#!/bin/bash
#
# Render the icon in every macOS look and compose one contact sheet.
#
#   tools/icon_review.sh [/tmp/vNotes-icon.png]

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ICON="$ROOT/Icon/AppIcon.icon"
OUT="${1:-/tmp/vNotes-icon.png}"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/vnotes-icon.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

ICTOOL="$(xcode-select -p)/../Applications/Icon Composer.app/Contents/Executables/ictool"
if [ ! -x "$ICTOOL" ]; then
  echo "error: Icon Composer's ictool was not found at $ICTOOL" >&2
  echo "install Xcode 26 or later, then run this again" >&2
  exit 1
fi

# Compile first: ictool exits 0 for a missing layer and renders an empty body.
"$ROOT/tools/make_icon.sh" "$TMP/compiled" >/dev/null

for rendition in Default Dark TintedLight ClearLight; do
  "$ICTOOL" "$ICON" \
    --export-image \
    --output-file "$TMP/$rendition.png" \
    --platform macOS \
    --rendition "$rendition" \
    --width 256 \
    --height 256 \
    --scale 1
done

"$ICTOOL" "$ICON" \
  --export-image \
  --output-file "$TMP/Default-32.png" \
  --platform macOS \
  --rendition Default \
  --width 32 \
  --height 32 \
  --scale 1

"$ICTOOL" "$ICON" \
  --export-image \
  --output-file "$TMP/Default-16.png" \
  --platform macOS \
  --rendition Default \
  --width 16 \
  --height 16 \
  --scale 1

swift "$ROOT/tools/icon_sheet.swift" "$OUT" \
  "$TMP/Default.png" "$TMP/Dark.png" "$TMP/TintedLight.png" "$TMP/ClearLight.png" \
  "$TMP/Default-32.png" "$TMP/Default-16.png"

echo "wrote $OUT"
