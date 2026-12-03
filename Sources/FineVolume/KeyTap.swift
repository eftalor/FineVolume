import Cocoa

/// Catches the volume up/down keys and turns each press into Option+Shift presses, which macOS itself handles
/// as quarter steps (64 levels): same on-screen display, same sound, same output-device handling as the system.
///
/// Volume keys arrive as NX_SYSDEFINED events (CGEventType 14), subtype 8 (NX_SUBTYPE_AUX_CONTROL_BUTTONS):
/// data1 = key code << 16 | key state << 8 | repeat bit. Key codes: 0 = sound up, 1 = sound down, 7 = mute.
/// Key state: 0xA = down, 0xB = up. A modifying event tap needs the Accessibility permission.
final class KeyTap {
    /// How a press is turned into quarter steps.
    enum Method: String {
        /// Add Option+Shift to the original event (one quarter step), post extra events for bigger steps.
        case modify
        /// Swallow the original event and post our own Option+Shift events.
        case post
    }

    static let soundUp = 0, soundDown = 1
    /// Marks events we post so the tap lets them through untouched.
    static let marker: Int64 = 0x4656_4F4C  // "FVOL"
    private static let systemDefined = CGEventType(rawValue: 14)!
    private static let userModifiers: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]

    /// Quarter steps per press: 1 = quarter (64 levels), 2 = half (32), 4 = macOS standard (16, untouched).
    var quarterSteps: () -> Int
    var method: () -> Method
    /// Called after a press was handled (on the main thread).
    var onPress: (() -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?

    init(quarterSteps: @escaping () -> Int, method: @escaping () -> Method) {
        self.quarterSteps = quarterSteps
        self.method = method
    }

    var isRunning: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    /// Fails (returns false) without the Accessibility permission.
    @discardableResult
    func start() -> Bool {
        if tap != nil { return true }
        let mask = CGEventMask(1 << Self.systemDefined.rawValue)
        guard let t = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, info in
                let me = Unmanaged<KeyTap>.fromOpaque(info!).takeUnretainedValue()
                return me.handle(type: type, event: event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        tap = t
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    func stop() {
        if let t = tap { CGEvent.tapEnable(tap: t, enable: false); CFMachPortInvalidate(t) }
        if let s = source { CFRunLoopRemoveSource(CFRunLoopGetMain(), s, .commonModes) }
        tap = nil
        source = nil
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(event)
        // macOS switches a tap off if a callback is slow or on some user input; switch it back on.
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = tap { CGEvent.tapEnable(tap: t, enable: true) }
            Log.write("tap: re-enabled after \(type == .tapDisabledByTimeout ? "timeout" : "user input")")
            return pass
        }
        guard type == Self.systemDefined,
              event.getIntegerValueField(.eventSourceUserData) != Self.marker,
              let ns = NSEvent(cgEvent: event), ns.subtype.rawValue == 8
        else { return pass }

        let code = (ns.data1 & 0xFFFF_0000) >> 16
        guard code == Self.soundUp || code == Self.soundDown else { return pass }  // mute etc.: macOS
        // Any modifier held (Option+Shift, Option = open Sound settings, ...): leave it to macOS.
        // Fn doesn't count: with "Use F1, F2... as standard function keys", Fn+F12 is the volume key.
        guard event.flags.intersection(Self.userModifiers).isEmpty else { return pass }
        let steps = quarterSteps()
        guard steps != 4 else { return pass }  // standard step: macOS as usual

        let isDown = ((ns.data1 & 0xFF00) >> 8) == 0xA
        if defaults.bool(forKey: "debug") {
            Log.write("key: \(code == Self.soundUp ? "up" : "down") \(isDown ? "press" : "release")\(ns.data1 & 1 == 1 ? " (repeat)" : "") -> \(steps) quarter step(s), \(method().rawValue)")
        }
        switch method() {
        case .modify:
            event.flags.insert([.maskAlternate, .maskShift])
            if isDown {
                for _ in 1..<max(steps, 1) { Self.post(code: code, down: true); Self.post(code: code, down: false) }
                DispatchQueue.main.async { self.onPress?() }
            }
            return pass
        case .post:
            if isDown {
                for _ in 0..<steps { Self.post(code: code, down: true); Self.post(code: code, down: false) }
                DispatchQueue.main.async { self.onPress?() }
            }
            return nil  // swallow the original (down and up)
        }
    }

    /// Posts one volume key event. With `fine` (the default) it carries Option+Shift, i.e. a quarter step.
    static func post(code: Int, down: Bool, fine: Bool = true, marked: Bool = true, repeating: Bool = false) {
        let state = down ? 0xA : 0xB
        let mods: NSEvent.ModifierFlags = fine ? [.option, .shift] : []
        guard let ns = NSEvent.otherEvent(
            with: .systemDefined, location: .zero,
            modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)).union(mods),
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0, context: nil,
            subtype: 8, data1: (code << 16) | (state << 8) | (repeating ? 1 : 0), data2: -1),
            let cg = ns.cgEvent
        else { return }
        cg.flags = fine ? [.maskAlternate, .maskShift] : []
        if marked { cg.setIntegerValueField(.eventSourceUserData, value: marker) }
        cg.post(tap: .cghidEventTap)
    }
}
