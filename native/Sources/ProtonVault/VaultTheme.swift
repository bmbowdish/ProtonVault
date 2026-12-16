import SwiftUI
import AppKit

enum VaultTheme {
    private static func adaptive(_ dark: UInt32, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
                return NSColor(srgbRed: CGFloat((dark >> 16) & 255) / 255,
                               green: CGFloat((dark >> 8) & 255) / 255,
                               blue: CGFloat(dark & 255) / 255, alpha: 1)
            }
            return light
        })
    }
    static let canvas = adaptive(0x101C2D, light: .windowBackgroundColor)
    static let canvasTop = adaptive(0x182940, light: .windowBackgroundColor)
    static let sidebar = adaptive(0x0C1626, light: .controlBackgroundColor)
    static let sidebarTop = adaptive(0x122139, light: .controlBackgroundColor)
    static let surface = adaptive(0x17263B, light: .controlBackgroundColor)
    static let raised = adaptive(0x20324A, light: .controlBackgroundColor)
    static let stroke = adaptive(0x2A3D57, light: NSColor.labelColor.withAlphaComponent(0.10))
    static var workspaceBackground: LinearGradient {
        LinearGradient(colors: [canvasTop, canvas], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var sidebarBackground: LinearGradient {
        LinearGradient(colors: [sidebarTop, sidebar], startPoint: .top, endPoint: .bottom)
    }
}
