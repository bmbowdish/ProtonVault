#!/bin/sh
set -eu
ROOT="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
DEST="$HOME/Library/Application Support/notproton/plugins"
mkdir -p "$DEST"
cp "$ROOT/plugin/90-protonvault.conf" "$DEST/90-protonvault.conf"
printf 'Installed ProtonVault marker in NotProton Compatibility:\n  %s/90-protonvault.conf\n' "$DEST"
printf 'It only bookmarks the game. It does NOT apply presets.\n'
printf 'Run companion manager:\n  cd "%s" && python3 -m protonvault\n' "$ROOT"

# Provide a double-clickable launcher in the user's Applications folder.
mkdir -p "$HOME/Applications"
LAUNCHER="$HOME/Applications/ProtonVault.command"
printf '#!/bin/sh\ncd %s || exit 1\nexec python3 -m protonvault\n' "$(python3 -c 'import shlex,sys; print(shlex.quote(sys.argv[1]))' "$ROOT")" > "$LAUNCHER"
chmod 700 "$LAUNCHER"
printf 'Double-click launcher: %s\nManager URL: http://127.0.0.1:8765\n' "$LAUNCHER"
