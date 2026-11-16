# 0004: Ad-hoc signing with an identifier-based designated requirement

**Status:** accepted · 2026-11-16

## Context
macOS asks for Bluetooth permission (TCC) per app and remembers the grant by code identity. An ad-hoc signature's default designated requirement is the cdhash, which changes on every build, so each rebuild would ask again. No Apple Developer ID is available.

## Decision
Sign ad hoc with `--requirements '=designated => identifier "io.github.jonasbingel.Hush"'`.

## Consequences
- The Bluetooth grant survives rebuilds.
- **Security trade-off:** any binary signed with the same identifier inherits the grant. This is acceptable for a personally built, never distributed app, because local code running as the user already has easier routes to Bluetooth. **Before distributing builds,** sign with a Developer ID, keep the default certificate-pinned requirement, and notarize.

*Amended by [0010](0010-releases.md):* release zips are signed with the default (cdhash) requirement; the identifier requirement is for local builds only.
