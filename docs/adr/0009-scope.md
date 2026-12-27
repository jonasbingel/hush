# 0009: Scope: what Hush leaves out compared to Open Sound Connect

**Status:** accepted · 2026-11-16

| Left out | Why |
|---|---|
| Main window, sidebar, 3D model | The brief asks for a minimal menu bar app. |
| Automatic scene triggers (app focus, schedule, connect) and shortcuts | Three presets were asked for, without automation. |
| Now Playing via private MediaRemote | Private API plus a bundled helper. Not needed to control the headset. (Play, pause and the play state are used since [ADR 0012](0012-play-pause-backup.md).) |
| Activity / traffic log UI | The `--probe` output covers diagnostics. |
| Safe-listening level and wearing-status polling | Nothing displays them. They cost two extra round trips on every 60 s refresh. |
| Update checker (network) | No network access at all. |
| 18 localizations | English UI. Strings are short and easy to localize later. |
| Head gestures, custom-button assignment, pairing mode, voice-guidance volume | Not exposed in the UI. The protocol code is kept, so adding a row is cheap. |

**Kept from Open Sound Connect:** connection robustness (generation-guarded connects, backoff reconnects, ACK-loss teardown), verified writes, headset prompts, the probe.
