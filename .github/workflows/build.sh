#!/bin/bash
# Builds Focus Boost.app + FocusBoost.dmg and installs the app to /Applications.
set -e
cd "$(dirname "$0")"
if ! command -v swift >/dev/null 2>&1; then
  echo "Swift not found. Run:  xcode-select --install   then re-run this script."; exit 1
fi
echo "▸ Compiling…"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/FocusBoost"

APP="build/Focus Boost.app"
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/FocusBoost"
cp Info.plist "$APP/Contents/Info.plist"
cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --deep --sign - "$APP"

echo "▸ Creating DMG…"
mkdir -p build/dmg && cp -R "$APP" build/dmg/ && ln -s /Applications build/dmg/Applications
hdiutil create -volname "Focus Boost" -srcfolder build/dmg -ov -format UDZO build/FocusBoost.dmg >/dev/null

echo "▸ Installing to /Applications…"
pkill -x FocusBoost 2>/dev/null || true
rm -rf "/Applications/Focus Boost.app"
cp -R "$APP" /Applications/
echo "✔ Done. Opening Focus Boost…"
open "/Applications/Focus Boost.app"
