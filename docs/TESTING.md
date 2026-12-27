# Testing

## Self-checks (no hardware)

```bash
scripts/test.sh
```

The suite covers framing vectors and escaping, frame reassembly, replay of a recorded WH-1000XM6 session (`Tests/Fixtures/wh1000xm6-fw315.txt`, redacted), V1/V2 regressions from the protocol cross-check, preset diffing, ordering, clamping and active detection, preset persistence and corrupt-file fallback, volume-confirmation rules, reconnecting, and the play/pause backup. To make sure it can fail, I broke one expectation and reverted one protocol fix; the runner reported both. 144 checks as of 0.1.2.

## Code review

A three-way multi-agent review (correctness and concurrency, SwiftUI/platform, dead code), with each finding re-checked by a skeptical verifier, found 12 real issues. All were fixed. The most important: dragging the EQ curve never sent anything, because the editor's draft fed back into the curve's own "changed?" check. EQ-curve dragging is the one fix not yet confirmed on hardware, because synthetic mouse events need Accessibility permission. Please drag a band once to confirm.

## Hardware: WH-1000XM6, firmware 3.1.5 (2026-11-16)

Run against a real headset with `open -n -W build/Hush.app --args --probe --exercise --exercise-extra --out probe.txt`. Each step writes, reads back through a mandatory reply, and restores the original value.

| Area | Result |
|---|---|
| Handshake, identity, function tables 1+2, capabilities | ✓ (protocol V2, 0x3003032) |
| Noise Canceling / Ambient (level 10, voice focus) / Off, restore | ✓ |
| EQ preset Heavy → Manual → custom bands → restore Custom 1 | ✓ |
| DSEE Extreme off/on | ✓ |
| Speak-to-Chat on/off, sensitivity High + timeout Long, restore | ✓ |
| Pause when taken off | ✓ |
| Auto power off | ✓ device reports only "when taken off" / "don't turn off" (`21 05 02 10 11`). Timed options are rejected, so Hush no longer offers them |
| Hear voice on calls, touch controls, voice guidance | ✓ |
| Listening mode Background Music (medium) → Cinema → Standard | ✓ (availability `E3 09 00`, `E3 04 00`) |
| Volume 16 → 15 → 16 | ✓ |
| Preset round-trip: capture → apply "Conversation" → restore → re-apply sends nothing | ✓ |
| Not exercised (reconnects the headset or plays tones): 2-device connection, power off, pairing mode | manual |

## Protocol V1 (WH-1000XM4 family) without hardware

`Tests/Fixtures/wh1000xm3-fw452.txt` holds the received frames of a real WH-1000XM3 session from libmdr's test captures (MIT). The suite replays it through `V1Driver` and checks model, firmware, the four noise modes incl. wind, the 5-band EQ with Clear Bass, codec (LDAC), volume notifications, auto-power-off options and general settings. The same file drives the UI preview (`--replay … `), which is how the XM4-style layout was checked:

<img src="screenshot-v1-replay.png" width="280" alt="Hush showing a replayed WH-1000XM3 session: four noise modes including Wind, a 5-band EQ curve with a Clear Bass slider, DSEE HX">

## Hardware: WH-1000XM4

Not available for this build. The V1 driver is Open Sound Connect's, hardware-verified upstream on firmware 2.6.0, plus the three V1 fixes in [ADR 0001](adr/0001-port-open-sound-connect-protocol.md). To check: run the same probe command with an XM4 connected and look for `FAIL` lines.
