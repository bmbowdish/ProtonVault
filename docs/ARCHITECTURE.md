# ProtonVault architecture (v0.1)

## NotProton source audit

- \`examples/plugins/10-framescope.conf\`: supported keys and grouped controls.
- \`dylib/feats/conf.c\`: strict .conf schema; \`section\` accepts \`dev\`, not custom new sidebar pages.
- \`dylib/feats/webpatch.c\`: Compatibility page implementation and Steam launch-options API.
- \`dylib/feats/compat_run.sh\`: per-game launch environment and hook lifecycle.
- \`plugin-host/notproton_plugin.h\`: runtime image/patch plugin interface; unrelated to a preset manager UI.
- \`dylib/feats/pluginlaunch.c\`: game launcher choices, not a way to add application tabs.

## Components

1. **Core** (\`protonvault/core.py\`): stdlib Steam VDF tokenizer and minimal scalar patching; Steam library discovery; JSON preset validation; multi-profile store; conservative backup-before-apply.
2. **Server** (\`protonvault/server.py\`): stdlib HTTP server bound to 127.0.0.1, same-origin token on state changes, no analytics or network calls.
3. **UI** (\`web/\`): responsive sidebar with multiple presets per game, verbatim launch options, compatibility mapping, exe filename, import/export and explicit Apply.
4. **NotProton marker** (\`plugin/90-protonvault.conf\`): optional compatibility row to tag games as managed. It cannot switch presets or add a Steam Properties page.

## Applying configurations

- Quit Steam before any writes. Refuse when \`steam_osx\` or \`steam\` is running.
- Find a single Steam account or require explicit user selection.
- Stage all changes in memory. Validate changed VDF syntax.
- Patch only \`LaunchOptions\` scalar for a known game in \`localconfig.vdf\`; add missing \`LaunchOptions\` inside an existing game block.
- If a preset requests a compatibility tool, patch its *existing* per-game mapping in \`config/config.vdf\`; otherwise fail closed.
- Backup originals to unique timestamped adjacent files, write temporary files and atomically replace; attempt rollback if a later write fails.
- Filename-only executable metadata is descriptive; no automatic path reconstruction or executable modification.

## Limitations

- A separate Steam Properties sidebar page is unsupported by NotProton's public plugin format.
- Applying a configuration with an absent compatibility-tool mapping is refused; switch the tool once through Steam first.
- Automatic restoration of custom executable paths is intentionally unsupported because exports only contain filenames.
- A preset may contain sensitive shell variables in its exact launch string; inspect exports.
- No automatic game launch detection, live switching, Steam Cloud sync, graphics resolution control or patching of Steam executable.
- Steam configuration formats and locations can change: real macOS/NotProton testing is required.
