import SwiftUI
import AppKit

/// An empty draggable region for a full-size content window. Native window
/// buttons remain managed by AppKit and are never replaced with custom icons.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { DragView() }
    func updateNSView(_ nsView: NSView, context: Context) {}
    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            if event.clickCount == 2 {
                let action = UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")
                if action == "Minimize" { window.miniaturize(nil) }
                else if action != "None" { window.zoom(nil) }
            } else {
                window.performDrag(with: event)
            }
        }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
}
