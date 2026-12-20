<div align="center">

<img src="docs/images/app-icon.png" width="128" alt="ProtonVault app icon">

# ProtonVault

**Save and reuse your NotProton game settings on macOS.**

A native macOS configuration manager for Steam and [NotProton](https://github.com/NotProtonNot/NotProton).

[![macOS](https://img.shields.io/badge/macOS-13%2B-111827?style=flat-square&logo=apple&logoColor=white)](#getting-started)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-0A84FF?style=flat-square&logo=swift&logoColor=white)](#features)
[![Release](https://img.shields.io/badge/Release-1.0.0-0A84FF?style=flat-square)](#roadmap)
[![License](https://img.shields.io/badge/License-GPL--3.0-64748B?style=flat-square)](LICENSE)

[Download](https://github.com/flixerdev/ProtonVault/releases/tag/v1.0.0) · [Getting started](#getting-started) · [Roadmap](#roadmap) · [Report an issue](https://github.com/flixerdev/ProtonVault/issues)

</div>

---

> [!NOTE]
> **Holiday break — December 19, 2026**
>
> I’m taking a few days off for the holidays. Development will resume after this short break. The project is not abandoned, and issues and pull requests remain welcome, although responses may be slower than usual.
>
> After the break, the next planned milestone is a beta release introducing Community Presets, allowing users to discover and share game configurations and help shape the feature through early feedback.
>
> Thank you for your support, and happy holidays!

## About this fork

> [!IMPORTANT]
> This is an unofficial personal fork of [flixerdev/ProtonVault](https://github.com/flixerdev/ProtonVault), not an official release. Official builds come from the original repository. Everything below is specific to this fork's `local-tweaks` branch; the rest of this README is the upstream text and still describes upstream behaviour.

### What this fork changes

| Change | What it does |
| :--- | :--- |
| **Capture falls back to saved files** | Upstream only reads live settings through Steam's debugging port while Steam is open, so **Capture Current** stays greyed out if Steam was started normally. Here the app reads Steam's files on disk instead, and the Configuration tab says so. Those values can lag behind changes made since Steam started. |
| **Enable / Disable Marker** | A button in the game header, left of **Open in Steam**, that switches NotProton's per-game "Enable ProtonVault marker" setting. It adds or removes the `NOTPROTON_PROTONVAULT=1` token in that game's Steam launch options and nothing else. Steam must be closed, and `localconfig.vdf` is backed up first. |
| **Marker checklist** | **Integration → Steam → ProtonVault markers**, a drop-down that is collapsed until you click it. Lists every installed game that is not hidden, with its icon and a checkbox; games with the marker on are ticked and highlighted. Ticking a box makes the same single-token change as the header button. The list is read-only while Steam is open, and each change backs up `localconfig.vdf`. |
| **Apply Preset** | The main button on a preset now applies the whole preset: its compatibility tool and its launch options, in one step, with Steam closed. A confirmation shows exactly what will be written and both files are backed up. The game's marker setting is kept as it is. **Apply Tool Only**, the upstream behaviour, is in the preset's menu. |
| **Launch-options check** | The Apply Preset confirmation flags launch options that go beyond `KEY=value … %command% args`: shell characters, a program run before the game, or variables that load code from a file. It is a plain rule check that warns; it does not block, and a clean result is not a guarantee. |
| **Cycle Steam** | **Integration → Steam**. Quits Steam if it is running, starts it, waits about ten seconds, and quits it again, so changes that need a Steam restart are picked up. It never force-quits. |
| **Launch Steam with live settings** | **Integration → Steam**, off by default. When on, **Launch Game** and **Open in Steam** make sure Steam is running with `-cef-enable-debugging` first, restarting Steam if it is not, so live capture works while Steam is open. |
| **Hide game** | Right-click a game to hide it from the sidebar, recent games and Quick Search. Presets are kept. Unhide from **Overview → Settings → Hidden games**. |
| **Fewer "Unknown" tiles** | **Backend** shows **Automatic** when nothing chooses one (the launcher's own fallback), and **Reduced x87 precision** shows **Not applicable** under Rosetta. |

### Where this fork departs from upstream's safety rules

Two changes deliberately cross lines the upstream project draws. Read these before using the fork:

- **It writes launch options.** Upstream never writes launch options. Here **Apply Preset** writes a preset's full launch-options string into Steam, and the marker button and checklist write one token. Launch options can run commands, so read the confirmation before applying a preset you did not make.
- **It can open Steam's debugging port.** Upstream never enables debugging or changes Steam's launch flags. With **Launch Steam with live settings** on, any program on your Mac can control the Steam client through `127.0.0.1:8080` for as long as that Steam session runs. Leave it off unless you want live capture.

The saved-files fallback also relaxes upstream's rule of only showing verified live data.

### Which of these belong upstream

| Change | Fit for upstream | Proposed PR | Reasoning |
| :--- | :--- | :--- | :--- |
| Hide game | Yes | [#1](https://github.com/flixerdev/ProtonVault/pull/1) | Library management only; touches nothing in Steam. |
| Fewer "Unknown" tiles | Yes | [#1](https://github.com/flixerdev/ProtonVault/pull/1) | Corrects misleading output. |
| Capture falls back to saved files | Maybe | N/A | Fixes a real dead end, but trades away the guarantee that shown values are live. |
| Launch Steam with live settings | Maybe | N/A | Removes the biggest setup hurdle and is opt-in, but upstream's diagnostics note says the app does not change Steam launch flags. |
| Enable / Disable Marker | No, as built | N/A | Contradicts the "protected launch options" promise. |
| Marker checklist | No, as built | N/A | Same write as the marker button, applied to many games. |
| Apply Preset | No, as built | N/A | Writes full launch options, the thing upstream protects most. |
| Launch-options check | Maybe | N/A | Only matters once launch options are written, but could also warn on import upstream. |
| Cycle Steam | No | N/A | A workaround for one workflow. |

Status:

- **Proposed upstream:** Hide game and the "Unknown" fix, in [flixerdev/ProtonVault#1](https://github.com/flixerdev/ProtonVault/pull/1) (branch [`hide-games-and-summary-labels`](https://github.com/bmbowdish/ProtonVault/tree/hide-games-and-summary-labels)).
- **Better raised as an issue first:** the greyed-out **Capture Current** experience on a fresh install, with the saved-files fallback and the opt-in launch setting as possible fixes. Those are decisions about upstream's safety model, so they are not in the pull request.
- **Staying in this fork:** Apply Preset with its launch-options check, the marker button, the marker checklist and Cycle Steam.

### Building this fork

```bash
git clone https://github.com/bmbowdish/ProtonVault.git
cd ProtonVault
bash native/build-app.sh
open native/dist/ProtonVault.app
```

### How it was tested

Tested on one Apple Silicon Mac mini, macOS 27.4, NotProton CrossOver 41428.

- 72 native tests pass, with the same 5 opt-in tests skipped as upstream.
- Run in the app: the live-settings launch with **Open in Steam** and with **Launch Game** (The Witcher 3), **Open in Steam** with the setting off, Cycle Steam, hiding games, both summary tiles, the marker checklist (one game unticked and re-ticked with Steam closed), and Apply Preset (two test presets applied in turn on one game). Both write tests left Steam's files byte-identical afterwards.
- Not exercised end to end: Apply Preset with a compatibility-tool change (the tool write is upstream's own code), the header marker button (it shares its write path with the checklist), the unhide menu, and a Steam quit that is blocked by a running game or dialog.

## Why ProtonVault?

I made ProtonVault because I kept changing NotProton settings while testing games and wanted an easy way to save a working setup before trying something else.

You can keep separate presets for DXMT, D3DMetal, FEX or Rosetta, save the full launch-options string and come back to it later. The app does not change how games render.

## A closer look

### Your library

Browse installed Steam games, reopen recently viewed titles and see how many configurations you have saved.

<p align="center">
  <img src="docs/images/library.jpg" width="100%" alt="ProtonVault library dashboard with recently opened games and preset counts">
</p>

### Per-game presets

Save working configurations, see the emulator and graphics backend at a glance, and copy launch options without changing Steam automatically.

<p align="center">
  <img src="docs/images/presets.jpg" width="100%" alt="Red Dead Redemption 2 preset showing CrossArch, D3DMetal, MetalFX and MSync settings">
</p>

### Quick Search

Press **⌘K** to find games, presets and actions without navigating through the sidebar.

<p align="center">
  <img src="docs/images/quick-search.jpg" width="100%" alt="ProtonVault Quick Search command palette">
</p>



## Features

| | |
| :--- | :--- |
| **Game library** | Automatically discover installed Steam games and browse them in a searchable native sidebar. |
| **Multiple presets** | Capture, name, edit and restore separate configurations for each game. |
| **NotProton integration** | Install the bundled compatibility marker with one click inside the app. |
| **Portable configurations** | Import and export JSON presets, including complete launch options. |
| **Native macOS** | SwiftUI interface, midnight-blue dark theme, light appearance and local Steam artwork where available. |
| **Quick Search** | Find games, presets and actions with ⌘K. |
| **Preset editor** | Visual controls for recognized launch options, with raw editing available for advanced configurations. |
| **Game information** | Steam store details and review summaries when available. |
| **Live configuration capture** | Read current Steam settings through the existing local debugging interface when available; verify game and account identity. |
| **Protected launch options** | Copy full launch strings manually; automatic restores never overwrite them. |
| **Compatibility tool restore** | Restore an existing tool mapping with Steam closed, preview checks, backups and readback verification. |
| **Prefix safety** | Read NotProton rebuild status when available; never rebuild or delete a prefix automatically. |
| **Account selection** | Recognizable Steam display/login names with internal numeric identity. |
| **Game notes** | Keep personal notes for each game on your Mac, separate from exported presets. |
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
> ProtonVault is built for Apple Silicon Macs. Downloaded builds are ad-hoc signed, not notarized, and may trigger Gatekeeper warnings.

1. Download the ARM64 DMG from [Releases](https://github.com/flixerdev/ProtonVault/releases/tag/v1.0.0).
2. Open the DMG and drag ProtonVault into Applications.
3. Open ProtonVault, select **Integration → Install Plugin**, and restart Steam.
4. Select a game, click **Capture Current**, and save your preset.
5. To restore a compatibility tool, completely quit Steam and click **Apply Tool**. Reopen Steam, use **Copy Launch Options**, and paste manually into Properties → General → Launch Options. Check NotProton for any required prefix rebuild.

No Python, browser server or Terminal is required to use the packaged native app.

## Share presets with friends

Found a setup that works well? Export your preset as a JSON file and send it to a friend. They can import it into ProtonVault for the same game and reuse your launch options and compatibility-tool settings without configuring everything from scratch.

Both players need the relevant game and compatible tools installed. Review the JSON before sharing, since launch options can contain personal paths or credentials.

## What gets saved?

| Field | Details |
| :--- | :--- |
| Launch options | Complete, unchanged string, including custom arguments and future NotProton options. |
| Compatibility tool | Existing per-game Steam tool mapping, when available. |
| Custom executable | Optional filename metadata; executable binaries are not included or restored. |
| Preset metadata | Name, game, Steam AppID and unique preset ID. |

ProtonVault preserves launch options verbatim rather than hard-coding every possible NotProton setting. It does not inject a HUD, change rendering itself or add a resolution setting.

## Testing

- Tested on Apple Silicon M4, macOS 27.2 and NotProton CrossOver 41428.
- 57 native regression tests and 10 legacy Python tests passed in the previous release. One opt-in test that writes to the real Steam configuration was skipped. The earlier alpha verified both runner-switch directions on this installation.
- Real RDR2 FEX → Rosetta → FEX configuration round trip passed; original Steam configuration and launch-options file verified byte-for-byte.
- Live RDR2 launch-options capture and JSON round trip passed.

**Known limitations:** prefix-status requests may time out; live capture requires Steam's existing loopback debugging interface. Tool changes are offline only. A dedicated Steam sidebar, automatic prefix rebuilding, gameplay verification after switching, community sharing and notarization are not included. Other macOS versions and chips have not been independently tested. The macOS 13+ deployment target is not a guarantee of compatibility with every release.

## Community Presets

![In development](https://img.shields.io/badge/In%20Development-Community%20Presets-0A84FF?style=flat-square)

A planned space to discover and share configurations from other Mac gamers, compare setups and find a starting point for your own hardware.

**Required:** game and configuration. **Optional:** macOS version, M-series chip, unified memory, reported FPS and test conditions, CrossOver and NotProton versions.

Community sharing is currently in development and is not included in the stable public release. Nothing is published automatically.

### A little early Christmas gift from Flixer 🎄

Before I take a few days off, here's a little sneak peek at what I've been working on for the upcoming Community Presets beta. You'll be able to browse community configurations, filter by Apple Silicon chip and graphics backend, and explore reported performance, settings and helpful fixes or mods in one place.

<p align="center">
  <img src="docs/images/community-preview.jpg" width="100%" alt="Early Community Presets browsing interface">
</p>

<p align="center">
  <img src="docs/images/community-preset-detail.jpg" width="100%" alt="Early community preset detail view with hardware, graphics, resolution, reported FPS and mod resources">
</p>

*These screenshots show an early development preview using a local demo preset. The interface and functionality may change before the beta, and the displayed FPS is not a verified benchmark.*

Happy holidays, and thank you for supporting ProtonVault! — Flixer

## Roadmap

| Feature | Status |
| :--- | :--- |
| Native preset manager | Implemented |
| One-click plugin installation | Implemented |
| Import and export | Implemented |
| Native branding and adaptive appearance | Implemented |
| Visual preset editor and Quick Search | Implemented |
| Favorites and preset comparison | Planned |
| Community Presets | In development — beta planned |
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

The build produces a native app and distribution ZIP in `native/dist/`. Run `bash native/build-dmg.sh` to create the drag-and-drop DMG. The macOS icon is generated from the [P brand mark](native/branding/protonvault-mark.svg).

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

## License

ProtonVault is licensed under [GNU GPL-3.0-only](LICENSE). Contributions are welcome through issues and pull requests. You may use, study, modify and redistribute the code under the GPL, including its source-disclosure and copyright-notice requirements.

Official releases are published by flixerdev in this repository. Independent forks must not imply that they are official releases.

Versions previously released under MIT retain their original license permissions.

Copyright (c) 2026 flixerdev.

<div align="center">

Independent project. Not affiliated with Valve, NotProton or CodeWeavers.

</div>
