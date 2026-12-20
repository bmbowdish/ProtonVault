import XCTest
@testable import ProtonVault

final class ProtectedLaunchTests: XCTestCase {
    func testCompatibilityOnly() throws {
        let config = try VDF("""
        "InstallConfigStore" { "Software" { "Valve" { "Steam" { "CompatToolMapping" { "123" { "name" "old" } } } } } }
        """)
        let p = Preset(appid:"123",game_name:"Game",name:"Test",launch_options:"CUSTOM=1 %command%",compat_tool:"new",executable_name:"")
        let result = try Vault.compatibilityOnly(p, config: config)
        XCTAssertEqual(try VDF(result).value(Vault.toolRoot + ["123","name"]), "new")
        XCTAssertFalse(result.contains("CUSTOM=1"))
    }
    func testUnchangedToolIsNoOp() throws {
        let config = try VDF("""
        "InstallConfigStore" { "Software" { "Valve" { "Steam" { "CompatToolMapping" { "123" { "name" "old" } } } } } }
        """)
        let p = Preset(appid:"123",game_name:"Game",name:"Test",launch_options:"CUSTOM=1 %command%",compat_tool:"old",executable_name:"")
        XCTAssertEqual(try Vault.compatibilityOnly(p,config:config), config.source)
    }
    func testMarkerIsMatchedAsWholeWord() {
        let options = "NOTPROTON_PLUGIN_LIBS='/a b/NOTPROTON_PROTONVAULT=1x.dylib' WINEMSYNC=1 %command% -dx11"
        XCTAssertFalse(Vault.markerEnabled(options))
        XCTAssertEqual(Vault.settingMarker(false, in: options), options)
        XCTAssertTrue(Vault.markerEnabled(Vault.settingMarker(true, in: options)))
    }
    func testMarkerRoundTripLeavesOtherOptionsUntouched() {
        let options = "NOTPROTON_PLUGIN_LIBS='/a b/lib.dylib' WINEMSYNC=1 %command% -dx11"
        let marked = Vault.settingMarker(true, in: options)
        XCTAssertEqual(marked, "NOTPROTON_PROTONVAULT=1 " + options)
        XCTAssertEqual(Vault.settingMarker(true, in: marked), marked)
        XCTAssertEqual(Vault.settingMarker(false, in: marked), options)
    }
    func testMarkerPlacement() {
        XCTAssertEqual(Vault.settingMarker(true, in: ""), "NOTPROTON_PROTONVAULT=1 %command%")
        XCTAssertEqual(Vault.settingMarker(true, in: "-dx11"), "NOTPROTON_PROTONVAULT=1 %command% -dx11")
        XCTAssertEqual(Vault.settingMarker(false, in: "NOTPROTON_PROTONVAULT=1 %command%"), "")
        XCTAssertEqual(Vault.settingMarker(false, in: "A=1 NOTPROTON_PROTONVAULT=1 %command%"), "A=1 %command%")
        XCTAssertEqual(Vault.settingMarker(false, in: "A=1 %command% NOTPROTON_PROTONVAULT=1"), "A=1 %command%")
    }
    func testFullApplyWritesToolAndLaunchOptions() throws {
        let local = try VDF("""
        "UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" { "123" { "LaunchOptions" "OLD=1 %command%" } "456" { "LaunchOptions" "B=1 %command%" } } } } } }
        """)
        let config = try VDF("""
        "InstallConfigStore" { "Software" { "Valve" { "Steam" { "CompatToolMapping" { "123" { "name" "old" } "456" { "name" "unrelated" } } } } } }
        """)
        let before = Preset(appid:"123",game_name:"Game",name:"Before",launch_options:"OLD=1 %command%",compat_tool:"old",executable_name:"")
        let target = Preset(appid:"123",game_name:"Game",name:"Target",launch_options:"NEW='a b' %command% -dx11",compat_tool:"new",executable_name:"")
        let plan = try Vault.prepareFullApply(target, expected: before, local: local, config: config)
        XCTAssertEqual(try VDF(plan.config).value(Vault.toolRoot + ["123","name"]), "new")
        XCTAssertEqual(try VDF(plan.config).value(Vault.toolRoot + ["456","name"]), "unrelated")
        XCTAssertEqual(try VDF(plan.local).value(Vault.appRoot + ["123","LaunchOptions"]), "NEW='a b' %command% -dx11")
        XCTAssertEqual(try VDF(plan.local).value(Vault.appRoot + ["456","LaunchOptions"]), "B=1 %command%")
        // Settings that changed since the preview are never overwritten.
        var stale = before
        stale.launch_options = "SOMETHING_ELSE=1 %command%"
        XCTAssertThrowsError(try Vault.prepareFullApply(target, expected: stale, local: local, config: config))
        // A line break cannot be stored in Steam's settings file.
        var broken = target
        broken.launch_options = "A=1\n%command%"
        XCTAssertThrowsError(try Vault.prepareFullApply(broken, expected: before, local: local, config: config))
    }
    func testFullApplyKeepsTheMarkerAsItIs() {
        let preset = Preset(appid:"123",game_name:"Game",name:"P",launch_options:"A=1 %command%",compat_tool:"tool",executable_name:"")
        XCTAssertEqual(Vault.launchOptionsToApply(preset, current: "NOTPROTON_PROTONVAULT=1 OLD=1 %command%"), "NOTPROTON_PROTONVAULT=1 A=1 %command%")
        XCTAssertEqual(Vault.launchOptionsToApply(preset, current: "OLD=1 %command%"), "A=1 %command%")
        var marked = preset
        marked.launch_options = "NOTPROTON_PROTONVAULT=1 A=1 %command%"
        XCTAssertEqual(Vault.launchOptionsToApply(marked, current: "OLD=1 %command%"), "A=1 %command%")
    }
    func testLaunchOptionsListsEveryGameThatHasThem() throws {
        let local = try VDF("""
        "UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" { "123" { "LaunchOptions" "NOTPROTON_PROTONVAULT=1 %command%" "cloud" { "LaunchOptions" "nested" } } "456" { "launchoptions" "B=1 %command%" } "789" { "Other" "2" } } "LaunchOptions" "stray" } } } }
        """)
        XCTAssertEqual(Vault.launchOptions(in: local), ["123": "NOTPROTON_PROTONVAULT=1 %command%", "456": "B=1 %command%"])
    }
    func testMarkerWritesOnlyThatGame() throws {
        let local = try VDF("""
        "UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" { "123" { "LaunchOptions" "A='x \\"y\\"' %command%" "Other" "1" } "456" { "LaunchOptions" "B=1 %command%" } "789" { "Other" "2" } } } } } }
        """)
        let original = "A='x \"y\"' %command%"
        let marked = try VDF(Vault.prepareMarker(true, appid: "123", expected: original, local: local))
        XCTAssertEqual(marked.value(Vault.appRoot + ["123","LaunchOptions"]), "NOTPROTON_PROTONVAULT=1 " + original)
        XCTAssertEqual(marked.value(Vault.appRoot + ["456","LaunchOptions"]), "B=1 %command%")
        XCTAssertEqual(marked.value(Vault.appRoot + ["123","Other"]), "1")
        // Switching it back off restores the file byte for byte.
        let restored = try Vault.prepareMarker(false, appid: "123", expected: "NOTPROTON_PROTONVAULT=1 " + original, local: marked)
        XCTAssertEqual(restored, local.source)
        // A game with no launch options yet gets a new entry.
        let created = try VDF(Vault.prepareMarker(true, appid: "789", expected: "", local: local))
        XCTAssertEqual(created.value(Vault.appRoot + ["789","LaunchOptions"]), "NOTPROTON_PROTONVAULT=1 %command%")
        XCTAssertEqual(created.value(Vault.appRoot + ["789","Other"]), "2")
        // Launch options that changed since they were shown are never overwritten.
        XCTAssertThrowsError(try Vault.prepareMarker(true, appid: "123", expected: "stale", local: local))
    }
}

extension ProtectedLaunchTests {
    func testFixtureRestoreAndRecovery() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let local = root.appendingPathComponent("localconfig.vdf")
        let config = root.appendingPathComponent("config.vdf")
        let options = "CUSTOM=1 %command% -example"
        let launch = """
        "UserLocalConfigStore" { "Software" { "Valve" { "Steam" { "apps" { "123" { "LaunchOptions" "CUSTOM=1 %command% -example" } } } } } }
        """
        let original = """
        "InstallConfigStore" { "Software" { "Valve" { "Steam" { "CompatToolMapping" { "123" { "name" "old" } "456" { "name" "unrelated" } } } } } }
        """
        try Data(launch.utf8).write(to: local)
        try Data(original.utf8).write(to: config)
        let before = Preset(appid:"123",game_name:"Game",name:"Original",launch_options:options,compat_tool:"old",executable_name:"")
        var target = before
        target.compat_tool = "new"
        target.launch_options = "DIFFERENT=1 %command%"
        let next = try Vault.prepareToolRestore(target,expected:before,local:Vault.read(local),config:Vault.read(config))
        try Vault.commitChanges([(config,original,next)])
        XCTAssertEqual(try Data(contentsOf:local),Data(launch.utf8))
        XCTAssertEqual(try Vault.read(config).value(Vault.toolRoot + ["123","name"]),"new")
        XCTAssertEqual(try Vault.read(config).value(Vault.toolRoot + ["456","name"]),"unrelated")
        XCTAssertThrowsError(try Vault.prepareToolRestore(target,expected:before,local:Vault.read(local),config:Vault.read(config)))
        try Vault.commitChanges([(config,next,original)])
        XCTAssertEqual(try Data(contentsOf:config),Data(original.utf8))
        XCTAssertEqual(try Data(contentsOf:local),Data(launch.utf8))
    }
}
