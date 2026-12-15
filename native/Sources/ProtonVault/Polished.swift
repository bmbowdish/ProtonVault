import SwiftUI
import Combine
import AppKit
import UniformTypeIdentifiers

private enum VaultStyle {
    static let blue = Color(red: 0.035, green: 0.51, blue: 1)
    static let surface = Color(nsColor: .controlBackgroundColor)
    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let stroke = Color.primary.opacity(0.10)
    static let corner: CGFloat = 12
}

struct PolishedVaultView: View {
    @AppStorage("ProtonVault.appearance") private var appearance = "system"
    @State private var games: [Game] = Vault.games()
    @State private var accounts: [String] = Vault.users()
    @State private var account: String = Vault.users().count == 1 ? Vault.users()[0] : ""
    @State private var presets: [Preset] = []
    @State private var selection: String? = "home"
    @State private var filter = ""
    @State private var tab = "Presets"
    @State private var noteDraft = ""
    @State private var editing: Preset?
    @State private var applying: Preset?
    @State private var deleting: Preset?
    @State private var showApply = false
    @State private var showDelete = false
    @State private var alertMessage = ""
    @State private var showAlert = false
    @State private var didLoad = false
    @State private var installed = FileManager.default.fileExists(atPath: Vault.plugin.path)
    @State private var live: Preset?
    @State private var pendingUpdate: Preset?
    @State private var showUpdate = false
    @State private var liveError: String?
    @State private var liveTask: Task<Void, Never>?
    @State private var liveLoading = false
    @State private var prefixStatus: LiveSteam.PrefixStatus?
    @State private var prefixStatusUnavailable = false
    @State private var prefixTask: Task<Void, Never>?
    @State private var prefixKey = ""
    @State private var prefixNextCheck = Date.distantPast
    @State private var prefixBusy = false
    @State private var applyBaseline: Preset?
    @State private var applyAccount = ""
    private let refreshTimer = Timer.publish(every: 5, on: .main, in: .common).autoconnect()

    private var library: [Game] {
        var indexed = Dictionary(uniqueKeysWithValues: games.filter { $0.id != "228980" }.map { ($0.id, $0) })
        for preset in presets where indexed[preset.appid] == nil && preset.appid != "228980" {
            indexed[preset.appid] = Game(id: preset.appid, name: preset.game_name)
        }
        return indexed.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    private var selectedGame: Game? { library.first { $0.id == selection } }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    ProtonVaultBrandIcon(size: 37)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ProtonVault").font(.headline.weight(.bold))
                        Text("Game configuration manager").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 17).padding(.top, 16).padding(.bottom, 10)
                List(selection: $selection) {
                    Section("Workspace") {
                        sidebarRow("Overview", "house.fill").tag("home")
                        sidebarRow("Integration", "puzzlepiece.extension").tag("plugin")
                        HStack(spacing: 9) {
                            Image(systemName: "globe").frame(width: 22).foregroundStyle(VaultStyle.blue)
                            Text("Community Presets").lineLimit(1)
                            Spacer(minLength: 2)
                            Text("Soon").font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(VaultStyle.blue)
                                .padding(.horizontal, 6).padding(.vertical, 3)
                                .background(VaultStyle.blue.opacity(0.11), in: Capsule())
                        }.padding(.vertical, 4).tag("community")
                    }
                    Section("Games (\(library.count))") {
                        ForEach(library.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) }) { game in
                            HStack(spacing: 11) {
                                GameArt(game: game, size: 28)
                                Text(game.name).lineLimit(1)
                            }.padding(.vertical, 4).help(game.name).tag(game.id)
                        }
                    }
                }
                .listStyle(.sidebar)
                .searchable(text: $filter, placement: .sidebar, prompt: "Search games")
                Divider()
                HStack(spacing: 10) {
                    Image(systemName: "internaldrive").font(.title3).foregroundStyle(.secondary).frame(width: 25)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Local library").font(.callout.weight(.medium))
                        Text("\(presets.count) saved presets · \(library.count) games")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                }.padding(14)
            }
            .navigationSplitViewColumnWidth(min: 247, ideal: 279, max: 325)
        } detail: {
            Group {
                if selection == "plugin" { pluginPage }
                else if selection == "community" { communityPage }
                else if let game = selectedGame { gamePage(game) }
                else { homePage }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(VaultStyle.canvas)
        }
        .tint(VaultStyle.blue)
        .preferredColorScheme(appearance == "light" ? .light : (appearance == "dark" ? .dark : nil))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button(action: refresh) { Label("Refresh", systemImage: "arrow.clockwise") }
                    .help("Refresh Steam library and account information")
            }
        }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            do { presets = try Vault.load() } catch { notify(error.localizedDescription) }
        }
        .onChange(of: selection) { _ in
            tab = "Presets"
            reloadLive()
            if let game = selectedGame { noteDraft = UserDefaults.standard.string(forKey: "ProtonVault.notes.\(game.id)") ?? "" }
        }
        .onChange(of: account) { _ in reloadLive() }
        .sheet(item: $editing) { preset in
            Editor(preset: preset) { changed in
                if presets.contains(where: { $0.id == changed.id }) {
                    pendingUpdate = changed
                    editing = nil
                    showUpdate = true
                } else {
                    persistPreset(changed)
                }
            } cancel: { editing = nil }
        }
        .onReceive(refreshTimer) { _ in
            if editing == nil && !showApply && selectedGame != nil && !liveLoading { reloadLive() }
        }
        .confirmationDialog("Replace saved preset?", isPresented: $showUpdate, titleVisibility: .visible) {
            Button("Save as new preset") {
                guard var copy = pendingUpdate else { return }
                copy.id = UUID()
                copy.name += " (copy)"
                persistPreset(copy)
                pendingUpdate = nil
            }
            Button("Replace existing preset", role: .destructive) {
                guard let changed = pendingUpdate else { return }
                persistPreset(changed)
                pendingUpdate = nil
            }
            Button("Cancel", role: .cancel) { pendingUpdate = nil }
        } message: {
            Text("Your original snapshot is protected. Replacing it requires confirmation.")
        }
        .alert("ProtonVault", isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        } message: { Text(alertMessage) }
        .confirmationDialog("Apply this preset?", isPresented: $showApply, titleVisibility: .visible) {
            Button("Apply compatibility tool") {
                guard let p = applying else { return }
                attempt {
                    guard let baseline = applyBaseline, account == applyAccount,
                          selectedGame?.id == p.appid else { throw VaultFailure(message: "Selection changed. Review the preset again.") }
                    try Vault.apply(p, user: account, expected: baseline)
                    reloadLive()
                    notify("Compatibility tool applied. Launch options were not changed. Reopen Steam, copy the saved launch options and paste them in Properties → General → Launch Options. Check NotProton for a required prefix rebuild.")
                }
            }
        } message: {
            Text(applyPreview)
        }
        .confirmationDialog("Delete this preset?", isPresented: $showDelete, titleVisibility: .visible) {
            Button("Delete preset", role: .destructive) {
                guard let p = deleting else { return }
                attempt {
                    let updated = presets.filter { $0.id != p.id }
                    try Vault.save(updated)
                    presets = updated
                }
            }
        } message: {
            Text("The saved preset will be deleted from ProtonVault. Steam's current settings will not change.")
        }
    }

    private func sidebarRow(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).frame(width: 22).foregroundStyle(VaultStyle.blue)
            Text(title)
        }.padding(.vertical, 5)
    }

    private func pageTitle(_ text: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text).font(.system(size: 29, weight: .bold, design: .default))
            Text(description).font(.body).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(VaultStyle.surface, in: RoundedRectangle(cornerRadius: VaultStyle.corner))
            .overlay(RoundedRectangle(cornerRadius: VaultStyle.corner).strokeBorder(VaultStyle.stroke))
    }

    private var homePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 16) {
                    ProtonVaultBrandIcon(size: 60)
                    pageTitle("Welcome to ProtonVault",
                              description: "Save and manage your Steam and NotProton configurations.")
                }
                HStack(spacing: 12) {
                    metric("Installed Games", value: "\(games.filter { $0.id != "228980" }.count)", symbol: "gamecontroller")
                    metric("Saved Presets", value: "\(presets.count)", symbol: "square.stack.3d.up")
                }
                panel {
                    HStack(spacing: 16) {
                        Image(systemName: "puzzlepiece.extension.fill")
                            .font(.system(size: 25)).foregroundStyle(VaultStyle.blue)
                            .frame(width: 43, height: 43)
                            .background(VaultStyle.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 5) {
                            Text("NotProton Plugin").font(.headline)
                            Text(installed ? "Installed · restart Steam after updating" : "Install the ProtonVault compatibility marker")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button(installed ? "Reinstall" : "Install Plugin") { installPlugin() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                panel {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Steam Account", systemImage: "person.crop.circle").font(.headline)
                        Picker("Account", selection: $account) {
                            Text("Choose an account").tag("")
                            ForEach(accounts, id: \.self) { Text(Vault.accountLabel($0)).tag($0) }
                        }.frame(maxWidth: 450, alignment: .leading)
                        Text("Only local Steam accounts are shown. Your presets stay on this Mac.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                panel {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Appearance", systemImage: "paintbrush").font(.headline)
                        Picker("Theme", selection: $appearance) {
                            Text("System").tag("system")
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                        }.pickerStyle(.segmented).frame(maxWidth: 350)
                        Text("Match the light concept or follow your macOS appearance.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                panel {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Getting started").font(.headline)
                        Label("Choose a game in the sidebar.", systemImage: "1.circle")
                        Label("Capture its current launch options and compatibility tool.", systemImage: "2.circle")
                        Label("Copy launch options manually; quit Steam before applying a tool.", systemImage: "3.circle")
                    }.font(.callout)
                }
            }.frame(maxWidth: 850, alignment: .leading).padding(26)
        }
    }

    private func metric(_ label: String, value: String, symbol: String) -> some View {
        panel {
            HStack(spacing: 13) {
                Image(systemName: symbol).font(.system(size: 23)).foregroundStyle(VaultStyle.blue)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(value).font(.title2.bold())
                    Text(label).font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
    }

    private var pluginPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 21) {
                pageTitle("NotProton Plugin", description: "One-click integration setup. No Terminal required.")
                panel {
                    HStack(spacing: 16) {
                        Image(systemName: "puzzlepiece.extension").font(.system(size: 29))
                            .foregroundStyle(VaultStyle.blue).frame(width: 46)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(installed ? "Plugin installed" : "Ready to install").font(.headline)
                            Text(installed ? "The ProtonVault marker is present in NotProton's plugin directory."
                                           : "Installs a small bundled configuration file for NotProton.")
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button(installed ? "Reinstall Plugin" : "Install Plugin") { installPlugin() }
                            .buttonStyle(.borderedProminent)
                    }
                }
                panel {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("What the integration does", systemImage: "info.circle").font(.headline)
                        Text("Adds a ProtonVault marker in the NotProton Compatibility settings. All preset switching happens inside this native application, not through the marker.")
                        Text("After installation, restart Steam to load the updated plugin configuration.")
                            .foregroundStyle(.secondary)
                    }
                }
            }.frame(maxWidth: 850, alignment: .leading).padding(26)
        }
    }

    private var communityPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .center, spacing: 13) {
                    Text("Community Presets").font(.system(size: 29, weight: .bold))
                    Text("Coming Soon")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(VaultStyle.blue)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(VaultStyle.blue.opacity(0.12), in: Capsule())
                }
                Text("Discover, compare and share configurations with other Mac gamers.")
                    .foregroundStyle(.secondary)
                panel {
                    VStack(alignment: .leading, spacing: 13) {
                        Text("Planned sharing details").font(.headline)
                        Label("Game and configuration · required", systemImage: "gamecontroller")
                        Divider()
                        Label("macOS version · optional", systemImage: "desktopcomputer")
                        Label("Apple silicon chip and memory · optional", systemImage: "cpu")
                        Label("Reported FPS and test conditions · optional", systemImage: "chart.xyaxis.line")
                        Label("CrossOver and NotProton versions · optional", systemImage: "gearshape.2")
                    }.font(.callout)
                }
                Label("Nothing is uploaded or collected automatically. Community sharing is not available in this preview.",
                      systemImage: "lock.shield").font(.callout).foregroundStyle(.secondary)
            }.frame(maxWidth: 850, alignment: .leading).padding(26)
        }
    }

    private func gamePage(_ game: Game) -> some View {
        let saved = presets.filter { $0.appid == game.id }
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                gameHero(game)
                HStack(spacing: 24) {
                    ForEach(["Presets", "Configuration", "Game Info", "Notes"], id: \.self) { item in
                        Button { tab = item } label: {
                            VStack(spacing: 10) {
                                Text(item).font(.callout.weight(tab == item ? .semibold : .regular))
                                    .foregroundStyle(tab == item ? VaultStyle.blue : Color.secondary)
                                Rectangle().fill(tab == item ? VaultStyle.blue : Color.clear).frame(height: 2)
                            }.fixedSize(horizontal: true, vertical: false)
                        }.buttonStyle(.plain)
                    }
                    Spacer()
                }.overlay(alignment: .bottom) {
                    Rectangle().fill(VaultStyle.stroke).frame(height: 1)
                }

                prefixNotice(game)

                if tab == "Presets" {
                    panel {
                        VStack(alignment: .leading, spacing: 15) {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 10) {
                                    presetHeading(saved.count)
                                    Spacer(minLength: 8)
                                    presetButtons(game)
                                }
                                VStack(alignment: .leading, spacing: 12) {
                                    presetHeading(saved.count)
                                    presetButtons(game)
                                }
                            }
                            if saved.isEmpty {
                                VStack(spacing: 10) {
                                    Image(systemName: "archivebox").font(.system(size: 30)).foregroundStyle(.secondary)
                                    Text("No saved presets").font(.headline)
                                    Text("Capture the current game configuration to get started.")
                                        .font(.callout).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity).padding(.vertical, 35)
                            } else {
                                ForEach(saved) { p in presetCard(p) }
                            }
                        }
                    }
                } else if tab == "Configuration" {
                    panel {
                        VStack(alignment: .leading, spacing: 13) {
                            Text("Current Configuration").font(.title2.bold())
                            if let live = live, live.appid == game.id {
                                Text("Compatibility tool").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Text(live.compat_tool.isEmpty ? "Default" : live.compat_tool).textSelection(.enabled)
                                Text("Launch options").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Text(live.launch_options.isEmpty ? "(empty)" : live.launch_options)
                                    .font(.system(.callout, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                                Button { var copy = live; copy.id = UUID(); editing = copy } label: { Label("Save as Preset", systemImage: "plus") }
                                    .buttonStyle(.borderedProminent)
                            } else {
                                Text(liveError ?? "Select a Steam account to read the current configuration.")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else if tab == "Game Info" {
                    panel {
                        VStack(alignment: .leading, spacing: 13) {
                            Text("Game Information").font(.title2.bold())
                            LabeledContent("Name", value: game.name)
                            LabeledContent("Steam AppID", value: game.id)
                            LabeledContent("Saved presets", value: "\(saved.count)")
                            LabeledContent("Installed", value: games.contains(game) ? "Detected" : "Not detected")
                        }
                    }
                } else {
                    panel {
                        VStack(alignment: .leading, spacing: 13) {
                            Text("Personal Notes").font(.title2.bold())
                            Text("Notes stay on this Mac and are never included in shared presets.")
                                .font(.callout).foregroundStyle(.secondary)
                            TextEditor(text: $noteDraft)
                                .font(.body).frame(minHeight: 170)
                                .padding(6).background(VaultStyle.canvas, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(VaultStyle.stroke))
                            HStack {
                                Spacer()
                                Button("Save Notes") {
                                    UserDefaults.standard.set(noteDraft, forKey: "ProtonVault.notes.\(game.id)")
                                    notify("Notes saved locally.")
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(noteDraft.count > 10_000)
                            }
                        }
                    }
                }
                Label("Launch options are copy-only. Quit Steam before applying a compatibility tool.",
                      systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: 1050, alignment: .leading)
            .padding(25)
        }
    }

    private func gameHero(_ game: Game) -> some View {
        let cache = Vault.steam.appendingPathComponent("appcache/librarycache")
        let paths = ["\(game.id)/library_hero.jpg", "\(game.id)_library_hero.jpg", "\(game.id)/header.jpg"]
        let artwork = paths.lazy.compactMap { NSImage(contentsOf: cache.appendingPathComponent($0)) }.first
        return ZStack(alignment: .bottomLeading) {
            GeometryReader { proxy in
                if let artwork {
                    Image(nsImage: artwork).resizable().scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height).clipped()
                } else {
                    Color(red: 0.08, green: 0.15, blue: 0.25)
                }
            }
            LinearGradient(colors: [.black.opacity(0.06), .black.opacity(0.88)], startPoint: .top, endPoint: .bottom)
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(game.name).font(.system(size: 28, weight: .bold)).lineLimit(2)
                    Text("Steam · AppID \(game.id)").font(.callout).foregroundStyle(.white.opacity(0.8))
                }
                Spacer(minLength: 8)
                Button {
                    if let url = URL(string: "steam://nav/games/details/\(game.id)") {
                        if !NSWorkspace.shared.open(url) { notify("Steam could not open this game page.") }
                    }
                } label: { Label("Open in Steam", systemImage: "arrow.up.right.square") }
                    .buttonStyle(.bordered).tint(.white)
            }.padding(22).foregroundStyle(.white)
        }.frame(height: 205).clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func presetHeading(_ count: Int) -> some View {
        HStack(spacing: 9) {
            Text("Saved Presets").font(.title2.bold())
            Text("\(count)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Color.primary.opacity(0.07), in: Capsule())
        }
    }

    private func presetButtons(_ game: Game) -> some View {
        HStack(spacing: 9) {
            Button { importPreset(for: game) } label: {
                Label("Import", systemImage: "square.and.arrow.down")
            }
            Button { if let live, live.appid == game.id, !liveLoading { editing = live } } label: {
                Label("Capture Current", systemImage: "plus")
            }.buttonStyle(.borderedProminent).disabled(live == nil || liveLoading || live?.appid != game.id)
        }
    }

    private func presetCard(_ preset: Preset) -> some View {
        let matches = live.map {
            $0.appid == preset.appid && $0.launch_options == preset.launch_options
            && $0.compat_tool == preset.compat_tool
        } ?? false
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 13) {
                presetGlyph(matches)
                presetContent(preset, matches: matches)
                Spacer(minLength: 4)
                presetActions(preset, matches: matches)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 12) {
                    presetGlyph(matches)
                    presetContent(preset, matches: matches)
                }
                HStack { Spacer(); presetActions(preset, matches: matches) }
            }
        }
        .padding(14)
        .background(matches ? VaultStyle.blue.opacity(0.065) : VaultStyle.canvas,
                    in: RoundedRectangle(cornerRadius: 11))
        .overlay(RoundedRectangle(cornerRadius: 11)
            .strokeBorder(matches ? VaultStyle.blue.opacity(0.56) : VaultStyle.stroke))
    }

    private func presetGlyph(_ matches: Bool) -> some View {
        Image(systemName: matches ? "bolt.fill" : "square.stack.3d.up")
            .font(.system(size: 23))
            .foregroundStyle(VaultStyle.blue)
            .frame(width: 52, height: 52)
            .background(VaultStyle.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 11))
    }

    private func presetContent(_ preset: Preset, matches: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                Text(preset.name).font(.headline).lineLimit(2)
                if matches {
                    Text("Matches Current").font(.caption.weight(.medium))
                        .foregroundStyle(VaultStyle.blue)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(VaultStyle.blue.opacity(0.10), in: Capsule())
                }
            }
            Text(preset.compat_tool.isEmpty ? "Default compatibility tool" : preset.compat_tool)
                .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            HStack(spacing: 9) {
                Text(preset.launch_options.isEmpty ? "No launch options" : preset.launch_options)
                    .font(.system(.caption, design: .monospaced)).lineLimit(2)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(preset.launch_options, forType: .string)
                } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(.plain)
                    .help("Copy launch options")
                    .accessibilityLabel("Copy launch options")
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func presetActions(_ preset: Preset, matches: Bool) -> some View {
        HStack(spacing: 8) {
            Button { applyBaseline = live; applyAccount = account; applying = preset; showApply = true } label: {
                Label("Apply Tool", systemImage: "play")
            }
            .disabled(account.isEmpty || live == nil || liveLoading || Vault.steamRunning || preset.compat_tool.isEmpty || live?.compat_tool == preset.compat_tool)
            .help(account.isEmpty ? "Select a Steam account first" : "Restore these settings after closing Steam")
            Menu {
                Button("Copy Launch Options") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(preset.launch_options, forType: .string)
                    notify("Paste the copied string into Steam → game Properties → General → Launch Options. Review it before launching.")
                }
                Button("Edit") { editing = preset }
                Button("Export…") { exportPreset(preset) }
                Divider()
                Button("Delete…", role: .destructive) {
                    deleting = preset
                    showDelete = true
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 21, height: 24)
            }
            .menuStyle(.borderlessButton).fixedSize()
            .accessibilityLabel("More options for \(preset.name)")
        }.fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder private func prefixNotice(_ game: Game) -> some View {
        if let status = prefixStatus, String(status.appid) == game.id {
            if status.inProgress || status.needsRebuild || status.rebuild == "failed" {
                panel {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: status.inProgress ? "hourglass" : "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.orange).font(.title2)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(status.inProgress ? "Prefix rebuild in progress" : status.rebuild == "failed" ? "Prefix rebuild failed" : "Prefix rebuild required").font(.headline)
                            Text(status.running ? "Quit the game before rebuilding its prefix in NotProton." : "Check NotProton’s compatibility settings. Prefer Backup & Rebuild Prefix to preserve your existing prefix.")
                                .font(.callout).foregroundStyle(.secondary)
                            Text("ProtonVault never rebuilds or deletes your prefix.").font(.caption).foregroundStyle(.secondary)
                            Button("Open game in Steam") {
                                if let url = URL(string: "steam://nav/games/details/\(game.id)") { NSWorkspace.shared.open(url) }
                            }.buttonStyle(.bordered)
                        }
                        Spacer(minLength: 0)
                    }
                }
            } else if tab == "Configuration" {
                Label("NotProton reports no prefix rebuild required", systemImage: "checkmark.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
        } else if prefixStatusUnavailable && tab == "Configuration" {
            Label("Prefix status unavailable. Check NotProton before launching after a tool change.", systemImage: "info.circle")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func reloadLive() {
        liveTask?.cancel()
        let key = account + ":" + (selectedGame?.id ?? "") + ":" + String(Vault.steamRunning)
        if key != prefixKey {
            prefixTask?.cancel()
            prefixKey = key
            prefixBusy = false
            prefixNextCheck = .distantPast
            prefixStatus = nil
            prefixStatusUnavailable = false
        }
        live = nil
        liveError = nil
        liveLoading = false
        guard let game = selectedGame, !account.isEmpty else { return }
        let selectedAccount = account
        liveLoading = true
        liveTask = Task { @MainActor in
            do {
                let snapshot = try await (Vault.steamRunning ? LiveSteam.capture(game, user: selectedAccount) : Vault.capture(game, user: selectedAccount))
                guard !Task.isCancelled, account == selectedAccount, selectedGame?.id == game.id else { return }
                live = snapshot
                liveLoading = false
                if Vault.steamRunning && !prefixBusy && Date() >= prefixNextCheck {
                    prefixBusy = true
                    prefixTask = Task { @MainActor in
                        defer {
                            if !Task.isCancelled && prefixKey == key { prefixBusy = false }
                        }
                        do {
                            let status = try await LiveSteam.prefixStatus(game, user: selectedAccount)
                            guard !Task.isCancelled, account == selectedAccount, selectedGame?.id == game.id else { return }
                            prefixStatus = status
                            prefixStatusUnavailable = false
                            prefixNextCheck = Date().addingTimeInterval(status.inProgress ? 3 : 15)
                        } catch {
                            guard !Task.isCancelled, account == selectedAccount, selectedGame?.id == game.id else { return }
                            prefixStatus = nil
                            prefixStatusUnavailable = true
                            prefixNextCheck = Date().addingTimeInterval(30)
                        }
                    }
                } else if !Vault.steamRunning { prefixStatusUnavailable = true }
            } catch {
                guard !Task.isCancelled, account == selectedAccount, selectedGame?.id == game.id else { return }
                liveError = "Unable to verify current settings: " + error.localizedDescription
                liveLoading = false
            }
        }
    }
    private var applyPreview: String {
        guard let old = applyBaseline, let new = applying else { return "Current configuration unavailable." }
        return "Account: " + Vault.accountLabel(applyAccount) + "\nGame: " + new.game_name
            + "\nCompatibility tool: " + (old.compat_tool == new.compat_tool ? "Unchanged" : "\(old.compat_tool) → \(new.compat_tool)")
            + "\nLaunch options: protected; no automatic changes. Copy the saved string and paste it manually in Steam."
            + "\n\nSteam must be closed. Backups are created before writing. Tool changes may require a manual prefix rebuild."
    }

    private func persistPreset(_ changed: Preset) {
        attempt {
            var updated = presets.filter { $0.id != changed.id }
            updated.append(changed)
            try Vault.save(updated)
            presets = updated
            editing = nil
        }
    }
    private func refresh() {
        games = Vault.games()
        accounts = Vault.users()
        if !account.isEmpty && !accounts.contains(account) { account = "" }
        installed = FileManager.default.fileExists(atPath: Vault.plugin.path)
        reloadLive()
    }
    private func notify(_ message: String) {
        alertMessage = message
        showAlert = true
    }
    private func attempt(_ action: () throws -> Void) {
        do { try action() } catch { notify(error.localizedDescription) }
    }
    private func installPlugin() {
        attempt {
            try Vault.install()
            installed = true
            notify("Plugin installed. Restart Steam to load the ProtonVault marker.")
        }
    }
    private func importPreset(for game: Game) {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.json]
        picker.allowsMultipleSelection = false
        guard picker.runModal() == .OK, let url = picker.url else { return }
        attempt {
            let bytes = try Data(contentsOf: url)
            guard bytes.count <= 262_144 else { throw VaultFailure(message: "Preset file is too large.") }
            var value = try JSONDecoder().decode(Preset.self, from: bytes)
            guard value.schema == "protonvault.preset.v1",
                  value.appid == game.id,
                  !value.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !value.executable_name.contains("/"), !value.executable_name.contains("\\")
            else { throw VaultFailure(message: "Invalid preset format or wrong game.") }
            value.id = UUID()
            editing = value
        }
    }
    private func exportPreset(_ preset: Preset) {
        let picker = NSSavePanel()
        picker.allowedContentTypes = [.json]
        picker.nameFieldStringValue = "ProtonVault-\(preset.appid).json"
        picker.message = "Launch options may contain private paths or credentials. Review before sharing."
        guard picker.runModal() == .OK, let url = picker.url else { return }
        attempt {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(preset).write(to: url, options: .atomic)
        }
    }
}
