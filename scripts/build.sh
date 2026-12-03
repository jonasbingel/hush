#!/bin/zsh
# Builds build/Hush.app with swiftc directly (no SwiftPM; see docs/adr/0003-build-with-swiftc.md).
#   scripts/build.sh            optimized build for this Mac
#   scripts/build.sh release    optimized build, packed with the install guide as build/Hush-<version>.zip
#                               (one folder "Hush": Hush.app + "How to open Hush.txt"); see docs/adr/0010-releases.md
#   scripts/build.sh publish build/notes.md
#                               tests, push, release, then GitHub release v<version> with that zip and those notes
#                               (the zip's SHA-256 is appended); bin/update on Jonas's Mac installs it from there
#   CONFIG=debug scripts/build.sh
set -euo pipefail
ROOT=${0:A:h:h}
MODE=${1:-}
NOTES=${2:+${2:A}}   # absolute, since we cd below
CONFIG=${CONFIG:-release}
BUNDLE_ID=io.github.jonasbingel.Hush
APP="$ROOT/build/Hush.app"
cd "$ROOT"

if [[ "$MODE" == publish ]]; then
  # Checked before building, so a bad call fails fast.
  [[ -f "$NOTES" ]] || { echo "usage: scripts/build.sh publish build/notes.md" >&2; exit 2; }
  [[ -z "$(git status --porcelain)" ]] || { echo "Commit first: the working tree has changes." >&2; exit 1; }
  scripts/test.sh
  git push origin HEAD
  MODE=release
else
  NOTES=
fi

[[ -z "$MODE" || "$MODE" == release ]] || { echo "usage: scripts/build.sh [release | publish <notes.md>]" >&2; exit 2; }
[[ "$MODE" == release && "$CONFIG" != release ]] && { echo "a release needs CONFIG=release" >&2; exit 2; }

case "$CONFIG" in
  release) OPT=(-O -whole-module-optimization) ;;
  debug)   OPT=(-Onone -g) ;;
  *) echo "CONFIG must be release or debug" >&2; exit 2 ;;
esac

# The macOS 27 SDK implements SwiftUI's @State as a macro whose plugin ships only with full Xcode, so the
# Command Line Tools must compile against the macOS 26 SDK. The app still runs natively on macOS 26 and 27.
SDK=${SDK:-}
if [[ -z "$SDK" ]]; then
  for candidate in /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk \
                   "$(xcrun --sdk macosx --show-sdk-path 2>/dev/null)"; do
    [[ -d "$candidate" ]] && { SDK="$candidate"; break; }
  done
fi

mkdir -p build
echo "==> swiftc ($CONFIG, SDK $SDK)"
# Apple silicon only: no Intel slice that could ever run under Rosetta.
swiftc "${OPT[@]}" -sdk "$SDK" -target arm64-apple-macos26.0 -swift-version 5 -module-name Hush \
  $(find Sources/Hush -name '*.swift' | sort) \
  -framework IOBluetooth -framework CoreBluetooth -framework AppKit -framework SwiftUI \
  -o build/Hush

echo "==> Assembling bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/Hush "$APP/Contents/MacOS/Hush"
cp Resources/Info.plist "$APP/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$(date +%Y%m%d%H%M)" "$APP/Contents/Info.plist"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp THIRD_PARTY_LICENSE-open-sound-connect.txt "$APP/Contents/Resources/"
xattr -cr "$APP" # extended attributes (e.g. com.apple.provenance) would end up as ._ files in the zip

if [[ "$MODE" == release ]]; then
  # Shared builds keep the default ad-hoc requirement (the cdhash): no other binary can claim this build's
  # Bluetooth grant. macOS asks for Bluetooth access again after each update (docs/adr/0010-releases.md).
  codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
else
  # Identifier-based designated requirement keeps the Bluetooth (TCC) grant across local rebuilds.
  # Trade-off (docs/adr/0004-ad-hoc-signing.md): any binary signed with this identifier inherits that grant.
  # Fine for a personal local build; release zips use the default requirement above.
  codesign --force --sign - --identifier "$BUNDLE_ID" \
    --requirements "=designated => identifier \"$BUNDLE_ID\"" "$APP"
fi
codesign --verify --strict "$APP"
echo "==> Built $APP"

if [[ "$MODE" == release ]]; then
  VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
  ZIP="build/Hush-$VERSION.zip"
  DIR="build/release/Hush" # unpacks to a plain "Hush" folder; the version is in the zip name
  rm -rf "$ZIP" build/release
  mkdir -p "$DIR"
  ditto "$APP" "$DIR/Hush.app"
  sed "s/{{VERSION}}/$VERSION/" Resources/INSTALL.txt > "$DIR/How to open Hush.txt"
  # ditto keeps the bundle and its signature intact; no resource forks or xattrs, so no stray ._ files
  ditto -c -k --norsrc --noextattr --keepParent "$DIR" "$ZIP"
  rm -rf build/release
  echo "==> Packed $ZIP"
  SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
  echo "    SHA-256: $SHA"
fi

if [[ -n "$NOTES" ]]; then
  { cat "$NOTES"; printf '\nSHA-256: `%s`\n' "$SHA"; } > build/release-notes.md
  gh release create "v$VERSION" "$ZIP" --title "Hush $VERSION" --notes-file build/release-notes.md --target "$(git rev-parse HEAD)"
fi
