import Cocoa

/// `open FineVolume.app --args --selftest`: presses volume-up with synthetic events and measures what macOS does,
/// with and without the tap. Needs Accessibility (to post events and run the tap). Results go to the log.
/// It changes the volume briefly and shows the volume display; the volume is put back at the end.
enum SelfTest {
    static func run(tap: KeyTap) {
        guard AXIsProcessTrusted() else {
            Log.write("selftest: FAIL no Accessibility access")
            exit(2)
        }
        guard let original = Volume.get() else {
            Log.write("selftest: FAIL this output has no volume control")
            exit(3)
        }
        let savedSteps = defaults.object(forKey: "quarterSteps")
        let savedMethod = defaults.object(forKey: "method")

        // Tap callbacks run on the main run loop, so the presses happen on another thread.
        Thread.detachNewThread {
            // One press, or a held key: a press, `repeats` auto-repeat presses (repeat bit set, 80 ms apart), a release.
            func press(fine: Bool, repeats: Int = 0) -> Float {
                Volume.set(0.25)
                Thread.sleep(forTimeInterval: 0.5)
                KeyTap.post(code: KeyTap.soundUp, down: true, fine: fine, marked: false)
                for _ in 0..<repeats {
                    Thread.sleep(forTimeInterval: 0.08)
                    KeyTap.post(code: KeyTap.soundUp, down: true, fine: fine, marked: false, repeating: true)
                }
                KeyTap.post(code: KeyTap.soundUp, down: false, fine: fine, marked: false)
                Thread.sleep(forTimeInterval: 0.8)
                return (Volume.get() ?? .nan) - 0.25
            }
            func onMain(_ f: @escaping () -> Void) { DispatchQueue.main.sync(execute: f) }

            var results: [(String, Float, Float)] = []
            onMain { tap.stop() }
            results.append(("macOS, plain press (no tap)", press(fine: false), 1 / 16))
            results.append(("macOS, synthetic Option+Shift press (no tap)", press(fine: true), 1 / 64))
            results.append(("macOS, held key: press + 7 repeats (no tap)", press(fine: false, repeats: 7), 8 / 16))
            for (method, steps) in [("modify", 1), ("post", 1), ("post", 2), ("modify", 2)] {
                onMain {
                    defaults.set(method, forKey: "method")
                    defaults.set(steps, forKey: "quarterSteps")
                    _ = tap.start()
                }
                results.append(("tap \(method), \(steps) quarter step(s)", press(fine: false), Float(steps) / 64))
                results.append(("tap \(method), \(steps) quarter step(s), held: press + 7 repeats",
                                press(fine: false, repeats: 7), Float(8 * steps) / 64))
            }
            onMain { tap.stop() }

            Volume.set(original)
            defaults.set(savedSteps, forKey: "quarterSteps")
            defaults.set(savedMethod, forKey: "method")
            for (name, got, want) in results {
                let ok = abs(got - want) < 0.004
                Log.write(String(format: "selftest: %@ %@: moved %.4f (%.2f/64), expected %.4f",
                                 ok ? "PASS" : "FAIL", name, got, got * 64, want))
            }
            Log.write("selftest: done; volume restored to \(original)")
            Thread.sleep(forTimeInterval: 0.3)  // let the log flush
            exit(0)
        }
    }
}

/// `open FineVolume.app --args --feedbacktest`: does a volume key press make the feedback click, with the setting
/// on and off, for a plain press and for FineVolume's Option+Shift press? "Heard" = the output device started
/// running within 1 s. Needs silence (nothing else playing) and Accessibility. Restores setting and volume.
enum FeedbackTest {
    static func run(tap: KeyTap) {
        guard AXIsProcessTrusted(), let volume = Volume.get() else {
            Log.write("feedbacktest: FAIL no Accessibility access or no volume control")
            exit(2)
        }
        let original = Feedback.isOn
        Thread.detachNewThread {
            func waitSilence() -> Bool {
                for _ in 0..<150 where Feedback.outputIsRunning() { Thread.sleep(forTimeInterval: 0.1) }
                return !Feedback.outputIsRunning()
            }
            func heard(fine: Bool) -> Bool? {
                guard waitSilence() else { return nil }
                Volume.set(0.3)
                Thread.sleep(forTimeInterval: 0.3)
                KeyTap.post(code: KeyTap.soundUp, down: true, fine: fine, marked: false)
                KeyTap.post(code: KeyTap.soundUp, down: false, fine: fine, marked: false)
                for _ in 0..<50 {
                    if Feedback.outputIsRunning() { return true }
                    Thread.sleep(forTimeInterval: 0.02)
                }
                return false
            }
            DispatchQueue.main.sync { tap.stop() }
            for on in [true, false, true] {
                Feedback.set(on)
                Thread.sleep(forTimeInterval: 1)
                for fine in [false, true] {
                    let h = heard(fine: fine)
                    Log.write("feedbacktest: setting \(on ? "on " : "off"), \(fine ? "Option+Shift" : "plain       ") press: "
                              + (h == nil ? "SKIP (output busy)" : h! ? "click" : "silent"))
                }
            }
            Feedback.set(original)
            Volume.set(volume)
            Log.write("feedbacktest: done; setting \(original ? "on" : "off"), volume \(volume) restored")
            Thread.sleep(forTimeInterval: 0.3)
            exit(0)
        }
    }
}
