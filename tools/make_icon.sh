#!/bin/bash
#
# Compile Icon/AppIcon.icon into Assets.car and AppIcon.icns.
#
#   tools/make_icon.sh [output-directory]
#
# The default output directory is build/icon. Scripts/build.sh copies the
# two files into the .app bundle.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ICON="$ROOT/Icon/AppIcon.icon"
OUT="${1:-$ROOT/build/icon}"

if [ ! -d "$ICON" ]; then
  echo "error: missing $ICON" >&2
  exit 1
fi

if [ "$(basename "$ICON")" != "AppIcon.icon" ]; then
  echo "error: the icon folder must be named AppIcon.icon" >&2
  exit 1
fi

rm -rf "$OUT"
mkdir -p "$OUT"

xcrun actool "$ICON" \
  --compile "$OUT" \
  --platform macosx \
  --minimum-deployment-target 15.0 \
  --app-icon AppIcon \
  --output-partial-info-plist "$OUT/partial-info.plist" \
  --warnings --errors --notices \
  --output-format human-readable-text

for file in Assets.car AppIcon.icns; do
  if [ ! -f "$OUT/$file" ]; then
    echo "error: actool did not write $OUT/$file" >&2
    echo "hint: keep the folder named AppIcon.icon and check the layer names" >&2
    exit 1
  fi
done

echo "wrote $OUT/Assets.car"
echo "wrote $OUT/AppIcon.icns"
