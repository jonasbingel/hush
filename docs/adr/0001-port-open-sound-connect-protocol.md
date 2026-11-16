# 0001: Port Open Sound Connect's protocol layer instead of writing one from scratch

**Status:** accepted · 2026-11-16

## Context
Sony's headphone control protocol ("MDR") is undocumented. Open Sound Connect (MIT, Swift) has a careful implementation. Its V1 driver is verified on WH-1000XM4 hardware, and it has a V2 driver that its author could not test on hardware. Writing our own would mean rediscovering framing, ACK/sequence rules and dozens of payload layouts without an XM4 to test against.

## Decision
Port `Transport/`, `Protocol/`, `Model/`, `HeadphoneController` and the probe runner almost unchanged, keeping MIT attribution (`THIRD_PARTY_LICENSE-open-sound-connect.txt`, README, Info.plist). Write the app shell, UI, presets and tests ourselves.

Then cross-check the ported drivers against two independent implementations, libmdr (mos9527/SonyHeadphonesClient) and Gadgetbridge. Each discrepancy was confirmed by an adversarial second review that tried to refute it. Six held up and were fixed:

| Family | Fix |
|---|---|
| V2 | Auto-power-off options come from `POWER_RET_CAPABILITY` (`20 05 → 21 05 n ids`), not a hard-coded list. The XM6 only accepts "when taken off" and "don't turn off". |
| V2 | Background Music uses inquired type 0x09 only when function 0xEB is present (0x03 for 0xE4). 0x45 is a restriction flag, not support. |
| V2 | Check `AUDIO_GET_STATUS` (`E2 t`) right before switching Background Music/Cinema on, and refuse if the headset reports it unavailable. |
| V1 | The auto-power-off select-time byte is the timer id, or 00 for when-taken-off/never (Gadgetbridge). |
| V1 | Ignore Speak-to-Chat PREVIEW_MODE frames (`F9 05 02 …`), which used to flip the switch. |
| V1 | Encode NC as 01 on headsets with the ON_OFF NC type. This is latent: the XM4 is dual/single/off. |

## Consequences
- XM4 support stands on upstream's hardware verification plus the cross-check. Hush itself was not run against an XM4.
- XM6 support was verified on real hardware ([TESTING.md](../TESTING.md)).
- Upstream fixes can be merged by hand. The files keep their names and structure on purpose.
