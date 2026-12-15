import SwiftUI
import UniformTypeIdentifiers

@main struct ProtonVaultApp: App {
    var body: some Scene {
        WindowGroup { VaultView().frame(minWidth: 780, minHeight: 510) }
            .defaultSize(width: 940, height: 640)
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
    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section("ProtonVault") {
                    Label("Setup", systemImage: "gearshape").tag("setup")
                    Label("Community Presets", systemImage: "globe").tag("community")
                }
                Section("Games") {
                    ForEach(library.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }) { game in
                        Label(game.name, systemImage: "gamecontroller").tag(game.id)
                    }
                }
            }.listStyle(.sidebar).searchable(text: $search, placement: .sidebar)
                .navigationSplitViewColumnWidth(min: 205, ideal: 240, max: 310)
        } detail: {
            if selection == "community" { community }
            else if let game = library.first(where: { $0.id == selection }) { detail(game) }
            else { setup }
        }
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
            Button("Apply preset") { if let p = pending { perform { try Vault.apply(p,user:user); message = "Preset applied. Reopen Steam."; alert = true } } }
        } message: { Text("Quit Steam completely first. Existing configuration files will be backed up. Review launch options before applying.") }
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
                        ForEach(users, id: \.self) { Text($0).tag($0) }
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
    func detail(_ game: Game) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(game.name).font(.largeTitle.bold())
            Text("Steam AppID \(game.id)").font(.caption).foregroundStyle(.secondary)
            HStack {
                Text("Saved presets").font(.headline)
                Spacer()
                Button { importPreset(game) } label: { Label("Import", systemImage: "square.and.arrow.down") }
                Button { perform { draft = try Vault.capture(game,user:user) } } label: { Label("Capture current", systemImage: "plus") }.buttonStyle(.borderedProminent)
            }
            if presets.filter({ $0.appid == game.id }).isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "archivebox").font(.system(size: 32)).foregroundStyle(.secondary)
                    Text("No saved presets").font(.headline)
                    Text("Capture your current configuration to get started.").foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(presets.filter { $0.appid == game.id }) { p in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(p.name).font(.headline)
                                Spacer()
                                Button("Apply") { pending = p; confirm = true }.buttonStyle(.bordered)
                                Menu {
                                    Button("Edit") { draft = p }
                                    Button("Export…") { exportPreset(p) }
                                    Button("Delete", role: .destructive) { perform { let next = presets.filter { $0.id != p.id }; try Vault.save(next); presets = next } }
                                } label: { Image(systemName: "ellipsis.circle") }.menuStyle(.borderlessButton).fixedSize()
                            }
                            Text(p.compat_tool.isEmpty ? "Default compatibility tool" : p.compat_tool).foregroundStyle(.secondary)
                            Text(p.launch_options.isEmpty ? "No launch options" : p.launch_options).font(.system(.caption, design: .monospaced)).lineLimit(2).textSelection(.enabled)
                        }.padding(.vertical, 7)
                    }
                }.listStyle(.inset)
            }
            Text("Restore presets with Steam closed. Executable filenames are reference metadata.").font(.caption).foregroundStyle(.secondary)
        }.padding(24)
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
        VStack(alignment: .leading, spacing: 14) {
            Text("Preset").font(.title2.bold())
            TextField("Preset name", text: $preset.name)
            Text("Launch options").font(.headline)
            TextEditor(text: $preset.launch_options).font(.system(.body, design: .monospaced)).frame(height: 130).border(.quaternary)
            TextField("Compatibility tool", text: $preset.compat_tool)
            TextField("Executable filename (optional)", text: $preset.executable_name)
            Text("Only the filename is stored separately. Raw launch options may contain private paths.").font(.caption).foregroundStyle(.secondary)
            HStack { Spacer(); Button("Cancel", action: cancel).keyboardShortcut(.cancelAction); Button("Save") { save(preset) }.keyboardShortcut(.defaultAction).disabled(preset.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || preset.executable_name.contains("/") || preset.executable_name.contains("\\")) }
        }.padding(24).frame(width: 510)
    }
}
