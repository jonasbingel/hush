#!/bin/zsh
# Builds build/Hush.app with swiftc directly (no SwiftPM; see docs/adr/0003-build-with-swiftc.md).
#   scripts/build.sh            optimized build
#   CONFIG=debug scripts/build.sh
set -euo pipefail
ROOT=${0:A:h:h}
CONFIG=${CONFIG:-release}
BUNDLE_ID=io.github.jonasbingel.Hush
APP="$ROOT/build/Hush.app"
cd "$ROOT"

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
swiftc "${OPT[@]}" -sdk "$SDK" -target arm64-apple-macos26.0 -swift-version 5 -module-name Hush \
  $(find Sources/Hush -name '*.swift' | sort) \
  -framework IOBluetooth -framework CoreBluetooth -framework CoreAudio -framework AppKit -framework SwiftUI \
  -o build/Hush

echo "==> Assembling bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/Hush "$APP/Contents/MacOS/Hush"
cp Resources/Info.plist "$APP/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$(date +%Y%m%d%H%M)" "$APP/Contents/Info.plist"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp LICENSE THIRD_PARTY_NOTICES.md "$APP/Contents/Resources/" 2>/dev/null || true

# Identifier-based designated requirement keeps the Bluetooth (TCC) grant across ad-hoc rebuilds.
# Trade-off (docs/adr/0004-ad-hoc-signing.md): any binary signed with this identifier inherits that grant. Fine for a
# personal local build; before distributing, sign with a Developer ID and keep the default (certificate-pinned) DR.
codesign --force --sign - --identifier "$BUNDLE_ID" \
  --requirements "=designated => identifier \"$BUNDLE_ID\"" "$APP"
codesign --verify --strict "$APP"
echo "==> Built $APP"
