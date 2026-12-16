#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"
echo "Building native ProtonVault for macOS…"
swift build -c release
BIN="$(swift build -c release --show-bin-path)/ProtonVault"
APP="$PWD/dist/ProtonVault.app"
ICONSET="$PWD/.build/ProtonVault.iconset"
MASTER="$PWD/.build/ProtonVault-1024.png"

rm -rf "$APP" "$ICONSET"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$ICONSET"
cp "$BIN" "$APP/Contents/MacOS/ProtonVault"
cp ../LICENSE "$APP/Contents/Resources/LICENSE.txt"
cp ../COPYRIGHT "$APP/Contents/Resources/COPYRIGHT.txt"

# Render a transparent logo directly, without Quick Look white matte.
swift branding/render-logo.swift "$MASTER"
sips -g pixelWidth -g pixelHeight "$MASTER" | grep -q 'pixelWidth: 1024'
sips -g pixelWidth -g pixelHeight "$MASTER" | grep -q 'pixelHeight: 1024'
cp "$MASTER" "$APP/Contents/Resources/ProtonVault-Brand.png"
# The Dock/Finder tile is separate from the transparent in-app mark.
swift branding/render-logo.swift "$MASTER" --app-icon
icon_png() {
  local logical="$1" scale="$2" actual="$3" suffix=""
  if [ "$scale" = 2 ]; then suffix="@2x"; fi
  sips -s format png -z "$actual" "$actual" "$MASTER" --out "$ICONSET/icon_${logical}x${logical}${suffix}.png" >/dev/null
}
icon_png 16 1 16
icon_png 16 2 32
icon_png 32 1 32
icon_png 32 2 64
icon_png 128 1 128
icon_png 128 2 256
icon_png 256 1 256
icon_png 256 2 512
icon_png 512 1 512
icon_png 512 2 1024
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/ProtonVault.icns"
test -s "$APP/Contents/Resources/ProtonVault.icns"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>ProtonVault</string>
<key>CFBundleIdentifier</key><string>dev.flixer.protonvault</string>
<key>NSHumanReadableCopyright</key><string>Copyright (c) 2026 flixerdev. GPL-3.0-only.</string>
<key>CFBundleName</key><string>ProtonVault</string>
<key>CFBundleDisplayName</key><string>ProtonVault</string>
<key>CFBundleIconFile</key><string>ProtonVault.icns</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSMultipleInstancesProhibited</key><true/>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
EOF
plutil -lint "$APP/Contents/Info.plist"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"
ditto -c -k --keepParent "$APP" "$PWD/dist/ProtonVault-macOS.zip"
echo "Packaged $APP and dist/ProtonVault-macOS.zip"
