<div align="center">

<img src="native/branding/protonvault-mark.svg" width="88" alt="ProtonVault P mark">

# ProtonVault

**Your games. Your settings. Your presets.**

Native macOS configuration manager for Steam and [NotProton](https://github.com/NotProtonNot/NotProton).

**v0.2 native preview — use with care while build and interface testing continue.**

</div>

---

## What is ProtonVault?

Save an individual game's working Steam/NotProton configuration so you can switch between *DXMT performance*, *D3DMetal*, *testing*, and other profiles without rebuilding a launch command from memory.

It **does not** inject an in-game HUD or add any game rendering options. There is deliberately **no resolution setting**.

### Saved fields

| Field | How |
| --- | --- |
| Steam launch options | Full unchanged string, including NotProton environment variables, game arguments and future options |
| Compatibility tool | Existing per-game Steam compatibility tool mapping, when found |
| Custom executable | Filename only, e.g. `ACOdyssey.exe`; no absolute path or executable bytes |
| Metadata | Preset name, game name, Steam AppID, creation date |
| Presets | Unlimited snapshots per game |
| Import/export | Portable `protonvault.preset.v1` JSON; exe metadata contains only a filename |

Launch options are captured **verbatim**. That is deliberate: hard-coding every DXMT/D3DMetal/NotProton option would make snapshots stale as soon as NotProton gains a new setting. It also means your custom launch arguments are kept intact.

### Native macOS application (recommended)

The application is written in SwiftUI. End users do **not** need Python, a browser or a Terminal window to manage their presets.

1. Download the **ProtonVault-macOS** artifact from the [Native macOS app workflow](https://github.com/flixerdev/ProtonVault/actions/workflows/native.yml) after a successful build.
2. Extract `ProtonVault.app` and move it to Applications.
3. Launch the app, select **Plugin → Install Plugin**, and restart Steam.
4. Choose a game in the sidebar, **Capture Current**, and save the named preset.
5. To restore, quit Steam completely and choose **Apply**.

**Developer build (requires Xcode/Swift toolchain):**

```bash
git clone https://github.com/flixerdev/ProtonVault.git
cd ProtonVault
bash native/build-app.sh
open native/dist/ProtonVault.app
```

The build produces `native/dist/ProtonVault.app` and `native/dist/ProtonVault-macOS.zip`. Its `ProtonVault.icns` is generated from the [approved P mark](native/branding/protonvault-mark.svg) at the standard macOS 1× and 2× icon resolutions. The app is currently **ad-hoc signed, not notarized**, so downloaded development builds may trigger Gatekeeper warnings.

**Native appearance:** native sidebar/navigation, adaptive light and dark mode, game artwork when available in Steam's local cache, editable preset cards, bundled one-click NotProton plugin marker, and a **Community Presets — Coming Soon** page. Online sharing is **not implemented**; no user system information or presets are uploaded.

**Data locations:** native presets are stored in `~/Library/Application Support/ProtonVault/native-presets.json`. This is currently separate from the older Python manager's per-game preset files; there is **no automatic migration** yet. Exports keep full raw launch options: inspect them for private tokens or paths before sharing.

### Legacy browser/CLI manager

The earlier `python3 -m protonvault` manager remains available for development, migration experiments and CLI users. It requires Python 3.10+ and serves `http://127.0.0.1:8765` locally. Its presets are stored in `~/Library/Application Support/ProtonVault/presets/`.

```bash
python3 -m unittest discover -s tests -v
python3 -m protonvault
```

The native application is the primary user interface going forward.

### Optional manual plugin installation (legacy)

```bash
sh ./install-plugin.sh
```

This installs `90-protonvault.conf` into `~/Library/Application Support/notproton/plugins`. It adds a **ProtonVault** grouped marker to the game's **Compatibility > Developer** section. Marking a game writes `NOTPROTON_PROTONVAULT=1` into launch options. This **only marks the game as managed**; preset editing and applying happen in the companion manager.

**NotProton's current public .conf plugin format does not support a new Steam Properties sidebar tab, custom buttons, or dynamically populated per-game preset lists.** Achieving the desired dedicated ProtonVault sidebar page would require upstream NotProton support or maintaining a fragile Steam WebUI patch. ProtonVault intentionally does neither in v0.1.

See upstream [plugin examples](https://github.com/NotProtonNot/NotProton/tree/main/examples/plugins) and the [schema in conf.c](https://github.com/NotProtonNot/NotProton/blob/main/dylib/feats/conf.c).

### Python CLI alternative

```bash
python3 -m protonvault doctor
python3 -m protonvault list 346110
python3 -m protonvault capture 346110 "DXMT stable" --exe ACOdyssey.exe
python3 -m protonvault export 346110 PRESET_ID > odyssey.json
python3 -m protonvault import 346110 odyssey.json
# Quit Steam first:
python3 -m protonvault apply 346110 PRESET_ID
```

### Data locations and safety

- Native presets: `~/Library/Application Support/ProtonVault/native-presets.json`\n- Legacy Python presets: `~/Library/Application Support/ProtonVault/presets/<appid>/<id>.json`
- Steam launch options: chosen Steam user's `userdata/<user>/config/localconfig.vdf`
- Compatibility tool mapping: `Steam/config/config.vdf` if an existing per-game mapping is present.
- Steam files are modified only on explicit **Apply**, never on save, capture, import or export.
- The VDF patcher edits the exact string value in place rather than reserializing the whole Steam configuration.
- Existing Steam game entries are required. If a mapping is missing, applying a preset that requires it is refused rather than inventing a tool configuration.
- Preset exports contain the complete launch-options string, **which may include tokens, credentials or other sensitive values you entered**. Check before sharing. NotProton's custom-executable setting may itself embed an absolute path **inside the raw launch-options string**. The separate filename field is path-free, but the launch-options field is deliberately preserved verbatim.
- Imported presets never apply automatically. Cross-game imports require explicit targeting and a confirmation in the interface.
- Steam's internal configuration format and NotProton's UI can change; this is a preview and not an official NotProton integration.

### Tests

```bash
python3 -m unittest discover -s tests -v
```

CI runs on macOS and Linux, exercising VDF parsing, exact updates, multi-preset management, import/export and backup behavior. Passing tests does not substitute for checking the UI and settings path on a real Mac.

See [Architecture](docs/ARCHITECTURE.md) for limitations and next steps.

MIT license. Not affiliated with Valve, NotProton or CodeWeavers.
