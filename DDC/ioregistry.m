@import Foundation;
@import IOKit;
@import ApplicationServices;
@import CoreGraphics;

#include "ioregistry.h"
#include "utils.h"

// Returns a +1 reference (caller releases).
static CFTypeRef getCFStringRef(io_service_t service, char* key) {
    CFStringRef cfstring = CFStringCreateWithCString(kCFAllocatorDefault, key, kCFStringEncodingASCII);
    CFTypeRef value = IORegistryEntrySearchCFProperty(service, kIOServicePlane, cfstring, kCFAllocatorDefault, kIORegistryIterateRecursively);
    CFRelease(cfstring);
    return value;
}

CGDisplayCount getOnlineDisplayInfos(DisplayInfos* displayInfos) {
    // Getting online display list and count
    CGDisplayCount screenCount;
    CGDirectDisplayID screenList[MAX_DISPLAYS];
    CGGetOnlineDisplayList(MAX_DISPLAYS, screenList, &screenCount);

    int validDisplayCount = 0;
    // Fetching each display infos from IOKit
    for (int i = 0; i < (int)screenCount && validDisplayCount < MAX_DISPLAYS; i++) {
        DisplayInfos *currDisplay = displayInfos + validDisplayCount;
        currDisplay->id = screenList[i];

        // This is a private API, but it's a shortcut to get the system UUID
        CFDictionaryRef displayInfoDict = CoreDisplay_DisplayCreateInfoDictionary(currDisplay->id);
        if (displayInfoDict == NULL) {
            // Skip virtual displays that don't provide info dictionary
            continue;
        }

        currDisplay->serial = CGDisplaySerialNumber(currDisplay->id);
        currDisplay->model = CGDisplayModelNumber(currDisplay->id);
        currDisplay->vendor = CGDisplayVendorNumber(currDisplay->id);

        NSString *uuid = (NSString *)CFDictionaryGetValue(displayInfoDict, CFSTR("kCGDisplayUUID"));
        NSString *ioLocation = (NSString *)CFDictionaryGetValue(displayInfoDict, CFSTR("IODisplayLocation"));

        // Skip virtual displays (like Sidecar/AirPlay) that don't have required properties
        if (uuid == NULL || ioLocation == NULL) {
            CFRelease(displayInfoDict);
            continue;
        }
        currDisplay->uuid = [[uuid copy] autorelease];
        currDisplay->ioLocation = [[ioLocation copy] autorelease];
        CFRelease(displayInfoDict);

        // Retrieving IORegistry entry for display
        currDisplay->adapter = IORegistryEntryCopyFromPath(kIOMainPortDefault, (CFStringRef)currDisplay->ioLocation);
        if (currDisplay->adapter == MACH_PORT_NULL) {
            continue;
        }

        // If successful, we can retrieve the EDID UUID, and other display attributes
        CFTypeRef edidRef = getCFStringRef(currDisplay->adapter, "EDID UUID");
        currDisplay->edid = edidRef ? [[(NSString *)edidRef copy] autorelease] : nil;
        if (edidRef) CFRelease(edidRef);

        CFDictionaryRef displayAttrs = getCFStringRef(currDisplay->adapter, "DisplayAttributes");
        if (displayAttrs) {
            NSDictionary* displayAttrsNS = (NSDictionary*)displayAttrs;
            NSDictionary* productAttrs = [displayAttrsNS objectForKey:@"ProductAttributes"];
            if (productAttrs) {
                currDisplay->productName = [[[productAttrs objectForKey:@"ProductName"] copy] autorelease] ?: @"Unknown Display";
                currDisplay->manufacturer = [[[productAttrs objectForKey:@"ManufacturerID"] copy] autorelease];
                currDisplay->alphNumSerial = [[[productAttrs objectForKey:@"AlphanumericSerialNumber"] copy] autorelease];
            }
            CFRelease(displayAttrs);
        }

        IOObjectRelease(currDisplay->adapter);
        currDisplay->adapter = MACH_PORT_NULL;

        validDisplayCount++;
    }

    return validDisplayCount;
}

/* 
 *  Returns display identifier based on identification method
 *  Allowed methods are:
 *  - id    Display ID                          "<id>"
 *  - uuid  Display UUID                        "<uuid>"
 *  - edid  Display EDID UUID                   "<edid>"
 *  - seid  Display Alphnum SN + EDID UUID      "<an_serial>:<edid>"
 *  - basic Match basic identifiers             "<vendor>:<model>:<serial>"
 *  - ext   Match basic + extended identifiers  "<vendor>:<model>:<serial>:<manufacturer>:<an_serial>:<name>"
 *  - full  Match basic + extended + location   "<vendor>:<model>:<serial>:<manufacturer>:<an_serial>:<name>:<location>"
 */
NSString *getDisplayIdentifier(DisplayInfos *display, char *identificationMethod) {
    if (STR_EQ(identificationMethod, "id")) {
        return [NSString stringWithFormat:@"%u", display->id];
    } else if (STR_EQ(identificationMethod, "uuid")) {
        return display->uuid ?: @"";
    } else if (STR_EQ(identificationMethod, "edid")) {
        return display->edid ?: @"";
    } else if (STR_EQ(identificationMethod, "seid")) {
        return [NSString stringWithFormat:@"%@:%@",
            display->alphNumSerial ?: @"",
            display->edid ?: @""];
    } else if (STR_EQ(identificationMethod, "basic")) {
        return [NSString stringWithFormat:@"%u:%u:%u",
            display->vendor,
            display->model,
            display->serial];
    } else if (STR_EQ(identificationMethod, "ext")) {
        return [NSString stringWithFormat:@"%d:%d:%d:%@:%@:%@",
            display->vendor,
            display->model,
            display->serial,
            display->manufacturer ?: @"",
            display->alphNumSerial ?: @"",
            display->productName ?: @""];
    } else if (STR_EQ(identificationMethod, "full")) {
        return [NSString stringWithFormat:@"%d:%d:%d:%@:%@:%@:%@",
            display->vendor,
            display->model,
            display->serial,
            display->manufacturer ?: @"",
            display->alphNumSerial ?: @"",
            display->productName ?: @"",
            display->ioLocation ?: @""];
    }
    return NULL;
}

DisplayInfos* selectDisplay(DisplayInfos *displays, int connectedDisplays, char *displayIdentifier) {

    // Checking if display identifier is a display index from the "list" command
    char *stop;
    long displayNumber = strtol(displayIdentifier, &stop, 10);
    if (*stop == '\0') {
        return displayNumber <= connectedDisplays ? displays + (displayNumber - 1) : NULL;
    }

    // Checking if an identification method is specified, otherwise defaulting to UUID
    char *identificationMethod = "uuid";
    char *delimiter = strstr(displayIdentifier, "=");
    if (delimiter != NULL) {
        // Delimiter should not be at the beginning or end of the string
        if (delimiter == displayIdentifier || delimiter == displayIdentifier + strlen(displayIdentifier) - 1) return NULL;
        // Splitting display identifier into identification method and value
        *delimiter = '\0';
        identificationMethod = displayIdentifier;
        displayIdentifier = delimiter + 1;
    }

    // Searching for display that matchs the identifier for the given identification method
    for (int i = 0; i < connectedDisplays; i++) {
        const char *displayValue = getDisplayIdentifier(displays + i, identificationMethod).UTF8String;
        if (displayValue != NULL && STR_EQ(displayIdentifier, displayValue)) {
            return displays + i;
        }
    }
    return NULL;
}

static kern_return_t getIORegistryRootIterator(io_iterator_t* iter) {
    io_registry_entry_t root = IORegistryGetRootEntry(kIOMainPortDefault);
    kern_return_t ret = IORegistryEntryCreateIterator(root, kIOServicePlane, kIORegistryIterateRecursively, iter);
    if (ret != KERN_SUCCESS) {
        IOObjectRelease(*iter);
    }
    return ret;
}

IOAVServiceRef getDefaultDisplayAVService() {
    return IOAVServiceCreate(kCFAllocatorDefault);
}

IOAVServiceRef getDisplayAVService(DisplayInfos* displayInfos) {
    if (displayInfos == NULL || displayInfos->ioLocation == NULL) {
        return NULL;
    }

    io_iterator_t iter;
    if (getIORegistryRootIterator(&iter) != KERN_SUCCESS) {
        return NULL;
    }

    // Registry children follow their parent in iteration order, so look for the
    // first External DCPAVServiceProxy after the display's own registry node.
    IOAVServiceRef result = NULL;
    bool passedDisplayNode = false;
    io_service_t service;
    while (result == NULL && (service = IOIteratorNext(iter)) != MACH_PORT_NULL) {
        if (!passedDisplayNode) {
            io_string_t servicePath;
            if (IORegistryEntryGetPath(service, kIOServicePlane, servicePath) == KERN_SUCCESS &&
                STR_EQ(servicePath, displayInfos->ioLocation.UTF8String)) {
                passedDisplayNode = true;
            }
        } else {
            io_name_t name;
            if (IORegistryEntryGetName(service, name) == KERN_SUCCESS && STR_EQ(name, "DCPAVServiceProxy")) {
                CFStringRef location = (CFStringRef)getCFStringRef(service, "Location");
                if (location != NULL) {
                    if (CFStringCompare(CFSTR("External"), location, 0) == kCFCompareEqualTo) {
                        result = IOAVServiceCreateWithService(kCFAllocatorDefault, service);
                    }
                    CFRelease(location);
                }
            }
        }
        IOObjectRelease(service);
    }
    IOObjectRelease(iter);
    return result;
}