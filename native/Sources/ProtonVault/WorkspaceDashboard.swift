import SwiftUI
import AppKit

struct DashboardGameCard: View {
    let game: Game
    let count: Int
    let open: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                        AsyncSteamArt(appid: game.id, kind: .hero) {
                            ZStack {
                                Color.accentColor.opacity(0.18)
                                GameArt(game: game, size: 44)
                            }
                        }
                        LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                }.aspectRatio(2.15, contentMode: .fit).clipped()
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(game.name).font(.callout.weight(.semibold)).lineLimit(2).frame(height: 34, alignment: .topLeading)
                        Text(count == 1 ? "1 saved preset" : "\(count) saved presets")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }.padding(12)
            }.frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .background(VaultTheme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(hovered ? Color.accentColor.opacity(0.95) : VaultTheme.stroke))
            .contentShape(RoundedRectangle(cornerRadius: 16))

        }.buttonStyle(.plain)
            .onHover { hovered = $0 }
            .help("Open " + game.name)
    }
}

struct WorkspaceCommand: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let keywords: String
    let perform: () -> Void
    var searchable: String { title + " " + subtitle + " " + keywords }
    static func search(_ commands: [WorkspaceCommand], query: String) -> [WorkspaceCommand] {
        let terms = query.split(whereSeparator: \.isWhitespace)
        return commands.filter { command in
            terms.allSatisfy { command.searchable.range(of: String($0), options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }
}

struct WorkspacePalette: View {
    let commands: [WorkspaceCommand]
    let cancel: () -> Void
    let execute: (WorkspaceCommand) -> Void
    @State private var query = ""
    @State private var index = 0
    @State private var eventMonitor: Any?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var results: [WorkspaceCommand] {
        WorkspaceCommand.search(commands, query: query)
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
                TextField("Search games, presets and actions…", text: $query)
                    .textFieldStyle(.plain).font(.title3).focused($focused)
                    .onSubmit { runSelected() }
                Button(action: cancel) { Text("esc").font(.caption.monospaced()).padding(6).background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5)) }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }.padding(20)
            Divider()
            if results.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(.secondary)
                    Text("No matching commands").font(.headline)

                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            Text(query.isEmpty ? "QUICK ACCESS" : "RESULTS · \(results.count)")
                                .font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 12).padding(.vertical, 6)
                            ForEach(Array(results.enumerated()), id: \.element.id) { i, command in
                                Button { execute(command) } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: command.icon).font(.system(size: 16)).foregroundStyle(Color.accentColor)
                                            .frame(width: 32, height: 32)
                                            .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(command.title).font(.callout.weight(.semibold)).lineLimit(1)
                                            Text(command.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                        Spacer()
                                        if i == index { Image(systemName: "return").font(.caption).foregroundStyle(.secondary) }
                                    }.padding(9).background(i == index ? Color.accentColor.opacity(0.13) : Color.clear, in: RoundedRectangle(cornerRadius: 9))
                                        .contentShape(Rectangle())
                                }.buttonStyle(.plain).id(command.id)
                                    .onHover { if $0 { index = i } }
                            }
                        }.padding(10)
                    }
                    .onChange(of: index) { _ in
                        guard results.indices.contains(index) else { return }
                        reader.scrollTo(results[index].id)
                    }
                }
            }
            Divider()
            HStack(spacing: 15) {
                Label("Navigate", systemImage: "arrow.up.arrow.down")
                Label("Open", systemImage: "return")
                Spacer()
                Text("Esc to close")
            }.font(.caption).foregroundStyle(.secondary).padding(14)
        }.frame(width: 600, height: 440)
            .onAppear {
                focused = true
                eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard event.window?.isSheet == true, event.window?.isKeyWindow == true,
                          event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty else { return event }
                    if event.keyCode == 125 || event.keyCode == 126 {
                        move(event.keyCode == 125 ? 1 : -1)
                        return nil
                    }
                    return event
                }
            }
            .onDisappear {
                if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
                eventMonitor = nil
            }
            .onChange(of: query) { _ in index = 0 }
            .onMoveCommand { direction in
                if direction == .down { move(1) }
                if direction == .up { move(-1) }
            }
    }
    private func move(_ delta: Int) {
        guard !results.isEmpty else { return }
        index = max(0, min(index + delta, results.count - 1))
    }
    private func runSelected() {
        guard results.indices.contains(index) else { return }
        execute(results[index])
    }
}
