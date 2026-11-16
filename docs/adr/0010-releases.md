# 0010: Releases as an ad-hoc signed zip on GitHub Releases

**Status:** accepted · 2026-11-16 · amends [0004](0004-ad-hoc-signing.md)

## Context
Hush has to be reinstallable after a fresh macOS install and shareable with friends who don't build from source. There is no paid Apple Developer ID, so no Developer ID signing or notarization. The repository is private. The same setup already works for Dayline, another of the user's menu bar apps, so Hush follows it.

ADR 0004 signs local builds with an identifier-based designated requirement so the Bluetooth grant survives rebuilds, and says not to distribute builds signed that way: on someone else's Mac, any binary claiming the identifier would inherit the grant.

## Decision
- Every release is a commit tagged `v<version>` (e.g. `v0.1`) locally and pushed together with `main` before the release is created (`--verify-tag`), with a GitHub release titled "Hush <version>". The version is `CFBundleShortVersionString` in `Resources/Info.plist`.
- `scripts/build.sh release` builds the app (Apple silicon only, as every build) and packs `build/Hush-<version>.zip`. It unpacks to one folder `Hush` with `Hush.app` and `How to open Hush.txt`, made from `Resources/INSTALL.txt` with the version filled in. The guide takes friends through Gatekeeper, Bluetooth access, using the app and updating, without the README.
- Release builds are signed ad hoc with the **default** designated requirement (the cdhash). Only local builds keep 0004's identifier requirement.
- Extended attributes are stripped from the bundle and `ditto` packs with `--norsrc --noextattr`, so the zip has no stray `._` files and the signature stays intact.
- Release notes follow one shape: **New in <version>** (what changed, for users; the first release has **What it does** instead), **Install**, the zip's SHA-256.
- No Homebrew: a private repository needs a custom download strategy with a token, and Homebrew no longer lets casks bypass Gatekeeper for apps that aren't notarized.

## Consequences
- A zip downloaded in a browser or received by AirDrop is quarantined, so the first launch needs *Open Anyway* or `xattr`. `gh release download` doesn't quarantine.
- Each release has a new cdhash, so macOS asks for Bluetooth access again after an update. That is the price of not sharing a grant across binaries.
- Updating is replacing `Hush.app` and opening it; the new copy quits the old one ([0011](0011-single-instance.md)).
- Revisit with a Developer ID (notarization, certificate-pinned requirement) or a public repository.
