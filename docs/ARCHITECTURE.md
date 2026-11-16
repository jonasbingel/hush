# Architecture

Hush is one process, about 5,800 lines of Swift, with no third-party dependencies. Five layers sit on top of each other, and each depends only on the layers below it:

```
 UI (SwiftUI MenuBarExtra, Liquid Glass)        PanelView · EqualizerEditor · PresetsSection · SettingsPage
        │ reads DeviceState, calls controller / store
 Presets                                         PresetStore → [DeviceChange] → controller.performGroup
        │
 Device   HeadphoneController (@Observable)      discovery · connect/reconnect · verified writes · toasts
        │ owns one driver + link per connection
 Protocol V1Driver | V2Driver                    handshake, capabilities, payloads, reply parsing → DeviceState
        │
 Transport MDRLink → RFCOMMTransport             framing, ACK/sequence, retries, reply correlation · IOBluetooth
```

Everything runs on the main actor. IOBluetooth callbacks hop to the main thread (`onMainActor`). Writes go one at a time through `MDRLink.exclusive`, which is an async FIFO gate.

## Data flow of one change

1. The UI calls `controller.apply(.upscaling(false))`, or `PresetStore.apply`, which calls `performGroup([...])`.
2. Inside `link.exclusive`, the driver encodes the payload (e.g. V2 `E8 01 00`). `MDRLink` frames it, sends it, waits for the ACK, and retries up to 4 times. Exhausted retries tear the link down instead of guessing the sequence bit.
3. The driver then sends the matching GET (`E6 01`) and waits for the reply, correlated by command and type byte. The reply handler updates `DeviceState`.
4. `DeviceChange.isReflected(in:)` compares the request with what the headset reported. The UI never shows an optimistic value: SwiftUI simply re-renders from `DeviceState`.
5. The headset's own notifications (button presses, phone app, wearing detection) go through the same parsers, so the panel stays in sync.

Sliders are the one exception. During a drag, ambient-level frames go out as "in progress" writes without read-back (coalesced, about 8 per second), and the release commits with a verified write. The volume and EQ editors keep a local draft until the headset confirms.

## Protocol families

| | V1 | V2 |
|---|---|---|
| Models | WH-1000XM4 and older | WH-1000XM5, WH-1000XM6 |
| RFCOMM service UUID | `96CC203E-5068-46AD-B32D-E316F5E069BA` | `956C7B26-D49A-4BA8-B03F-B17D393CB6E2` |
| On/off encoding | 01 = on | **00 = on** (inverted) |
| Noise | `68 02 …` dual/single/off (incl. wind) | `68 19 …` (adaptive) / `68 17 …` |
| EQ | 5 bands ±10 + Clear Bass | 10 bands ±6 |

The family is chosen by which service UUID the device publishes, not by its name. Features are gated on the function list the headset returns (`06 00 → 07 …`).

## Presets

A `Preset` is a set of optional fields (noise, EQ preset and bands, listening mode, DSEE, Speak-to-Chat). Applying one:

1. Turns it into `[DeviceChange]` in a safe order. Listening mode goes first because Background Music disables the EQ, then noise, EQ preset, EQ bands, DSEE, Speak-to-Chat.
2. Drops fields the headset doesn't support (wind on XM6, 5-band curves on a 10-band EQ) and clamps values to the reported ranges.
3. Drops changes that already match. Applying the active preset sends nothing.
4. Runs the rest as one `performGroup` transaction, which stops at the first change the headset does not keep.

Slots live in `~/Library/Application Support/Hush/presets.json`. They are written atomically, and a corrupt or partial file falls back to defaults slot by slot.

## Connection lifecycle

`HeadphoneController` watches Bluetooth authorization (CoreBluetooth gates IOBluetooth through TCC) and baseband connect/disconnect notifications. When the selected headset connects at the OS level, Hush opens its own RFCOMM control channel alongside the audio link. If the link drops while the headset is still connected, it reconnects with backoff (1, 2, 4, 8, 15, 30 s). Every connection attempt has a generation number, so a stale attempt can never touch shared state. A status refresh (battery, codec, volume) runs every 60 s. The app does nothing else while idle (0.0% CPU measured).

## What was deliberately left out

See [ADR 0009](adr/0009-scope.md): main window, automatic scene triggers, Now Playing (private MediaRemote), 3D model, activity log UI, update checker and localization. Each of these is in Open Sound Connect, and none was needed for a minimal menu bar controller.
