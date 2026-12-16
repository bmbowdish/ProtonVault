import Foundation

/// Deliberately narrow grammar: environment assignments followed by %command%
/// and an opaque suffix. Complex shell wrappers remain editable in Advanced.
struct LaunchOptionEditor {
    struct Assignment {
        let key: String
        let value: String
        let raw: String
    }
    let assignments: [Assignment]
    let suffix: String
    let original: String
    init?(_ source: String) {
        original = source
        if source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            assignments = []; suffix = ""; return
        }
        let pattern = #"\G[ \t]*([A-Za-z_][A-Za-z0-9_]*)=("[^"\\$\x60]*"|'[^']*'|[A-Za-z0-9_./,:+@%=-]+)(?=[ \t]|$)[ \t]*"#
        let regex = try! NSRegularExpression(pattern: pattern)
        let ns = source as NSString
        var position = 0
        var parsed: [Assignment] = []
        while position < ns.length {
            guard let m = regex.firstMatch(in: source, options: [.anchored], range: NSRange(location: position, length: ns.length-position)), m.range.location == position, m.range.length > 0 else { break }
            let key = ns.substring(with: m.range(at: 1))
            let raw = ns.substring(with: m.range(at: 2))
            let quoted = raw.hasPrefix("'") || raw.hasPrefix("\"")
            parsed.append(.init(key:key,value:quoted ? String(raw.dropFirst().dropLast()) : raw,raw:key+"="+raw))
            position = NSMaxRange(m.range)
        }
        let rest = ns.substring(from: position)
        let leading = rest.drop(while: { $0 == " " || $0 == "\t" })
        guard leading.hasPrefix("%command%") else { return nil }
        let after = leading.dropFirst("%command%".count)
        guard after.isEmpty || after.first?.isWhitespace == true else { return nil }
        // Reject shell composition in the suffix, even if it might be quoted.
        guard !after.contains(where: { ";|&<>`$\n\r".contains($0) }) else { return nil }
        assignments = parsed
        suffix = String(after)
    }
    func value(_ key: String) -> String? { assignments.last { $0.key == key }?.value }
    func updating(_ key: String, to value: String?) -> String {
        guard key.range(of: #"^[A-Z_][A-Z0-9_]*$"#, options: .regularExpression) != nil,
              value == nil || value!.range(of: #"^[A-Za-z0-9_.-]+$"#, options: .regularExpression) != nil else { return original }
        if self.value(key) == value { return original }
        var result = assignments.filter { $0.key != key }.map(\.raw)
        if let value { result.append(key+"="+value) }
        return (result + ["%command%"]).joined(separator:" ") + suffix
    }
}
struct EditorRunner: Identifiable {
    let id: String
    let title: String
    let flavor: String?
    let metal: Bool
    let arm: Bool
    let plugin: Bool
    static func installed() -> [EditorRunner] {
        let root = Vault.steam.appendingPathComponent("compatibilitytools.d")
        return ((try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix("notproton-") }
            .compactMap { dir in
                let id = dir.lastPathComponent
                let defaults = PresetSummary.localDefaults(id)
                guard !defaults.isEmpty else { return nil }
                let flavor = (try? String(contentsOf: dir.appendingPathComponent("flavor"), encoding:.utf8))?.trimmingCharacters(in:.whitespacesAndNewlines)
                return EditorRunner(id:id,title:PresetSummary.toolName(id),flavor:flavor,metal:defaults["D3DM_ENABLE_METALFX"] != nil,arm:defaults["FEX_X87REDUCEDPRECISION"] != nil,plugin:defaults["NOTPROTON_MFXSWITCH_DEFAULT"] != nil)
            }.sorted { $0.title < $1.title }
    }
}
