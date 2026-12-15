<div align="center">

# ◈ ProtonVault

**Your games. Your settings. Your presets.**

A local-first configuration vault for Steam games using [NotProton](https://github.com/NotProtonNot/NotProton) on macOS.

Multiple configurations per game · Lossless launch-option snapshots · JSON sharing · Safe restore

**v0.1 Developer Preview — test on your own Mac before depending on it.**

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

### Getting started

Requires macOS, Steam with NotProton, and Python 3.10+ (standard library only).

```bash
git clone https://github.com/flixerdev/ProtonVault.git
cd ProtonVault
python3 -m unittest discover -s tests -v
python3 -m protonvault
```

The manager starts at **http://127.0.0.1:8765** in your browser. It listens **only** on your own Mac; it does not transmit presets to a server.

Choose an installed Steam game in the left sidebar, enter a preset name, then **Capture current** to save Steam's current launch options and tool mapping. Or edit the fields and choose **Save as new preset**. Import and export JSON from saved-preset cards.

**To apply a saved preset:** fully quit Steam (including the Steam menu bar process), choose **Apply**, and reopen Steam. ProtonVault refuses to write while it detects Steam running. It creates timestamped adjacent `.bak` files before any changes.

If your installation has multiple Steam users, select the correct user in the top-right dropdown.

### Optional entry inside NotProton Compatibility

```bash
sh ./install-plugin.sh
```

This installs `90-protonvault.conf` into `~/Library/Application Support/notproton/plugins`. It adds a **ProtonVault** grouped marker to the game's **Compatibility > Developer** section. Marking a game writes `NOTPROTON_PROTONVAULT=1` into launch options. This **only marks the game as managed**; preset editing and applying happen in the companion manager.

**NotProton's current public .conf plugin format does not support a new Steam Properties sidebar tab, custom buttons, or dynamically populated per-game preset lists.** Achieving the desired dedicated ProtonVault sidebar page would require upstream NotProton support or maintaining a fragile Steam WebUI patch. ProtonVault intentionally does neither in v0.1.

See upstream [plugin examples](https://github.com/NotProtonNot/NotProton/tree/main/examples/plugins) and the [schema in conf.c](https://github.com/NotProtonNot/NotProton/blob/main/dylib/feats/conf.c).

### Terminal alternative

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

- Presets: `~/Library/Application Support/ProtonVault/presets/<appid>/<id>.json`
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
