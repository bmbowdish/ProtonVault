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
