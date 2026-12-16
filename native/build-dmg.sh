#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
APP="$PWD/dist/ProtonVault.app"
DMG="$PWD/dist/ProtonVault-0.2.0-alpha.2-arm64.dmg"
codesign --verify --deep --strict "$APP"
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/ProtonVault.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -ov -volname "ProtonVault" -srcfolder "$STAGE" -format UDZO "$DMG"
hdiutil verify "$DMG"
(cd "$(dirname "$DMG")" && shasum -a 256 "$(basename "$DMG")" > "$(basename "$DMG").sha256")
