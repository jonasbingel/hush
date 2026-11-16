#!/bin/zsh
# Compiles the app sources (minus the @main entry point) with Tests/*.swift and runs the self-checks.
set -euo pipefail
ROOT=${0:A:h:h}
cd "$ROOT"
SDK=${SDK:-}
if [[ -z "$SDK" ]]; then
  for candidate in /Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk /Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk \
                   "$(xcrun --sdk macosx --show-sdk-path 2>/dev/null)"; do
    [[ -d "$candidate" ]] && { SDK="$candidate"; break; }
  done
fi
mkdir -p build
swiftc -Onone -g -sdk "$SDK" -target arm64-apple-macos26.0 -swift-version 5 -module-name Hush \
  $(find Sources/Hush -name '*.swift' ! -path '*/App/Main.swift' | sort) Tests/*.swift \
  -framework IOBluetooth -framework CoreBluetooth -framework CoreAudio -framework AppKit -framework SwiftUI \
  -o build/HushTests
build/HushTests
