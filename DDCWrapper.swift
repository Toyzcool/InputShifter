import Foundation
import IOKit

public struct DDCWrapper {
    public static func setInput(isLGSpecific: Bool, value: UInt16) {
        let controlID: UInt8 = isLGSpecific ? 0xF4 : 0x60
        let sourceAddr: UInt8 = isLGSpecific ? 0x50 : 0x51
        
        #if arch(arm64)
        _ = DDCWriteAppleSilicon(controlID, value, sourceAddr)
        #else
        _ = DDCWriteIntelWrapper(controlID, value, sourceAddr)
        #endif
    }
}
