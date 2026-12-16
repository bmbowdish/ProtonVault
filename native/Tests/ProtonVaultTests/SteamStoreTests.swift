import XCTest
@testable import ProtonVault
final class SteamStoreTests: XCTestCase {
    func testReviewParsing() {
        let html = """
        <a data-tooltip-html="87% of the 872 user reviews in the last 30 days are positive."><span class="game_review_summary positive">Very Positive</span></a>
        <a data-tooltip-html="89% of the 60,876 user reviews in your language are positive"><span class="game_review_summary positive" itemprop="description">Very Positive</span></a>
        """
        let (overall,recent) = SteamStore.parseStoreReviews(html)
        XCTAssertEqual(overall?.percent,89)
        XCTAssertEqual(overall?.count,60876)
        XCTAssertEqual(overall?.scope,"English-language reviews")
        XCTAssertEqual(recent?.percent,87)
        XCTAssertEqual(recent?.count,872)
    }
    func testCanonicalStoreURL() {
        XCTAssertTrue(SteamStore.validStorePath("/app/302510", appid: "302510"))
        XCTAssertTrue(SteamStore.validStorePath("/app/302510/Ryse", appid: "302510"))
        XCTAssertFalse(SteamStore.validStorePath("/app/3025100", appid: "302510"))
        XCTAssertFalse(SteamStore.validStorePath("/", appid: "302510"))
    }
    func testInvalidReviews() {
        XCTAssertNil(SteamStore.parseStoreReviews("100% of arbitrary text").0)
        XCTAssertFalse(SteamStore.valid("../other"))
    }
}
