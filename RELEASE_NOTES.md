This is the first public alpha of ProtonVault. I started this project because I wanted to keep my working NotProton configurations without having to remember every launch option whenever I switched settings.

## What's in this build

- Native macOS app with a searchable Steam library, game artwork and personal notes.
- Save multiple presets for each game, edit them and import/export JSON files. Export a preset and send the JSON to a friend so they can import and reuse your setup. Review personal paths or credentials before sharing; they will need the relevant game and compatible tools.
- Capture your current Steam launch options and compatibility tool.
- Copy saved launch options in one click. ProtonVault never overwrites your custom launch options automatically.
- Restore compatibility tools with Steam closed, including FEX and Rosetta.
- Configuration previews, backups, conflict checks and verification after writing.
- Steam account names instead of raw user IDs.
- Live configuration reading and NotProton prefix-status checks when the local interface is available.
- One-click installation of the NotProton integration marker.

## Download and install

Download **ProtonVault-0.2.0-alpha.1-arm64.dmg**, open it and drag ProtonVault into Applications. No Python or Terminal needed.

This build is for Apple Silicon. It is ad-hoc signed, not notarized, so macOS may show a security warning. Only open it if you trust the download.

## What I've tested

- 33 Swift regression tests and 10 Python tests passed.
- RDR2: FEX → Rosetta → FEX on an actual Steam installation. Both changes were read back successfully, the original configuration was restored byte-for-byte, and launch options were untouched.
- Live RDR2 configuration capture and preset JSON round trip.
- Tested on a Mac mini M4, macOS 27.2 and NotProton CrossOver 41428.

## Before you use it

This is an alpha, not a stable release. Close Steam before applying a compatibility tool. Paste saved launch options manually into Steam's Properties → General → Launch Options. If NotProton needs a prefix rebuild, use its own controls and back up first.

Prefix-status requests can still time out. Switching has been verified at the configuration level, not through gameplay in both runners. The dedicated Steam Properties tab and community presets are planned, not included. Other Macs and macOS versions still need testing.

If you try it, please report any problems under [Issues](https://github.com/flixerdev/ProtonVault/issues), including your Mac model, macOS version, NotProton version and game. Remove personal paths and credentials from any logs you share.
