import SwiftUI
import Carbon
import ServiceManagement

enum LaunchAtLogin {
    static var isEnabled: Bool {
        get {
            if #available(macOS 13.0, *) {
                return SMAppService.mainApp.status == .enabled
            } else {
                return legacyIsEnabled()
            }
        }
        set {
            if #available(macOS 13.0, *) {
                modernSet(newValue)
            } else {
                legacySet(newValue)
            }
        }
    }

    static func enableByDefaultOnFirstLaunch() {
        let key = "LaunchAtLogin.firstLaunchHandled"
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        isEnabled = true
    }

    @available(macOS 13.0, *)
    private static func modernSet(_ newValue: Bool) {
        do {
            if newValue {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            NSLog("LaunchAtLogin toggle failed: \(error)")
        }
    }

    // macOS 12 (Monterey) fallback: drive System Events via AppleScript.
    // Note: on first run macOS will prompt the user to allow automation of System Events.

    private static var bundlePath: String { Bundle.main.bundlePath }
    private static var bundleName: String {
        (bundlePath as NSString).lastPathComponent.replacingOccurrences(of: ".app", with: "")
    }

    private static func runAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let result = script.executeAndReturnError(&error)
        if let error = error {
            NSLog("LaunchAtLogin AppleScript error: \(error)")
            return nil
        }
        return result.stringValue
    }

    private static func legacyIsEnabled() -> Bool {
        let src = """
        tell application "System Events"
            if exists (login item "\(bundleName)") then
                return "1"
            else
                return "0"
            end if
        end tell
        """
        return runAppleScript(src) == "1"
    }

    private static func legacySet(_ newValue: Bool) {
        let src: String
        if newValue {
            src = """
            tell application "System Events"
                if not (exists (login item "\(bundleName)")) then
                    make login item at end with properties {path:"\(bundlePath)", hidden:false, name:"\(bundleName)"}
                end if
            end tell
            """
        } else {
            src = """
            tell application "System Events"
                if exists (login item "\(bundleName)") then
                    delete login item "\(bundleName)"
                end if
            end tell
            """
        }
        _ = runAppleScript(src)
    }
}

@main
struct InputShifterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

func myHotKeyHandler(nextHandler: EventHandlerCallRef?, theEvent: EventRef?, userData: UnsafeMutableRawPointer?) -> OSStatus {
    var hotKeyID = EventHotKeyID()
    let err = GetEventParameter(theEvent, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID)
    if err == noErr {
        switch hotKeyID.id {
        case 1: DDCWrapper.setInput(isLGSpecific: true, value: 0xD1) // Type C
        case 2: DDCWrapper.setInput(isLGSpecific: true, value: 0xD0) // DP
        case 3: DDCWrapper.setInput(isLGSpecific: true, value: 0x90) // HDMI1
        case 4: DDCWrapper.setInput(isLGSpecific: true, value: 0x91) // HDMI2
        default: break
        }
    }
    return noErr
}

class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    var statusItem: NSStatusItem?
    var popover = NSPopover()
    
    // Carbon Event handler for global shortcuts
    var eventHandlerRef: EventHandlerRef?
    var eventMonitor: Any?
    var mouseLeaveTimer: Timer?
    var localEventMonitor: Any?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusItem?.button {
            button.image = Self.makeMenuBarIcon()
            button.action = #selector(togglePopover(_:))
        }
        
        let contentView = ContentView()
        popover.contentSize = NSSize(width: 250, height: 200)
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: contentView)
        popover.delegate = self
        
        LaunchAtLogin.enableByDefaultOnFirstLaunch()

        setupHotkeys()
        
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            if let popover = self?.popover, popover.isShown {
                popover.performClose(event)
            }
        }
        
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            self?.resetMouseTimer()
            return event
        }
    }
    
    func resetMouseTimer() {
        mouseLeaveTimer?.invalidate()
        mouseLeaveTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            if let popover = self?.popover, popover.isShown {
                // Check if mouse is actually outside the popover window
                if let window = popover.contentViewController?.view.window {
                    let mouseLoc = NSEvent.mouseLocation
                    let windowFrame = window.frame
                    // Expand frame slightly to avoid edge jitter
                    let expandedFrame = windowFrame.insetBy(dx: -10, dy: -10)
                    if !expandedFrame.contains(mouseLoc) {
                        popover.performClose(nil)
                    }
                }
            }
        }
    }
    
    func popoverWillShow(_ notification: Notification) {
        resetMouseTimer()
    }
    
    func popoverWillClose(_ notification: Notification) {
        mouseLeaveTimer?.invalidate()
        mouseLeaveTimer = nil
    }
    
    // Menu-bar glyph (display outline + switch arrow) drawn as a template image,
    // so the system tints it for light/dark menu bars and the pressed state.
    static func makeMenuBarIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()

            let screen = NSBezierPath(roundedRect: NSRect(x: 1.5, y: 4.9, width: 15, height: 9.8), xRadius: 1.9, yRadius: 1.9)
            screen.lineWidth = 1.5
            screen.stroke()

            let stem = NSBezierPath()
            stem.move(to: NSPoint(x: 9, y: 4.9))
            stem.line(to: NSPoint(x: 9, y: 3.0))
            stem.lineWidth = 1.5
            stem.stroke()

            let base = NSBezierPath()
            base.lineCapStyle = .round
            base.move(to: NSPoint(x: 6.0, y: 2.35))
            base.line(to: NSPoint(x: 12.0, y: 2.35))
            base.lineWidth = 1.5
            base.stroke()

            let cy: CGFloat = 9.8
            let shaft = NSBezierPath()
            shaft.lineWidth = 1.3
            shaft.lineCapStyle = .round
            shaft.move(to: NSPoint(x: 5.5, y: cy))
            shaft.line(to: NSPoint(x: 12.5, y: cy))
            shaft.stroke()

            for (tipX, innerX): (CGFloat, CGFloat) in [(5.1, 7.2), (12.9, 10.8)] {
                let head = NSBezierPath()
                head.lineWidth = 1.3
                head.lineCapStyle = .round
                head.lineJoinStyle = .round
                head.move(to: NSPoint(x: innerX, y: cy + 1.85))
                head.line(to: NSPoint(x: tipX, y: cy))
                head.line(to: NSPoint(x: innerX, y: cy - 1.85))
                head.stroke()
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "InputShifter"
        return image
    }

    @objc func togglePopover(_ sender: AnyObject?) {
        if let button = statusItem?.button {
            if popover.isShown {
                popover.performClose(sender)
            } else {
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: NSRectEdge.minY)
            }
        }
    }
    
    func setupHotkeys() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        
        InstallEventHandler(GetApplicationEventTarget(), myHotKeyHandler, 1, &eventType, nil, &eventHandlerRef)
        
        // Command + Shift + 1, 2, 3, 4
        // Key codes: 1=18, 2=19, 3=20, 4=21
        let cmdModifier = UInt32(cmdKey | shiftKey)

        
        let hk1 = EventHotKeyID(signature: OSType(1), id: 1)
        var hk1Ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(18), cmdModifier, hk1, GetApplicationEventTarget(), 0, &hk1Ref)
        
        let hk2 = EventHotKeyID(signature: OSType(2), id: 2)
        var hk2Ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(19), cmdModifier, hk2, GetApplicationEventTarget(), 0, &hk2Ref)
        
        let hk3 = EventHotKeyID(signature: OSType(3), id: 3)
        var hk3Ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(20), cmdModifier, hk3, GetApplicationEventTarget(), 0, &hk3Ref)
        
        let hk4 = EventHotKeyID(signature: OSType(4), id: 4)
        var hk4Ref: EventHotKeyRef?
        RegisterEventHotKey(UInt32(21), cmdModifier, hk4, GetApplicationEventTarget(), 0, &hk4Ref)
    }
}

struct ContentView: View {
    @State private var launchAtLogin: Bool = LaunchAtLogin.isEnabled

    var body: some View {
        VStack(spacing: 15) {
            Text("LG Input Shifter")
                .font(.headline)
                .padding(.top, 10)
            
            HStack(spacing: 15) {
                InputButton(title: "Type C", shortcut: "⌘⇧1", icon: "cable.connector", action: {
                    DDCWrapper.setInput(isLGSpecific: true, value: 0xD1)
                })
                InputButton(title: "DP", shortcut: "⌘⇧2", icon: "display", action: {
                    DDCWrapper.setInput(isLGSpecific: true, value: 0xD0)
                })
            }

            HStack(spacing: 15) {
                InputButton(title: "HDMI1", shortcut: "⌘⇧3", icon: "tv", action: {
                    DDCWrapper.setInput(isLGSpecific: true, value: 0x90)
                })
                InputButton(title: "HDMI2", shortcut: "⌘⇧4", icon: "tv", action: {
                    DDCWrapper.setInput(isLGSpecific: true, value: 0x91)
                })
            }
            
            Toggle(isOn: $launchAtLogin) {
                Text("开机自动启动").font(.system(size: 12))
            }
            .toggleStyle(.checkbox)
            .padding(.top, 8)
            .onChange(of: launchAtLogin) { newValue in
                LaunchAtLogin.isEnabled = newValue
            }

            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            .padding(.top, 5)
            .padding(.bottom, 10)
        }
        .padding()
        .frame(width: 250)
    }
}

struct InputButton: View {
    let title: String
    let shortcut: String
    let icon: String
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            VStack {
                Image(systemName: icon)
                    .font(.system(size: 24))
                    .padding(.bottom, 2)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Text(shortcut)
                    .font(.system(size: 10))
                    .foregroundColor(.gray)
            }
            .frame(width: 90, height: 70)
            .background(Color(NSColor.controlBackgroundColor))
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
            )
        }
        .buttonStyle(PlainButtonStyle())
    }
}
