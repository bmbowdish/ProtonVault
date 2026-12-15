# ProtonVault 0.2.0 Alpha 1

Save your working Steam and NotProton configurations, experiment with alternatives, and return to your preferred settings without remembering every launch argument.

## What's included

- Native SwiftUI game library with local Steam artwork, search, light/dark appearance and game notes.
- Multiple named presets per game, capture, editing, import/export and explicit confirmation before replacing saved snapshots.
- Steam account display names and account-verified live capture where the existing local debugging interface is available.
- Complete custom launch-options preservation and manual copy/paste restoration.
- Compatibility-tool restoration while Steam is closed, with previews, backups, conflict detection and readback.
- NotProton prefix rebuild warnings, bounded retries and safe unavailable status.
- One-click NotProton marker installation; no dedicated Steam properties tab yet.

## Installation

Download the ARM64 DMG, open it and drag ProtonVault to Applications. Apple Silicon only; macOS 13+ is the deployment target, tested on macOS 27.2. This alpha is ad-hoc signed, not notarized. macOS may show a Gatekeeper warning.

## Validation

33 native regression tests and 10 Python tests passed in the offline suite. Actual RDR2 FEX → Rosetta → FEX configuration switching passed, restoring original Steam configuration and preserving launch options byte-for-byte. Live RDR2 capture also passed.

## Alpha limitations

Quit Steam before applying a compatibility tool. Paste launch options manually. Prefix status may time out; use NotProton's own rebuild controls and prefer backup first. No automatic prefix changes, live tool switching, gameplay verification after runner changes, community sharing or notarization. Interactive UI and wider hardware coverage remain incomplete.

Report reproducible issues with macOS, chip, NotProton version and game AppID; remove private paths and credentials from logs.
