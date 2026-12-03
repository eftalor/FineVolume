<p align="center"><img src="docs/icon.png" width="128" alt="FineVolume icon"></p>

# FineVolume

**Finer volume keys for macOS.** Every press of the volume keys moves in quarter steps (64 levels instead of 16),
exactly as if you held **Option+Shift**, without holding anything.

- Uses macOS's own quarter steps: the same on-screen volume display, the same click sound, the same handling of
  every output device. FineVolume only adds Option+Shift to your key press.
- Pick the step in the menu bar: **Quarter** (64 levels, default), **Half** (32), or **Standard** (16, macOS as usual).
- Holding a key repeats in quarter steps too: the whole range in about 2 seconds.
- Hold any modifier to get macOS's normal behaviour (Option+Shift still works, Option still opens Sound settings).
- The mute key is left to macOS.
- Turn the volume **click** (macOS's "Play feedback when volume is changed") on or off right from the menu.
- Hide the menu-bar icon if your menu bar is crowded; FineVolume keeps working.
- Tiny: one menu-bar icon (a little speaker and staircase; can be hidden), no Dock icon, no network, no settings window. A few hundred lines of Swift.

## Why

macOS has no setting, `defaults` key or CLI for the volume step: the quarter step is hard-wired to Option+Shift
(checked on macOS 27.2.1). Apps like Supercharge or Karabiner-Elements can change it, but this is all FineVolume does.
Karabiner also installs a driver extension, which company-managed Macs often block. FineVolume needs no driver.

## Install

**Terminal install** (recommended). Installs or updates to the latest release. A download made with `curl` isn't
marked as coming from the internet, so there's no Gatekeeper prompt, and endpoint security on company-managed Macs is
less likely to hold it:

```sh
pkill -x FineVolume; cd /tmp && rm -rf finevolume && mkdir finevolume && cd finevolume \
  && curl -fsSLO https://github.com/eftalor/FineVolume/releases/latest/download/FineVolume.zip \
  && ditto -x -k FineVolume.zip . && rm -rf /Applications/FineVolume.app \
  && ditto FineVolume.app /Applications/FineVolume.app && open /Applications/FineVolume.app
```

Or download **FineVolume-x.y.zip** from [Releases](https://github.com/eftalor/FineVolume/releases/latest), unzip it,
move **FineVolume.app** into Applications and open it. It isn't notarized, so the first time use right-click → **Open**.

### Accessibility permission

To change the volume keys FineVolume needs **Accessibility** access. On first launch macOS asks: click
**Open System Settings** and switch FineVolume on. The menu-bar icon shows a speaker with **!** until it's allowed.

- **After every update** macOS asks again. The app is ad-hoc signed, so macOS sees each build as a new app.
  FineVolume clears its old entry itself, so just allow it again.
- On some company-managed Macs the Accessibility list is hidden in System Settings, but the request dialog still
  works. If it doesn't appear, run `tccutil reset Accessibility local.finevolume` and open FineVolume again.

### Open at Login

Turn on **Open at Login** in FineVolume's menu.

### Volume click

**Play Feedback When Volume Is Changed** in FineVolume's menu is the same switch as in *System Settings → Sound*:
the short click on each volume key press. FineVolume changes the system setting itself, so System Settings shows
the same state.

### Hiding the menu-bar icon

Choose **Hide Menu Bar Icon…** in its menu. FineVolume keeps working. To get the icon back, open FineVolume again
(from Applications or Spotlight). While it lacks Accessibility access the icon always shows, so you can see the "!".

## Build

```sh
git clone https://github.com/eftalor/FineVolume.git
cd FineVolume
./build.sh --install     # universal app (Apple Silicon + Intel) into ~/Applications
```

Needs Xcode **or** just the Command Line Tools (`xcode-select --install`). Without `--install`, `build.sh` leaves
`FineVolume.app` and `dist/FineVolume.zip` in the project folder. The icon is drawn by `swift icon/make-icon.swift`.

**Self-test:** `open -n -W /Applications/FineVolume.app --args --selftest` (quit FineVolume first). It presses
volume-up with synthetic key events, measures the real change, puts your volume back, and writes PASS/FAIL lines to
`~/Library/Logs/FineVolume.log`.

**Click test:** `open -n -W /Applications/FineVolume.app --args --feedbacktest` (quit FineVolume first, nothing
else playing). Presses volume-up with the click setting on and off and logs whether a sound played.

### Releasing

The version lives in `VERSION`. GitHub Actions builds every push; a version tag also publishes a release:

```sh
./release.sh 0.2 "What changed"
```

## How it works

Volume keys reach apps as `NX_SYSDEFINED` events (subtype 8, key code 0 = up, 1 = down, 7 = mute). FineVolume runs
an event tap that swallows a plain volume-up/down press and posts the same key with Option+Shift held (twice for
Half). macOS then does its normal quarter step. Its own events are marked, so the tap lets them through.

| File | What it does |
|---|---|
| `KeyTap.swift` | The event tap and the Option+Shift events |
| `main.swift` | Menu-bar item, settings, Accessibility request, Open at Login |
| `Feedback.swift` | The volume click setting (`com.apple.sound.beep.feedback`) |
| `Volume.swift` | Reads/sets the output volume through CoreAudio (for the menu and the self-test) |
| `SelfTest.swift` | `--selftest` |
| `Log.swift` | `~/Library/Logs/FineVolume.log` |

## License

MIT
