import XCTest
@testable import ProtonVault

final class SteamProcessTests: XCTestCase {
    @MainActor func testWaitReturnsOnceConditionHolds() async {
        var checks = 0
        let held = await SteamProcess.wait(upTo: 5, checkingEvery: 0.01) { checks += 1; return checks == 3 }
        XCTAssertTrue(held)
        XCTAssertEqual(checks, 3)
    }
    @MainActor func testWaitGivesUpAfterTimeout() async {
        let held = await SteamProcess.wait(upTo: 0.05, checkingEvery: 0.01) { false }
        XCTAssertFalse(held)
    }
}
