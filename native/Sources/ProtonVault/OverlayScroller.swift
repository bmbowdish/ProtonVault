import AppKit
import SwiftUI

/// Configure the native scroller after SwiftUI has finished constructing its
/// hosting hierarchy. No observers, wheel forwarding or custom drawing.
struct OverlayScroller: NSViewRepresentable {
    func makeNSView(context: Context) -> ScrollAttachment { ScrollAttachment() }
    func updateNSView(_ view: ScrollAttachment, context: Context) { view.scheduleAttachment() }
    static func dismantleNSView(_ view: ScrollAttachment, coordinator: ()) { view.stop() }
}

final class ScrollAttachment: NSView {
    private var generation = 0
    private var pending = false
    private var stopped = false
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        generation += 1
        pending = false
        if window != nil { scheduleAttachment() }
    }
    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        scheduleAttachment()
    }
    func scheduleAttachment() {
        guard !stopped, !pending, window != nil else { return }
        pending = true
        let token = generation
        // SwiftUI can reset the style while laying out the first frame.
        // Retry only during mounting, not while scrolling.
        for delay in [0.0, 0.05, 0.2, 0.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, !self.stopped, self.generation == token else { return }
                if let target = self.enclosingScrollView {
                    if target.scrollerStyle != .overlay { target.scrollerStyle = .overlay }
                    if !target.autohidesScrollers { target.autohidesScrollers = true }
                    if !target.hasVerticalScroller { target.hasVerticalScroller = true }
                }
                if delay == 0.5 { self.pending = false }
            }
        }
    }
    func stop() { stopped = true; generation += 1; pending = false }
}
extension View {
    func floatingScrollbar() -> some View {
        background(OverlayScroller().frame(width: 1, height: 1).allowsHitTesting(false))
    }
}
