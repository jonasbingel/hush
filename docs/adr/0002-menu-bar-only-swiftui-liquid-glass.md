# 0002: Menu bar only, SwiftUI `MenuBarExtra(.window)` with Liquid Glass, macOS 26+

**Status:** accepted · 2026-11-16

## Context
The brief asks for a menu bar app with Liquid Glass that is more minimal than Open Sound Connect but just as premium, native to Apple silicon, lightweight and robust.

## Decision
- `LSUIElement` app (no Dock icon) with a single `MenuBarExtra` in `.window` style and a fixed 320 pt column. Settings is a second page inside the same panel, not a separate window.
- Liquid Glass through SwiftUI's own APIs: `glassEffect(.regular.interactive())`, `GlassEffectContainer`, `.buttonStyle(.glass/.glassProminent)`. Selected states add an accent fill inside the glass (`selectableGlass`), because a glass tint alone is too faint over the menu bar material and turns grey while the panel is inactive.
- One fixed accent color (deep blue #00497E, `Theme.accent`, also used for the app icon) rather than the system accent.
- Deployment target macOS 26.0, arm64 only.

## Consequences
- No Intel or pre-Tahoe support. That's acceptable for a personal tool and keeps the code free of availability checks.
- Menu bar managers may hide the item on first launch (README notes this).
- A development-only `--preview-window` flag shows the same panel in a normal window for screenshots, because the real panel can't be opened from scripts when the status item is hidden.
