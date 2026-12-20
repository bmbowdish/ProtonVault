import SwiftUI

/// A checklist of installed games for switching NotProton's ProtonVault marker on several at once.
///
/// The marker lives in each game's Steam launch options. Steam keeps those in memory while it
/// runs and writes them back on exit, so the list shows what is saved on disk and can only be
/// changed while Steam is closed.
struct MarkerChecklist: View {
    let games: [Game]
    let account: String
    /// Reports a failed change to the user.
    let onFailure: (String) -> Void
    /// Called after a marker was written, so the owner can refresh anything showing launch options.
    let onChange: () -> Void

    /// Whether the list of games is showing. Collapsed, only the heading and count remain.
    @AppStorage("ProtonVault.markerChecklistExpanded") private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var launchOptions: [String: String] = [:]
    @State private var loadError: String?
    @State private var steamRunning = Vault.steamRunning
    /// Modification date of the settings file when it was last read, to skip needless re-reads.
    @State private var loadedVersion: Date?

    private static let refreshInterval: UInt64 = 2_000_000_000

    private var enabledCount: Int { games.filter(isEnabled).count }
    private func isEnabled(_ game: Game) -> Bool { Vault.markerEnabled(launchOptions[game.id] ?? "") }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if !expanded {
                EmptyView()
            } else if account.isEmpty {
                Text("Select a Steam account in Overview to see its markers.").foregroundStyle(.secondary)
            } else if let loadError {
                Label(loadError, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            } else if games.isEmpty {
                Text("No installed games found.").foregroundStyle(.secondary)
            } else {
                VStack(spacing: 4) { ForEach(games) { row($0) } }
            }
        }
        .task(id: account) {
            loadedVersion = nil
            while !Task.isCancelled {
                refresh()
                try? await Task.sleep(nanoseconds: Self.refreshInterval)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack {
                    Text("ProtonVault markers").font(.headline)
                    Spacer()
                    if !account.isEmpty && loadError == nil && !games.isEmpty {
                        Text("\(enabledCount) of \(games.count) enabled").font(.caption).foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(expanded ? "Hide the list of games" : "Show the list of games")
            .accessibilityLabel("ProtonVault markers")
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            Text("Tick a game to turn on NotProton's ProtonVault marker for it.").foregroundStyle(.secondary)
            if expanded && steamRunning {
                Label("Quit Steam completely to change markers. This shows what Steam last saved.", systemImage: "lock")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
    }

    private func row(_ game: Game) -> some View {
        let enabled = isEnabled(game)
        return Toggle(isOn: Binding(get: { enabled }, set: { setMarker($0, for: game) })) {
            HStack(spacing: 10) {
                GameArt(game: game, size: 28)
                Text(game.name).lineLimit(1)
            }.padding(.leading, 6)
        }
        .toggleStyle(.checkbox)
        .disabled(steamRunning)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(enabled ? AnyShapeStyle(.tint.opacity(0.14)) : AnyShapeStyle(.clear), in: RoundedRectangle(cornerRadius: 8))
    }

    /// Re-reads the saved launch options when the settings file has changed since the last read.
    private func refresh(force: Bool = false) {
        let running = Vault.steamRunning
        if steamRunning != running { steamRunning = running }
        guard !account.isEmpty else { return }
        let version = (try? Vault.local(account).resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        guard force || loadedVersion == nil || version != loadedVersion else { return }
        do {
            launchOptions = try Vault.launchOptions(user: account)
            loadError = nil
        } catch {
            launchOptions = [:]
            loadError = "Unable to read Steam's saved settings: " + error.localizedDescription
        }
        loadedVersion = version
    }

    private func setMarker(_ enabled: Bool, for game: Game) {
        do {
            try Vault.setMarker(enabled, game: game, user: account, expected: launchOptions[game.id] ?? "")
            onChange()
        } catch {
            onFailure(error.localizedDescription)
        }
        refresh(force: true)
    }
}
