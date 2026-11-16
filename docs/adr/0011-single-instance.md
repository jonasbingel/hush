# 0011: One running copy, the newest launch wins

**Status:** accepted · 2026-11-16

## Context
Updating means opening a new `Hush.app` while the old one may still run, and a zip downloaded twice gives two copies. Two copies show two menu bar icons and both open an RFCOMM control channel to the same headset, where their writes and read-backs would interleave. Dayline hit the same problem with two copies (its ADR-25) and solved it this way.

## Decision
`SingleInstance.quitOthers()` runs at launch, before the controller connects. It asks every *older* running copy with Hush's bundle id to quit (earlier launch date, or the lower pid when the dates are equal), waits up to 2 s, force-quits what is left and waits up to 1 s more. The old copy closes its channel in `applicationWillTerminate`. Preview (`--preview-window`) and replay runs skip it, because they share the bundle id and must not quit the real app. The `--probe` runner doesn't call it either.

## Consequences
- Opening a new version replaces the running one, also when Finder replaced the bundle in `/Applications`.
- Copies started at the same moment don't quit each other; exactly one, the newer, stays.
- SwiftUI creates the menu bar item before `applicationDidFinishLaunching`, so for up to about 2 s both icons can show.
- Overwriting the bundle in place (`ditto`) and opening the same path doesn't start a new process: LaunchServices brings the running old copy forward. The Terminal update commands in the README quit Hush first.
