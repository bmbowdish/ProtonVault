import XCTest
@testable import ProtonVault

final class LibraryRegressionTests: XCTestCase {
    private func preset() -> Preset {
        Preset(appid: "1174180", game_name: "RDR2", name: "Balanced", launch_options: "WINEMSYNC=1 %command%", compat_tool: "notproton-test", executable_name: "RDR2.exe", default_snapshot: ["WINEMSYNC":"0"])
    }
    func testLibraryRoundTripAndReplacement() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("presets.json")
        XCTAssertTrue(try Vault.load(from: url).isEmpty)
        let p = preset()
        try Vault.save([p], to: url)
        let loaded = try XCTUnwrap(Vault.load(from: url).first)
        XCTAssertEqual(loaded.id,p.id)
        XCTAssertEqual(loaded.launch_options,p.launch_options)
        XCTAssertEqual(loaded.default_snapshot,p.default_snapshot)
        var edited = loaded
        edited.name = "Quality"
        try Vault.save([edited], to: url)
        XCTAssertEqual(try Vault.load(from: url).first?.name,"Quality")
        try Vault.save([], to: url)
        XCTAssertTrue(try Vault.load(from: url).isEmpty)
    }
    func testMalformedLibraryCannotBeOverwritten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let bytes = Data("invalid json".utf8)
        try bytes.write(to: url)
        XCTAssertThrowsError(try Vault.load(from: url))
        XCTAssertThrowsError(try Vault.save([preset()], to: url))
        XCTAssertEqual(try Data(contentsOf: url),bytes)
    }
    func testImportValidation() throws {
        let p = preset()
        XCTAssertNoThrow(try Vault.validatePreset(p,appid: p.appid))
        XCTAssertThrowsError(try Vault.validatePreset(p,appid:"302510"))
        var broken = p
        broken.appid = "../bad"
        XCTAssertThrowsError(try Vault.validatePreset(broken))
        broken = p; broken.compat_tool = "../bad"
        XCTAssertThrowsError(try Vault.validatePreset(broken))
        broken = p; broken.name = " "
        XCTAssertThrowsError(try Vault.validatePreset(broken))
        broken = p; broken.executable_name = "/tmp/game.exe"
        XCTAssertThrowsError(try Vault.validatePreset(broken))
        broken = p; broken.schema = "future"
        XCTAssertThrowsError(try Vault.validatePreset(broken))
    }
    func testDuplicateIdentityRejected() throws {
        let p = preset()
        XCTAssertThrowsError(try Vault.decodePresets(JSONEncoder().encode([p,p])))
    }
}
