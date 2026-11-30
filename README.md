# Hush

A small, native macOS menu bar app for the **Sony WH-1000XM6** and **WH-1000XM4**: noise canceling and ambient sound, volume, equalizer, listening modes, DSEE, Speak-to-Chat, three presets and the headset's own settings. It lives in the menu bar, uses Liquid Glass, and talks to the headphones directly over Bluetooth. There's no account and no network access.

<p align="center">
  <img src="docs/screenshot-main.png" width="320" alt="Hush panel in dark mode: header with battery and codec, noise mode buttons, ambient and volume sliders, equalizer curve, listening mode, DSEE and Speak-to-Chat toggles, three presets">
  &nbsp;
  <img src="docs/screenshot-settings.png" width="320" alt="Hush settings page: pause when taken off, auto power off, Speak-to-Chat options, multipoint, touch controls, voice guidance, open at login">
</p>

## Features

| | WH-1000XM6 (V2) | WH-1000XM4 (V1) |
|---|---|---|
| Noise Canceling / Ambient Sound / Off | ✓ hardware-verified | ✓ (upstream-verified) |
| Wind Reduction | — (not on XM6) | ✓ |
| Ambient level + Focus on Voice | 0–20 ✓ | 1–20 ✓ |
| Volume | 0–30 ✓ | 0–30 ✓ |
| Equalizer presets + curve editor | 10 bands, ±6 ✓ | 5 bands ±10 + Clear Bass |
| Listening mode (Standard / Background Music / Cinema) | ✓ | — |
| DSEE Extreme, Speak-to-Chat (+ sensitivity, timeout) | ✓ | ✓ |
| Pause when taken off, auto power off, voice guidance | ✓ | ✓ |
| Touch controls, 2-device connection, hear voice on calls | ✓ | as reported |
| NC Optimizer, connection priority | — | ✓ |
| Battery, codec | ✓ | ✓ |
| **Three presets** (click = apply, right-click = save/rename/icon/reset) | ✓ | ✓ |

Every control appears only if the connected headset reports that it supports it. Every change is read back from the headset before the UI shows it as done. "✓ hardware-verified" means it passed write → read back → restore on a real WH-1000XM6 (firmware 3.1.5); see [docs/TESTING.md](docs/TESTING.md).

## Install

Hush runs on Macs with Apple silicon (M1 or newer) and macOS 26 or later. The headphones have to be paired with the Mac in *System Settings › Bluetooth*. Each [release](https://github.com/jonasbingel/hush/releases) ships `Hush-<version>.zip`. It unpacks to a folder `Hush` with the ready-to-use `Hush.app` and `How to open Hush.txt`, a short install guide for people who don't read this README.

### On your own Mac (also after reinstalling macOS)

Download the zip with the GitHub CLI and unpack it into `/Applications`:

```bash
gh release download v0.1.1 -R jonasbingel/hush -p 'Hush-*.zip' -D ~/Downloads
```

```bash
pkill -x Hush; ditto -x -k ~/Downloads/Hush-0.1.1.zip ~/Downloads && ditto ~/Downloads/Hush/Hush.app /Applications/Hush.app
```

`pkill` first quits a running Hush: `ditto` overwrites the app in place, and opening that same path while the old copy still runs would only bring the old copy forward. Then open Hush from `/Applications`, allow Bluetooth access, and turn on *Settings › Open at Login*. Files that `gh` downloads aren't quarantined, so macOS opens the app without a Gatekeeper warning. If you download the zip in a browser instead, you get the same one-time "Not Opened" dialog as described for friends below.

### Sending it to a friend

1. Send them `Hush-0.1.1.zip`. The repository is private, so either send the file directly (AirDrop, mail, cloud drive) or add them as a collaborator.
2. They double-click the zip and drag `Hush.app` into *Applications*. Safari usually unpacks the zip by itself (setting *Open "safe" files after downloading*), so they may find `Hush.app` in *Downloads* straight away.
3. On first launch macOS says "“Hush” Not Opened … Apple could not verify…", because the app isn't notarized by Apple ([ADR 0010](docs/adr/0010-releases.md)). They click *Done* (not *Move to Trash*), then go to *System Settings › Privacy & Security*, scroll to "“Hush” was blocked…", click *Open Anyway* and confirm with their password or Touch ID. This is only needed once per downloaded version.

   In Terminal this does the same:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Hush.app
   ```

### Updating

Drag the new `Hush.app` into `/Applications`, replace the old one, and open it. A running older Hush quits by itself when the new one starts ([ADR 0011](docs/adr/0011-single-instance.md)), so you never end up with two menu bar icons fighting over the headphones. If Finder says the app is in use, quit Hush first (menu bar icon › *Quit*). In Terminal, use the two commands above; they quit Hush first. Presets are kept. Because each release has a new ad-hoc signature, macOS asks for Bluetooth access again.

**Can't see the icon?** Menu bar managers (Bartender, Ice, Thaw…) often put new items in their hidden section, and a notched MacBook display has little room. Move Hush out of the hidden section there.

### Making a release

1. Raise `CFBundleShortVersionString` in `Resources/Info.plist` (and the version in the commands above).
2. Run `scripts/test.sh`, then `scripts/build.sh release`. This builds the app and packs it with the install guide (`Resources/INSTALL.txt`, with the version filled in) as `build/Hush-<version>.zip`, and prints its SHA-256.
3. Commit, tag that commit and push both. `gh release create` would otherwise tag whatever GitHub's `main` is at that moment:

```bash
git tag v0.1.1 && git push origin main v0.1.1
```

4. Create the release from the tag. The notes have three parts: **New in <version>** (user-facing changes; the first release has **What it does** instead), **Install**, and the zip's SHA-256 (see earlier releases):

```bash
gh release create v0.1.1 build/Hush-0.1.1.zip --verify-tag --title "Hush 0.1.1" --notes-file notes.md
```

## Build and run from source

You need the Command Line Tools (`xcode-select --install`) or Xcode, with Swift 6.

```bash
scripts/build.sh                 # optimized build → build/Hush.app
open build/Hush.app              # first launch asks for Bluetooth access
scripts/test.sh                  # self-checks (no hardware needed)
```

The build uses `swiftc` directly rather than SwiftPM/Xcode. [ADR 0003](docs/adr/0003-build-with-swiftc.md) explains why. Local builds keep the Bluetooth grant across rebuilds ([ADR 0004](docs/adr/0004-ad-hoc-signing.md)); release zips don't ([ADR 0010](docs/adr/0010-releases.md)).

## Using it

- **Mode buttons**: Noise Canceling / (Wind) / Ambient / Off. In Ambient you get a level slider and a Focus on Voice button.
- **Equalizer**: pick a preset, or open the curve with the chevron and drag any band. Dragging a fixed preset switches the headset to *Manual* first.
- **Presets**: click to apply. Right-click to **Save Current Settings Here**, rename, change the icon, or reset. A preset applies only what it contains (the defaults set just the noise mode) and skips anything that already matches. The active preset is highlighted.
- **Settings** (bottom left): the rarely changed headset settings plus Open at Login.

## Hardware diagnostics

```bash
open -n -W build/Hush.app --args --probe --out ~/Desktop/probe.txt                 # read-only
open -n -W build/Hush.app --args --probe --exercise --exercise-extra --out …      # reversible write → read back → restore
```

Probe logs contain your headset's Bluetooth address and paired device names. Keep them out of git; `build/` is ignored.

UI preview without the menu bar, or for a model you don't have (read-only, nothing is sent):

```bash
scripts/preview.sh build/shots/xm6.png --dark                                   # live headset, panel in a window
scripts/preview.sh build/shots/v1.png --dark --replay "$PWD/Tests/Fixtures/wh1000xm3-fw452.txt"   # recorded V1 session
```

## Project layout

```
Sources/Hush/
  Transport/  RFCOMM channel (IOBluetooth), MDR link: ACK/sequence, retries, request/reply correlation
  Protocol/   MDR framing, V1 driver (WH-1000XM4 and older), V2 driver (WH-1000XM5/XM6)
  Model/      DeviceState (observable, reported values only) and value types
  Device/     HeadphoneController: discovery, connect/reconnect, verified writes
  Presets/    Preset model + PresetStore (3 slots, JSON in ~/Library/Application Support/Hush)
  UI/         SwiftUI MenuBarExtra panel (Liquid Glass), EQ curve editor, settings page
  App/        entry point, app delegate, single instance, --probe runner
Resources/    Info.plist, app icon, INSTALL.txt (the guide in the release zip)
scripts/      build.sh (also packs releases), test.sh, preview.sh
Tests/        self-check runner, recorded XM6 and XM3 session fixtures
docs/         ARCHITECTURE.md, TESTING.md, adr/
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and the [architecture decision records](docs/adr/).

## Uninstall

1. Turn off *Settings › Open at Login*, then quit Hush.
2. Move `Hush.app` to the Trash.
3. Remove the presets and the remembered headset:

```bash
rm -rf ~/Library/Application\ Support/Hush
```

```bash
defaults delete io.github.jonasbingel.Hush
```

4. Reset Bluetooth access:

```bash
tccutil reset BluetoothAlways io.github.jonasbingel.Hush
```

## Credits

The Bluetooth protocol layer (`Transport/`, `Protocol/`, `Model/`, `Device/HeadphoneController.swift`, `App/ProbeRunner.swift`) is ported from **[Open Sound Connect](https://github.com/rolottr/open-sound-connect)** by rolottr, MIT licensed (see [THIRD_PARTY_LICENSE-open-sound-connect.txt](THIRD_PARTY_LICENSE-open-sound-connect.txt)). Hush adds fixes found by cross-checking it against [mos9527/SonyHeadphonesClient (libmdr)](https://github.com/mos9527/SonyHeadphonesClient) and [Gadgetbridge](https://codeberg.org/Freeyourgadget/Gadgetbridge). Hush is not affiliated with Sony.
