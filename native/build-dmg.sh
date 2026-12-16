#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="$PWD/dist/ProtonVault.app"
DMG="$PWD/dist/ProtonVault-1.0.0-arm64.dmg"
codesign --verify --deep --strict "$APP"
WORK=$(mktemp -d)
MOUNT="/Volumes/ProtonVault Setup"
test ! -e "$MOUNT"
mkdir -p "$WORK/stage/.background"
trap 'hdiutil detach "$MOUNT" >/dev/null 2>&1 || true; rm -rf "$WORK"' EXIT
ditto "$APP" "$WORK/stage/ProtonVault.app"
ln -s /Applications "$WORK/stage/Applications"
swift branding/render-installer.swift "$WORK/stage/.background/background.png"
hdiutil create -volname "ProtonVault Setup" -srcfolder "$WORK/stage" -format UDRW -fs HFS+ "$WORK/layout.dmg"
hdiutil attach "$WORK/layout.dmg" -mountpoint "$MOUNT" -noverify -noautoopen
cp "$APP/Contents/Resources/ProtonVault.icns" "$MOUNT/.VolumeIcon.icns"
SetFile -a C "$MOUNT"
osascript <<'APPLESCRIPT'
tell application "Finder"
    tell disk "ProtonVault Setup"
        open
        delay 1
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set pathbar visible of container window to false
        set bounds of container window to {200, 150, 840, 548}
        set opts to icon view options of container window
        set arrangement of opts to not arranged
        set icon size of opts to 112
        set text size of opts to 13
        set background picture of opts to file ".background:background.png"
        set position of item "ProtonVault.app" of container window to {197, 174}
        set position of item "Applications" of container window to {445, 174}
        delay 2
        close container window
        open
        delay 1
        set background picture of icon view options of container window to file ".background:background.png"
        delay 2
        close container window
        open
        delay 1
        get properties of container window
        close container window
    end tell
end tell
APPLESCRIPT
sleep 2
ls -la "$MOUNT"
test -s "$MOUNT/.DS_Store"
strings -a "$MOUNT/.DS_Store" > "$WORK/layout-strings.txt"
grep -F 'background.png' "$WORK/layout-strings.txt"
sync
hdiutil detach "$MOUNT"
hdiutil convert "$WORK/layout.dmg" -format UDZO -o "$WORK/final.dmg"
hdiutil verify "$WORK/final.dmg"
mv "$WORK/final.dmg" "$DMG"
(cd "$(dirname "$DMG")" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
