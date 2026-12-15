# Native UI and packaging QA

## Design direction

The approved direction is the **first light macOS concept**, not a custom-rendered Steam clone. It uses native SwiftUI `NavigationSplitView`, AppKit window chrome, SF typography, SF Symbols, macOS appearance, and restrained ProtonVault blue. The user can choose **System**, **Light**, or **Dark** in Home.

The **P logo** is reconstructed from the lower-left mark of the approved design board. Its vector source is `native/branding/protonvault-mark.svg`. The app bundle icon is generated using the same two-path geometry and a navy rounded-square tile.

## Layout contract (points, not physical pixels)

| Element | Implementation |
|---|---|
| Initial window | 1130 × 735 pt |
| Minimum window | 910 × 600 pt |
| Sidebar width | 247–325 pt; preferred 279 pt |
| Main viewport | Scrollable; adapts at narrower widths |
| Detail outer inset | 25–26 pt |
| Primary header art | 77 × 77 pt |
| Sidebar artwork | 28 × 28 pt |
| Preset icon | 52 × 52 pt |
| Card inset | 14 pt |
| Card corner radius | 11–12 pt |
| Sidebar navigation spacing | 9–11 pt icon-to-label gap |
| Main heading | 25–29 pt, semantically grouped |
| Monospaced launch options | System caption with selectable and copyable text |
| Narrow action layout | `ViewThatFits` switches from horizontal to stacked layout |

These are **SwiftUI points**; macOS maps them to backing pixels for Retina or external monitors. A two-column layout at 910 pt still leaves approximately 663 pt for the content pane before system dividers and padding. When content height exceeds the window height, the detail scrolls rather than clipping.

## Icon output

The image generator produces a 1024 × 1024 PNG master. `sips` and `iconutil` create the standard icon pairs:

- 16 pt: 16 px and 32 px
- 32 pt: 32 px and 64 px
- 128 pt: 128 px and 256 px
- 256 pt: 256 px and 512 px
- 512 pt: 512 px and 1024 px

The ten PNGs become `Contents/Resources/ProtonVault.icns`. `CFBundleIconFile` references the icon; CI checks the resource and signing integrity. The symbol is intentionally high contrast at 16 pt. It is an approximation of the concept art mark, not a crop of the overall design board.

## Manual acceptance checks before public release

- [ ] Compile full app on supported macOS with release configuration.
- [ ] Inspect window at 910 × 600, 1130 × 735, and 1440 × 900 points.
- [ ] Check System, Light, and Dark appearances.
- [ ] Verify keyboard focus, navigation, VoiceOver labels, and enlarged text.
- [ ] Verify empty state, long game names, 20+ presets, and lengthy launch options.
- [ ] Inspect title bar/sidebar alignment and native button hit targets on real macOS.
- [ ] Verify 16/32/128/512-point icons in Finder, Dock, and Cmd-Tab.
- [ ] Verify icon appearance on Retina and non-Retina screens.
- [ ] Verify bundled NotProton marker installation and Steam restart.
- [ ] Verify capture/import/export, backup restore, and rejection while Steam runs.
- [ ] Test malformed JSON and private-path launch options before online sharing.
- [ ] Sign with Developer ID and notarize for distribution (currently ad-hoc signed).

**Status:** source redesign and packaging checks have been committed; full macOS build and in-app visual tests remain unverified until a runner or local Mac executes them. Do not equate the earlier concept image with a screenshot of the running app.
