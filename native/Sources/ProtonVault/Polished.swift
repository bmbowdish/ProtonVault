import SwiftUI
import Combine
import AppKit
import UniformTypeIdentifiers

private enum VaultStyle {
    static let blue = Color(red: 0.035, green: 0.51, blue: 1)
    static let surface = VaultTheme.surface
    static let canvas = VaultTheme.canvas
    static let stroke = VaultTheme.stroke
    static let corner: CGFloat = 12
}

struct PolishedVaultView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("ProtonVault.appearance") private var appearance = "system"
    @State private var games: [Game] = Vault.games()
    @State private var accounts: [String] = Vault.users()
    @State private var account: String = Vault.users().count == 1 ? Vault.users()[0] : ""
    @State private var presets: [Preset] = []
    @State private var expandedPresets: Set<UUID> = []
    @State private var selection: String? = "home"
    @State private var filter = ""
    @AppStorage("ProtonVault.sidebarCollapsed") private var sidebarCollapsed = false
    @AppStorage("ProtonVault.searchTipDismissed") private var searchTipDismissed = false
    @State private var globeMonitor: Any?

    @AppStorage("ProtonVault.recentGames") private var recentGameStorage = ""
    @AppStorage("ProtonVault.hiddenGames") private var hiddenGameStorage = ""
    @State private var showPalette = false
    @State private var pendingCommand: WorkspaceCommand?
    @State private var pendingCaptureGame: String?

    @State private var tab = "Presets"
    @State private var storeData: [String: StoreSnapshot] = [:]
    @State private var storeLoading = false
    @State private var storeTask: Task<Void, Never>?

    @State private var noteDraft = ""
    @State private var editing: Preset?
    @State private var applying: Preset?
    @State private var deleting: Preset?
    @State private var showApply = false
    /// Whether the apply being confirmed writes launch options too, or only the compatibility tool.
    @State private var applyIncludesLaunchOptions = false
    @State private var showDelete = false
    @State private var toastQueue = ToastQueue()
    @State private var toastExpiryTask: Task<Void, Never>?
    @State private var didLoad = false
    @State private var installed = FileManager.default.fileExists(atPath: Vault.plugin.path)
    @State private var live: Preset?
    @State private var pendingUpdate: Preset?
    @State private var showUpdate = false
    @State private var liveError: String?
    /// The current configuration came from Steam's files while Steam was open, so it may be stale.
    @State private var liveFromDisk = false
    /// Progress of the Steam restart in flight, shown on the Integration page; nil when idle.
    @State private var steamTaskStatus: String?
    @AppStorage("ProtonVault.steamDebugLaunch") private var steamDebugLaunch = false
    /// How long Cycle Steam leaves Steam open before closing it again.
    private static let cycleOpenDuration: UInt64 = 10_000_000_000
    /// How long to wait for a freshly started Steam to finish loading before giving up on it.
    private static let clientReadyTimeout: TimeInterval = 90
    @State private var liveTask: Task<Void, Never>?
    @State private var liveLoading = false
    @State private var liveKey = ""
    @State private var prefixStatus: LiveSteam.PrefixStatus?
    @State private var prefixStatusUnavailable = false
    @State private var prefixTask: Task<Void, Never>?
    @State private var prefixKey = ""
    @State private var prefixNextCheck = Date.distantPast
    @State private var prefixBusy = false
    @State private var applyBaseline: Preset?
    @State private var applyAccount = ""


    /// Installed games plus any game that only exists as a saved preset.
    private var fullLibrary: [Game] {
        var indexed = Dictionary(uniqueKeysWithValues: games.filter { $0.id != "228980" }.map { ($0.id, $0) })
        for preset in presets where indexed[preset.appid] == nil && preset.appid != "228980" {
            indexed[preset.appid] = Game(id: preset.appid, name: preset.game_name)
        }
        return indexed.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    // Hiding a game only removes it from the lists in this app. Its presets are kept.
    private var hiddenGameIDs: Set<String> { Set(hiddenGameStorage.split(separator: ",").map(String.init)) }
    private var library: [Game] { fullLibrary.filter { !hiddenGameIDs.contains($0.id) } }
    private var hiddenGames: [Game] { fullLibrary.filter { hiddenGameIDs.contains($0.id) } }
    private func setHidden(_ game: Game, _ hidden: Bool) {
        var ids = hiddenGameIDs
        if hidden { ids.insert(game.id) } else { ids.remove(game.id) }
        hiddenGameStorage = ids.sorted().joined(separator: ",")
        guard hidden else { return }
        if selection == game.id { selection = "home" }
        notify("Its presets are kept. Unhide it from Overview → Settings → Hidden games.", title: game.name + " hidden", kind: .info)
    }
    private var selectedGame: Game? { library.first { $0.id == selection } }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                WindowDragArea().frame(height: 38)
                Button(action: toggleSidebar) {
                    HStack(spacing: 12) {
                        ProtonVaultBrandIcon(size: 40).frame(width: 44)
                        if !sidebarCollapsed {
                            Text("ProtonVault").font(.title3.weight(.semibold)).transition(.opacity)
                            Spacer(minLength: 0)
                            Image(systemName: "sidebar.left").foregroundStyle(.secondary)
                        }
                    }.frame(maxWidth: .infinity, alignment: sidebarCollapsed ? .center : .leading)
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).keyboardShortcut("\\", modifiers: .command)
                    .help(sidebarCollapsed ? "Expand sidebar" : "Collapse sidebar")
                    .accessibilityLabel(sidebarCollapsed ? "Expand sidebar" : "Collapse sidebar")
                HStack(spacing: 8) {
                    Button { showPalette = true } label: {
                        Image(systemName: "magnifyingglass").font(.system(size: 17, weight: .medium))
                            .frame(width: 38, height: 38)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain).keyboardShortcut("k", modifiers: .command)
                        .help("Command palette (⌘K)").accessibilityLabel("Command palette")
                    if !sidebarCollapsed {
                        TextField("Filter games", text: $filter).textFieldStyle(.plain)
                        if !filter.isEmpty {
                            Button { filter = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                        }
                    }
                }.padding(6).background(Color.primary.opacity(sidebarCollapsed ? 0 : 0.045), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, 12).padding(.bottom, 12)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        if !sidebarCollapsed { Text("WORKSPACE").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.bottom, 4) }
                        navRow("Overview", symbol: "house", id: "home")
                        navRow("Integration", symbol: "puzzlepiece.extension", id: "plugin")
                        navRow("Community Presets", symbol: "globe", id: "community", soon: true)
                        Divider().padding(.vertical, 12)
                        if !sidebarCollapsed { Text("LIBRARY · \(library.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.horizontal, 10).padding(.bottom, 4) }
                        ForEach(library.filter { game in
                            sidebarCollapsed || filter.isEmpty || game.name.localizedCaseInsensitiveContains(filter) ||
                            presets.contains { $0.appid == game.id && $0.name.localizedCaseInsensitiveContains(filter) }
                        }) { game in
                            navRow(game.name, symbol: "gamecontroller", id: game.id, game: game)
                                .contextMenu { gameQuickActions(game) }
                        }
                    }.padding(.horizontal, 12).floatingScrollbar()
                }
                Divider()
                HStack(spacing: 8) {
                    Button(action: refresh) {
                        Image(systemName: "arrow.clockwise").frame(width: 38, height: 38)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    }.buttonStyle(.plain).keyboardShortcut("r", modifiers: .command).help("Refresh library (⌘R)")
                    if !sidebarCollapsed {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(library.count) games · \(presets.count) presets").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                }.padding(12)
            }.frame(width: sidebarCollapsed ? 88 : 264)
                .clipped()
                .background(VaultTheme.sidebarBackground)
            Rectangle().fill(VaultStyle.stroke).frame(width: 1)
            Group {
                if selection == "plugin" { pluginPage.padding(.top, 12) }
                else if selection == "community" { communityPage.padding(.top, 12) }
                else if let game = selectedGame { gamePage(game) }
                else { homePage.padding(.top, 12) }
            }.id(selection)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(VaultTheme.workspaceBackground)
        }
        .overlay(alignment: .bottomTrailing) {
            if !toastQueue.items.isEmpty {
                VaultToastStack(items: toastQueue.items, dismiss: { id in
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { toastQueue.dismiss(id) }; scheduleToastExpiry()
                })
            }
        }
        .tint(VaultStyle.blue)
        .preferredColorScheme(appearance == "light" ? .light : (appearance == "dark" ? .dark : nil))
        .ignoresSafeArea(.container, edges: .top)
        .onAppear {
            if globeMonitor == nil {
                globeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    guard event.keyCode == 40, event.modifierFlags.contains(.function),
                          event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
                          event.window?.isSheet != true, editing == nil, !showPalette else { return event }
                    showPalette = true
                    return nil
                }
            }
            guard !didLoad else { return }
            didLoad = true
            do { presets = try Vault.load() } catch { notify(error.localizedDescription) }
        }
        .onDisappear { if let globeMonitor { NSEvent.removeMonitor(globeMonitor) }; globeMonitor = nil }
        .onChange(of: selection) { _ in
            tab = "Presets"
            liveTask?.cancel()
            prefixTask?.cancel()
            storeTask?.cancel()
            live = nil
            liveError = nil
            liveLoading = false
            prefixStatus = nil
            prefixStatusUnavailable = false
            prefixKey = ""
            prefixBusy = false
            storeLoading = false
            if let game = selectedGame {
                rememberGame(game.id)
                noteDraft = UserDefaults.standard.string(forKey: "ProtonVault.notes.\(game.id)") ?? ""
            }
            if pendingCaptureGame != selection { pendingCaptureGame = nil }
        }
        .task(id: selection) {
            // Let the new page render before reading Steam or the store cache.
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard !Task.isCancelled else { return }
            reloadLive()
            reloadStore()
        }
        .onChange(of: account) { _ in pendingCaptureGame = nil; reloadLive() }
        .sheet(isPresented: $showPalette, onDismiss: {
            let command = pendingCommand
            pendingCommand = nil
            command?.perform()
        }) {
            WorkspacePalette(commands: workspaceCommands, cancel: { showPalette = false }, execute: {
                pendingCommand = $0
                showPalette = false
            })
        }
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
            .overlay(alignment: .bottomTrailing) {
                if !toastQueue.items.isEmpty {
                    VaultToastStack(items: toastQueue.items, dismiss: { id in
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { toastQueue.dismiss(id) }; scheduleToastExpiry()
                    })
                }
            }
        }
        .task {
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: 5_000_000_000) } catch { break }
                if NSApp.isActive && editing == nil && !showPalette && !showApply && selectedGame != nil && !liveLoading { reloadLive() }
            }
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
        .confirmationDialog("Apply this preset?", isPresented: $showApply, titleVisibility: .visible) {
            Button(applyIncludesLaunchOptions ? "Apply tool and launch options" : "Apply compatibility tool") {
                guard let p = applying else { return }
                attempt {
                    guard let baseline = applyBaseline, account == applyAccount,
                          selectedGame?.id == p.appid else { throw VaultFailure(message: "Selection changed. Review the preset again.") }
                    if applyIncludesLaunchOptions {
                        try Vault.applyFully(p, user: account, expected: baseline)
                        reloadLive()
                        notify("Reopen Steam and check whether NotProton requires a prefix rebuild.", title: "Preset applied", kind: .success)
                    } else {
                        try Vault.apply(p, user: account, expected: baseline)
                        reloadLive()
                        notify("Launch options unchanged. Reopen Steam, paste saved options manually and check whether NotProton requires a prefix rebuild.", title: "Compatibility tool applied", kind: .warning)
                    }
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
                    notify("The saved preset was removed. Steam settings are unchanged.", title: "Preset deleted", kind: .success)
                }
            }
        } message: {
            Text("The saved preset will be deleted from ProtonVault. Steam's current settings will not change.")
        }
    }

    private func toggleSidebar() {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.24)) {
            if !sidebarCollapsed { filter = "" }
            sidebarCollapsed.toggle()
        }
    }
    private func navRow(_ title: String, symbol: String, id: String, game: Game? = nil, soon: Bool = false) -> some View {
        let active = selection == id
        return Button {
            if sidebarCollapsed { toggleSidebar() }
            selection = id
        } label: {
            HStack(spacing: 10) {
                Group {
                    if let game { GameArt(game: game, size: 32) }
                    else { Image(systemName: symbol).font(.system(size: 19, weight: .medium)) }
                }.frame(width: 38, height: 38)
                    .background(active ? Color.white.opacity(0.16) : Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 13))
                if !sidebarCollapsed {
                    Text(title).font(.callout.weight(active ? .semibold : .regular)).lineLimit(1)
                    Spacer(minLength: 0)
                    if soon { Text("Soon").font(.caption2.weight(.semibold)).foregroundStyle(active ? Color.white : VaultStyle.blue) }
                }
            }
            .foregroundStyle(active ? Color.white : Color.primary)
            .padding(.horizontal, 6).frame(maxWidth: .infinity, alignment: sidebarCollapsed ? .center : .leading).frame(height: 48)
            .background(active ? VaultStyle.blue.opacity(0.88) : Color.clear, in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(active ? VaultStyle.blue.opacity(0.85) : .clear))
            .shadow(color: active ? VaultStyle.blue.opacity(0.16) : .clear, radius: 3)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: active)
            .contentShape(Rectangle())
        }.buttonStyle(.plain).help(title).accessibilityLabel(title)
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
                if !searchTipDismissed {
                    searchTip.transition(.opacity.combined(with: .move(edge: .top)))
                }
                dashboardHeader
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 12), count: 3), spacing: 12) {
                    metric("Installed games", value: String(games.filter { $0.id != "228980" }.count), symbol: "gamecontroller")
                    metric("Saved presets", value: String(presets.count), symbol: "square.stack.3d.up")
                    metric("Games with presets", value: String(Set(presets.map(\.appid)).count), symbol: "checkmark.circle")
                }
                dashboardLibrary
                Text("Settings").font(.title2.weight(.semibold))
                panel {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 12) {
                            Image(systemName: "puzzlepiece.extension").frame(width: 24).foregroundStyle(.secondary)
                            Text("NotProton").font(.callout.weight(.medium))
                            Spacer()
                            Text(installed ? "Installed" : "Not installed").font(.callout).foregroundStyle(.secondary)
                            Button(installed ? "Reinstall" : "Install") { installPlugin() }
                                .buttonStyle(.bordered)
                        }.padding(.vertical, 12)
                        Divider()
                        HStack(spacing: 12) {
                            Image(systemName: "person.crop.circle").frame(width: 24).foregroundStyle(.secondary)
                            Text("Steam account").font(.callout.weight(.medium))
                            Spacer()
                            Picker("Steam account", selection: $account) {
                                Text("Choose account").tag("")
                                ForEach(accounts, id: \.self) { Text(Vault.accountLabel($0)).tag($0) }
                            }.labelsHidden().frame(maxWidth: 250)
                        }.padding(.vertical, 12)
                        Divider()
                        HStack(spacing: 12) {
                            Image(systemName: "paintbrush").frame(width: 24).foregroundStyle(.secondary)
                            Text("Appearance").font(.callout.weight(.medium))
                            Spacer()
                            Picker("Appearance", selection: $appearance) {
                                Text("System").tag("system")
                                Text("Light").tag("light")
                                Text("Dark").tag("dark")
                            }.labelsHidden().pickerStyle(.segmented).frame(width: 220)
                        }.padding(.vertical, 12)
                        if !hiddenGames.isEmpty {
                            Divider()
                            HStack(spacing: 12) {
                                Image(systemName: "eye.slash").frame(width: 24).foregroundStyle(.secondary)
                                Text("Hidden games").font(.callout.weight(.medium))
                                Spacer()
                                Menu("\(hiddenGames.count) hidden") {
                                    ForEach(hiddenGames) { game in Button("Unhide " + game.name) { setHidden(game, false) } }
                                    Divider()
                                    Button("Unhide all") { hiddenGameStorage = "" }
                                }.frame(maxWidth: 250)
                            }.padding(.vertical, 12)
                        }
                    }.padding(.vertical, -8)
                }
            }.padding(26).frame(maxWidth: 1100, alignment: .leading).frame(maxWidth: .infinity, alignment: .center).floatingScrollbar()
        }
    }

    private var recentGames: [Game] {
        recentGameStorage.split(separator: ",").compactMap { id in library.first { $0.id == String(id) } }
    }
    private func rememberGame(_ id: String) {
        var ids = recentGameStorage.split(separator: ",").map(String.init).filter { $0 != id }
        ids.insert(id, at: 0)
        recentGameStorage = ids.prefix(8).joined(separator: ",")
    }
    private var searchTip: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass").font(.title2).foregroundStyle(VaultStyle.blue)
            VStack(alignment: .leading, spacing: 4) {
                Text("Quick Search").font(.callout.bold())
                Text("Search games, presets and actions with ⌘K or the sidebar search button.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) { searchTipDismissed = true } } label: {
                Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).frame(width: 30, height: 30)
            }.buttonStyle(.plain).help("Dismiss this tip permanently").accessibilityLabel("Dismiss search tip")
        }.padding(13).background(VaultStyle.blue.opacity(0.07), in: RoundedRectangle(cornerRadius: 13))
            .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(VaultStyle.blue.opacity(0.35)))
    }
    private var dashboardHeader: some View {
        Text("Library").font(.system(size: 28, weight: .semibold))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var dashboardLibrary: some View {
        let recent = recentGames
        let displayed = recent.isEmpty ? Array(library.prefix(6)) : Array(recent.prefix(6))
        return VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(recent.isEmpty ? "Games" : "Recently opened").font(.title2.weight(.semibold))
                Spacer()
                Button { showPalette = true } label: { Label("Browse", systemImage: "arrow.right") }.buttonStyle(VaultActionStyle())
            }
            if displayed.isEmpty {
                panel { Label("No games detected. Refresh your Steam library.", systemImage: "gamecontroller").foregroundStyle(.secondary) }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 245), spacing: 16)], spacing: 12) {
                    ForEach(displayed) { game in
                        DashboardGameCard(game: game, count: presets.filter { $0.appid == game.id }.count) { selection = game.id }
                            .contextMenu { gameQuickActions(game) }
                    }
                }
            }
        }
    }
    private func launchGame(_ game: Game) {
        if selectedGame?.id == game.id, let status = prefixStatus, status.inProgress || status.needsRebuild || status.rebuild == "failed" {
            notify("Review the NotProton prefix status before launching this game.", title: "Prefix requires attention", kind: .warning)
            return
        }
        guard games.contains(where: { $0.id == game.id }), SteamStore.valid(game.id),
              let url = URL(string: "steam://run/" + game.id) else { return }
        openInSteam(url, failure: "Steam could not launch this game.")
    }
    private func openSteam(_ game: Game) {
        if let url = URL(string: "steam://nav/games/details/" + game.id) {
            openInSteam(url, failure: "Steam could not open this game page.")
        }
    }
    private func copyOptions(_ preset: Preset) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(preset.launch_options, forType: .string)
        notify("Paste them manually into Steam → Properties → General.", title: "Launch options copied", kind: .info)
    }
    private func captureQuick(_ game: Game) {
        guard !account.isEmpty else { notify("Select a Steam account in Overview first.", title: "Steam account required", kind: .warning); return }
        if selection == game.id, let live, live.appid == game.id, liveError == nil {
            var copy = live; copy.id = UUID(); editing = copy
        } else {
            pendingCaptureGame = game.id
            if selection == game.id { reloadLive() } else { selection = game.id }
        }
    }
    @ViewBuilder private func gameQuickActions(_ game: Game) -> some View {
        Button { selection = game.id; tab = "Presets" } label: { Label("View presets", systemImage: "square.stack.3d.up") }
        Button { launchGame(game) } label: { Label("Launch Game", systemImage: "play.fill") }.disabled(!games.contains { $0.id == game.id })
        Button { openSteam(game) } label: { Label("Open in Steam", systemImage: "arrow.up.right.square") }
        Divider()
        Button { captureQuick(game) } label: { Label("Capture current configuration", systemImage: "camera") }.disabled(account.isEmpty)
        Button { importPreset(for: game) } label: { Label("Import preset…", systemImage: "square.and.arrow.down") }
        Button { setHidden(game, true) } label: { Label("Hide game", systemImage: "eye.slash") }
        let saved = presets.filter { $0.appid == game.id }
        if !saved.isEmpty {
            Menu("Copy launch options") {
                ForEach(saved) { p in Button(p.name) { copyOptions(p) } }
            }
            Menu("Edit preset") {
                ForEach(saved) { p in Button(p.name) { editing = p } }
            }
        }
    }
    private var workspaceCommands: [WorkspaceCommand] {
        var items: [WorkspaceCommand] = [
            .init(id: "home", title: "Overview", subtitle: "Workspace", icon: "house", keywords: "dashboard settings appearance account", perform: { selection = "home" }),
            .init(id: "refresh", title: "Refresh library", subtitle: "Steam games and accounts", icon: "arrow.clockwise", keywords: "reload sync", perform: refresh),
            .init(id: "integration", title: "NotProton integration", subtitle: "Workspace", icon: "puzzlepiece.extension", keywords: "plugin install", perform: { selection = "plugin" })
        ]
        items.append(.init(id: "preview-notifications", title: "Preview notifications", subtitle: "Show sample notifications without changing anything", icon: "bell.badge", keywords: "test demo toast", perform: {
            notify("This is a sample confirmation.", title: "Preset saved · Preview", kind: .success)
            notify("This is a sample information message.", title: "Launch options copied · Preview", kind: .info)
            notify("This is a sample persistent warning.", title: "Prefix warning · Preview", kind: .warning)
        }))
        if let game = selectedGame {
            items.append(.init(id: "capture-current", title: "Capture current configuration", subtitle: game.name, icon: "camera", keywords: "save preset", perform: { captureQuick(game) }))
            items.append(.init(id: "import-current", title: "Import preset", subtitle: game.name, icon: "square.and.arrow.down", keywords: "json", perform: { importPreset(for: game) }))
        }
        let ordered = recentGames + library.filter { game in !recentGames.contains(game) }
        for game in ordered {
            items.append(.init(id: "game-" + game.id, title: game.name, subtitle: "Open game · " + String(presets.filter { $0.appid == game.id }.count) + " presets", icon: "gamecontroller", keywords: "library", perform: { selection = game.id }))
            if games.contains(where: { $0.id == game.id }) {
                items.append(.init(id: "launch-" + game.id, title: "Launch Game", subtitle: game.name, icon: "play.fill", keywords: "play start", perform: { launchGame(game) }))
            }
            items.append(.init(id: "steam-" + game.id, title: "Open in Steam", subtitle: game.name, icon: "arrow.up.right.square", keywords: "steam", perform: { openSteam(game) }))
        }
        for p in presets {
            items.append(.init(id: "edit-" + p.id.uuidString, title: "Edit " + p.name, subtitle: p.game_name, icon: "slider.horizontal.3", keywords: "preset configuration", perform: { editing = p }))
            items.append(.init(id: "copy-" + p.id.uuidString, title: "Copy " + p.name, subtitle: p.game_name, icon: "doc.on.doc", keywords: "launch options preset", perform: { copyOptions(p) }))
        }
        return items
    }

    private func metric(_ label: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 20, weight: .medium))
                    .foregroundStyle(VaultStyle.blue).frame(width: 36, height: 36)
                    .background(VaultStyle.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 9))
                Text(value).font(.system(size: 26, weight: .bold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.65)
                Spacer(minLength: 0)
            }
            Text(label).font(.callout.weight(.medium)).foregroundStyle(.secondary)
                .lineLimit(2).frame(height: 32, alignment: .topLeading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }.padding(15)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .background(VaultStyle.surface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(VaultStyle.stroke))
    }

    private var pluginPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 21) {
                Text("NotProton").font(.system(size: 28, weight: .semibold))
                panel {
                    HStack(spacing: 16) {
                        Image(systemName: "puzzlepiece.extension").font(.system(size: 29))
                            .foregroundStyle(VaultStyle.blue).frame(width: 46)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(installed ? "Installed" : "Not installed").font(.headline)
                            Text(installed ? "Restart Steam after reinstalling."
                                           : "Adds a marker to NotProton compatibility settings.")
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button(installed ? "Reinstall Plugin" : "Install Plugin") { installPlugin() }
                            .buttonStyle(VaultActionStyle(primary: true))
                    }
                }
                panel {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Integration details").font(.headline)
                        Text("The plugin adds a marker to NotProton. Presets are managed in ProtonVault.")
                        Text("After installation, restart Steam to load the updated plugin configuration.")
                            .foregroundStyle(.secondary)
                    }
                }
                steamSection
            }.frame(maxWidth: 850, alignment: .leading).padding(26).floatingScrollbar()
        }
    }

    @ViewBuilder private var steamSection: some View {
        Text("Steam").font(.system(size: 28, weight: .semibold)).padding(.top, 8)
        panel {
            HStack(spacing: 16) {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 26))
                    .foregroundStyle(VaultStyle.blue).frame(width: 46)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Cycle Steam").font(.headline)
                    Text(steamTaskStatus ?? "Starts Steam once so plugin and marker changes take effect, then closes it again.")
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button("Cycle Steam") { cycleSteam() }
                    .buttonStyle(VaultActionStyle())
                    .disabled(steamTaskStatus != nil)
                    .help("Open Steam, wait a few seconds, then quit it. Disabled until Steam has quit.")
            }
        }
        panel {
            HStack(spacing: 16) {
                Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 26))
                    .foregroundStyle(VaultStyle.blue).frame(width: 46)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Launch Steam with live settings").font(.headline)
                    Text("Launch Game and Open in Steam start Steam with \(SteamProcess.debuggingArgument), restarting Steam first if it is running without it, so ProtonVault can read current settings while Steam is open.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Text("While Steam runs this way, other programs on this Mac can control the Steam client through a local port.")
                        .font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("Launch Steam with live settings", isOn: $steamDebugLaunch)
                    .labelsHidden().toggleStyle(.switch)
            }
        }
        panel {
            MarkerChecklist(games: library.filter { game in games.contains { $0.id == game.id } }, account: account,
                            onFailure: { notify($0) }, onChange: reloadLive)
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
                Text("Community sharing is not available yet. Nothing is uploaded automatically.")
                    .foregroundStyle(.secondary)
            }.frame(maxWidth: 850, alignment: .leading).padding(26).floatingScrollbar()
        }
    }

    private func gamePage(_ game: Game) -> some View {
        let saved = presets.filter { $0.appid == game.id }
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                gameHero(game)
                VStack(alignment: .leading, spacing: 20) {
                VaultTabBar(selection: $tab)

                prefixNotice(game)

                Group {
                if tab == "Presets" {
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
                                    Text("Capture current Steam settings or import a preset.")
                                        .font(.callout).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity).padding(.vertical, 35)
                            } else {
                                ForEach(saved) { p in presetCard(p) }
                            }
                    }
                } else if tab == "Configuration" {
                    panel {
                        VStack(alignment: .leading, spacing: 13) {
                            Text("Current Configuration").font(.title2.bold())

                            if let live = live, live.appid == game.id {
                                Text("Compatibility tool").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Text(PresetSummary.toolName(live.compat_tool)).font(.headline).textSelection(.enabled)
                                if let liveError { Label(liveError, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange) }
                                else if liveFromDisk {
                                    Label("Read from Steam's saved files because Steam's live interface is unavailable. Changes made since Steam started may be missing.", systemImage: "internaldrive")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                PresetSummaryView(preset: live)
                                Divider()
                                Text("Launch options").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                Text(live.launch_options.isEmpty ? "(empty)" : live.launch_options)
                                    .font(.system(.callout, design: .monospaced))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(12)
                                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                                Button { var copy = live; copy.id = UUID(); editing = copy } label: { Label("Save as Preset", systemImage: "plus") }
                                    .buttonStyle(VaultActionStyle(primary: true)).disabled(liveError != nil)
                            } else {
                                Text(liveError ?? "Select a Steam account to read the current configuration.")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else if tab == "Game Info" {
                    gameInfoPage(game, saved: saved)
                } else {
                    panel {
                        VStack(alignment: .leading, spacing: 13) {
                            Text("Notes").font(.title2.weight(.semibold))
                            Text("Notes are local and excluded from exports.")
                                .font(.callout).foregroundStyle(.secondary)
                            TextEditor(text: $noteDraft)
                                .font(.body).frame(minHeight: 220)
                                .padding(6).background(VaultStyle.canvas, in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(VaultStyle.stroke))
                            HStack {
                                Text("\(noteDraft.count) / 10,000").font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button("Save Notes") {
                                    UserDefaults.standard.set(noteDraft, forKey: "ProtonVault.notes.\(game.id)")
                                    notify("Your notes are saved locally.", title: "Notes saved", kind: .success)
                                }
                                .buttonStyle(VaultActionStyle(primary: true))
                                .disabled(noteDraft.count > 10_000)
                            }
                        }
                    }
                }
                }.id(tab)

                }.padding(25).frame(maxWidth: 1100, alignment: .leading)
                    .frame(maxWidth: .infinity, alignment: .center)
            }.frame(maxWidth: .infinity, alignment: .leading).floatingScrollbar()
        }
    }

    private func gameInfoPage(_ game: Game, saved: [Preset]) -> some View {
        let installed = games.contains { $0.id == game.id }
        return VStack(alignment: .leading, spacing: 16) {
            StoreInfoView(snapshot: storeData[game.id], loading: storeLoading) { reloadStore(force: true) }
            Text("Installation").font(.title2.weight(.semibold))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 12), count: 3), spacing: 12) {
                metric("Steam AppID", value: game.id, symbol: "number")
                metric("Saved presets", value: String(saved.count), symbol: "square.stack.3d.up")
                metric("Installation", value: installed ? "Detected" : "Not detected", symbol: "internaldrive")
            }
            panel {
                VStack(alignment: .leading, spacing: 14) {
                    Label("Library details", systemImage: "gamecontroller").font(.headline)
                    LabeledContent("Current runner", value: live.map { PresetSummary.toolName($0.compat_tool) } ?? "Unavailable")
                    Divider()
                    LabeledContent("Prefix status", value: prefixStatus.map { $0.inProgress ? "Rebuilding" : $0.needsRebuild ? "Rebuild required" : $0.rebuild == "failed" ? "Rebuild failed" : "No rebuild required" } ?? "Unavailable")
                }.font(.callout)
            }
            panel {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Game shortcuts", systemImage: "arrow.up.right.square").font(.headline)
                    HStack {
                        Button { if let url = URL(string: "steam://nav/games/details/" + game.id) { NSWorkspace.shared.open(url) } } label: { Label("Open in Steam", systemImage: "gamecontroller") }
                            .buttonStyle(VaultActionStyle(primary: true))
                        Button { if let url = URL(string: "https://store.steampowered.com/app/" + game.id) { NSWorkspace.shared.open(url) } } label: { Label("Store page", systemImage: "arrow.up.right") }
                            .buttonStyle(VaultActionStyle())
                    }
                }
            }
        }
    }

    private func gameHero(_ game: Game) -> some View {
        return ZStack(alignment: .bottomLeading) {
            AsyncSteamArt(appid: game.id, kind: .hero) {
                Color(red: 0.08, green: 0.15, blue: 0.25)
            }
            LinearGradient(stops: [.init(color: .black.opacity(0.08), location: 0), .init(color: .clear, location: 0.30), .init(color: .black.opacity(0.80), location: 0.82), .init(color: .black.opacity(0.95), location: 1)], startPoint: .top, endPoint: .bottom)
            HStack(alignment: .bottom, spacing: 14) {
                GameArt(game: game, size: 62)
                VStack(alignment: .leading, spacing: 7) {
                    Text(game.name).font(.system(size: 32, weight: .bold)).lineLimit(2)
                    if let review = storeData[game.id]?.overall {
                        Label("\(review.percent)% positive · \(review.label)", systemImage: "hand.thumbsup.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(.white)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 8) {
                    Button { launchGame(game) } label: { Label("Launch Game", systemImage: "play.fill") }
                        .buttonStyle(VaultActionStyle(primary: true, accent: Color(red: 0.13, green: 0.55, blue: 0.30)))
                        .disabled(!games.contains { $0.id == game.id })
                        .help("Launch with current Steam settings")
                    HStack(spacing: 8) {
                        markerButton(for: game)
                        Button { openSteam(game) } label: { Label("Open in Steam", systemImage: "arrow.up.right.square") }
                            .buttonStyle(VaultActionStyle(foreground: .white, neutralFill: .white.opacity(0.13)))
                    }
                }
            }.padding(22).foregroundStyle(.white)
        }.frame(height: 270).clipped()
            .overlay(alignment: .top) {
                WindowDragArea().frame(height: 32)
            }
    }

    /// Switches NotProton's per-game ProtonVault marker. Needs the game's current launch options,
    /// so it stays disabled until they have been read, and while Steam is open.
    private func markerButton(for game: Game) -> some View {
        let options = live?.appid == game.id && liveError == nil ? live?.launch_options : nil
        let enabled = options.map(Vault.markerEnabled) ?? false
        return Button { if let options { toggleMarker(game, on: !enabled, expected: options) } } label: {
            Label(enabled ? "Disable Marker" : "Enable Marker", systemImage: enabled ? "bookmark.slash" : "bookmark")
        }
        .buttonStyle(VaultActionStyle(foreground: .white, neutralFill: .white.opacity(0.13)))
        .disabled(account.isEmpty || options == nil || Vault.steamRunning)
        .help(Vault.steamRunning ? "Quit Steam completely to change the ProtonVault marker"
                                 : "Flips NotProton's ProtonVault marker switch for this game by editing its Steam launch options")
    }

    private func presetHeading(_ count: Int) -> some View {
        HStack(spacing: 9) {
            Text("Presets").font(.title2.weight(.semibold))
            Text("\(count)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Color.primary.opacity(0.07), in: Capsule())
        }
    }

    private func presetButtons(_ game: Game) -> some View {
        HStack(spacing: 12) {
            Button { importPreset(for: game) } label: {
                Label("Import", systemImage: "square.and.arrow.down")
            }.buttonStyle(VaultActionStyle())
            Button { if let live, live.appid == game.id, liveError == nil { var copy = live; copy.id = UUID(); editing = copy } } label: {
                Label("Capture Current", systemImage: "plus")
            }.buttonStyle(VaultActionStyle(primary: true)).disabled(live == nil || liveError != nil || live?.appid != game.id)
        }
    }

    private func presetCard(_ preset: Preset) -> some View {
        let matches = liveError == nil && (live.map {
            $0.appid == preset.appid && $0.launch_options == preset.launch_options
            && $0.compat_tool == preset.compat_tool
        } ?? false)
        let expanded = expandedPresets.contains(preset.id)
        let summary = PresetSummary(preset)
        return VStack(alignment: .leading, spacing: 16) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    if expanded { expandedPresets.remove(preset.id) }
                    else { expandedPresets.insert(preset.id) }
                }
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .center, spacing: 12) {
                        presetGlyph(matches)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(preset.name).font(.title3.bold())
                            Text(PresetSummary.toolName(preset.compat_tool))
                                .font(.callout).foregroundStyle(.secondary)
                            if matches {
                                Label("Matches current Steam settings", systemImage: "checkmark.circle")
                                    .font(.caption).foregroundStyle(VaultStyle.blue)
                            }
                        }
                        Spacer(minLength: 8)
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(VaultStyle.blue)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 8) {
                        ForEach([summary.cpu[0], summary.graphics[0], summary.graphics[2], summary.graphics[3], summary.graphics[1], summary.graphics[4]]) { item in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.label).font(.caption).foregroundStyle(.secondary)
                                Text(item.value).font(.callout.weight(.semibold))
                                    .foregroundStyle(item.color)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                            .overlay(alignment: .leading) {
                                if ["Enabled", "Disabled", "Unknown"].contains(item.value) {
                                    RoundedRectangle(cornerRadius: 2).fill(item.color).frame(width: 3).padding(.vertical, 5)
                                }
                            }
                        }
                    }
                    Text(expanded ? "Hide full configuration" : "Show full configuration")
                        .font(.caption.weight(.medium)).foregroundStyle(VaultStyle.blue)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(expanded ? "Collapse " + preset.name : "Expand " + preset.name)
            if expanded {
                Divider()
                if !preset.compat_tool.isEmpty {
                    LabeledContent("Tool identifier", value: preset.compat_tool)
                        .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
                PresetSummaryView(preset: preset)
                Divider()
                Text("Raw launch options").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(preset.launch_options.isEmpty ? "No launch options" : preset.launch_options)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
            }
            HStack {
                Button {
                    copyOptions(preset)
                } label: { Label("Copy Launch Options", systemImage: "doc.on.doc") }.buttonStyle(VaultActionStyle())
                Spacer()
                presetActions(preset, matches: matches)
            }
        }
        .padding(18)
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

    private func presetActions(_ preset: Preset, matches: Bool) -> some View {
        HStack(spacing: 10) {
            let canApply = !account.isEmpty && live != nil && liveError == nil && !Vault.steamRunning
            let toolDiffers = live?.compat_tool != preset.compat_tool
            let optionsDiffer = live.map { Vault.launchOptionsToApply(preset, current: $0.launch_options) != $0.launch_options } ?? false
            Button { confirmApply(preset, includingLaunchOptions: true) } label: {
                Label("Apply Preset", systemImage: "play")
            }
            .buttonStyle(VaultActionStyle(primary: true))
            .disabled(!canApply || !(toolDiffers || optionsDiffer))
            .help(account.isEmpty ? "Select a Steam account first" : "Quit Steam before applying. Writes this preset's compatibility tool and launch options to Steam.")
            Menu {
                Button("Apply Tool Only") { confirmApply(preset, includingLaunchOptions: false) }
                    .disabled(!canApply || preset.compat_tool.isEmpty || !toolDiffers)
                Button("Copy Launch Options") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(preset.launch_options, forType: .string)
                    notify("Paste into Steam → Properties → General → Launch Options.", title: "Launch options copied", kind: .info)
                }
                Button("Edit") { editing = preset }
                Button("Export…") { exportPreset(preset) }
                Divider()
                Button("Delete…", role: .destructive) {
                    deleting = preset
                    showDelete = true
                }
            } label: {
                Image(systemName: "ellipsis").frame(width: 38, height: 40).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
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

    private func reloadStore(force: Bool = false) {
        storeTask?.cancel()
        storeLoading = false
        guard let game = selectedGame else { return }
        if storeData[game.id] == nil { storeData[game.id] = SteamStore.cached(game.id) }
        if !force, let cached = storeData[game.id], cached.overall != nil, cached.details != nil, Date().timeIntervalSince(cached.fetched) < 21_600 { return }
        storeLoading = true
        storeTask = Task { @MainActor in
            let result = await SteamStore.fetch(game.id, force: force)
            guard !Task.isCancelled, selectedGame?.id == game.id else { return }
            if let result { storeData[game.id] = result }
            storeLoading = false
        }
    }

    private func reloadLive() {
        liveTask?.cancel()
        let steamWasRunning = Vault.steamRunning
        let key = account + ":" + (selectedGame?.id ?? "") + ":" + String(steamWasRunning)
        if key != prefixKey {
            prefixTask?.cancel()
            prefixKey = key
            prefixBusy = false
            prefixNextCheck = .distantPast
            prefixStatus = nil
            prefixStatusUnavailable = false
        }
        // Preserve the last verified snapshot during routine polling.
        // Clear it immediately when the account, game or Steam mode changes.
        if key != liveKey {
            liveKey = key
            live = nil
            liveError = nil
        }
        liveLoading = false
        guard let game = selectedGame, !account.isEmpty else { return }
        let selectedAccount = account
        liveLoading = true
        liveTask = Task { @MainActor in
            do {
                let snapshot: Preset
                var fromDisk = false
                if steamWasRunning {
                    do { snapshot = try await LiveSteam.capture(game, user: selectedAccount) }
                    catch is LiveSteam.InterfaceUnavailable {
                        // Steam is open without its debugging interface. Its saved files are the
                        // next best source, though they can lag behind changes made this session.
                        snapshot = try await Task.detached(priority: .utility) { try Vault.capture(game, user: selectedAccount) }.value
                        fromDisk = true
                    }
                } else {
                    snapshot = try await Task.detached(priority: .utility) { try Vault.capture(game, user: selectedAccount) }.value
                }
                guard !Task.isCancelled, liveKey == key, account == selectedAccount, selectedGame?.id == game.id else { return }
                guard Vault.steamRunning == steamWasRunning else { reloadLive(); return }
                if liveFromDisk != fromDisk { liveFromDisk = fromDisk }
                if live?.appid != snapshot.appid || live?.game_name != snapshot.game_name ||
                    live?.launch_options != snapshot.launch_options || live?.compat_tool != snapshot.compat_tool ||
                    live?.executable_name != snapshot.executable_name || live?.default_snapshot != snapshot.default_snapshot {
                    live = snapshot
                }
                if liveError != nil { liveError = nil }
                liveLoading = false
                if pendingCaptureGame == game.id {
                    pendingCaptureGame = nil
                    guard editing == nil else { return }
                    var copy = snapshot
                    copy.id = UUID()
                    editing = copy
                }
                if Vault.steamRunning && !prefixBusy && Date() >= prefixNextCheck {
                    prefixBusy = true
                    prefixTask = Task { @MainActor in
                        defer {
                            if !Task.isCancelled && prefixKey == key { prefixBusy = false }
                        }
                        do {
                            let status = try await LiveSteam.prefixStatus(game, user: selectedAccount)
                            guard !Task.isCancelled, liveKey == key, account == selectedAccount, selectedGame?.id == game.id, Vault.steamRunning == steamWasRunning else { return }
                            prefixStatus = status
                            prefixStatusUnavailable = false
                            prefixNextCheck = Date().addingTimeInterval(status.inProgress ? 3 : 15)
                        } catch {
                            guard !Task.isCancelled, liveKey == key, account == selectedAccount, selectedGame?.id == game.id else { return }
                            prefixStatus = nil
                            prefixStatusUnavailable = true
                            prefixNextCheck = Date().addingTimeInterval(30)
                        }
                    }
                } else if !Vault.steamRunning { prefixStatusUnavailable = true }
            } catch {
                guard !Task.isCancelled, liveKey == key, account == selectedAccount, selectedGame?.id == game.id else { return }
                let message = "Unable to verify current settings: " + error.localizedDescription
                if liveError != message { liveError = message }
                liveLoading = false
                if pendingCaptureGame == game.id { pendingCaptureGame = nil; notify(message) }
            }
        }
    }
    private func confirmApply(_ preset: Preset, includingLaunchOptions: Bool) {
        applyBaseline = live
        applyAccount = account
        applying = preset
        applyIncludesLaunchOptions = includingLaunchOptions
        showApply = true
    }
    private var applyPreview: String {
        guard let old = applyBaseline, let new = applying else { return "Current configuration unavailable." }
        var launchOptions: String
        if applyIncludesLaunchOptions {
            let updated = Vault.launchOptionsToApply(new, current: old.launch_options)
            launchOptions = updated == old.launch_options ? "Unchanged"
                : "will be replaced with:\n" + (updated.isEmpty ? "(empty)" : updated)
            let warnings = updated == old.launch_options ? [] : LaunchOptionReview.warnings(for: updated)
            if !warnings.isEmpty {
                launchOptions += "\n\nCheck before applying:\n" + warnings.map { "• " + $0 }.joined(separator: "\n")
            }
        } else {
            launchOptions = "protected; no automatic changes. Copy the saved string and paste it manually in Steam."
        }
        return "Account: " + Vault.accountLabel(applyAccount) + "\nGame: " + new.game_name
            + "\nCompatibility tool: " + (old.compat_tool == new.compat_tool ? "Unchanged" : "\(old.compat_tool) → \(new.compat_tool)")
            + "\nLaunch options: " + launchOptions
            + "\n\nSteam must be closed. Backups are created before writing. Tool changes may require a manual prefix rebuild."
            + (applyIncludesLaunchOptions ? " Launch options can run commands, so read them before applying a preset you did not make." : "")
    }

    private func persistPreset(_ changed: Preset) {
        attempt {
            var updated = presets.filter { $0.id != changed.id }
            updated.append(changed)
            try Vault.save(updated)
            presets = updated
            editing = nil
            notify("Your configuration is saved locally.", title: "Preset saved", kind: .success)
        }
    }
    private func refresh() {
        SteamArtwork.invalidate()
        games = Vault.games()
        accounts = Vault.users()
        if !account.isEmpty && !accounts.contains(account) { account = "" }
        installed = FileManager.default.fileExists(atPath: Vault.plugin.path)
        reloadLive()
    }
    private func notify(_ message: String, title: String = "Action unsuccessful", kind: ToastKind = .error) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) {
            toastQueue.add(kind, title: title, message: message)
        }
        scheduleToastExpiry()
    }
    private func scheduleToastExpiry() {
        toastExpiryTask?.cancel()
        guard let deadline = toastQueue.items.compactMap({ item in
            item.kind.duration.map { item.created.addingTimeInterval($0) }
        }).min() else { return }
        toastExpiryTask = Task { @MainActor in
            let delay = max(0, deadline.timeIntervalSinceNow)
            do { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000) + 1_000_000) } catch { return }
            guard !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.20)) { toastQueue.expire(at: Date()) }
            scheduleToastExpiry()
        }
    }
    private func attempt(_ action: () throws -> Void) {
        do { try action() } catch { notify(error.localizedDescription) }
    }
    private func toggleMarker(_ game: Game, on: Bool, expected: String) {
        attempt {
            guard selectedGame?.id == game.id else { throw VaultFailure(message: "Selection changed. Try again.") }
            try Vault.setMarker(on, game: game, user: account, expected: expected)
            reloadLive()
            notify("A backup of the Steam settings file was saved next to it. Reopen Steam to see the switch.", title: on ? "ProtonVault marker enabled" : "ProtonVault marker disabled", kind: .success)
        }
    }
    /// Runs one Steam restart at a time, reporting failures and refreshing the current configuration after.
    private func runSteamTask(_ task: @escaping @MainActor () async throws -> Void) {
        guard steamTaskStatus == nil else {
            notify("Steam is still being restarted. Try again in a moment.", title: "Steam is busy", kind: .warning)
            return
        }
        steamTaskStatus = "Starting…"
        Task { @MainActor in
            defer { steamTaskStatus = nil; reloadLive() }
            do { try await task() } catch { notify(error.localizedDescription) }
        }
    }
    /// Starts Steam once so it loads changes that need a restart, then leaves it closed.
    private func cycleSteam() {
        runSteamTask {
            steamTaskStatus = "Closing Steam…"
            try await SteamProcess.quit()
            steamTaskStatus = "Opening Steam…"
            try await SteamProcess.launch()
            steamTaskStatus = "Steam is open. Closing it in a few seconds…"
            try? await Task.sleep(nanoseconds: Self.cycleOpenDuration)
            steamTaskStatus = "Closing Steam…"
            try await SteamProcess.quit()
            notify("Steam was started once and is now closed.", title: "Steam cycled", kind: .success)
        }
    }
    /// Opens a steam:// link. With "Launch Steam with live settings" on, first makes sure Steam is
    /// running with its debugging interface, restarting it if it is not.
    private func openInSteam(_ url: URL, failure: String) {
        func open() { if !NSWorkspace.shared.open(url) { notify(failure) } }
        guard steamDebugLaunch else { open(); return }
        runSteamTask {
            steamTaskStatus = "Checking Steam…"
            if await !LiveSteam.interfaceAvailable() {
                if Vault.steamRunning {
                    notify("Steam is running without live settings, so it is being restarted first.", title: "Restarting Steam", kind: .info)
                    steamTaskStatus = "Closing Steam…"
                    try await SteamProcess.quit()
                }
                steamTaskStatus = "Opening Steam with live settings…"
                try await SteamProcess.launch(arguments: [SteamProcess.debuggingArgument])
                // Steam drops links that arrive while it is still starting up.
                let ready = await SteamProcess.wait(upTo: Self.clientReadyTimeout, checkingEvery: 1, until: LiveSteam.clientReady)
                if !ready {
                    notify("Steam started, but it was not ready for live settings within \(Int(Self.clientReadyTimeout)) seconds. It may be updating or waiting for sign-in.", title: "Live settings unavailable", kind: .warning)
                }
            }
            open()
        }
    }
    private func installPlugin() {
        attempt {
            try Vault.install()
            installed = true
            notify("Restart Steam to load the ProtonVault marker.", title: "Plugin installed", kind: .warning)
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
            try Vault.validatePreset(value, appid: game.id)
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
            notify("Your JSON file is ready to share.", title: "Preset exported", kind: .success)
        }
    }
}
