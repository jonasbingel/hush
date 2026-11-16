# Testing

## Self-checks (no hardware)

```bash
scripts/test.sh
```

The suite covers framing vectors and escaping, frame reassembly, replay of a recorded WH-1000XM6 session (`Tests/Fixtures/wh1000xm6-fw315.txt`, redacted), V1/V2 regressions from the protocol cross-check, preset diffing, ordering, clamping and active detection, preset persistence and corrupt-file fallback, and volume-confirmation rules. To make sure it can fail, I broke one expectation and reverted one protocol fix; the runner reported both.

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

## Hardware: WH-1000XM4

Not available for this build. The V1 driver is Open Sound Connect's, hardware-verified upstream on firmware 2.6.0, plus the three V1 fixes in [ADR 0001](adr/0001-port-open-sound-connect-protocol.md). To check: run the same probe command with an XM4 connected and look for `FAIL` lines.
