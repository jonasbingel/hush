# 0006: Show only reported capabilities; every write is read back

**Status:** accepted (inherited from Open Sound Connect) · 2026-11-16

## Context
Sony models and firmware versions differ in subtle ways (e.g. the XM6 rejects timed auto-power-off). Guessing from the model name produces controls that silently do nothing.

## Decision
- Every control is gated on what the headset reports: the function list, capability replies (EQ bands and presets, auto-power-off options, ambient range) and the general-setting slots.
- Every write is followed by a mandatory GET in the same exclusive transaction. The UI renders `DeviceState` (what the headset said), never the request. A mismatch shows a toast: "The headphones did not keep …".
- Prompts from the headset itself (e.g. multipoint change) appear as an in-panel banner with Continue/Cancel.

## Consequences
- The UI lags a write by one round trip (about 30–100 ms on the XM6), which is not noticeable.
- Slider drags are the exception: intermediate values go out unverified, and the release is verified.
