#!/bin/bash
#
# vNotes build script
#
#   ./Scripts/build.sh [release|debug]
#
# Produces:
#   build/vNotes.app   - the macOS application bundle
#   build/vNotes.dmg   - a disk image with the app and an /Applications link
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"
BUILD_DIR="$ROOT/build"
APP_NAME="vNotes"
BUNDLE_ID="com.vnotes.app"
VERSION="1.0.0"

cd "$ROOT"

echo "==> Cleaning previous bundle"
rm -rf "$BUILD_DIR/$APP_NAME.app" "$BUILD_DIR/$APP_NAME.dmg" "$BUILD_DIR/dmg-staging"
mkdir -p "$BUILD_DIR"

echo "==> Building Swift package ($CONFIG)"
if [ "$CONFIG" = "release" ]; then
  # Universal binary when the toolchain allows it, native-only otherwise.
  if ! swift build -c release --arch arm64 --arch x86_64 2>/dev/null; then
    echo "    (universal build unavailable, falling back to native)"
    swift build -c release
  fi
else
  swift build -c "$CONFIG"
fi

BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"
BINARY="$BIN_DIR/$APP_NAME"
if [ ! -x "$BINARY" ]; then
  echo "error: binary not found at $BINARY" >&2
  exit 1
fi

echo "==> Creating app bundle"
APP="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP/Contents"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BINARY" "$CONTENTS/MacOS/$APP_NAME"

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

sed "s/__VERSION__/$VERSION/g" "$ROOT/Scripts/Info.plist" > "$CONTENTS/Info.plist"

echo "==> Signing (ad-hoc)"
# See Scripts/run.sh: a stable designated requirement keeps Keychain access
# across builds even though the signature is ad-hoc.
codesign --force --deep --sign - \
  -r='designated => identifier "com.vnotes.app"' "$APP"

echo "==> Building disk image"
STAGING="$BUILD_DIR/dmg-staging"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/"
ln -sf /Applications "$STAGING/Applications"
cat > "$STAGING/Read me.txt" <<'TXT'
vNotes $VERSION

Drag vNotes into your Applications folder to install it.

Notes are stored in:
~/Library/Application Support/vNotes/Notes
TXT

rm -f "$BUILD_DIR/$APP_NAME.dmg"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -ov -format UDZO "$BUILD_DIR/$APP_NAME.dmg"

echo ""
echo "Done:"
echo "  $APP"
echo "  $BUILD_DIR/$APP_NAME.dmg"
