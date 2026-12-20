import Foundation

/// A plain-rule review of a launch-options string, shown before a preset writes it to Steam.
///
/// Steam runs launch options through a shell, so anything beyond `KEY=value … %command% args`
/// can start other programs. This flags those cases for the user to read; it does not block
/// them and is not a guarantee that an unflagged string is harmless.
enum LaunchOptionReview {
    /// Variables that make the game load code from a file the launch options name.
    private static let codeLoadingKeys: Set<String> = [
        "LD_PRELOAD", "NOTPROTON_PLUGIN_LIBS", "NOTPROTON_PLUGIN_DLLS", "NOTPROTON_PLUGIN_PATCHES",
    ]
    private static let shellCharacters: [(Character, String)] = [
        (";", ";"), ("|", "|"), ("&", "&"), ("<", "<"), (">", ">"), ("`", "`"), ("$", "$"),
    ]

    /// What in `options` goes beyond settings followed by `%command%`. Empty when nothing does.
    static func warnings(for options: String) -> [String] {
        var warnings: [String] = []
        let words = wordsBeforeCommand(in: options)
        let assignments = words.compactMap(assignmentKey)

        // The app's own strict grammar already rules out shell syntax and wrapper programs.
        if LaunchOptionEditor(options) == nil {
            let found = shellCharacters.filter { options.contains($0.0) }.map(\.1)
            if !found.isEmpty {
                warnings.append("Contains shell characters (\(found.joined(separator: " "))) that can chain or substitute commands.")
            }
            if options.contains(where: \.isNewline) { warnings.append("Contains a line break.") }
            let programs = words.filter { assignmentKey($0) == nil }
            if options.contains("%command%"), !programs.isEmpty {
                warnings.append("Runs something before the game: \(programs.joined(separator: " ")).")
            }
            if warnings.isEmpty, options.contains("%command%") {
                warnings.append("Is not plain settings followed by %command%. Read it carefully.")
            }
        }
        let loaders = assignments.filter { codeLoadingKeys.contains($0) || $0.hasPrefix("DYLD_") }
        if !loaders.isEmpty {
            warnings.append("Loads code into the game from a file: \(loaders.joined(separator: ", ")).")
        }
        return warnings
    }

    /// The space-separated words in front of `%command%`, keeping quoted text together.
    private static func wordsBeforeCommand(in options: String) -> [String] {
        let prefix = options.components(separatedBy: "%command%").first ?? ""
        let regex = try! NSRegularExpression(pattern: #"(?:[^\s"']+|"[^"]*"|'[^']*')+"#)
        return regex.matches(in: prefix, range: NSRange(prefix.startIndex..., in: prefix)).compactMap {
            Range($0.range, in: prefix).map { String(prefix[$0]) }
        }
    }
    /// The variable name if `word` is a `KEY=value` assignment.
    private static func assignmentKey(_ word: String) -> String? {
        guard let range = word.range(of: #"^[A-Za-z_][A-Za-z0-9_]*(?==)"#, options: .regularExpression) else { return nil }
        return String(word[range])
    }
}
