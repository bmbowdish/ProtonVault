# ProtonVault brand

The mark is the stylized **P** selected from the bottom-left of the approved December 2026 concept board. The clean vector reconstruction is kept in `protonvault-mark.svg` and reused in the macOS icon generator.

| Role | Color |
| --- | --- |
| Primary | `#0A84FF` |
| Accent | `#3DA3FF` |
| Dark background | `#0B0D12` |
| Dark surface | `#151821` |
| Dark elevated | `#1F2632` |
| Light background | macOS window background (system) |
| Light elevated | macOS control background (system) |
| Success | macOS semantic green |
| Text | macOS primary/secondary dynamic colors |

Use **system SF fonts** and SF Symbols for controls. Never draw imitation macOS window chrome. AppKit supplies titlebar, traffic lights, menu behavior, focus and accessibility. The accent is visual identity, not a reason to color every control.

## Icon

`native/build-app.sh` generates `ProtonVault.icns` with 1×/2× macOS sizes from the existing `protonvault-mark.svg` source using `SVGIconRenderer.swift`, `sips`, and `iconutil`; it embeds the generated `ProtonVault.icns` using `CFBundleIconFile`, and bundles `ProtonVault-Brand.png` for in-app branding. The P mark is not redrawn separately for the application. The P is optically centered, inset within a rounded square, and retains legibility at 16 points.

Design source: the concept board produced in this project. The vector mark is manually reconstructed and not guaranteed to be an exact pixel match to the concept art.
