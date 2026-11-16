# 0003: Build with `swiftc` scripts and the macOS 26 SDK, not SwiftPM or Xcode

**Status:** accepted · 2026-11-16

## Context
This machine has the Command Line Tools for macOS 27.2 (Swift 6.4) and no Xcode. Two toolchain problems turned up:
1. **SwiftPM is broken.** Even an empty `Package.swift` fails to link its manifest (undefined symbols in `libPackageDescription`). Open Sound Connect's own manifest fails the same way.
2. **The macOS 27 SDK implements SwiftUI's `@State` as a compiler macro** whose plugin (`SwiftUIMacros`) ships only with Xcode. With the Command Line Tools, `@State` fails to expand.

## Decision
- `scripts/build.sh` calls `swiftc` directly on all sources, links IOBluetooth/CoreBluetooth/AppKit/SwiftUI, assembles the `.app` bundle and signs it ad hoc.
- It pins the newest macOS 26 SDK from the Command Line Tools (`MacOSX26.5.sdk`). Override with `SDK=…`. That SDK has every Liquid Glass API and plain property-wrapper `@State`. The app still runs natively on macOS 27.
- `scripts/test.sh` compiles the same sources (minus `App/Main.swift`) with `Tests/*.swift` into a self-check executable ([0008](0008-testing-strategy.md)).

## Consequences
- No dependency resolution. That's fine because there are no dependencies.
- A full rebuild takes about 10 s, release with whole-module optimization slightly longer. Incremental builds aren't needed at this size.
- If Xcode is installed later, a `Package.swift` or Xcode project can be added without code changes.
