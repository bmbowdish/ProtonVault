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
}
struct VaultFailure: LocalizedError { let message: String; var errorDescription: String? { message } }
struct VDF {
    struct Token { let value: String; let range: Range<String.Index>; let brace: Bool }
    let source: String
    var fields: [[String]: Token] = [:]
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
                    if key.value == "}" && nested { return }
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
        guard let token = fields[path.map({ $0.lowercased() })] else { throw VaultFailure(message: "Setting not found. Set it in Steam once before restoring.") }
        guard !value.contains("\0") else { throw VaultFailure(message: "Invalid launch options.") }
        var result = source
        result.replaceSubrange(token.range, with: "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"")
        _ = try VDF(result)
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
        return Preset(appid: game.id, game_name: game.name, name: "", launch_options: v.value(appRoot + [game.id,"LaunchOptions"]) ?? "", compat_tool: (try? read(config).value(toolRoot + [game.id,"name"])) ?? "", executable_name: "")
    }
    static func save(_ presets: [Preset]) throws {
        try fm.createDirectory(at: store.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(presets).write(to: store, options: .atomic)
    }
    static func load() throws -> [Preset] {
        guard fm.fileExists(atPath: store.path) else { return [] }
        return try JSONDecoder().decode([Preset].self, from: Data(contentsOf: store))
    }
    static func apply(_ p: Preset, user: String) throws {
        guard users().contains(user) else { throw VaultFailure(message: "Select a Steam account.") }
        guard !NSWorkspace.shared.runningApplications.contains(where: { $0.bundleIdentifier == "com.valvesoftware.steam" || $0.executableURL?.lastPathComponent.lowercased() == "steam_osx" || $0.executableURL?.lastPathComponent.lowercased() == "steam" }) else { throw VaultFailure(message: "Quit Steam completely before applying a preset.") }
        let l = try read(local(user))
        var changes = [(local(user), l.source, try l.replacing(appRoot + [p.appid,"LaunchOptions"], with: p.launch_options))]
        if !p.compat_tool.isEmpty {
            let c = try read(config)
            changes.append((config,c.source,try c.replacing(toolRoot + [p.appid,"name"], with: p.compat_tool)))
        }
        var written: [(URL,String)] = []
        do {
            for (url, old, new) in changes where old != new {
                guard try String(contentsOf: url, encoding: .utf8) == old else { throw VaultFailure(message: "Steam settings changed during restore.") }
                try fm.copyItem(at: url, to: url.appendingPathExtension("protonvault-\(UUID().uuidString).bak"))
                try Data(new.utf8).write(to: url, options: .atomic)
                written.append((url,old))
            }
        } catch {
            for (url, old) in written.reversed() { try? Data(old.utf8).write(to: url, options: .atomic) }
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
