#!/bin/bash
# Packages build/"ClamAV GUI.app" into dist/ClamAV-GUI-<version>.dmg
# with the classic drag-to-Applications layout. Run AFTER build-app.sh.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="ClamAV GUI"
APP="build/$APP_NAME.app"
DIST="dist"
STAGE="$(mktemp -d)"

[[ -d "$APP" ]] || { echo "Run scripts/build-app.sh first ($APP missing)" >&2; exit 1; }
mkdir -p "$DIST"

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' \
            "$APP/Contents/Info.plist")"
OUT="$DIST/ClamAV-GUI-$VERSION.dmg"
rm -f "$OUT"

cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

hdiutil create \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$STAGE" \
  -format UDZO \
  -fs HFS+ \
  -o "$OUT"

rm -rf "$STAGE"
echo "==> Packaged: $OUT"
echo "    Upload as a GitHub release asset for tag v$VERSION, then record its"
echo "    SHA256 into the Homebrew cask:  shasum -a 256 '$OUT' | cut -d' ' -f1"
