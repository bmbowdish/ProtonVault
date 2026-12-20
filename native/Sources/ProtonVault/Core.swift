import Foundation
import AppKit

struct Game: Identifiable, Hashable { let id: String; let name: String }
struct Preset: Codable, Identifiable {
    var schema = "protonvault.preset.v1"
    var appid: String
    var game_name: String
    var name: String
    var launch_options: String
    var compat_tool: String
    var executable_name: String
    var id = UUID()
    var default_snapshot: [String: String]? = nil
}
struct VaultFailure: LocalizedError { let message: String; var errorDescription: String? { message } }
struct VDF {
    struct Token { let value: String; let range: Range<String.Index>; let brace: Bool }
    let source: String
    var fields: [[String]: Token] = [:]
    var blockEnds: [[String]: String.Index] = [:]
    init(_ source: String) throws {
        self.source = source
        let regex = try NSRegularExpression(pattern: #"//[^\r\n]*|"(?:\\.|[^"\\])*"|[{}]|[^\s{}"]+"#)
        let matches = regex.matches(in: source, range: NSRange(source.startIndex..., in: source))
        var tokens: [Token] = []
        var end = source.startIndex
        for match in matches {
            guard let r = Range(match.range, in: source) else { continue }
            guard source[end..<r.lowerBound].allSatisfy({ $0.isWhitespace }) else { throw VaultFailure(message: "Unsupported Steam file syntax.") }
            end = r.upperBound
            let raw = String(source[r])
            if raw.hasPrefix("//") { continue }
            let quoted = raw.hasPrefix("\"")
            let value = quoted ? String(raw.dropFirst().dropLast()).replacingOccurrences(of: #"\\(["\\])"#, with: "$1", options: .regularExpression) : raw
            tokens.append(Token(value: value, range: r, brace: !quoted && (raw == "{" || raw == "}")))
        }
        guard source[end...].allSatisfy({ $0.isWhitespace }) else { throw VaultFailure(message: "Incomplete Steam file.") }
        var i = 0
        func parse(_ path: [String], _ nested: Bool) throws {
            while i < tokens.count {
                let key = tokens[i]; i += 1
                if key.brace {
                    if key.value == "}" && nested { blockEnds[path] = key.range.lowerBound; return }
                    throw VaultFailure(message: "Invalid Steam configuration.")
                }
                guard i < tokens.count else { throw VaultFailure(message: "Missing Steam value.") }
                let value = tokens[i]; i += 1
                let p = path + [key.value.lowercased()]
                if value.brace {
                    guard value.value == "{" else { throw VaultFailure(message: "Invalid Steam block.") }
                    try parse(p, true)
                } else { fields[p] = value }
            }
            if nested { throw VaultFailure(message: "Unclosed Steam block.") }
        }
        try parse([], false)
    }
    func value(_ path: [String]) -> String? { fields[path.map { $0.lowercased() }]?.value }
    func replacing(_ path: [String], with value: String) throws -> String {
        guard !value.contains("\0"), !path.isEmpty else { throw VaultFailure(message: "Invalid setting.") }
        func quote(_ text: String) -> String {
            "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        }
        let normalized = path.map { $0.lowercased() }
        var result = source
        if let token = fields[normalized] {
            result.replaceSubrange(token.range, with: quote(value))
        } else {
            // Insert only below a known existing parent; do not reconstruct the file.
            guard let parentCount = (1..<path.count).reversed().first(where: {
                blockEnds[Array(normalized.prefix($0))] != nil
            }), let end = blockEnds[Array(normalized.prefix(parentCount))] else {
                throw VaultFailure(message: "Steam settings block not found.")
            }
            guard !(parentCount..<path.count - 1).contains(where: {
                fields[Array(normalized.prefix($0 + 1))] != nil
            }) else { throw VaultFailure(message: "Steam setting conflicts with a scalar.") }
            guard blockEnds[normalized] == nil else { throw VaultFailure(message: "Steam setting conflicts with a block.") }
            var fragment = quote(path.last!) + " " + quote(value) + "\n"
            for part in path[parentCount..<path.count - 1].reversed() {
                fragment = quote(part) + "\n{\n" + fragment + "}\n"
            }
            result.insert(contentsOf: "\n" + fragment, at: end)
        }
        guard try VDF(result).value(path) == value else { throw VaultFailure(message: "Steam setting verification failed.") }
        return result
    }
}
enum Vault {
    static let fm = FileManager.default
    static let support = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
    static let steam = support.appendingPathComponent("Steam")
    static let store = support.appendingPathComponent("ProtonVault/native-presets.json")
    static let plugin = support.appendingPathComponent("notproton/plugins/90-protonvault.conf")
    static let appRoot = ["UserLocalConfigStore","Software","Valve","Steam","apps"]
    static let toolRoot = ["InstallConfigStore","Software","Valve","Steam","CompatToolMapping"]
    static func users() -> [String] {
        ((try? fm.contentsOfDirectory(atPath: steam.appendingPathComponent("userdata").path)) ?? []).filter {
            !$0.isEmpty && $0.allSatisfy(\.isNumber) && fm.fileExists(atPath: local($0).path)
        }.sorted()
    }
    static func accountLabel(_ user: String) -> String {
        guard let records = try? read(steam.appendingPathComponent("config/loginusers.vdf")) else { return "Steam account " + user }
        return accountLabel(user, records: records)
    }
    static func accountLabel(_ user: String, records: VDF) -> String {
        guard let id = UInt32(user) else { return "Steam account " + user }
        let path = ["users", String(76561197960265728 + UInt64(id))]
        let persona = records.value(path + ["PersonaName"]) ?? ""
        let name = records.value(path + ["AccountName"]) ?? ""
        if !persona.isEmpty && !name.isEmpty && persona != name { return persona + " (" + name + ")" }
        if !persona.isEmpty { return persona }
        if !name.isEmpty { return name }
        return "Steam account " + user
    }
    static func local(_ user: String) -> URL { steam.appendingPathComponent("userdata/\(user)/config/localconfig.vdf") }
    static var config: URL { steam.appendingPathComponent("config/config.vdf") }
    static func read(_ url: URL) throws -> VDF { try VDF(String(contentsOf: url, encoding: .utf8)) }
    static func games() -> [Game] {
        var roots = [steam]
        if let libs = try? read(steam.appendingPathComponent("steamapps/libraryfolders.vdf")) {
            for (key, token) in libs.fields where key.count == 3 && key.first == "libraryfolders" && key.last == "path" { roots.append(URL(fileURLWithPath: token.value)) }
        }
        var result: [String: Game] = [:]
        for root in roots {
            let folder = root.appendingPathComponent("steamapps")
            for file in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.lastPathComponent.hasPrefix("appmanifest_") && file.pathExtension == "acf" {
                if let v = try? read(file), let id = v.value(["AppState","appid"]), let name = v.value(["AppState","name"]) { result[id] = Game(id: id, name: name) }
            }
        }
        return result.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
    static func capture(_ game: Game, user: String) throws -> Preset {
        guard users().contains(user) else { throw VaultFailure(message: "Select a Steam account.") }
        let v = try read(local(user))
        let c = try read(config)
        let tool = c.value(toolRoot + [game.id,"name"]) ?? ""
        return Preset(appid: game.id, game_name: game.name, name: "", launch_options: v.value(appRoot + [game.id,"LaunchOptions"]) ?? "", compat_tool: tool, executable_name: "", default_snapshot: PresetSummary.localDefaults(tool))
    }
    static func validatePreset(_ p: Preset, appid: String? = nil) throws {
        guard p.schema == "protonvault.preset.v1",
              UInt32(p.appid) != nil, p.appid.allSatisfy({ $0.isASCII && $0.isNumber }),
              appid == nil || p.appid == appid,
              !p.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !p.game_name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !p.executable_name.contains("/"), !p.executable_name.contains("\\"),
              !p.compat_tool.contains("/"), !p.compat_tool.contains("\\"), p.compat_tool != ".", p.compat_tool != "..",
              p.launch_options.utf8.count <= 262_144 else {
            throw VaultFailure(message: "Invalid preset format or wrong game.")
        }
    }
    static func decodePresets(_ data: Data) throws -> [Preset] {
        let values = try JSONDecoder().decode([Preset].self, from: data)
        guard Set(values.map(\.id)).count == values.count else { throw VaultFailure(message: "Duplicate preset identifiers.") }
        for p in values { try validatePreset(p) }
        return values
    }
    static func save(_ presets: [Preset], to url: URL = store) throws {
        let bytes = try JSONEncoder().encode(presets)
        _ = try decodePresets(bytes)
        // Refuse to overwrite a malformed existing library.
        if fm.fileExists(atPath: url.path) { _ = try decodePresets(Data(contentsOf: url)) }
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: url, options: .atomic)
    }
    static func load(from url: URL = store) throws -> [Preset] {
        guard fm.fileExists(atPath: url.path) else { return [] }
        return try decodePresets(Data(contentsOf: url))
    }
    static var steamRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == "com.valvesoftware.steam" || ["steam_osx", "steam"].contains($0.executableURL?.lastPathComponent.lowercased() ?? "") }
    }
    static func apply(_ p: Preset, user: String, expected: Preset? = nil) throws {
        guard users().contains(user) else { throw VaultFailure(message: "Select a Steam account.") }
        guard !NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == "com.valvesoftware.steam" || $0.executableURL?.lastPathComponent.lowercased() == "steam_osx" || $0.executableURL?.lastPathComponent.lowercased() == "steam" }) else { throw VaultFailure(message: "Quit Steam completely before applying a preset.") }
        let l = try read(local(user))
        let c = try read(config)
        let updated = try prepareToolRestore(p, expected: expected, local: l, config: c)
        guard !steamRunning else { throw VaultFailure(message: "Steam reopened. No changes applied.") }
        try commitChanges([(config, c.source, updated)])
    }
    /// The launch options a full apply of `p` writes: the preset's own string, except that the
    /// ProtonVault marker stays as the game has it now. The marker is this app's bookkeeping,
    /// not part of a configuration, so applying a preset should not switch it.
    static func launchOptionsToApply(_ p: Preset, current: String) -> String {
        settingMarker(markerEnabled(current), in: p.launch_options)
    }
    /// Plans applying a whole preset: the compatibility tool exactly as `prepareToolRestore` does,
    /// plus the launch options. Returns the new contents of the config and local settings files.
    static func prepareFullApply(_ p: Preset, expected: Preset?, local: VDF, config: VDF) throws -> (config: String, local: String) {
        try validatePreset(p)
        let updatedConfig = try prepareToolRestore(p, expected: expected, local: local, config: config)
        let path = appRoot + [p.appid, "LaunchOptions"]
        let current = local.value(path) ?? ""
        let options = launchOptionsToApply(p, current: current)
        if options == current { return (updatedConfig, local.source) }
        // A line break cannot be represented in Steam's settings file.
        guard !options.contains(where: \.isNewline) else {
            throw VaultFailure(message: "Launch options contain a line break and cannot be applied.")
        }
        guard local.blockEnds[appRoot.map { $0.lowercased() }] != nil else {
            throw VaultFailure(message: "Steam settings block not found.")
        }
        return (updatedConfig, try local.replacing(path, with: options))
    }
    /// Applies a preset's compatibility tool and launch options together. Steam must be closed.
    /// Both files are backed up, and the first is rolled back if the second cannot be written.
    static func applyFully(_ p: Preset, user: String, expected: Preset? = nil) throws {
        guard users().contains(user) else { throw VaultFailure(message: "Select a Steam account.") }
        guard !steamRunning else { throw VaultFailure(message: "Quit Steam completely before applying a preset.") }
        let localFile = local(user)
        let localSettings = try read(localFile)
        let configSettings = try read(config)
        let plan = try prepareFullApply(p, expected: expected, local: localSettings, config: configSettings)
        guard !steamRunning else { throw VaultFailure(message: "Steam reopened. No changes applied.") }
        try commitChanges([(config, configSettings.source, plan.config), (localFile, localSettings.source, plan.local)])
    }
    // NotProton stores its per-game "Enable ProtonVault marker" switch as this assignment in the
    // game's Steam launch options. Apart from applying a whole preset, it is the only part of the
    // launch options ProtonVault writes.
    static let markerToken = "NOTPROTON_PROTONVAULT=1"
    /// Matches the marker only as a whole word, never inside a path or another value.
    private static let markerPattern = #"(?<!\S)"# + NSRegularExpression.escapedPattern(for: markerToken) + #"(?!\S)"#
    static func markerEnabled(_ options: String) -> Bool {
        options.range(of: markerPattern, options: .regularExpression) != nil
    }
    /// Returns `options` with the marker added or removed and everything else untouched.
    static func settingMarker(_ enabled: Bool, in options: String) -> String {
        guard enabled != markerEnabled(options) else { return options }
        if enabled {
            if options.trimmingCharacters(in: .whitespaces).isEmpty { return markerToken + " %command%" }
            // Environment assignments only take effect in front of %command%.
            return markerToken + (options.contains("%command%") ? " " : " %command% ") + options
        }
        // Take one neighbouring run of spaces with the marker so no double space is left behind.
        let stripped = options
            .replacingOccurrences(of: #"\s+"# + markerPattern + "$", with: "", options: .regularExpression)
            .replacingOccurrences(of: markerPattern + #"\s*"#, with: "", options: .regularExpression)
        // A bare %command% is what Steam does anyway, so leave the field empty instead.
        return stripped.trimmingCharacters(in: .whitespaces) == "%command%" ? "" : stripped
    }
    /// Every game's saved Steam launch options, keyed by app ID. Games with none are absent.
    static func launchOptions(in local: VDF) -> [String: String] {
        let apps = appRoot.map { $0.lowercased() }
        var result: [String: String] = [:]
        for (path, token) in local.fields
        where path.count == apps.count + 2 && Array(path.prefix(apps.count)) == apps && path.last == "launchoptions" {
            result[path[apps.count]] = token.value
        }
        return result
    }
    static func launchOptions(user: String) throws -> [String: String] {
        guard users().contains(user) else { throw VaultFailure(message: "Select a Steam account.") }
        return launchOptions(in: try read(local(user)))
    }
    /// Returns the contents of `local` with the marker switched for one game.
    /// `expected` is the launch-options string the caller last showed the user.
    static func prepareMarker(_ enabled: Bool, appid: String, expected: String, local: VDF) throws -> String {
        let path = appRoot + [appid, "LaunchOptions"]
        let current = local.value(path) ?? ""
        guard UInt32(appid) != nil, current == expected else {
            throw VaultFailure(message: "Launch options changed since they were read. Refresh and try again.")
        }
        let updated = settingMarker(enabled, in: current)
        if updated == current { return local.source }
        guard local.blockEnds[appRoot.map { $0.lowercased() }] != nil else {
            throw VaultFailure(message: "Steam settings block not found.")
        }
        return try local.replacing(path, with: updated)
    }
    /// Switches NotProton's ProtonVault marker for one game. Steam must be closed, as for `apply`.
    static func setMarker(_ enabled: Bool, game: Game, user: String, expected: String) throws {
        guard users().contains(user) else { throw VaultFailure(message: "Select a Steam account.") }
        guard !steamRunning else { throw VaultFailure(message: "Quit Steam completely before changing the ProtonVault marker.") }
        let file = local(user)
        let settings = try read(file)
        let updated = try prepareMarker(enabled, appid: game.id, expected: expected, local: settings)
        guard !steamRunning else { throw VaultFailure(message: "Steam reopened. No changes applied.") }
        try commitChanges([(file, settings.source, updated)])
    }
    static func prepareToolRestore(_ p: Preset, expected: Preset?, local: VDF, config: VDF) throws -> String {
        if let expected {
            guard expected.appid == p.appid,
                  (local.value(appRoot + [p.appid,"LaunchOptions"]) ?? "") == expected.launch_options,
                  (config.value(toolRoot + [p.appid,"name"]) ?? "") == expected.compat_tool else {
                throw VaultFailure(message: "Configuration changed since preview. Review it again.")
            }
        }
        return try compatibilityOnly(p, config: config)
    }
    static func compatibilityOnly(_ p: Preset, config: VDF) throws -> String {
        let path = toolRoot + [p.appid,"name"]
        let current = config.value(path) ?? ""
        if current == p.compat_tool { return config.source }
        guard !p.compat_tool.isEmpty, !current.isEmpty else {
            throw VaultFailure(message: "Select the desired compatibility tool manually in Steam.")
        }
        return try config.replacing(path, with: p.compat_tool)
    }
    static func commitChanges(_ changes: [(URL, String, String)],
                              write: (URL, String) throws -> Void = { url, value in
                                  try Data(value.utf8).write(to: url, options: .atomic)
                              }) throws {
        var written: [(URL, String, String)] = []
        var backups: [URL] = []
        do {
            for (url, old, new) in changes where old != new {
                guard try String(contentsOf: url, encoding: .utf8) == old else {
                    throw VaultFailure(message: "Steam settings changed during restore.")
                }
                let backup = url.appendingPathExtension("protonvault-\(UUID().uuidString).bak")
                try fm.copyItem(at: url, to: backup)
                backups.append(backup)
                written.append((url, old, new))
                try write(url, new)
                guard try String(contentsOf: url, encoding: .utf8) == new else {
                    throw VaultFailure(message: "Configuration readback failed.")
                }
            }
        } catch {
            var failures: [String] = []
            for (url, old, new) in written.reversed() {
                do {
                    let current = try String(contentsOf: url, encoding: .utf8)
                    if current == old { continue }
                    guard current == new else {
                        throw VaultFailure(message: "External change detected; refusing to overwrite.")
                    }
                    try write(url, old)
                    guard try String(contentsOf: url, encoding: .utf8) == old else {
                        throw VaultFailure(message: "Recovery readback failed.")
                    }
                } catch { failures.append(url.lastPathComponent + ": " + error.localizedDescription) }
            }
            if !failures.isEmpty {
                throw VaultFailure(message: "Restore failed and recovery is incomplete: " + failures.joined(separator: "; ") + ". Backups: " + backups.map { $0.path }.joined(separator: ", "))
            }
            throw error
        }
    }
    static func install() throws {
        try fm.createDirectory(at: plugin.deletingLastPathComponent(), withIntermediateDirectories: true)
        let content = """
        [NOTPROTON_PROTONVAULT]
        label = Enable ProtonVault marker
        name = ProtonVault
        group = ProtonVault
        section = dev
        description = Open ProtonVault from Applications to manage this game's presets.
        compatible_with = *
        """
        try Data(content.utf8).write(to: plugin, options: .atomic)
    }
}
