import SwiftUI
import Combine

enum ToastKind: Equatable {
    case success, info, warning, error
    var duration: TimeInterval? { self == .success || self == .info ? 4 : nil }
    var color: Color {
        switch self {
        case .success: return .green
        case .info: return .accentColor
        case .warning: return .orange
        case .error: return .red
        }
    }
    var icon: String {
        switch self {
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "exclamationmark.circle.fill"
        }
    }
}
struct VaultToast: Identifiable, Equatable {
    let id = UUID()
    let kind: ToastKind
    let title: String
    let message: String
    let created: Date
    func remaining(at date: Date) -> Double {
        guard let duration = kind.duration else { return 1 }
        return max(0, min(1, 1 - date.timeIntervalSince(created) / duration))
    }
}
struct ToastQueue {
    private(set) var items: [VaultToast] = []
    mutating func add(_ kind: ToastKind, title: String, message: String, now: Date = Date()) {
        // Replace duplicates rather than filling the window with repeat warnings.
        items.removeAll { $0.kind == kind && $0.title == title && $0.message == message }
        items.append(VaultToast(kind:kind,title:title,message:message,created:now))
        // Bound visible notifications, preferentially discard transient ones.
        while items.count > 4 {
            items.remove(at: items.firstIndex { $0.kind.duration != nil } ?? 0)
        }
    }
    mutating func dismiss(_ id: UUID) { items.removeAll { $0.id == id } }
    mutating func expire(at date: Date) {
        items.removeAll { $0.kind.duration != nil && $0.remaining(at:date) <= 0 }
    }
}
struct VaultToastStack: View {
    let items: [VaultToast]
    let dismiss: (UUID) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        VStack(alignment:.trailing,spacing:9) {
            ForEach(items) { toast in
                VStack(alignment:.leading,spacing:10) {
                    HStack(alignment:.top,spacing:11) {
                        Image(systemName:toast.kind.icon)
                            .font(.system(size:20,weight:.semibold))
                            .foregroundStyle(toast.kind.color)
                            .frame(width:36,height:36)
                            .background(toast.kind.color.opacity(0.13),in:RoundedRectangle(cornerRadius:11))
                        VStack(alignment:.leading,spacing:4) {
                            Text(toast.title).font(.callout.bold())
                            Text(toast.message).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal:false,vertical:true)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                        Button { dismiss(toast.id) } label: {
                            Image(systemName:"xmark").font(.system(size:12,weight:.semibold))
                                .frame(width:25,height:25).contentShape(Rectangle())
                        }.buttonStyle(.plain).foregroundStyle(.secondary)
                            .accessibilityLabel("Dismiss "+toast.title)
                    }
                    if toast.kind.duration != nil {
                        ToastCountdown(toast: toast)
                            .accessibilityHidden(true)
                    }
                }.padding(13).frame(width:340)
                    .background(VaultTheme.raised,in:RoundedRectangle(cornerRadius:15))
                    .overlay(RoundedRectangle(cornerRadius:15).strokeBorder(toast.kind.color.opacity(0.43)))
                    .shadow(color:toast.kind.color.opacity(0.13),radius:9,y:3)
                    .shadow(color:.black.opacity(0.14),radius:8,y:4)
                    .transition(reduceMotion ? .identity : .move(edge:.trailing).combined(with:.opacity))
                    .accessibilityElement(children:.contain)
            }
        }.padding(18)
    }
}


// Animate a fixed-size layer transform rather than relayout of a progress bar.
// The compositor interpolates the scale continuously at the display cadence.
private struct ToastCountdown: View {
    let toast: VaultToast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var fraction: CGFloat = 1

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(toast.kind.color.opacity(0.15))
            Capsule().fill(toast.kind.color)
                .scaleEffect(x: fraction, y: 1, anchor: .leading)
        }
        .frame(height: 3)
        .clipped()
        .task(id: toast.id) {
            let start = CGFloat(toast.remaining(at: Date()))
            var initial = Transaction()
            initial.disablesAnimations = true
            withTransaction(initial) { fraction = start }
            guard !reduceMotion else { return }
            // Yield once so the starting state is committed before the animation.
            await Task.yield()
            guard !Task.isCancelled else { return }
            let remaining = max(0, (toast.kind.duration ?? 0) - Date().timeIntervalSince(toast.created))
            withAnimation(.linear(duration: remaining)) { fraction = 0 }
        }
    }
}
