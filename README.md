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

## Requirements

- macOS 26 or later (Liquid Glass), Apple silicon
- Command Line Tools or Xcode (Swift 6)
- Headphones paired with the Mac in System Settings › Bluetooth

## Build, run, install

```bash
scripts/build.sh                 # optimized build → build/Hush.app
open build/Hush.app              # first launch asks for Bluetooth access
scripts/test.sh                  # self-checks (no hardware needed)
ditto build/Hush.app /Applications/Hush.app   # install (then enable Settings › Open at Login)
```

The build uses `swiftc` directly rather than SwiftPM/Xcode. [ADR 0003](docs/adr/0003-build-with-swiftc.md) explains why.

**Can't see the icon?** Menu bar managers (Bartender, Ice, Thaw…) often put new items in their hidden section. Move Hush out of it there.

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
  App/        entry point, app delegate, --probe runner
Tests/        self-check runner, recorded XM6 session fixture
docs/         ARCHITECTURE.md, TESTING.md, adr/
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and the [architecture decision records](docs/adr/).

## Credits

The Bluetooth protocol layer (`Transport/`, `Protocol/`, `Model/`, `Device/HeadphoneController.swift`, `App/ProbeRunner.swift`) is ported from **[Open Sound Connect](https://github.com/rolottr/open-sound-connect)** by rolottr, MIT licensed (see [THIRD_PARTY_LICENSE-open-sound-connect.txt](THIRD_PARTY_LICENSE-open-sound-connect.txt)). Hush adds fixes found by cross-checking it against [mos9527/SonyHeadphonesClient (libmdr)](https://github.com/mos9527/SonyHeadphonesClient) and [Gadgetbridge](https://codeberg.org/Freeyourgadget/Gadgetbridge). Hush is not affiliated with Sony.
