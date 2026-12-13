#!/bin/bash
#
# vNotes build script
#
#   ./Scripts/build.sh [release|debug]
#
# Produces:
#   build/vNotes.app            - the macOS application bundle
#   build/vNotes-<version>-<arch>.dmg - disk image with app and /Applications link
#   build/SHA256SUMS.txt        - SHA-256 checksum of the disk image
#
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"
BUILD_DIR="$ROOT/build"
APP_NAME="vNotes"
BUNDLE_ID="com.vnotes.app"
VERSION="1.1.0"
DMG_NAME="$APP_NAME-$VERSION-$(uname -m).dmg"

cd "$ROOT"

echo "==> Cleaning previous bundle"
rm -rf "$BUILD_DIR/$APP_NAME.app" "$BUILD_DIR/SHA256SUMS.txt" "$BUILD_DIR/dmg-staging"
rm -f "$BUILD_DIR"/"$APP_NAME-$VERSION"*.dmg "$BUILD_DIR"/"$APP_NAME-$VERSION".dmg
mkdir -p "$BUILD_DIR"

echo "==> Building Swift package ($CONFIG)"
# Native-arch build only: v1 targets Apple silicon. The speech engines
# (KokoroCoreML and PhononCore) are arm64-only, so no universal binary yet —
# see docs/RELEASE-PLAN.md Phase 2. The DMG name carries $(uname -m) so the
# artifact never over-promises the architecture.
swift build -c "$CONFIG"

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
cat > "$STAGING/Read me.txt" <<TXT
vNotes $VERSION

To install: drag vNotes into your Applications folder.

FIRST LAUNCH — please read:
This build is not notarized by Apple, so macOS may warn that vNotes
"cannot be opened" or comes from an unidentified developer.
To open it the first time: in Finder, Control-click (right-click)
vNotes in your Applications folder, choose Open, then confirm Open.
If macOS shows only "Move to Trash" and "Done", open System Settings,
go to Privacy & Security, scroll to Security, click "Open Anyway" next
to the vNotes message, then confirm.
You only need to do this once.
Alternatively, in Terminal run:
  xattr -cr /Applications/vNotes.app

Requires an Apple silicon Mac (M1 or later) running
macOS 15 (Sequoia) or later. Intel Macs are not supported yet.

Your notes are plain Markdown/text files stored in:
~/Library/Application Support/vNotes/Notes
Back them up, sync them, or edit them in any other editor.
Nothing is uploaded anywhere.

vNotes is free and open source (MIT):
https://github.com/jwhijazi/vNotes

If vNotes is useful to you, consider supporting its development:
https://ko-fi.com/jwhijazi
TXT

DMG="$BUILD_DIR/$DMG_NAME"
rm -f "$DMG"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGING" -ov -format UDZO "$DMG"

echo "==> Writing checksum"
(cd "$BUILD_DIR" && shasum -a 256 "$DMG_NAME" > SHA256SUMS.txt)

echo ""
echo "Done:"
echo "  $APP"
echo "  $DMG"
echo "  $BUILD_DIR/SHA256SUMS.txt"
