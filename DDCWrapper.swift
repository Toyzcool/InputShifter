import AppKit
import Foundation
import IOKit
import os.log

public struct DDCWrapper {
    // DDC transactions block for 100ms+ (spec-mandated waits), keep them off the main thread.
    private static let queue = DispatchQueue(label: "com.toyz.InputShifter.ddc", qos: .userInitiated)
    private static let log = OSLog(subsystem: "com.toyz.InputShifter", category: "app")

    // Newer commands supersede in-flight retry loops.
    private static let genLock = NSLock()
    private static var generation: UInt64 = 0

    private static func nextGeneration() -> UInt64 {
        genLock.lock(); defer { genLock.unlock() }
        generation &+= 1
        return generation
    }

    private static func isCurrent(_ gen: UInt64) -> Bool {
        genLock.lock(); defer { genLock.unlock() }
        return gen == generation
    }

    public static func setInput(isLGSpecific: Bool, value: UInt16) {
        let controlID: UInt8 = isLGSpecific ? 0xF4 : 0x60
        let sourceAddr: UInt8 = isLGSpecific ? 0x50 : 0x51
        let gen = nextGeneration()

        queue.async {
            // The External DCP service can flap while the link (re)negotiates,
            // so retry briefly unless a newer command has superseded this one.
            var ok = writeOnce(controlID, value, sourceAddr)
            var attempts = 1
            while !ok && attempts < 3 && isCurrent(gen) {
                usleep(800_000)
                guard isCurrent(gen) else { return }
                ok = writeOnce(controlID, value, sourceAddr)
                attempts += 1
            }

            os_log("setInput vcp=0x%02X value=0x%04X attempts=%d -> %{public}@",
                   log: log, controlID, value, attempts, ok ? "ok" : "FAILED")
            if !ok && isCurrent(gen) {
                // Audible cue: the command could not reach the display.
                DispatchQueue.main.async { NSSound.beep() }
            }
        }
    }

    private static func writeOnce(_ controlID: UInt8, _ value: UInt16, _ sourceAddr: UInt8) -> Bool {
        #if arch(arm64)
        return DDCWriteAppleSilicon(controlID, value, sourceAddr)
        #else
        return DDCWriteIntelWrapper(controlID, value, sourceAddr)
        #endif
    }
}
