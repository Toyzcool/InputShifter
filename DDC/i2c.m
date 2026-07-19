@import Foundation;
@import IOKit;

#include <os/log.h>

#include "i2c.h"
#include "utils.h"

static os_log_t ddcLog(void) {
    static os_log_t log = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ log = os_log_create("com.toyz.InputShifter", "ddc"); });
    return log;
}

static int getBytesUsed(UInt8* data) {
    int bytes = 0;
    // Check up to DDC_BUFFER_SIZE bytes, not sizeof(data) which is just pointer size
    for (int i = 0; i < DDC_BUFFER_SIZE; ++i) {
        if (data[i] != 0) {
            bytes = i + 1;
        }
    }
    return bytes;
}

// Function to get ready for DDC operations for a specific display attribute
DDCPacket createDDCPacket(UInt8 attrCode) {
    DDCPacket packet = {};
    packet.data[2] = attrCode;
    packet.inputAddr = packet.data[2] == INPUT_ALT ? ALTERNATE_INPUT_ADDRESS : DEFAULT_INPUT_ADDRESS;
    return packet;
}

// Prepare DDC packet for read
void prepareDDCRead(UInt8* data) {
    data[0] = 0x82;
    data[1] = 0x01;
    data[3] = 0x6e ^ data[0] ^ data[1] ^ data[2] ^ data[3];
}

// Prepare DDC packet for write
void prepareDDCWrite(DDCPacket *packet, UInt16 newValue) {
    UInt8* data = packet->data;
    data[0] = 0x84;
    data[1] = 0x03;
    data[3] = (newValue) >> 8;
    data[4] = newValue & 255;
    data[5] = 0x6E ^ packet->inputAddr ^ data[0] ^ data[1] ^ data[2] ^ data[3] ^ data[4];
}


IOReturn performDDCRead(IOAVServiceRef avService, DDCPacket *packet) {
    memset(packet->data, 0, sizeof(UInt8) * DDC_BUFFER_SIZE);
    usleep(DDC_WAIT);
    return IOAVServiceReadI2C(avService, 0x37, packet->inputAddr, packet->data, 12);
}

IOReturn performDDCWrite(IOAVServiceRef avService, DDCPacket *packet) {
    IOReturn ret;

    for (int i = 0; i < DDC_ITERATIONS; ++i) {
        usleep(DDC_WAIT);
        if ((ret = IOAVServiceWriteI2C(avService, 0x37, packet->inputAddr, packet->data, getBytesUsed(packet->data)))) {
            return ret;
        }
    }
    return ret;
}


DDCValue convertI2CtoDDC(char *i2cBytes) {
    DDCValue displayAttr = {};
    NSData *i2cData = [NSData dataWithBytes:(const void *)i2cBytes length:(NSUInteger)11];
    NSRange maxValueRange = {7, 2};
    uint16_t maxValue = 0;
    [[i2cData subdataWithRange:maxValueRange] getBytes:&maxValue length:sizeof(2)];
    displayAttr.maxValue = CFSwapInt16BigToHost(maxValue);

    NSRange curValueRange = {8, 2};
    uint16_t curValue = 0;
    [[i2cData subdataWithRange:curValueRange] getBytes:&curValue length:sizeof(2)];
    displayAttr.curValue = CFSwapInt16BigToHost(curValue);

    return displayAttr;
}
// True if the service answers a harmless VCP 0x60 read with a valid DDC header.
static bool avServiceRespondsToDDC(IOAVServiceRef avService) {
    if (avService == NULL) return false;
    DDCPacket packet = createDDCPacket(INPUT);
    prepareDDCRead(packet.data);
    usleep(DDC_WAIT);
    if (IOAVServiceWriteI2C(avService, 0x37, packet.inputAddr, packet.data, 4) != 0) return false;
    if (performDDCRead(avService, &packet) != 0) return false;
    return packet.data[0] == 0x6e;
}

IOAVServiceRef copyWorkingAVService(void) {
    IOAVServiceRef avService = IOAVServiceCreate(kCFAllocatorDefault);
    if (avServiceRespondsToDDC(avService)) {
        return avService;
    }
    if (avService) CFRelease(avService);
    os_log_info(ddcLog(), "default AVService unusable, scanning External DCPAVServiceProxy nodes");

    io_iterator_t iter;
    io_registry_entry_t root = IORegistryGetRootEntry(kIOMainPortDefault);
    if (IORegistryEntryCreateIterator(root, kIOServicePlane, kIORegistryIterateRecursively, &iter) != KERN_SUCCESS) {
        return NULL;
    }

    IOAVServiceRef result = NULL;
    io_service_t service;
    while (result == NULL && (service = IOIteratorNext(iter)) != MACH_PORT_NULL) {
        io_name_t name;
        if (IORegistryEntryGetName(service, name) == KERN_SUCCESS && STR_EQ(name, "DCPAVServiceProxy")) {
            CFStringRef location = IORegistryEntrySearchCFProperty(service, kIOServicePlane, CFSTR("Location"),
                                                                   kCFAllocatorDefault, kIORegistryIterateRecursively);
            if (location != NULL) {
                if (CFStringCompare(CFSTR("External"), location, 0) == kCFCompareEqualTo) {
                    IOAVServiceRef candidate = IOAVServiceCreateWithService(kCFAllocatorDefault, service);
                    if (avServiceRespondsToDDC(candidate)) {
                        result = candidate;
                    } else if (candidate) {
                        CFRelease(candidate);
                    }
                }
                CFRelease(location);
            }
        }
        IOObjectRelease(service);
    }
    IOObjectRelease(iter);
    return result;
}

// Collects (+1 each) every External DCPAVServiceProxy — the monitor-side DDC
// endpoints. Returns the number found, up to max.
static int copyExternalAVServices(IOAVServiceRef *out, int max) {
    io_iterator_t iter;
    io_registry_entry_t root = IORegistryGetRootEntry(kIOMainPortDefault);
    if (IORegistryEntryCreateIterator(root, kIOServicePlane, kIORegistryIterateRecursively, &iter) != KERN_SUCCESS) {
        return 0;
    }

    int count = 0;
    io_service_t service;
    while (count < max && (service = IOIteratorNext(iter)) != MACH_PORT_NULL) {
        io_name_t name;
        if (IORegistryEntryGetName(service, name) == KERN_SUCCESS && STR_EQ(name, "DCPAVServiceProxy")) {
            CFStringRef location = IORegistryEntrySearchCFProperty(service, kIOServicePlane, CFSTR("Location"),
                                                                   kCFAllocatorDefault, kIORegistryIterateRecursively);
            if (location != NULL) {
                if (CFStringCompare(CFSTR("External"), location, 0) == kCFCompareEqualTo) {
                    IOAVServiceRef candidate = IOAVServiceCreateWithService(kCFAllocatorDefault, service);
                    if (candidate != NULL) {
                        out[count++] = candidate;
                    }
                }
                CFRelease(location);
            }
        }
        IOObjectRelease(service);
    }
    IOObjectRelease(iter);
    return count;
}

bool DDCWriteAppleSilicon(uint8_t control_id, uint16_t new_value, uint8_t sourceAddr) {
    DDCPacket packet = {};
    packet.data[2] = control_id;
    packet.inputAddr = sourceAddr;

    prepareDDCWrite(&packet, new_value);

    // Target the monitor's External DCP endpoints explicitly and blindly write
    // to every one of them (original write semantics, deterministic routing).
    // IOAVServiceCreate's "default" service is ambiguous: depending on link
    // state it may vanish or point away from the monitor.
    IOAVServiceRef services[MAX_DISPLAYS];
    int count = copyExternalAVServices(services, MAX_DISPLAYS);

    if (count == 0) {
        // Link torn down (e.g. after the monitor switched away on macOS 26
        // beta). Fire the legacy default service as a last resort, but report
        // failure so the user hears feedback instead of a silent no-op.
        os_log_error(ddcLog(), "no External DCPAVServiceProxy — display link is down");
        IOAVServiceRef fallback = IOAVServiceCreate(kCFAllocatorDefault);
        if (fallback != NULL) {
            performDDCWrite(fallback, &packet);
            CFRelease(fallback);
        }
        return false;
    }

    bool anyOK = false;
    for (int i = 0; i < count; i++) {
        IOReturn err = performDDCWrite(services[i], &packet);
        if (err == 0) {
            anyOK = true;
        } else {
            os_log_error(ddcLog(), "DDC write on external service %d/%d failed: 0x%X", i + 1, count, err);
        }
        CFRelease(services[i]);
    }
    os_log_info(ddcLog(), "DDC write vcp=0x%02X value=0x%04X via %d external service(s) -> %{public}s",
                control_id, new_value, count, anyOK ? "ok" : "FAILED");
    return anyOK;
}
