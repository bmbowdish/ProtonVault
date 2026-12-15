import XCTest
@testable import ProtonVault

final class RDR2Tests: XCTestCase {
    func testRealConfigurationRoundTrip() async throws {
        guard ProcessInfo.processInfo.environment["PROTONVAULT_LIVE_TEST"] == "1" else {
            throw XCTSkip("Opt-in read-only Steam integration test")
        }
        let users = Vault.users()
        guard users.count == 1, Vault.steamRunning else {
            throw XCTSkip("Requires running Steam and one local account")
        }
        let game = Game(id: "1174180", name: "Red Dead Redemption 2")
        let user = users[0]
        let before = try await LiveSteam.capture(game, user: user)
        XCTAssertEqual(before.appid, game.id)
        var preset = before
        preset.name = "RDR2 integration test"
        let bytes = try JSONEncoder().encode(preset)
        let restored = try JSONDecoder().decode(Preset.self, from: bytes)
        XCTAssertEqual(restored.id, preset.id)
        XCTAssertEqual(restored.appid, before.appid)
        XCTAssertTrue(restored.launch_options.utf8.elementsEqual(before.launch_options.utf8), "Launch options must be preserved byte-for-byte")
        XCTAssertTrue(restored.compat_tool == before.compat_tool, "Compatibility tool must be preserved")
        let after = try await LiveSteam.capture(game, user: user)
        XCTAssertTrue(after.launch_options.utf8.elementsEqual(before.launch_options.utf8), "Live launch options changed during test")
        XCTAssertTrue(after.compat_tool == before.compat_tool, "Compatibility tool changed during test")
        print("RDR2: launch options UTF-8 bytes=\(before.launch_options.utf8.count); nonempty=\(!before.launch_options.isEmpty); contains %command%=\(before.launch_options.contains("%command%")); tool present=\(!before.compat_tool.isEmpty)")
        print("RDR2: snapshot round-trip verified; live settings unchanged")
    }
}
