import ApplicationServices
import Cocoa
import ServiceManagement

let bundleID = Bundle.main.bundleIdentifier ?? "local.finevolume"
let defaults = UserDefaults.standard
defaults.register(defaults: ["quarterSteps": 1, "method": KeyTap.Method.post.rawValue])

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let tap = KeyTap(
        quarterSteps: { defaults.integer(forKey: "quarterSteps") },
        method: { KeyTap.Method(rawValue: defaults.string(forKey: "method") ?? "") ?? .post })
    var statusItem: NSStatusItem!
    var trustTimer: Timer?

    let volumeItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let accessItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let loginItem = NSMenuItem(title: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
    let feedbackItem = NSMenuItem(title: "Play Feedback When Volume Is Changed", action: #selector(toggleFeedback),
                                  keyEquivalent: "")
    var stepItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ note: Notification) {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        Log.write("start: FineVolume \(v), step \(defaults.integer(forKey: "quarterSteps"))/4, method \(tap.method().rawValue)")
        if CommandLine.arguments.contains("--selftest") { SelfTest.run(tap: tap); return }
        if CommandLine.arguments.contains("--feedbacktest") { FeedbackTest.run(tap: tap); return }
        buildMenu()
        ensureAccess()
    }

    // MARK: Accessibility

    /// Starts the tap if allowed; otherwise asks for Accessibility and waits for it.
    func ensureAccess() {
        if AXIsProcessTrusted(), tap.start() {
            Log.write("tap: running")
            updateIcon()
            return
        }
        // An update has a new ad-hoc signature, so an old "allowed" entry no longer matches this copy and can't
        // be switched on again (on managed Macs the Accessibility list is often hidden). Clear our entry once per
        // build so macOS asks again.
        let build = buildStamp()
        if defaults.string(forKey: "accessResetFor") != build {
            defaults.set(build, forKey: "accessResetFor")
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = ["reset", "Accessibility", bundleID]
            try? p.run()
            p.waitUntilExit()
            Log.write("access: not allowed; cleared the old entry (tccutil exit \(p.terminationStatus))")
        }
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        Log.write("access: asked; waiting")
        updateIcon()
        trustTimer?.invalidate()
        trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] t in
            guard let self, AXIsProcessTrusted() else { return }
            t.invalidate()
            self.trustTimer = nil
            Log.write(self.tap.start() ? "access: allowed; tap running" : "access: allowed but the tap failed")
            self.updateIcon()
        }
    }

    func buildStamp() -> String {
        let exe = Bundle.main.executableURL?.path ?? ""
        let date = (try? FileManager.default.attributesOfItem(atPath: exe))?[.modificationDate] as? Date
        return "\(Bundle.main.infoDictionary?["CFBundleVersion"] ?? "?")-\(date?.timeIntervalSince1970 ?? 0)"
    }

    // MARK: Menu

    func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        volumeItem.isEnabled = false
        menu.addItem(volumeItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Volume key step", action: nil, keyEquivalent: "").isEnabled = false
        for (steps, title) in [(1, "Quarter: 64 levels (like ⌥⇧)"), (2, "Half: 32 levels"),
                               (4, "Standard: 16 levels (macOS)")] {
            let item = NSMenuItem(title: title, action: #selector(pickStep(_:)), keyEquivalent: "")
            item.tag = steps
            item.target = self
            item.indentationLevel = 1
            stepItems.append(item)
            menu.addItem(item)
        }
        feedbackItem.target = self
        menu.addItem(feedbackItem)
        menu.addItem(.separator())
        accessItem.target = self
        menu.addItem(accessItem)
        loginItem.target = self
        menu.addItem(loginItem)
        let hide = NSMenuItem(title: "Hide Menu Bar Icon…", action: #selector(hideIcon), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)
        menu.addItem(.separator())
        let about = NSMenuItem(title: "About FineVolume", action: #selector(about), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        menu.addItem(withTitle: "Quit FineVolume", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem.menu = menu
        updateIcon()
    }

    func menuWillOpen(_ menu: NSMenu) {
        if let v = Volume.get() {
            volumeItem.title = String(format: "Volume: %.0f%%  (%d of 64)", v * 100, Int((v * 64).rounded()))
        } else {
            volumeItem.title = "Volume: this output has no volume control"
        }
        let steps = defaults.integer(forKey: "quarterSteps")
        for item in stepItems { item.state = item.tag == steps ? .on : .off }
        if tap.isRunning {
            accessItem.title = "Accessibility: allowed"
            accessItem.action = nil
        } else {
            accessItem.title = "Allow Accessibility Access…"
            accessItem.action = #selector(askAccess)
        }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        feedbackItem.state = Feedback.isOn ? .on : .off
    }

    func updateIcon() {
        let ok = tap.isRunning
        statusItem?.button?.image = Self.menuBarIcon(active: ok)
        statusItem?.button?.toolTip = ok ? "FineVolume" : "FineVolume needs Accessibility access"
        // Hidden only while working: without Accessibility the "!" icon must stay visible.
        statusItem?.isVisible = !(ok && defaults.bool(forKey: "hideIcon"))
    }

    /// The app icon in miniature: a speaker and a staircase, as a template image (follows light/dark menu bars).
    /// Without Accessibility it's drawn faint with a small "!" over the stairs.
    static func menuBarIcon(active: Bool) -> NSImage {
        let size = NSSize(width: 24, height: 18)
        let img = NSImage(size: size, flipped: false) { _ in
            let alpha: CGFloat = active ? 1 : 0.4
            if let sym = NSImage(systemSymbolName: "speaker.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(.init(pointSize: 10, weight: .bold)) {
                let s = sym.size
                sym.draw(in: NSRect(x: 0, y: 3, width: s.width, height: s.height),
                         from: .zero, operation: .sourceOver, fraction: alpha)
            }
            // Four steps rising to the right, from x 11 to 23, bottom 3, top 15.
            let stairs = NSBezierPath()
            let steps = 4, x0: CGFloat = 11, x1: CGFloat = 23, y0: CGFloat = 3, top: CGFloat = 15
            let w = (x1 - x0) / CGFloat(steps), h = (top - y0) / CGFloat(steps)
            stairs.move(to: NSPoint(x: x0, y: y0))
            for i in 0..<steps {
                let x = x0 + CGFloat(i) * w, y = y0 + CGFloat(i + 1) * h
                stairs.line(to: NSPoint(x: x, y: y))
                stairs.line(to: NSPoint(x: x + w, y: y))
            }
            stairs.line(to: NSPoint(x: x1, y: y0))
            stairs.close()
            NSColor.black.withAlphaComponent(alpha).setFill()
            stairs.fill()
            if !active {
                let bang = NSAttributedString(string: "!", attributes: [
                    .font: NSFont.systemFont(ofSize: 11, weight: .heavy), .foregroundColor: NSColor.black])
                bang.draw(at: NSPoint(x: 13, y: 7))
            }
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "FineVolume"
        return img
    }

    @objc func pickStep(_ sender: NSMenuItem) {
        defaults.set(sender.tag, forKey: "quarterSteps")
        Log.write("settings: step \(sender.tag)/4")
    }

    @objc func askAccess() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if trustTimer == nil { ensureAccess() }
    }

    @objc func toggleFeedback() { Feedback.set(!Feedback.isOn) }

    @objc func hideIcon() {
        let alert = NSAlert()
        alert.messageText = "Hide the FineVolume icon?"
        alert.informativeText = "FineVolume keeps working in the background. To show the icon again, open "
            + "FineVolume again (from Applications or Spotlight)."
        alert.addButton(withTitle: "Hide Icon")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        defaults.set(true, forKey: "hideIcon")
        Log.write("settings: icon hidden")
        updateIcon()
    }

    /// Opening the app while it runs (Finder, Spotlight, `open`) brings a hidden icon back.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if defaults.bool(forKey: "hideIcon") {
            defaults.set(false, forKey: "hideIcon")
            Log.write("settings: icon shown again (app reopened)")
            updateIcon()
        }
        return false
    }

    @objc func toggleLogin() {
        let svc = SMAppService.mainApp
        do {
            if svc.status == .enabled { try svc.unregister() } else { try svc.register() }
            Log.write("login item: \(svc.status == .enabled ? "on" : "off")")
        } catch {
            Log.write("login item: failed: \(error.localizedDescription)")
            let alert = NSAlert()
            alert.messageText = "Couldn't change Open at Login"
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    @objc func about() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(string: "Finer volume key steps for macOS.\ngithub.com/eftalor/FineVolume"),
        ])
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
