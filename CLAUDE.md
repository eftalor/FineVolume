# FineVolume: notes for working on it

A menu-bar app that makes the macOS volume keys move in quarter steps (64 levels), like holding Option+Shift.
User-facing docs are in `README.md`. This file covers design, build, test, release, traps, and the task list.
Started 2026-12-03.

## Why it exists (research, 2026-12-03, macOS 27.2.1)

- No setting, `defaults` key or CLI changes the volume step. Volume keys are handled by
  `/System/Library/LoginPlugins/BezelServices.loginPlugin` (loaded by loginwindow); its strings show
  `changeState:smallIncrements:` and `changeVolumeBy:type:`, i.e. "small increments" is a yes/no chosen by
  Option+Shift, not a size. Its only volume-related keys are `VolumeLimit` and `playVolumeKeyFeedback`.
  `com.apple.soundpref` doesn't exist on 27.2.1. `hidutil` mappings can't add modifiers.
- Karabiner-Elements is blocked on the user's work Mac (its driver extension); the Shortcuts-app route was rejected.

## Design

- `KeyTap.swift`: session event tap (`.cgSessionEventTap`, head insert, `.defaultTap`) on `NX_SYSDEFINED` (type 14).
  For subtype 8, key code 0/1 (sound up/down), no Shift/Control/Option/Command held (Fn ignored), and step ≠ 4:
  - method `post` (default): swallow the original down and up; on down post `quarterSteps` pairs of synthetic
    down/up events with Option+Shift, marked with `eventSourceUserData = 0x46564F4C` ("FVOL") so the tap passes them.
  - method `modify`: add Option+Shift to the original event, post extra pairs for bigger steps.
  - Both measured to work (see Testing). Hidden default `method` switches (`defaults write local.finevolume method modify`).
  - Re-enables itself on `tapDisabledByTimeout` / `tapDisabledByUserInput`.
- Settings (UserDefaults, domain `local.finevolume`): `quarterSteps` 1 (quarter, default) / 2 (half) / 4 (standard =
  tap passes everything). `accessResetFor` = build stamp of the last self-reset of the TCC entry.
- `main.swift`: `.accessory` app (LSUIElement, no Dock icon), `NSStatusItem` with menu (volume readout, step
  choice, Play Feedback When Volume Is Changed, Accessibility status, Open at Login via `SMAppService.mainApp`,
  Hide Menu Bar Icon…, About, Quit). Menu-bar icon: `menuBarIcon(active:)` draws the
  app icon in miniature (24x18 pt template: `speaker.fill` 10 pt + a 4-step staircase); faint with a "!" while the
  tap isn't running. Status items have no window of their own in CGWindowList on macOS 27; check it with
  `screencapture -x -R <menu-bar region>` and crop.
- Accessibility flow: `AXIsProcessTrusted()` → start tap. Otherwise, once per build (executable mtime + version),
  run `tccutil reset Accessibility local.finevolume` (a stale grant from an older ad-hoc build can't be re-enabled,
  and the list is hidden on the work Mac), then `AXIsProcessTrustedWithOptions(prompt)` and poll every 2 s.
- No SwiftUI on purpose (only the Command Line Tools on the Air: SwiftUI macros don't compile; see MiniDeck notes).

## Build

- `./build.sh [--install]`: arm64 + x86_64 builds (`.build-arm64`, `.build-x86`), `lipo`, Info.plist (bundle id
  `local.finevolume`, version from `VERSION`, LSUIElement, macOS 13+), `icon/AppIcon.icns`, ad-hoc signature,
  `dist/FineVolume.zip`. The x86 link warns about `libswiftCompatibilityPacks.a` missing x86_64; harmless.
- Local install for testing: `pkill -x FineVolume; rm -rf /Applications/FineVolume.app && ditto FineVolume.app /Applications/FineVolume.app && open /Applications/FineVolume.app`.
  Every new build needs Accessibility allowed again (a person must click).
- Icon: `swift icon/make-icon.swift` writes the iconset, `icon/AppIcon.icns` (via `iconutil`) and `docs/icon.png`.
  Indigo tile, white `speaker.fill`, a 7-step staircase (4 steps at 16/32 px) fading in left to right.

## Testing

- `open -n -W /Applications/FineVolume.app --args --selftest`. **Quit the running copy first** (its tap would also
  transform the test presses). Launch via `open` so the app itself (not the terminal) is the TCC-responsible process.
  Posts unmarked volume-up presses, measures CoreAudio's virtual main volume from 0.5, restores the volume.
- **2026-12-03 on the Air (27.2.1): all 6 PASS**: plain press 4/64, synthetic Option+Shift 1/64, tap modify 1 → 1/64,
  post 1 → 1/64, post 2 → 2/64, modify 2 → 2/64. So BezelServices honours the flags of synthetic events.
- **Held keys, 2026-12-03:** self-test with a press + 7 repeat events (repeat bit, data1 & 1): macOS alone 8/16,
  with the tap 8/64 (quarter) and 16/64 (half), both methods: 11/11 PASS. Real F11/F12 holds on the Air (debug log):
  repeats start after ~0.4 s and come every ~33 ms (the user's key-repeat setting); each became one quarter step
  (259 repeats, every press had its release). A hold sweeps 0-100 % in ~2 s (macOS alone: ~0.5 s).
- **Volume click** (`Feedback.swift`): global pref `com.apple.sound.beep.feedback` 0/1 (CFPreferences, any app, current
  user, any host), then the distributed notification `com.apple.sound.settingsChangedNotification` (BezelServices has
  `beepFeedbackChanged:`). Observing *all* distributed notifications (name nil) delivers nothing on macOS 27, and the
  log shows nothing, so the exact System Settings notification wasn't captured; the click test proves it works.
- **Click test, 2026-12-03 on the Air:** `--feedbacktest` (output device "running somewhere" within 1 s of a press =
  click). Setting on: plain and Option+Shift presses click; off: both silent; on again: both click. So Option+Shift
  does not invert the setting (Shift alone does, per Apple). The user also toggled it from the menu: works.
- Debug log: `defaults write local.finevolume debug -bool true` logs every volume key event the tap sees
  (`key: up|down press|release (repeat) -> N quarter step(s), method`); `defaults delete local.finevolume debug` to stop.
- Log: `~/Library/Logs/FineVolume.log` (start, tap state, access, settings, selftest lines).

## Release

- Same flow as MiniDeck: `./release.sh X.Y "notes"` (clean tree on `main`, writes `VERSION`, annotated tag, push,
  follows CI). `.github/workflows/build.yml` on `macos-15` (was `macos-26` until 0.3: long runner waits) builds, checks both archs, the icon, the version and the
  signature, uploads the artifact and, on a tag, publishes `FineVolume-X.Y.zip` and `FineVolume.zip`.
  `rerun-once.yml` retries a failed build once. Tag builds sometimes wait for a `macos-26`
  runner until cancelled (15 min, no steps run); `gh run rerun <id>` again, it got through on the 3rd attempt for 0.1.
- Only release when the user asks.

## Traps

- Ad-hoc signatures change with every build, so TCC grants don't carry over (handled by the self-reset above).
- A tap callback that blocks stalls all system-defined events; keep it short. The self-test does its presses on a
  background thread because the tap runs on the main run loop.
- On the user's work Mac (company-managed) the Accessibility list is hidden in System Settings, but the request
  dialog works and granting through it works (tested with Terminal/cmux on 2026-12-03).

## Tasks

- [x] Research: no built-in way (2026-12-03)
- [x] Tap + Option+Shift injection, menu, Accessibility flow, self-test (0.1)
- [x] Icon (staircase + speaker, the user's idea)
- [x] Repo `eftalor/FineVolume`, CI
- [x] Release 0.1 (2026-12-03)
- [x] Installed on the Pro with the terminal install; works (2026-12-03)
- [x] Real F11/F12 presses on the Air and the Pro; holding a key (2026-12-03)
- [x] External keyboard on the Pro (2026-12-03, the user)
- [x] Hide Menu Bar Icon… (default `hideIcon`; `statusItem.isVisible`, never hidden while the tap isn't running;
      opening the app again shows it via `applicationShouldHandleReopen`). Tested on the Air 2026-12-03: hide from
      the menu (the user), reopen shows it, restart with `hideIcon` keeps it hidden (screenshots).
- [x] Volume click switch in the menu (the user's idea), tested 2026-12-03
- [ ] Test Open at Login (SMAppService with an ad-hoc signed app) on both Macs
- [ ] Check Fn+F12 with "Use F1, F2… as standard function keys" on

## Ideas

- Same treatment for the brightness keys (Option+Shift also gives quarter steps there).
- Developer ID signing + notarization would keep the Accessibility grant across updates (needs a paid account).
