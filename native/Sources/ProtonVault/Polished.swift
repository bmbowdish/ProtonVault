import SwiftUI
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

    private var library: [Game] {
        var indexed = Dictionary(uniqueKeysWithValues: games.map { ($0.id, $0) })
        for preset in presets where indexed[preset.appid] == nil {
            indexed[preset.appid] = Game(id: preset.appid, name: preset.game_name)
        }
        return indexed.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    private var selectedGame: Game? { library.first { $0.id == selection } }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath))
                        .resizable().interpolation(.high).frame(width: 37, height: 37)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ProtonVault").font(.headline.weight(.bold))
                        Text("Game configuration manager").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }.padding(.horizontal, 17).padding(.top, 16).padding(.bottom, 10)
                List(selection: $selection) {
                    Section("Library") {
                        sidebarRow("Home", "house.fill").tag("home")
                        sidebarRow("Plugin", "puzzlepiece.extension").tag("plugin")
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
                attempt {
                    var updated = presets.filter { $0.id != changed.id }
                    updated.append(changed)
                    try Vault.save(updated)
                    presets = updated
                    editing = nil
                }
            } cancel: { editing = nil }
        }
        .alert("ProtonVault", isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        } message: { Text(alertMessage) }
        .confirmationDialog("Apply this preset?", isPresented: $showApply, titleVisibility: .visible) {
            Button("Apply preset") {
                guard let p = applying else { return }
                attempt {
                    try Vault.apply(p, user: account)
                    reloadLive()
                    notify("Preset applied. You can reopen Steam.")
                }
            }
        } message: {
            Text("Steam must be completely closed. ProtonVault creates backups of modified Steam settings.")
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
                    Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath))
                        .resizable().frame(width: 60, height: 60)
                    pageTitle("Welcome to ProtonVault",
                              description: "Save and manage your Steam and NotProton configurations.")
                }
                HStack(spacing: 12) {
                    metric("Installed Games", value: "\(games.count)", symbol: "gamecontroller")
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
                            ForEach(accounts, id: \.self) { Text($0).tag($0) }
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
                        Label("Quit Steam before applying a saved preset.", systemImage: "3.circle")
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
                HStack(alignment: .center, spacing: 16) {
                    GameArt(game: game, size: 77)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(game.name).font(.system(size: 25, weight: .bold))
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 12) {
                            Text("Steam AppID: \(game.id)")
                            if games.contains(game) {
                                Label("Detected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            }
                        }.font(.callout).foregroundStyle(.secondary)
                        Text("Manage and switch between your saved configurations.")
                            .font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Button {
                        guard let url = URL(string: "steam://nav/games/details/\(game.id)") else { return }
                        if !NSWorkspace.shared.open(url) { notify("Steam could not open this game page.") }
                    } label: { Label("Open in Steam", systemImage: "arrow.up.right.square") }
                        .help("Open this game's library page in Steam")
                }
                Picker("Game tab", selection: $tab) {
                    Text("Presets").tag("Presets")
                    Text("Configuration").tag("Configuration")
                    Text("Game Info").tag("Game Info")
                    Text("Notes").tag("Notes")
                }.pickerStyle(.segmented).labelsHidden()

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
                                Button { editing = live } label: { Label("Save as Preset", systemImage: "plus") }
                                    .buttonStyle(.borderedProminent)
                            } else {
                                Text("Select a Steam account to read the current configuration.")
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
                Label("Steam must be closed before restoring a configuration.",
                      systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: 1050, alignment: .leading)
            .padding(25)
        }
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
            Button { attempt { editing = try Vault.capture(game, user: account) } } label: {
                Label("Capture Current", systemImage: "plus")
            }.buttonStyle(.borderedProminent)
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
            Button { applying = preset; showApply = true } label: {
                Label("Apply", systemImage: "play")
            }
            .disabled(matches || account.isEmpty)
            .help(account.isEmpty ? "Select a Steam account first" : "Restore these settings after closing Steam")
            Menu {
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

    private func reloadLive() {
        guard let game = selectedGame, !account.isEmpty else { live = nil; return }
        live = try? Vault.capture(game, user: account)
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
