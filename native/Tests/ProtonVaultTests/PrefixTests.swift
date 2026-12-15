import XCTest
@testable import ProtonVault

final class PrefixTests: XCTestCase {
    private func payload(_ required: Bool, _ phase: String = "", _ after: String = "test", _ id: Int = 123) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["accountBefore":"test","accountAfter":after,"status":["appid":id,"needsRebuild":required,"running":false,"rebuild":phase]])
    }
    func testRebuildRequired() throws {
        XCTAssertTrue(try LiveSteam.validatePrefix(payload(true), appid: 123, account: "test").needsRebuild)
    }
    func testNoRebuild() throws {
        XCTAssertFalse(try LiveSteam.validatePrefix(payload(false), appid: 123, account: "test").needsRebuild)
    }
    func testInProgress() throws {
        XCTAssertTrue(try LiveSteam.validatePrefix(payload(true,"copy"), appid: 123, account: "test").inProgress)
    }
    func testAccountMismatch() throws {
        XCTAssertThrowsError(try LiveSteam.validatePrefix(payload(true,"","other"), appid: 123, account: "test"))
    }
    func testWrongGame() throws {
        XCTAssertThrowsError(try LiveSteam.validatePrefix(payload(true,"","test",124), appid: 123, account: "test"))
    }
    func testMalformedStatus() throws {
        XCTAssertThrowsError(try LiveSteam.validatePrefix(Data("{}".utf8), appid: 123, account: "test"))
    }
    func testRetryRecovers() async throws {
        var attempts = 0
        let result = try await LiveSteam.retryPrefix(delay: 0) {
            attempts += 1
            if attempts == 1 { throw LiveSteam.PrefixUnavailable.timeout }
            return 42
        }
        XCTAssertEqual(result, 42)
        XCTAssertEqual(attempts, 2)
    }
    func testRetryStopsAfterSecondTimeout() async throws {
        var attempts = 0
        do {
            let _: Int = try await LiveSteam.retryPrefix(delay: 0) {
                attempts += 1
                throw LiveSteam.PrefixUnavailable.timeout
            }
            XCTFail("Expected timeout")
        } catch LiveSteam.PrefixUnavailable.timeout {
            XCTAssertEqual(attempts, 2)
        }
    }
    func testUnsupportedDoesNotRetry() async throws {
        var attempts = 0
        do {
            let _: Int = try await LiveSteam.retryPrefix(delay: 0) {
                attempts += 1
                throw LiveSteam.PrefixUnavailable.unsupported
            }
            XCTFail("Expected unsupported error")
        } catch LiveSteam.PrefixUnavailable.unsupported {
            XCTAssertEqual(attempts, 1)
        }
    }
    func testNullStatusIsTimeout() throws {
        let data = try JSONSerialization.data(withJSONObject: ["accountBefore":"test","accountAfter":"test","status":NSNull()])
        XCTAssertThrowsError(try LiveSteam.validatePrefix(data, appid: 123, account: "test")) { error in
            XCTAssertEqual(error as? LiveSteam.PrefixUnavailable, .timeout)
        }
    }
    func testActualPrefixStatus() async throws {
        guard ProcessInfo.processInfo.environment["PROTONVAULT_LIVE_TEST"] == "1" else { throw XCTSkip("Opt-in live read test") }
        let users = Vault.users()
        guard users.count == 1, Vault.steamRunning else { throw XCTSkip("Requires running Steam and one local account") }
        let status = try await LiveSteam.prefixStatus(Game(id:"1237970",name:"Titanfall 2"), user:users[0])
        XCTAssertEqual(status.appid,1237970)
        print("Verified prefix status; rebuild required: \(status.needsRebuild)")
    }
}
