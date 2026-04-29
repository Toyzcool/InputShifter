#include "DDC.h"
#include "SharedDDC.h"
#include "i2c.h"
#include "ioregistry.h"

// Apple Silicon wrapper
bool DDCWriteAppleSilicon(uint8_t control_id, uint16_t new_value, uint8_t sourceAddr);
bool DDCWriteIntelWrapper(uint8_t control_id, uint16_t new_value, uint8_t sourceAddr);
