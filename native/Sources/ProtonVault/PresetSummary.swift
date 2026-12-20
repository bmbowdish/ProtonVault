import Foundation
import SwiftUI

struct PresetSetting: Identifiable {
    let label: String
    let value: String
    let explicit: Bool
    var id: String { label }
    var color: Color {
        switch value {
        case "Enabled": return .green
        case "Disabled", "Not applicable": return .secondary
        case "Unknown": return .orange
        default: return .primary
        }
    }
}

struct PresetSummary {
    let values: [String: String]
    let defaults: [String: String]
    init(_ options: String, defaults: [String: String] = [:]) {
        self.defaults = defaults
        // Only recognize simple assignments before the Steam command placeholder.
        let prefix = options.components(separatedBy: "%command%").first ?? ""
        let regex = try! NSRegularExpression(pattern: #"(?<!\S)([A-Z_][A-Z0-9_]*)=(?:"([^"]*)"|'([^']*)'|([^\s"';&|]+))(?=\s|$)"#)
        var result: [String: String] = [:]
        for match in regex.matches(in: prefix, range: NSRange(prefix.startIndex..., in: prefix)) {
            guard let key = Range(match.range(at: 1), in: prefix) else { continue }
            for index in 2...4 {
                if let range = Range(match.range(at: index), in: prefix) {
                    result[String(prefix[key])] = String(prefix[range])
                    break
                }
            }
        }
        values = result
    }
    func setting(_ label: String, _ key: String, mapping: [String: String] = [:]) -> PresetSetting {
        guard let value = values[key] ?? defaults[key] else { return .init(label: label, value: "Unknown", explicit: false) }
        return .init(label: label, value: mapping[value] ?? value, explicit: values[key] != nil)
    }
    func toggle(_ label: String, _ key: String, inverted: Bool = false) -> PresetSetting {
        setting(label, key, mapping: ["1": inverted ? "Disabled" : "Enabled", "0": inverted ? "Enabled" : "Disabled"])
    }
    var cpu: [PresetSetting] {
        let x87 = toggle("Reduced x87 precision", "FEX_X87REDUCEDPRECISION")
        // Local patch: this is a FEX setting, so it has no value when the emulator is Rosetta.
        let rosetta = (values["CX_X86_EMULATOR"] ?? defaults["CX_X86_EMULATOR"]) == "rosetta"
        return [setting("Emulator", "CX_X86_EMULATOR", mapping: ["fex":"FEX", "crossarch":"CrossArch", "rosetta":"Rosetta", "auto":"Automatic"]),
                rosetta && x87.value == "Unknown" ? PresetSetting(label: x87.label, value: "Not applicable", explicit: true) : x87]
    }
    var graphics: [PresetSetting] {
        [setting("Backend", "CX_GRAPHICS_BACKEND", mapping: ["dxmt":"DXMT", "d3dmetal":"D3DMetal", "dxvk":"DXVK", "wined3d":"WineD3D", "auto":"Automatic"]),
         toggle("Metal HUD", "MTL_HUD_ENABLED"), toggle("DLSS → MetalFX", "D3DM_ENABLE_METALFX"),
         toggle("MSync", "WINEMSYNC"), toggle("High resolution", "NOTPROTON_RETINA"),
         toggle("Don't scale Windows DPI", "NOTPROTON_RETINA_DPI", inverted: true)]
    }
    var other: [PresetSetting] {
        [toggle("Direct controller access", "NOTPROTON_RAW_CONTROLLERS"),
         toggle("Disable hidraw", "NOTPROTON_DISABLE_HIDRAW"),
         toggle("Disable macOS Game Mode", "NOTPROTON_GAME_MODE", inverted: true),
         toggle("MFXSwitch default provider", "NOTPROTON_MFXSWITCH_DEFAULT")]
    }
    init(_ preset: Preset) {
        var defaults = preset.default_snapshot ?? Self.localDefaults(preset.compat_tool)
        // Local patch: presets captured before the automatic-backend fallback was read
        // have no backend in their snapshot; fill only that gap from the launcher.
        if preset.default_snapshot != nil, defaults["CX_GRAPHICS_BACKEND"] == nil,
           Self.localDefaults(preset.compat_tool)["CX_GRAPHICS_BACKEND"] == "auto" {
            defaults["CX_GRAPHICS_BACKEND"] = "auto"
        }
        self.init(preset.launch_options, defaults: defaults)
    }
    // Read only recognized NotProton defaults. Never execute a launch string.
    static func localDefaults(_ tool: String) -> [String: String] {
        guard tool.hasPrefix("notproton-"), !tool.contains("/"), !tool.contains("\\") else { return [:] }
        let dir = Vault.steam.appendingPathComponent("compatibilitytools.d").appendingPathComponent(tool)
        func read(_ url: URL) -> String? { try? String(contentsOf: url, encoding: .utf8) }
        guard let flavor = read(dir.appendingPathComponent("flavor"))?.trimmingCharacters(in: .whitespacesAndNewlines),
              ["fex", "rosetta"].contains(flavor),
              let build = read(dir.appendingPathComponent("build"))?.trimmingCharacters(in: .whitespacesAndNewlines),
              !build.isEmpty, build.range(of: #"^[A-Za-z0-9.-]+$"#, options: .regularExpression) != nil,
              let launcher = read(dir.appendingPathComponent("run")),
              launcher.contains("np_from_defaults()"), launcher.contains("np_defaults_file=") else { return [:] }
        let root = Vault.support.appendingPathComponent("notproton")
        let runner = root.appendingPathComponent("runners/crossover-" + build + "/CrossOver")
        let arm = flavor != "rosetta" && Vault.fm.isExecutableFile(atPath: runner.appendingPathComponent("lib/wine/aarch64-unix/wine.app/Contents/MacOS/wine").path) && Vault.fm.isExecutableFile(atPath: runner.appendingPathComponent("bin/wineserver-arm64").path)
        let metal = !arm || Vault.fm.fileExists(atPath: runner.appendingPathComponent("lib/apple_gptk/wine/aarch64-windows/d3d11.dll").path)
        let override = root.appendingPathComponent("defaults-override-" + build + "-" + flavor)
        let base = root.appendingPathComponent("defaults-" + flavor)
        let file = Vault.fm.fileExists(atPath: override.path) ? override : base
        // Known launcher fallback values, gated by the corresponding implementation.
        var result: [String: String] = [:]
        if launcher.contains("WINEMSYNC:-0") { result["WINEMSYNC"] = "0" }
        if launcher.contains("FEX_X87REDUCEDPRECISION-1"), arm { result["FEX_X87REDUCEDPRECISION"] = "1" }
        if launcher.contains("NOTPROTON_RETINA:-0") { result["NOTPROTON_RETINA"] = "0" }
        if launcher.contains("plan_logpixels()") { result["NOTPROTON_RETINA_DPI"] = "1" }
        if launcher.contains("controllers: games read them directly") { result["NOTPROTON_RAW_CONTROLLERS"] = "0" }
        if launcher.contains("controllers: hidraw disabled") { result["NOTPROTON_DISABLE_HIDRAW"] = "0" }
        if launcher.contains("game mode turned off by NOTPROTON_GAME_MODE") { result["NOTPROTON_GAME_MODE"] = "1" }
        // Unset opt-in flags are off; this describes configuration, not GPU execution.
        if launcher.contains("MTL_HUD_ENABLED=[01]") { result["MTL_HUD_ENABLED"] = "0" }
        if launcher.contains("D3DM_ENABLE_METALFX=[01]"), metal { result["D3DM_ENABLE_METALFX"] = "0" }
        if Vault.fm.fileExists(atPath: root.appendingPathComponent("plugins/60-mfxswitch.conf").path) { result["NOTPROTON_MFXSWITCH_DEFAULT"] = "0" }
        let allowed = Set(["WINEMSYNC","MTL_HUD_ENABLED","D3DM_ENABLE_METALFX","NOTPROTON_RETINA","NOTPROTON_RETINA_DPI","NOTPROTON_RAW_CONTROLLERS","NOTPROTON_DISABLE_HIDRAW","NOTPROTON_GAME_MODE","FEX_X87REDUCEDPRECISION"])
        if let contents = read(file) {
            var seen = Set<String>()
            for line in contents.split(separator: "\n") {
                let pair = line.split(separator: "=", maxSplits: 1).map(String.init)
                guard pair.count == 2, !seen.contains(pair[0]) else { continue }
                let key = pair[0], value = pair[1]
                if key == "CX_GRAPHICS_BACKEND", ["dxmt","dxvk","wined3d","d3dmetal"].contains(value), value != "d3dmetal" || metal {
                    result[key] = value; seen.insert(key)
                } else if key == "CX_X86_EMULATOR", arm, ["fex","crossarch"].contains(value) {
                    result[key] = value; seen.insert(key)
                } else if allowed.contains(key), ["0","1"].contains(value), (key != "FEX_X87REDUCEDPRECISION" || arm), (key != "D3DM_ENABLE_METALFX" || metal) {
                    result[key] = value; seen.insert(key)
                }
            }
        }
        // Local patch: with no backend chosen anywhere, the launcher itself falls back to automatic.
        if result["CX_GRAPHICS_BACKEND"] == nil, launcher.contains("CX_GRAPHICS_BACKEND:-auto") { result["CX_GRAPHICS_BACKEND"] = "auto" }
        if flavor == "rosetta" { result["CX_X86_EMULATOR"] = "rosetta" }
        else if arm && result["CX_X86_EMULATOR"] == nil { result["CX_X86_EMULATOR"] = "auto" }
        return result
    }
    static func toolName(_ id: String) -> String {
        guard !id.isEmpty else { return "Default compatibility tool" }
        guard !id.contains("/"), !id.contains("\\"), id != ".", id != ".." else { return id }
        let url = Vault.steam.appendingPathComponent("compatibilitytools.d").appendingPathComponent(id).appendingPathComponent("compatibilitytool.vdf")
        return (try? Vault.read(url))?.value(["compatibilitytools", "compat_tools", id, "display_name"]) ?? id
    }
}

struct PresetSummaryView: View {
    let preset: Preset
    var body: some View {
        let summary = PresetSummary(preset)
        VStack(alignment: .leading, spacing: 12) {
            group("CPU EMULATION", symbol: "cpu", settings: summary.cpu)
            Divider()
            group("GRAPHICS & DISPLAY", symbol: "display", settings: summary.graphics)
            Divider()
            group("CONTROLLERS & OTHER", symbol: "gamecontroller", settings: summary.other)
            Divider()
            group("LAUNCH EXECUTABLE", symbol: "doc", settings: [
                .init(label: "Executable reference", value: preset.executable_name.isEmpty ? "Not captured" : preset.executable_name, explicit: !preset.executable_name.isEmpty)
            ])
            Text(preset.default_snapshot == nil ? "Older preset: missing values use current local NotProton defaults, not historical values. Capture defaults in Edit to freeze them." : "Default values are saved at capture time. This is a configuration snapshot, not verification of runtime behavior.").font(.caption).foregroundStyle(.secondary)
        }
    }
    private func group(_ title: String, symbol: String, settings: [PresetSetting]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 175), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 8) {
                ForEach(settings) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.label).font(.caption).foregroundStyle(.secondary)
                        Text(item.value).font(.callout.weight(.semibold))
                            .foregroundStyle(item.color)
                            .textSelection(.enabled)
                        if !item.explicit && item.value != "Unknown" && item.label != "Executable reference" {
                            Text(preset.default_snapshot == nil ? "Current local default" : "Captured default").font(.caption2).foregroundStyle(.secondary)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(alignment: .leading) {
                        if ["Enabled", "Disabled", "Unknown"].contains(item.value) {
                            RoundedRectangle(cornerRadius: 2).fill(item.color).frame(width: 3).padding(.vertical, 5)
                        }
                    }
                }
            }
        }
    }
}
