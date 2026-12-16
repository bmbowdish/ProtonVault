import SwiftUI

struct VaultActionStyle: ButtonStyle {
    var primary = false
    var accent: Color = .accentColor
    var foreground: Color? = nil
    var neutralFill: Color = Color.primary.opacity(0.06)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.semibold))
            .padding(.horizontal, 15)
            .frame(minHeight: 40)
            .foregroundStyle(primary && enabled ? Color.white : (foreground ?? Color.primary))
            .background(primary && enabled ? accent : neutralFill, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.10)))
            .opacity(enabled ? (configuration.isPressed ? 0.75 : 1) : 0.42)
            .scaleEffect(configuration.isPressed && enabled && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.13), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

struct VaultTabBar: View {
    @Binding var selection: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let tabs = ["Presets","Configuration","Game Info","Notes"]
    private let icons = ["square.stack.3d.up","slider.horizontal.3","info.circle","note.text"]
    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 5
            let width = max(0, (proxy.size.width - gap * 3) / 4)
            let selected = tabs.firstIndex(of: selection) ?? 0
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.accentColor)
                    .frame(width: width, height: 44)
                    .offset(x: CGFloat(selected) * (width + gap))
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: selected)
                    .allowsHitTesting(false)
                HStack(spacing: gap) {
                    ForEach(tabs.indices, id: \.self) { i in
                        Button { selection = tabs[i] } label: {
                            Label(tabs[i], systemImage: icons[i])
                                .font(.callout.weight(.medium))
                                .foregroundStyle(selected == i ? Color.white : Color.primary)
                                .lineLimit(1)
                                .frame(width: width, height: 44)
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain)
                            .accessibilityAddTraits(selected == i ? .isSelected : [])
                    }
                }
            }
        }.frame(height: 44).padding(5)
            .background(VaultTheme.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.10)))
    }
}

struct TabContentFade: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    func body(content: Content) -> some View {
        content.opacity(reduceMotion || visible ? 1 : 0.82)
            .onAppear { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { visible = true } }
    }
}

/// Only the incoming page animates; the previous page is removed immediately.
struct QuickPageAppearance: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = false
    func body(content: Content) -> some View {
        content.opacity(reduceMotion || visible ? 1 : 0.94)
            .onAppear {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.10)) { visible = true }
            }
    }
}
