<div align="center">

<img src="native/branding/protonvault-mark.svg" width="104" alt="ProtonVault logo">

# ProtonVault

**Your games. Your settings. Your presets.**

A native macOS configuration manager for Steam and [NotProton](https://github.com/NotProtonNot/NotProton).

[![macOS](https://img.shields.io/badge/macOS-13%2B-111827?style=flat-square&logo=apple&logoColor=white)](#getting-started)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-0A84FF?style=flat-square&logo=swift&logoColor=white)](#features)
[![Preview](https://img.shields.io/badge/Status-Developer%20Preview-0A84FF?style=flat-square)](#roadmap)
[![License](https://img.shields.io/badge/License-MIT-64748B?style=flat-square)](LICENSE)

[Download builds](https://github.com/flixerdev/ProtonVault/actions/workflows/native.yml) · [Getting started](#getting-started) · [Roadmap](#roadmap) · [Report an issue](https://github.com/flixerdev/ProtonVault/issues)

</div>

---

## Stop rebuilding your launch options.

Found a configuration that finally works? Save it. Want to experiment with another graphics backend? Keep your working configuration and create another preset.

ProtonVault keeps your per-game Steam launch options and compatibility tool settings together, so you can copy the exact launch options and restore the compatibility tool without remembering every environment variable.

## Features

| | |
| :--- | :--- |
| **Game library** | Automatically discover installed Steam games and browse them in a searchable native sidebar. |
| **Multiple presets** | Capture, name, edit and restore separate configurations for each game. |
| **NotProton integration** | Install the bundled compatibility marker with one click inside the app. |
| **Portable configurations** | Import and export JSON presets, including complete launch options. |
| **Native macOS** | SwiftUI interface, local Steam artwork where available, light and dark appearance. |
| **Local by default** | No account registration or online service required for local preset management. |

### One game. Different configurations.

For example, you could save these separate launch options for the same game:

| Preset | Example launch options |
| :--- | :--- |
| DXMT | `CX_GRAPHICS_BACKEND=dxmt %command%` |
| D3DMetal | `CX_GRAPHICS_BACKEND=d3dmetal %command%` |
| Experimental | Your own custom arguments and environment variables |

These are illustrative configurations, not tested performance recommendations.

## Getting started

> [!NOTE]
> ProtonVault is currently a developer preview. Downloaded builds are ad-hoc signed, not notarized, and may trigger Gatekeeper warnings.

1. Download **ProtonVault-macOS** from a successful [native build](https://github.com/flixerdev/ProtonVault/actions/workflows/native.yml). GitHub may require you to sign in to download artifacts.
2. Extract `ProtonVault.app` and move it to Applications.
3. Open ProtonVault, select **Plugin → Install Plugin**, and restart Steam.
4. Select a game, click **Capture Current**, and save your preset.
5. To restore a compatibility tool, completely quit Steam and click **Apply Tool**. Reopen Steam, use **Copy Launch Options**, and paste manually into Properties → General → Launch Options. Check NotProton for any required prefix rebuild.

No Python, browser server or Terminal is required to use the packaged native app.

## What gets saved?

| Field | Details |
| :--- | :--- |
| Launch options | Complete, unchanged string, including custom arguments and future NotProton options. |
| Compatibility tool | Existing per-game Steam tool mapping, when available. |
| Custom executable | Optional filename metadata; executable binaries are not included or restored. |
| Preset metadata | Name, game, Steam AppID and creation date. |

ProtonVault preserves launch options verbatim rather than hard-coding every possible NotProton setting. It does not inject a HUD, change rendering itself or add a resolution setting.

## Community Presets

![Coming soon](https://img.shields.io/badge/Coming%20Soon-Community%20Presets-0A84FF?style=flat-square)

A planned space to discover and share configurations from other Mac gamers, compare setups and find a starting point for your own hardware.

**Required:** game and configuration. **Optional:** macOS version, M-series chip, unified memory, reported FPS and test conditions, CrossOver and NotProton versions.

Online sharing is not implemented yet. Nothing is collected or published automatically.

## Roadmap

| Feature | Status |
| :--- | :--- |
| Native preset manager | Implemented · preview |
| One-click plugin installation | Implemented · preview |
| Import and export | Implemented · preview |
| Native branding and adaptive appearance | Implemented · visual verification pending |
| Community Presets | Planned |
| Live switching while Steam is open | Under consideration |
| Notarized public distribution | Planned |

## Safety and compatibility

> [!IMPORTANT]
> Quit Steam completely before applying compatibility tools. ProtonVault never automatically writes custom launch options or rebuilds prefixes. Review imported launch options before manually pasting them: they may contain executable commands, private paths or credentials.

ProtonVault backs up modified Steam configuration files and refuses to invent missing compatibility tool mappings. Capture, save, import and export do not modify Steam settings. The NotProton plugin is a marker, not a live preset switcher or a dedicated Steam Properties tab.

<details>
<summary><b>Local storage and configuration paths</b></summary>

- Native presets: `~/Library/Application Support/ProtonVault/native-presets.json`
- Legacy presets: `~/Library/Application Support/ProtonVault/presets/`
- Steam launch options: selected user's `userdata/<user>/config/localconfig.vdf`
- Compatibility mappings: `Steam/config/config.vdf`

Native and legacy presets currently use separate storage with no automatic migration. The separate executable filename field is path-free, but raw launch options can still contain absolute paths.

</details>

## Development

Build locally using the macOS Swift/Xcode toolchain:

```bash
git clone https://github.com/flixerdev/ProtonVault.git
cd ProtonVault
bash native/build-app.sh
open native/dist/ProtonVault.app
```

The build produces a native app and distribution ZIP in `native/dist/`. The macOS icon is generated from the [P brand mark](native/branding/protonvault-mark.svg).

<details>
<summary><b>Legacy Python manager and tests</b></summary>

The original browser and CLI manager remains available for development. It requires Python 3.10+.

```bash
python3 -m unittest discover -s tests -v
python3 -m protonvault
```

Open `http://127.0.0.1:8765` while the local server is running. The legacy test suite covers VDF parsing, preset storage and backup behavior; it does not verify the SwiftUI interface.

Manual plugin installation: `sh ./install-plugin.sh`.

</details>

See [Architecture](docs/ARCHITECTURE.md) and [Brand guidelines](native/branding/README.md) for additional technical details.

---

<div align="center">

**ProtonVault** · [MIT License](LICENSE)

Independent project. Not affiliated with Valve, NotProton or CodeWeavers.

</div>
