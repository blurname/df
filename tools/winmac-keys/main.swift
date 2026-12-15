import Cocoa
import CoreGraphics
import Foundation
import IOKit.hid

// MARK: - Constants & KeyCodes (ANSI macOS Virtual KeyCodes)

private let kSelfEventTag: Int64 = 0x574D_4B59 // "WMKY"

// Device-dependent modifier masks from IOKit/hidsystem/IOLLEvent.h
private let kDeviceLeftControlMask: UInt64  = 0x0000_0001
private let kDeviceLeftShiftMask: UInt64    = 0x0000_0002
private let kDeviceRightShiftMask: UInt64   = 0x0000_0004
private let kDeviceLeftCommandMask: UInt64  = 0x0000_0008
private let kDeviceRightCommandMask: UInt64 = 0x0000_0010
private let kDeviceLeftOptionMask: UInt64   = 0x0000_0020
private let kDeviceRightOptionMask: UInt64  = 0x0000_0040
private let kDeviceRightControlMask: UInt64 = 0x0000_2000

private enum KeyCode: Int64 {
    case s = 1
    case d = 2
    case f = 3
    case c = 8
    case v = 9
    case q = 12
    case w = 13
    case e = 14
    case r = 15
    case y = 16
    case z = 6
    case num1 = 18
    case num2 = 19
    case num3 = 20
    case num4 = 21
    case num6 = 22
    case num5 = 23
    case num9 = 25
    case num7 = 26
    case num8 = 28
    case openBracket = 33
    case i = 34
    case closeBracket = 30
    case l = 37
    case period = 47
    case tab = 48
    case space = 49
    case grave = 50
    case backspace = 51
    case escape = 53
    case f11 = 103
    case f12 = 111
    case home = 115
    case forwardDelete = 117
    case f4 = 118
    case end = 119
    case leftArrow = 123
    case rightArrow = 124
    case downArrow = 125
    case upArrow = 126
}

private let kDockSlotByKeyCode: [Int64: Int] = [
    KeyCode.num1.rawValue: 1,
    KeyCode.num2.rawValue: 2,
    KeyCode.num3.rawValue: 3,
    KeyCode.num4.rawValue: 4,
    KeyCode.num5.rawValue: 5,
    KeyCode.num6.rawValue: 6,
    KeyCode.num7.rawValue: 7,
    KeyCode.num8.rawValue: 8,
    KeyCode.num9.rawValue: 9,
]

private let kTerminalBundleIDs: Set<String> = [
    "com.mitchellh.ghostty",
    "com.superlogical.rex",
    "dev.herdr.app",
]

private let kBrowserBundleIDs: Set<String> = [
    "com.apple.Safari",
    "com.google.Chrome",
    "com.microsoft.edgemac",
    "org.mozilla.firefox",
    "com.brave.Browser",
    "com.vivaldi.Vivaldi",
]

private let kHerdrBundleID = "dev.herdr.app"

// MARK: - Hardware-Layer HID Remapping (hidutil)

private enum HIDRemap {
    // Built-in keyboard:
    //   CapsLock (0x700000039) <-> Escape (0x700000029)
    //   Left Option (0x7000000E2) <-> Left Command (0x7000000E3)
    //   Right Option (0x7000000E6) <-> Right Command (0x7000000E7)
    private static let builtInMappingJSON = """
    {"UserKeyMapping":[\
    {"HIDKeyboardModifierMappingSrc":30064771129,"HIDKeyboardModifierMappingDst":30064771113},\
    {"HIDKeyboardModifierMappingSrc":30064771113,"HIDKeyboardModifierMappingDst":30064771129},\
    {"HIDKeyboardModifierMappingSrc":30064771298,"HIDKeyboardModifierMappingDst":30064771299},\
    {"HIDKeyboardModifierMappingSrc":30064771299,"HIDKeyboardModifierMappingDst":30064771298},\
    {"HIDKeyboardModifierMappingSrc":30064771302,"HIDKeyboardModifierMappingDst":30064771303},\
    {"HIDKeyboardModifierMappingSrc":30064771303,"HIDKeyboardModifierMappingDst":30064771302}\
    ]}
    """

    // External keyboards:
    //   CapsLock (0x700000039) <-> Escape (0x700000029)
    private static let externalMappingJSON = """
    {"UserKeyMapping":[\
    {"HIDKeyboardModifierMappingSrc":30064771129,"HIDKeyboardModifierMappingDst":30064771113},\
    {"HIDKeyboardModifierMappingSrc":30064771113,"HIDKeyboardModifierMappingDst":30064771129}\
    ]}
    """

    static func applyAll() {
        runHidutil(["property", "--matching", "{\"Built-In\":true}", "--set", builtInMappingJSON])
        runHidutil(["property", "--matching", "{\"Built-In\":false}", "--set", externalMappingJSON])
    }

    static func resetAll() {
        runHidutil(["property", "--set", "{\"UserKeyMapping\":[]}"])
    }

    private static func runHidutil(_ args: [String]) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
        task.arguments = args
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
        task.waitUntilExit()
    }
}

// MARK: - Dock Slot & App Launcher (Native NSWorkspace, <5ms)

private enum AppLauncher {
    private static let queue = DispatchQueue(label: "com.bl.winmac-keys.launcher", qos: .userInteractive)

    static func activateDockSlot(_ slot: Int) {
        queue.async {
            guard let dockDefaults = UserDefaults(suiteName: "com.apple.dock"),
                  let tiles = dockDefaults.array(forKey: "persistent-apps") as? [[String: Any]] else {
                return
            }
            var appURLs: [URL] = []
            appURLs.reserveCapacity(tiles.count)
            for tile in tiles {
                guard let tileData = tile["tile-data"] as? [String: Any],
                      let fileData = tileData["file-data"] as? [String: Any],
                      let urlString = fileData["_CFURLString"] as? String,
                      let url = URL(string: urlString),
                      url.isFileURL,
                      url.pathExtension.lowercased() == "app" else {
                    continue
                }
                appURLs.append(url)
            }
            let idx = slot - 1
            guard idx >= 0 && idx < appURLs.count else { return }
            let appURL = appURLs[idx]
            guard FileManager.default.fileExists(atPath: appURL.path) else { return }
            openApp(at: appURL)
        }
    }

    static func openFinder() {
        queue.async {
            openApp(at: URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
        }
    }

    static func openSystemSettings() {
        queue.async {
            if let url = URL(string: "x-apple.systempreferences:") {
                NSWorkspace.shared.open(url)
            }
        }
    }

    private static func openApp(at url: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
    }
}

// MARK: - Synthetic Key Posting

private enum KeyPoster {
    static func sendKey(_ keyCode: Int64, flags: CGEventFlags = []) {
        guard let src = CGEventSource(stateID: .hidSystemState),
              let down = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(keyCode), keyDown: true),
              let up = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(keyCode), keyDown: false) else {
            return
        }
        down.flags = flags
        up.flags = flags
        down.setIntegerValueField(.eventSourceUserData, value: kSelfEventTag)
        up.setIntegerValueField(.eventSourceUserData, value: kSelfEventTag)
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }

    static func sendFlagsChanged(keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let src = CGEventSource(stateID: .hidSystemState),
              let ev = CGEvent(keyboardEventSource: src, virtualKey: keyCode, keyDown: false) else {
            return
        }
        ev.type = .flagsChanged
        ev.flags = flags
        ev.setIntegerValueField(.eventSourceUserData, value: kSelfEventTag)
        ev.post(tap: .cghidEventTap)
    }
}

// MARK: - Core Key Remapper

private final class WinMacRemapper {
    var eventTap: CFMachPort?
    private var frontmostBundleID: String = ""

    // Single-tap Win (Command) -> Spotlight
    private var cmdWasDown = false
    private var cmdDownTimeNs: UInt64 = 0
    private var cmdUsedWithOtherKey = false
    private let aloneTimeoutNs: UInt64 = 250_000_000 // 250ms

    // Alt+Tab native App Switcher state
    private var altTabActive = false
    private var optWasDown = false

    // KeyCodes whose keyDown was consumed so we also consume their keyUp
    private var swallowedKeyCodes = Set<Int64>()

    init() {
        frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication {
                self?.frontmostBundleID = app.bundleIdentifier ?? ""
            }
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { _ in
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 1.0) {
                HIDRemap.applyAll()
            }
        }
    }

    private var isTerminal: Bool { kTerminalBundleIDs.contains(frontmostBundleID) }
    private var isBrowser: Bool { kBrowserBundleIDs.contains(frontmostBundleID) }
    private var isHerdr: Bool { frontmostBundleID == kHerdrBundleID }

    func handle(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        // Ignore our own synthetic events
        if event.getIntegerValueField(.eventSourceUserData) == kSelfEventTag {
            return Unmanaged.passUnretained(event)
        }

        switch type {
        case .flagsChanged:
            return handleFlagsChanged(event)
        case .keyDown:
            return handleKeyDown(event)
        case .keyUp:
            return handleKeyUp(event)
        default:
            return Unmanaged.passUnretained(event)
        }
    }

    private func handleFlagsChanged(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let flags = event.flags
        let cmdDown = flags.contains(.maskCommand)
        let optDown = flags.contains(.maskAlternate)
        let ctrlDown = flags.contains(.maskControl)
        let shiftDown = flags.contains(.maskShift)

        // Track single-tap Command (Win key) -> Spotlight
        if cmdDown && !cmdWasDown {
            cmdWasDown = true
            cmdDownTimeNs = DispatchTime.now().uptimeNanoseconds
            cmdUsedWithOtherKey = optDown || ctrlDown || shiftDown
        } else if !cmdDown && cmdWasDown {
            cmdWasDown = false
            let elapsed = DispatchTime.now().uptimeNanoseconds &- cmdDownTimeNs
            if !cmdUsedWithOtherKey && elapsed <= aloneTimeoutNs {
                DispatchQueue.main.async {
                    KeyPoster.sendKey(KeyCode.space.rawValue, flags: .maskCommand)
                }
            }
            cmdUsedWithOtherKey = false
        } else if cmdDown && (optDown || ctrlDown || shiftDown) {
            cmdUsedWithOtherKey = true
        }

        // Release native Cmd+Tab switcher when Option (Alt) is released
        if optWasDown && !optDown && altTabActive {
            altTabActive = false
            optWasDown = false
            var releaseFlags = flags
            releaseFlags.remove(.maskCommand)
            releaseFlags.remove(.maskAlternate)
            DispatchQueue.main.async {
                KeyPoster.sendFlagsChanged(keyCode: 55, flags: releaseFlags)
            }
            return nil
        }
        optWasDown = optDown

        return Unmanaged.passUnretained(event)
    }

    private func handleKeyUp(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        if swallowedKeyCodes.remove(keyCode) != nil {
            return nil
        }
        if altTabActive && event.flags.contains(.maskAlternate) {
            var newFlags = event.flags
            newFlags.remove(.maskAlternate)
            newFlags.insert(.maskCommand)
            event.flags = newFlags
        }
        return Unmanaged.passUnretained(event)
    }

    private func handleKeyDown(_ event: CGEvent) -> Unmanaged<CGEvent>? {
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        let raw = flags.rawValue

        if cmdWasDown {
            cmdUsedWithOtherKey = true
        }

        let hasCmd = flags.contains(.maskCommand)
        let hasOpt = flags.contains(.maskAlternate)
        let hasCtrl = flags.contains(.maskControl)
        let hasShift = flags.contains(.maskShift)
        let hasLeftCtrl = (raw & kDeviceLeftControlMask) != 0

        // 0. If Alt+Tab switcher is active, keep translating Option -> Command
        if altTabActive && hasOpt {
            var newFlags = flags
            newFlags.remove(.maskAlternate)
            newFlags.insert(.maskCommand)
            event.flags = newFlags
            return Unmanaged.passUnretained(event)
        }

        // 1. Windows key (Command) layer — no Ctrl/Opt
        if hasCmd && !hasCtrl && !hasOpt {
            if let result = handleWinLayer(event: event, keyCode: keyCode, hasShift: hasShift) {
                return result.event
            }
        }

        // 2. Windows Alt (Option) layer — no Ctrl/Cmd
        if hasOpt && !hasCtrl && !hasCmd {
            if let result = handleAltLayer(event: event, keyCode: keyCode, flags: flags, hasShift: hasShift) {
                return result.event
            }
        }

        // 3. Terminal layer (Ghostty / Rex / Herdr): Ctrl+Shift+C/V -> Cmd+C/V, keep all other Ctrl signals
        if isTerminal && hasCtrl && !hasCmd && !hasOpt {
            if hasShift && (keyCode == KeyCode.c.rawValue || keyCode == KeyCode.v.rawValue) {
                event.flags = .maskCommand
                return Unmanaged.passUnretained(event)
            }
            return Unmanaged.passUnretained(event)
        }

        // 4. Windows Ctrl layer (non-terminal GUI apps): Left Control behaves like Command
        if !isTerminal && hasLeftCtrl && !hasCmd {
            return handleCtrlLayer(event: event, keyCode: keyCode, flags: flags, hasOpt: hasOpt, hasShift: hasShift)
        }

        return Unmanaged.passUnretained(event)
    }

    private struct Action {
        let event: Unmanaged<CGEvent>?
    }

    // MARK: Win (Command) Layer

    private func handleWinLayer(event: CGEvent, keyCode: Int64, hasShift: Bool) -> Action? {
        // Win+1..9 -> Dock pinned apps
        if !hasShift, let slot = kDockSlotByKeyCode[keyCode] {
            swallowedKeyCodes.insert(keyCode)
            AppLauncher.activateDockSlot(slot)
            return Action(event: nil)
        }

        // Win+Shift+S -> Screenshot (Cmd+Shift+4)
        if hasShift && keyCode == KeyCode.s.rawValue {
            event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.num4.rawValue)
            event.flags = [.maskCommand, .maskShift]
            return Action(event: Unmanaged.passUnretained(event))
        }

        guard !hasShift else { return nil }

        switch keyCode {
        case KeyCode.l.rawValue:
            // Win+L -> Lock Screen (Ctrl+Cmd+Q)
            event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.q.rawValue)
            event.flags = [.maskControl, .maskCommand]
            return Action(event: Unmanaged.passUnretained(event))

        case KeyCode.e.rawValue:
            swallowedKeyCodes.insert(keyCode)
            AppLauncher.openFinder()
            return Action(event: nil)

        case KeyCode.i.rawValue:
            swallowedKeyCodes.insert(keyCode)
            AppLauncher.openSystemSettings()
            return Action(event: nil)

        case KeyCode.d.rawValue:
            // Win+D -> Show Desktop (Fn+F11)
            event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.f11.rawValue)
            event.flags = [.maskSecondaryFn]
            return Action(event: Unmanaged.passUnretained(event))

        case KeyCode.r.rawValue, KeyCode.s.rawValue:
            // Win+R / Win+S -> Spotlight (Cmd+Space)
            event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.space.rawValue)
            event.flags = [.maskCommand]
            return Action(event: Unmanaged.passUnretained(event))

        case KeyCode.space.rawValue:
            // Win+Space -> Switch input source (Ctrl+Space)
            event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.space.rawValue)
            event.flags = [.maskControl]
            return Action(event: Unmanaged.passUnretained(event))

        case KeyCode.period.rawValue:
            // Win+. -> Emoji picker (Ctrl+Cmd+Space)
            event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.space.rawValue)
            event.flags = [.maskControl, .maskCommand]
            return Action(event: Unmanaged.passUnretained(event))

        case KeyCode.tab.rawValue:
            // Win+Tab -> Mission Control (Ctrl+Up)
            event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.upArrow.rawValue)
            event.flags = [.maskControl]
            return Action(event: Unmanaged.passUnretained(event))

        case KeyCode.leftArrow.rawValue:
            event.flags = [.maskSecondaryFn, .maskControl]
            return Action(event: Unmanaged.passUnretained(event))

        case KeyCode.rightArrow.rawValue:
            event.flags = [.maskSecondaryFn, .maskControl]
            return Action(event: Unmanaged.passUnretained(event))

        case KeyCode.upArrow.rawValue:
            event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.f.rawValue)
            event.flags = [.maskSecondaryFn, .maskControl]
            return Action(event: Unmanaged.passUnretained(event))

        case KeyCode.downArrow.rawValue:
            event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.r.rawValue)
            event.flags = [.maskSecondaryFn, .maskControl]
            return Action(event: Unmanaged.passUnretained(event))

        default:
            return nil
        }
    }

    // MARK: Alt (Option) Layer

    private func handleAltLayer(event: CGEvent, keyCode: Int64, flags: CGEventFlags, hasShift: Bool) -> Action? {
        // Herdr App: Alt+` -> F12
        if isHerdr && !hasShift && keyCode == KeyCode.grave.rawValue {
            swallowedKeyCodes.insert(keyCode)
            KeyPoster.sendKey(KeyCode.f12.rawValue, flags: [])
            return Action(event: nil)
        }

        // Alt+Tab / Alt+Shift+Tab -> native Cmd+Tab App Switcher
        if keyCode == KeyCode.tab.rawValue {
            altTabActive = true
            var cmdFlags: CGEventFlags = [.maskCommand]
            if hasShift { cmdFlags.insert(.maskShift) }
            KeyPoster.sendFlagsChanged(keyCode: 55, flags: cmdFlags)
            event.flags = cmdFlags
            return Action(event: Unmanaged.passUnretained(event))
        }

        // Alt+Shift+F4 -> Quit app (Cmd+Q); Alt+F4 -> Close window (Cmd+W)
        if keyCode == KeyCode.f4.rawValue {
            event.setIntegerValueField(.keyboardEventKeycode, value: hasShift ? KeyCode.q.rawValue : KeyCode.w.rawValue)
            event.flags = [.maskCommand]
            return Action(event: Unmanaged.passUnretained(event))
        }

        // Browser back/forward: Alt+Left/Right -> Cmd+[/]
        if isBrowser && !hasShift {
            if keyCode == KeyCode.leftArrow.rawValue {
                event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.openBracket.rawValue)
                event.flags = [.maskCommand]
                return Action(event: Unmanaged.passUnretained(event))
            }
            if keyCode == KeyCode.rightArrow.rawValue {
                event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.closeBracket.rawValue)
                event.flags = [.maskCommand]
                return Action(event: Unmanaged.passUnretained(event))
            }
        }

        return nil
    }

    // MARK: Ctrl Layer (Non-Terminal GUI Apps)

    private func handleCtrlLayer(event: CGEvent, keyCode: Int64, flags: CGEventFlags, hasOpt: Bool, hasShift: Bool) -> Unmanaged<CGEvent>? {
        if !hasOpt {
            // Ctrl+Tab / Ctrl+Shift+Tab -> keep native Ctrl+Tab (browser/editor tabs)
            if keyCode == KeyCode.tab.rawValue {
                return Unmanaged.passUnretained(event)
            }

            // Ctrl+Y -> Redo (Cmd+Shift+Z)
            if !hasShift && keyCode == KeyCode.y.rawValue {
                event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.z.rawValue)
                event.flags = [.maskCommand, .maskShift]
                return Unmanaged.passUnretained(event)
            }

            // Ctrl+F4 -> Close tab/window (Cmd+W)
            if !hasShift && keyCode == KeyCode.f4.rawValue {
                event.setIntegerValueField(.keyboardEventKeycode, value: KeyCode.w.rawValue)
                event.flags = [.maskCommand]
                return Unmanaged.passUnretained(event)
            }

            // Ctrl+Left/Right -> Word navigation (Opt+Left/Right, preserve Shift)
            if keyCode == KeyCode.leftArrow.rawValue || keyCode == KeyCode.rightArrow.rawValue {
                var newFlags: CGEventFlags = [.maskAlternate]
                if hasShift { newFlags.insert(.maskShift) }
                event.flags = newFlags
                return Unmanaged.passUnretained(event)
            }

            // Ctrl+Backspace / Ctrl+Delete -> Delete word (Opt+Backspace / Opt+Delete)
            if !hasShift && (keyCode == KeyCode.backspace.rawValue || keyCode == KeyCode.forwardDelete.rawValue) {
                event.flags = [.maskAlternate]
                return Unmanaged.passUnretained(event)
            }

            // Ctrl+Home / Ctrl+End -> Document top/bottom (Cmd+Up / Cmd+Down, preserve Shift)
            if keyCode == KeyCode.home.rawValue || keyCode == KeyCode.end.rawValue {
                event.setIntegerValueField(
                    .keyboardEventKeycode,
                    value: keyCode == KeyCode.home.rawValue ? KeyCode.upArrow.rawValue : KeyCode.downArrow.rawValue
                )
                var newFlags: CGEventFlags = [.maskCommand]
                if hasShift { newFlags.insert(.maskShift) }
                event.flags = newFlags
                return Unmanaged.passUnretained(event)
            }
        }

        // General Left-Ctrl -> Left-Cmd (preserves Shift & Option)
        var raw = flags.rawValue
        raw &= ~CGEventFlags.maskControl.rawValue
        raw &= ~kDeviceLeftControlMask
        raw |= CGEventFlags.maskCommand.rawValue
        raw |= kDeviceLeftCommandMask
        event.flags = CGEventFlags(rawValue: raw)
        return Unmanaged.passUnretained(event)
    }
}

// MARK: - Hot-Plug Keyboard Watcher (re-applies hidutil on new external keyboard)

private final class KeyboardHotPlugWatcher {
    private let manager: IOHIDManager

    init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDDeviceUsagePageKey as String: kHIDPage_GenericDesktop,
            kIOHIDDeviceUsageKey as String: kHIDUsage_GD_Keyboard,
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { _, _, _, _ in
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5) {
                HIDRemap.applyAll()
            }
        }, nil)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
    }
}

// MARK: - Entry Point

let args = CommandLine.arguments
if args.contains("--reset-hid") {
    HIDRemap.resetAll()
    print("winmac-keys: hidutil mappings reset.")
    exit(0)
}
if args.contains("--apply-hid-only") {
    HIDRemap.applyAll()
    print("winmac-keys: hidutil mappings applied.")
    exit(0)
}

// Check Accessibility permission
let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
if !AXIsProcessTrustedWithOptions(opts) {
    fputs("winmac-keys: 需要辅助功能 (Accessibility) 权限，请在系统设置中勾选后重试。\n", stderr)
}

// Apply hardware-layer hidutil mapping (Built-in Opt<->Cmd + Caps<->Esc; External Caps<->Esc)
HIDRemap.applyAll()

private let remapper = WinMacRemapper()
private let hotPlugWatcher = KeyboardHotPlugWatcher()
_ = hotPlugWatcher

let eventMask: CGEventMask =
    (1 << CGEventType.keyDown.rawValue) |
    (1 << CGEventType.keyUp.rawValue) |
    (1 << CGEventType.flagsChanged.rawValue)

let userInfo = Unmanaged.passUnretained(remapper).toOpaque()
guard let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap,
    place: .headInsertEventTap,
    options: .defaultTap,
    eventsOfInterest: eventMask,
    callback: { proxy, type, event, refcon in
        guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
        let instance = Unmanaged<WinMacRemapper>.fromOpaque(refcon).takeUnretainedValue()
        return instance.handle(proxy: proxy, type: type, event: event)
    },
    userInfo: userInfo
) else {
    fputs("winmac-keys: 创建 CGEventTap 失败！请确认已在「系统设置 -> 隐私与安全性 -> 辅助功能」中授权当前终端或 winmac-keys。\n", stderr)
    exit(1)
}

remapper.eventTap = tap
let runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)

// Cleanly reset hidutil on SIGINT/SIGTERM if run interactively? No, keep hidutil intact on restart,
// users can run `winmac-keys --reset-hid` anytime to reset.
fputs("winmac-keys: running (Ctrl/Alt/Win layers + Dock 1-9 + hidutil active)\n", stderr)
CFRunLoopRun()
