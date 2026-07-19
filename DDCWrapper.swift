import AppKit
import Foundation
import IOKit
import os.log

public struct DDCWrapper {
    // DDC transactions block for 100ms+ (spec-mandated waits), keep them off the main thread.
    private static let queue = DispatchQueue(label: "com.toyz.InputShifter.ddc", qos: .userInitiated)
    private static let log = OSLog(subsystem: "com.toyz.InputShifter", category: "app")

    public static func setInput(isLGSpecific: Bool, value: UInt16) {
        let controlID: UInt8 = isLGSpecific ? 0xF4 : 0x60
        let sourceAddr: UInt8 = isLGSpecific ? 0x50 : 0x51

        queue.async {
            let ok: Bool
            #if arch(arm64)
            ok = DDCWriteAppleSilicon(controlID, value, sourceAddr)
            #else
            ok = DDCWriteIntelWrapper(controlID, value, sourceAddr)
            #endif

            os_log("setInput vcp=0x%02X value=0x%04X -> %{public}@",
                   log: log, controlID, value, ok ? "ok" : "FAILED")
            if !ok {
                // Audible cue: the command could not reach the display
                // (e.g. the link was torn down after switching away).
                DispatchQueue.main.async { NSSound.beep() }
            }
        }
    }
}
