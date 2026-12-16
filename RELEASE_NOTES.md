ProtonVault 1.0.0 is the first regular release. It includes the redesigned interface from the previous alpha and a new drag-and-drop installer with a navy background, larger icons and a simpler layout.

The app itself retains the features and safeguards tested in Alpha 2. This is a regular release, but compatibility testing is still limited to my own Mac.

### What's new

- Redesigned library with recent games, artwork and preset counts.
- Dark navy theme, light mode, a new app icon and a collapsible sidebar.
- Visual preset editor for common NotProton settings, with raw launch options still available.
- Preset cards show the emulator, backend, MSync, MetalFX, HUD and resolution settings. Expand a card to see more.
- Quick Search (⌘K) for games, presets and actions, plus right-click shortcuts.
- Game pages now show Steam store information and reviews when available, with buttons to launch installed games or open their Steam page.
- Notifications, auto-hiding scrollbars and several fixes for UI flicker and artwork loading.
- Import validation and protection against overwriting a damaged preset library.

Existing presets remain compatible. Older presets without a saved defaults snapshot show the current local defaults, not historical ones.

### Installing

Download the ARM64 DMG below, open it and drag ProtonVault into Applications. You can replace the previous app without deleting your saved presets. The build is ad-hoc signed, not notarized, so macOS may show a security warning.

### Testing and limitations

57 Swift tests and 10 Python tests passed for Alpha 2 on my Mac mini M4. The 1.0.0 installer was rebuilt, mounted and checked separately. One opt-in test that changes real Steam configuration was skipped for this release. Live configuration reads, prefix-status checks and Steam store lookups were tested. Other Mac models and macOS versions still need testing.

As before, quit Steam before applying a compatibility tool. Launch options are copy-only and must be pasted manually. ProtonVault does not rebuild prefixes automatically. Community sharing is not available yet.

If something breaks, please open an issue with your Mac model, macOS version, NotProton version and game. Remove private paths or credentials from any logs you share.
