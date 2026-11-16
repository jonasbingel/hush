# 0005: Three preset slots of optional fields, applied as one verified transaction

**Status:** accepted · 2026-11-16

## Context
The brief asks to save different presets, up to three. Open Sound Connect has open-ended "scenes" with automatic triggers. Hush should be more minimal.

## Decision
- Exactly three slots, always present. Defaults: Deep Focus (NC), Out & About (ambient 12), Conversation (ambient 20 with voice focus).
- A preset holds **optional** fields: noise (mode, level, voice focus), EQ (preset id, plus bands only for editable presets), listening mode, DSEE, Speak-to-Chat. `nil` means "leave as is". The defaults set only noise. "Save Current Settings Here" captures everything the headset reports.
- Volume is deliberately not part of a preset. Changing loudness when switching scenes is surprising, and the Mac controls it too.
- Applying a preset diffs against the current state, orders the writes safely, drops unsupported fields, clamps values, and runs everything in one `performGroup`. The group holds the link for the whole sequence and stops at the first unconfirmed change.
- A preset counts as active when the headset matches every field it sets. The active tile is highlighted, so the UI needs no separate "selected preset" state.
- Interaction: click applies; right-click to save, rename, change icon or reset. Presets are stored as JSON in Application Support.

## Consequences
- Presets are portable between XM4 and XM6. Fields the other model can't do are skipped, not sent.
- No triggers or keyboard shortcuts. Easy to add later if wanted.
