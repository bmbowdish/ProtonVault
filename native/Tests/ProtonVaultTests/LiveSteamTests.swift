import XCTest
@testable import ProtonVault

final class LiveSteamTests: XCTestCase {
    private func payload(_ before: String = "test", _ after: String = "test", _ id: Int = 123) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["accountBefore":before,"accountAfter":after,"appid":id,"launch":"TEST=1 %command%","tool":"test-tool"])
    }
    func testValidSnapshot() throws {
        let value = try LiveSteam.validate(payload(), appid: 123, account: "test")
        XCTAssertEqual(value.launch, "TEST=1 %command%")
        XCTAssertEqual(value.tool, "test-tool")
    }
    func testWrongAccount() throws {
        XCTAssertThrowsError(try LiveSteam.validate(payload("other","other"), appid: 123, account: "test"))
    }
    func testAccountChangesDuringRead() throws {
        XCTAssertThrowsError(try LiveSteam.validate(payload("test","other"), appid: 123, account: "test"))
    }
    func testWrongApp() throws {
        XCTAssertThrowsError(try LiveSteam.validate(payload("test","test",124), appid: 123, account: "test"))
    }
    func testMissingFields() throws {
        XCTAssertThrowsError(try LiveSteam.validate(Data("{}".utf8), appid: 123, account: "test"))
    }
    func testEmptyExpectedAccount() throws {
        XCTAssertThrowsError(try LiveSteam.validate(payload("",""), appid: 123, account: ""))
    }
    func testActualSteamRead() async throws {
        guard ProcessInfo.processInfo.environment["PROTONVAULT_LIVE_TEST"] == "1" else { throw XCTSkip("Opt-in live read test") }
        let users = Vault.users()
        guard users.count == 1, Vault.steamRunning else { throw XCTSkip("Requires running Steam and one local account") }
        let game = Game(id: "1237970", name: "Titanfall 2")
        let p = try await LiveSteam.capture(game, user: users[0])
        XCTAssertEqual(p.appid, game.id)
        print("Verified live read; launch option length: \(p.launch_options.count)")
    }
}
