#!/bin/bash
#
# Builds a debug bundle and launches it (a real .app bundle, so the menu bar
# and window behave exactly like the released build).
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="$ROOT/build"
APP_NAME="vNotes"

cd "$ROOT"
echo "==> Quitting running $APP_NAME"
osascript -e 'tell application "vNotes" to quit' >/dev/null 2>&1 || true
pkill -x "$APP_NAME" >/dev/null 2>&1 || true
for _ in 1 2 3 4 5 6 7 8 9 10; do
  pgrep -x "$APP_NAME" >/dev/null 2>&1 || break
  sleep 0.2
done

echo "==> Building (debug)"
swift build -c debug

BIN_DIR="$(swift build -c debug --show-bin-path)"
APP="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP/Contents"

rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BIN_DIR/$APP_NAME" "$CONTENTS/MacOS/$APP_NAME"

echo "==> Copying resource bundles"
# SwiftPM puts the resources of every dependency in its own .bundle next to
# the binary. The app has to carry them, or Bundle.module cannot find them.
shopt -s nullglob
for bundle in "$BIN_DIR"/*.bundle; do
  echo "    $(basename "$bundle")"
  cp -R "$bundle" "$CONTENTS/Resources/"
done
shopt -u nullglob

echo "==> Compiling icon"
ICON_OUT="$BUILD_DIR/icon"
"$ROOT/tools/make_icon.sh" "$ICON_OUT"
cp "$ICON_OUT/Assets.car" "$CONTENTS/Resources/Assets.car"
cp "$ICON_OUT/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"

if [ -f "$ROOT/Scripts/Info.plist" ]; then
  cp "$ROOT/Scripts/Info.plist" "$CONTENTS/Info.plist"
else
  echo "error: Scripts/Info.plist is missing" >&2
  exit 1
fi

# Ad-hoc signing normally gives every build a different code hash, so the
# Keychain ACL treats each rebuild as a new app and asks for the login
# password. A stable designated requirement lets saved API keys stay readable
# across rebuilds ("Always Allow" once is enough).
codesign --force --deep --sign - \
  -r='designated => identifier "com.vnotes.app"' "$APP"

echo "==> Launching"
open -n "$APP"
