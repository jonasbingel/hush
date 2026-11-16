# 0007: Control headphone volume over the Sony protocol, not CoreAudio

**Status:** accepted · 2026-11-16

## Context
The volume could be changed through CoreAudio (the Mac's output volume for the headset device) or through the headset's own playback-volume command (`A8 20 v` on V2, `A8 01 20 v` on V1, 0–30).

## Decision
Use the protocol command, and show the slider only when the headset reports playback control and a volume value.

## Consequences
- The slider shows the headset's actual volume, including changes made with its touch panel or from the phone in multipoint use.
- On Bluetooth absolute-volume sync the headset can round by ±1 step (seen on the XM4). This is recorded as an adjustment, not a failure.
- Verified on the XM6 (16 → 15 → 16, confirmed by read-back).
