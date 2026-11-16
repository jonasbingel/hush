#!/bin/zsh
# Development aid: relaunch Hush with its panel in an ordinary window and screenshot it.
#   scripts/preview.sh build/shots/main.png [--dark]
set -euo pipefail
ROOT=${0:A:h:h}
OUT=${1:-$ROOT/build/shots/preview.png}
shift || true
mkdir -p "${OUT:h}"
pkill -x Hush || true
sleep 0.5
open "$ROOT/build/Hush.app" --args --preview-window "$@"
for _ in {1..20}; do
  sleep 1
  ID=$(swift -e 'import CoreGraphics; let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []; for w in l where (w[kCGWindowOwnerName as String] as? String) == "Hush" { print(w[kCGWindowNumber as String]!); break }')
  [[ -n "$ID" ]] && break
done
sleep ${SETTLE:-5}
screencapture -x -o -l "$ID" "$OUT"
echo "$OUT"
