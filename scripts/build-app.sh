#!/bin/bash
# Builds "ClamAV GUI.app" into ./build. Usage: scripts/build-app.sh [--install]
#   --install  also copies the app to /Applications
#
# Icons: prefers the layered Icon Composer source (Resources/AppIcon.icon,
# rendered live on macOS 27) and generates a flattened AppIcon.icns from
# the largest Default export in Resources/AppIcon Exports/, falling back to
# the drawn placeholder so the bundle is never icon-less.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="ClamAV GUI"
BUNDLE_ID="com.local.clamav-gui"
VERSION="1.1"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
RESOURCES="$APP/Contents/Resources"

echo "==> Compiling (release)…"
swift build -c release --arch arm64 --arch x86_64 2>/dev/null \
  || swift build -c release   # fall back to native arch only
BIN_PATH="$(swift build -c release --show-bin-path 2>/dev/null || true)"
if [ -f ".build/apple/Products/Release/ClamAVGUI" ]; then
  EXE=".build/apple/Products/Release/ClamAVGUI"
else
  EXE="$BIN_PATH/ClamAVGUI"
fi

echo "==> Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$RESOURCES"
cp "$EXE" "$APP/Contents/MacOS/ClamAVGUI"

make_icns() {
  local png="$1" tmp iconset s
  tmp="$(mktemp -d)"
  iconset="$tmp/AppIcon.iconset"
  mkdir -p "$iconset"
  for s in 16 32 128 256 512; do
    sips -z "$s" "$s" "$png" --out "$iconset/icon_${s}x${s}.png" >/dev/null || return 1
    sips -z $((s*2)) $((s*2)) "$png" --out "$iconset/icon_${s}x${s}@2x.png" >/dev/null || return 1
  done
  iconutil -c icns "$iconset" -o "$RESOURCES/AppIcon.icns" >/dev/null || return 1
  rm -rf "$tmp"
}

ICON_SOURCE=""
LOCATIONS=("Resources/AppIcon.icon" "Resources/ClamAV.icon" "Sources/ClamAVGUI/Resources/AppIcon.icon")
for c in "${LOCATIONS[@]}"; do
  [[ -e "$c" ]] && { ICON_SOURCE="$c"; break; }
done
if [[ -z "$ICON_SOURCE" ]]; then
  found="$(find . \( -name '.build' -o -name 'build' \) -prune -o -name '*.icon' -print 2>/dev/null | head -n 1)"
  [[ -n "$found" ]] && ICON_SOURCE="${found#./}"
fi

LAYERS=""
echo "==> Icon"
if [[ -n "$ICON_SOURCE" ]]; then
  cp -R "$ICON_SOURCE" "$RESOURCES/AppIcon.icon"
  LAYERS=1
  echo "    Bundled layered icon: $ICON_SOURCE"
else
  echo "    No *.icon found; falling back to the drawn placeholder."
fi

EXPORT_DIR=""
for d in "Resources/ClamAV Exports" "Resources/AppIcon Exports"; do
  [[ -d "$d" ]] && { EXPORT_DIR="$d"; break; }
done
[[ -n "$EXPORT_DIR" ]] && echo "    Flat renders folder: $EXPORT_DIR"
SEED=""
CLI_TMP=""
if [[ -f "Resources/AppIcon-export.png" && -s "Resources/AppIcon-export.png" ]]; then
  SEED="Resources/AppIcon-export.png"
elif [[ -n "$EXPORT_DIR" ]]; then
  SEED=$(find "$EXPORT_DIR" -iname '*default*1024*.png' 2>/dev/null | head -n1)
  if [[ -z "$SEED" ]]; then
    SEED=$(find "$EXPORT_DIR" -iname '*.png' -exec stat -f '%z %N' {} + 2>/dev/null \
             | sort -rn | head -n1 | cut -d' ' -f2-)
  fi
elif [[ -n "$LAYERS" ]] && xcrun --find iconcomposer >/dev/null 2>&1; then
  CLI_TMP="$(mktemp -d)"
  if xcrun iconcomposer export "$ICON_SOURCE" --platform mac --output "$CLI_TMP/icon.png" >/dev/null 2>&1 \
     && [[ -s "$CLI_TMP/icon.png" ]]; then
    SEED="$CLI_TMP/icon.png"
  fi
fi

ICNS_OK=""
if [[ -n "$SEED" ]]; then
  echo "    Building AppIcon.icns from ${SEED/#$PWD\//}"
  if make_icns "$SEED"; then ICNS_OK=1; fi
fi
[[ -n "$CLI_TMP" ]] && rm -rf "$CLI_TMP"
if [[ -z "$ICNS_OK" ]]; then
  echo "    ⚠︎  Could not build AppIcon.icns automatically."
  if [[ -n "$LAYERS" ]]; then
    echo "       macOS 27 renders the layered .icon at runtime regardless; if the Dock"
    echo "       briefly shows a generic tile, export a 1024px PNG from Icon Composer" 
    echo "       into Resources/AppIcon Exports/ and rerun."
  fi
fi

# Last resort so the bundle is never icon-less.
if [[ ! -f "$RESOURCES/AppIcon.icon" && ! -f "$RESOURCES/AppIcon.icns" ]]; then
  TMP="$(mktemp -d)"
  swift scripts/make-icon.swift "$TMP/icon.png"
  make_icns "$TMP/icon.png" || true
  rm -rf "$TMP"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDisplayName</key><string>$APP_NAME</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>ClamAVGUI</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>27.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <!-- Lets you drop any file/folder on the Dock icon or use "Open With" to scan it -->
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Any Item</string>
      <key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array><string>public.item</string><string>public.folder</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST

echo "==> Ad-hoc code signing"
codesign --force --deep --sign - "$APP"
codesign --verify "$APP" >/dev/null 2>&1 \
  && echo "    Signature verified: OK" || true
echo "==> Built: $APP"
echo "    Resources: $(ls "$RESOURCES" | tr '\n' ' ')"
if [[ "${1:-}" == "--install" ]]; then
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  echo "==> Installed to /Applications/$APP_NAME.app"
  echo "    If the Dock icon looks stale: killall Dock, then relaunch."
fi
