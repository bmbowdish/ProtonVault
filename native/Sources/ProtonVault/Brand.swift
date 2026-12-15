import SwiftUI
import AppKit

/// Displays the bundled ProtonVault mark rather than asking Launch Services for an
/// app icon (which can return a blank placeholder for freshly built, ad-hoc apps).
struct ProtonVaultBrandIcon: View {
    let size: CGFloat

    var body: some View {
        Group {
            if let url = Bundle.main.url(forResource: "ProtonVault-Brand", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "square.stack.3d.up.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.blue)
                    .padding(size * 0.18)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("ProtonVault")
    }
}
