# 0008: Test with recorded frames, a self-check runner and a hardware probe

**Status:** accepted · 2026-11-16

## Decision
Three layers:
1. **Self-check runner** (`scripts/test.sh`, `Tests/`): plain Swift functions with `check`/`equal`, compiled together with the app. It covers framing vectors, replay of a recorded WH-1000XM6 session (our redacted capture) and a WH-1000XM3 V1 session (libmdr's MIT test captures), V1/V2 regressions from the cross-check and review, preset logic and persistence. No hardware needed.
2. **Hardware probe** (`--probe`, `--exercise`, `--exercise-extra`): connects to the real headset, reads everything, and with the exercise flags runs write → read back → restore cycles. That covers noise modes, EQ preset and bands, DSEE, Speak-to-Chat (+ options), pause when taken off, auto power off, general settings, voice guidance, listening modes, volume and a full preset round-trip. Steps that reconnect the headset or play tones are skipped.
3. **Visual check** (`--preview-window`, `scripts/preview.sh`): renders the live panel in a window and screenshots it, in light and dark mode. With `--replay FILE [--v2]` it renders a recorded session instead, read-only, to check a model that isn't at hand (e.g. the 4-mode, 5-band V1 layout).

## Consequences
- XCTest and Swift Testing are unavailable without a working SwiftPM ([0003](0003-build-with-swiftc.md)). The runner was checked to really fail on a broken expectation and on a reverted protocol fix.
- There is no XM4 capture. The XM3 capture uses the same V1 tables and NC/EQ layout. Together with the targeted V1 regression tests and upstream's XM4 hardware validation, that is the XM4 coverage.
