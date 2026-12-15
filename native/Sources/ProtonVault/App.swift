import SwiftUI
import AppKit
import UniformTypeIdentifiers

@main struct ProtonVaultApp: App {
    var body: some Scene {
        Window("ProtonVault", id: "main") { PolishedVaultView().frame(minWidth: 910, minHeight: 600) }
            .defaultSize(width: 1130, height: 735)
    }
}
struct VaultView: View {
    @State private var games = Vault.games()
    @State private var users = Vault.users()
    @State private var user = Vault.users().count == 1 ? Vault.users().first! : ""
    @State private var presets: [Preset] = []
    @State private var selection: String? = "setup"
    @State private var search = ""
    @State private var draft: Preset?
    @State private var pending: Preset?
    @State private var message = ""
    @State private var alert = false
    @State private var confirm = false
    @State private var installed = Vault.fm.fileExists(atPath: Vault.plugin.path)
    @State private var loaded = false
    var library: [Game] {
        var all = Dictionary(uniqueKeysWithValues: games.map { ($0.id,$0) })
        for p in presets where all[p.appid] == nil { all[p.appid] = Game(id:p.appid,name:p.game_name) }
        return all.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    @State private var tab = "Presets"
    @State private var current: Preset?
    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("ProtonVault") {
                    navRow("Home", "house").tag("setup")
                    navRow("Community Presets", "globe").tag("community")
                }
                Section("Games (\(library.count))") {
                    ForEach(library.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }) { game in
                        HStack(spacing: 10) { GameArt(game: game, size: 26); Text(game.name).lineLimit(1) }.padding(.vertical, 4).help(game.name).tag(game.id)
                    }
                }
            }.listStyle(.sidebar).searchable(text: $search, placement: .sidebar)
                .navigationSplitViewColumnWidth(min: 250, ideal: 290, max: 360)
        } detail: {
            if selection == "community" { community }
            else if let game = library.first(where: { $0.id == selection }) { detail(game) }
            else { setup }
        }
        .tint(Color(red: 0, green: 0.4, blue: 0.96))
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button { games = Vault.games(); users = Vault.users() } label: { Label("Refresh library", systemImage: "arrow.clockwise") }
            }
        }
        .onAppear {
            guard !loaded else { return }
            do { presets = try Vault.load(); loaded = true } catch { report(error) }
        }
        .sheet(item: $draft) { p in
            Editor(preset: p) { edited in
                do { var next = presets.filter { $0.id != edited.id }; next.append(edited); try Vault.save(next); presets = next; draft = nil } catch { report(error) }
            } cancel: { draft = nil }
        }
        .alert("ProtonVault", isPresented: $alert) { Button("OK", role: .cancel) {} } message: { Text(message) }
        .confirmationDialog("Restore this configuration?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Apply preset") { if let p = pending { perform { try Vault.apply(p,user:user); current = try Vault.capture(Game(id:p.appid,name:p.game_name),user:user); message = "Tool applied. Copy saved launch options and paste manually in Steam."; alert = true } } }
        } message: { Text("Quit Steam completely first. Existing configuration files will be backed up. Launch options are protected and must be copied manually.") }
    }
    var setup: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("Setup").font(.largeTitle.bold())
                Text("Manage Steam and NotProton configurations from one place.").foregroundStyle(.secondary)
                GroupBox {
                    HStack(alignment: .center, spacing: 14) {
                        Image(systemName: "puzzlepiece.extension").font(.title2).foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 5) {
                            Text("NotProton plugin").font(.headline)
                            Text(installed ? "Installed · restart Steam after updating." : "Adds a ProtonVault marker to Compatibility.").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(installed ? "Reinstall" : "Install plugin") { perform { try Vault.install(); installed = true } }.buttonStyle(.borderedProminent)
                    }.padding(8)
                }
                GroupBox("Steam account") {
                    Picker("Account", selection: $user) {
                        Text("Select account").tag("")
                        ForEach(users, id: \.self) { Text(Vault.accountLabel($0)).tag($0) }
                    }.padding(8)
                }
                Text("\(games.count) installed games detected. Choose a game in the sidebar to capture or restore presets.").foregroundStyle(.secondary)
                Text("Presets are stored locally. Applying requires Steam to be closed. The plugin marker does not switch presets by itself.").font(.callout).foregroundStyle(.secondary)
            }.padding(28).frame(maxWidth: 700, alignment: .leading)
        }
    }
    var community: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack { Text("Community Presets").font(.largeTitle.bold()); Text("Coming soon").font(.caption.weight(.medium)).padding(5).background(.quaternary, in: Capsule()) }
                Text("Discover configurations shared by other Mac gamers.").font(.title3).foregroundStyle(.secondary)
                GroupBox("What you will be able to share") {
                    VStack(alignment: .leading, spacing: 14) {
                        Label("Game and configuration · required", systemImage: "gamecontroller")
                        Divider()
                        Label("macOS version", systemImage: "desktopcomputer")
                        Label("Apple silicon chip (M-series)", systemImage: "cpu")
                        Label("Reported FPS and test conditions", systemImage: "chart.bar")
                        Label("CrossOver version", systemImage: "shippingbox")
                        Text("Hardware, software and performance details are optional. Nothing is collected or published automatically.").foregroundStyle(.secondary).font(.callout)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                }
                Text("Online sharing is not available in this version.").foregroundStyle(.secondary)
            }.padding(28).frame(maxWidth: 700, alignment: .leading)
        }
    }
    func navRow(_ name: String, _ symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 22).foregroundStyle(Color.accentColor)
            Text(name)
        }.padding(.vertical, 5)
    }
    func detail(_ game: Game) -> some View {
        let saved = presets.filter { $0.appid == game.id }
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 18) {
                    GameArt(game: game, size: 86)
                    VStack(alignment: .leading, spacing: 7) {
                        Text(game.name).font(.system(size: 26, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 12) {
                            Text("Steam AppID: \(game.id)").foregroundStyle(.secondary)
                            if games.contains(game) { Label("Detected", systemImage: "checkmark.circle.fill").foregroundStyle(.green) }
                        }.font(.callout)
                        Text("Manage and switch between your saved configurations.").foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button { if let url = URL(string: "steam://nav/games/details/\(game.id)") { NSWorkspace.shared.open(url) } } label: { Label("Open in Steam", systemImage: "arrow.up.right.square") }
                }
                Picker("View", selection: $tab) {
                    Text("Presets").tag("Presets")
                    Text("Configuration").tag("Configuration")
                    Text("Game Info").tag("Game Info")
                }.pickerStyle(.segmented).labelsHidden()
                VStack(alignment: .leading, spacing: 12) {
                    if tab == "Presets" {
                        HStack(alignment: .center, spacing: 10) {
                            Text("Saved Presets").font(.title2.bold())
                            Text("\(saved.count)").font(.caption.weight(.medium)).padding(.horizontal, 8).padding(.vertical, 4).background(.quaternary, in: Capsule())
                            Spacer()
                            Button { importPreset(game) } label: { Label("Import", systemImage: "square.and.arrow.down") }
                            Button { perform { draft = try Vault.capture(game,user:user) } } label: { Label("Capture Current", systemImage: "plus") }.buttonStyle(.borderedProminent)
                        }
                        if saved.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "archivebox").font(.system(size: 30)).foregroundStyle(.secondary)
                                Text("No saved presets").font(.headline)
                                Text("Capture your current configuration to get started.").foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity).padding(.vertical, 40)
                        }
                        ForEach(saved) { p in presetRow(p) }
                    } else if tab == "Configuration" {
                        Text("Current configuration").font(.title2.bold())
                        if let c = current {
                            Text(c.compat_tool.isEmpty ? "Default compatibility tool" : c.compat_tool).foregroundStyle(.secondary)
                            Text(c.launch_options.isEmpty ? "No launch options" : c.launch_options).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            Button("Capture as preset") { draft = c }
                        } else { Text("Current configuration unavailable. Select a Steam account and refresh.").foregroundStyle(.secondary) }
                    } else {
                        Text("Game information").font(.title2.bold())
                        Text(game.name)
                        Text("Steam AppID: \(game.id)").foregroundStyle(.secondary)
                        Text("\(saved.count) saved presets").foregroundStyle(.secondary)
                    }
                }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.09)))
                Label("Quit Steam before applying a preset.", systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }.padding(24)
        }.onAppear { current = try? Vault.capture(game,user:user) }
         .onChange(of: game.id) { _ in tab = "Presets"; current = try? Vault.capture(game,user:user) }
         .onChange(of: user) { _ in current = try? Vault.capture(game,user:user) }
    }
    func presetRow(_ p: Preset) -> some View {
        let active = current.map { $0.appid == p.appid && $0.launch_options == p.launch_options && $0.compat_tool == p.compat_tool } ?? false
        return HStack(alignment: .center, spacing: 14) {
            Image(systemName: active ? "bolt.fill" : "square.stack").font(.system(size: 24)).foregroundStyle(Color.accentColor)
                .frame(width: 48, height: 48).background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(p.name).font(.headline)
                    if active { Text("Matches current").font(.caption).foregroundStyle(Color.accentColor) }
                }
                Text(p.compat_tool.isEmpty ? "Default compatibility tool" : p.compat_tool).font(.callout).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Text(p.launch_options.isEmpty ? "No launch options" : p.launch_options).font(.system(.caption, design: .monospaced)).lineLimit(2).textSelection(.enabled)
                    Spacer(minLength: 0)
                    Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(p.launch_options, forType: .string) } label: { Image(systemName: "doc.on.doc") }.buttonStyle(.plain).help("Copy launch options")
                }.padding(8).background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 6))
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button { pending = p; confirm = true } label: { Label("Apply", systemImage: "play") }.disabled(active)
            Menu {
                Button("Edit") { draft = p }
                Button("Export…") { exportPreset(p) }
                Button("Delete", role: .destructive) { perform { let next = presets.filter { $0.id != p.id }; try Vault.save(next); presets = next } }
            } label: { Image(systemName: "ellipsis") }.menuStyle(.borderlessButton).fixedSize()
        }.padding(12)
         .background(active ? Color.accentColor.opacity(0.075) : Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
         .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(active ? Color.accentColor.opacity(0.5) : Color.primary.opacity(0.10)))
    }
    func perform(_ action: () throws -> Void) { do { try action() } catch { report(error) } }
    func report(_ error: Error) { message = error.localizedDescription; alert = true }
    func importPreset(_ game: Game) {
        let panel = NSOpenPanel(); panel.allowedContentTypes = [.json]; panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform {
            let data = try Data(contentsOf: url)
            guard data.count < 262144 else { throw VaultFailure(message: "Preset file too large.") }
            var p = try JSONDecoder().decode(Preset.self, from: data)
            guard p.schema == "protonvault.preset.v1", p.appid == game.id, !p.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !p.executable_name.contains("/"), !p.executable_name.contains("\\") else { throw VaultFailure(message: "Invalid preset or wrong game.") }
            p.id = UUID(); draft = p
        }
    }
    func exportPreset(_ p: Preset) {
        let panel = NSSavePanel(); panel.allowedContentTypes = [.json]; panel.nameFieldStringValue = "ProtonVault-\(p.appid).json"
        panel.message = "Launch options may contain private paths or credentials. Review before sharing."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        perform { let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted,.sortedKeys]; try encoder.encode(p).write(to: url, options: .atomic) }
    }
}
struct Editor: View {
    @State var preset: Preset
    let save: (Preset) -> Void
    let cancel: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                ProtonVaultBrandIcon(size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Configure preset").font(.title2.bold())
                    Text(preset.game_name).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text("Preset name").font(.headline)
                TextField("e.g. Balanced performance", text: $preset.name)
                    .textFieldStyle(.roundedBorder)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Steam launch options").font(.headline)
                TextEditor(text: $preset.launch_options)
                    .font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8).frame(height: 140)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.12)))
                Text("Saved as text only. Copy and paste manually into Steam; ProtonVault never writes launch options.").font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Compatibility tool").font(.headline)
                TextField("Tool identifier", text: $preset.compat_tool)
                Text("Executable filename (optional)").font(.headline)
                TextField("Game.exe", text: $preset.executable_name)
                Text("Filename is reference metadata only. Launch options may contain private paths.").font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            HStack {
                Spacer()
                Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
                Button("Save preset") { save(preset) }
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(preset.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || preset.executable_name.contains("/") || preset.executable_name.contains("\\"))
            }
        }.padding(26).frame(width: 560)
    }
}

struct GameArt: View {
    let game: Game
    let size: CGFloat
    var body: some View {
        let cache = Vault.steam.appendingPathComponent("appcache/librarycache")
        let candidates = [cache.appendingPathComponent("\(game.id)_icon.jpg"), cache.appendingPathComponent("\(game.id)_library_600x900.jpg"), cache.appendingPathComponent("\(game.id)/library_600x900.jpg")]
        let local = candidates.lazy.compactMap { NSImage(contentsOf: $0) }.first
        Group {
            if let local = local { Image(nsImage: local).resizable().scaledToFill() }
            else { Image(systemName: "gamecontroller").font(.system(size: size * 0.48)).foregroundStyle(Color.accentColor).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.accentColor.opacity(0.10)) }
        }.frame(width: size, height: size).clipShape(RoundedRectangle(cornerRadius: size * 0.15))
    }
}
