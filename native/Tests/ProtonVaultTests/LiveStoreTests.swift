import XCTest
@testable import ProtonVault
final class LiveStoreTests: XCTestCase {
    func testInstalledGameStoreAndCache() async throws {
        guard ProcessInfo.processInfo.environment["PROTONVAULT_STORE_TEST"] == "1" else { throw XCTSkip("Opt-in public Steam store network test") }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        for id in ["302510","1174180","812140"] {
            let fetched = await SteamStore.fetch(id,force:true,directory:folder)
            let snapshot = try XCTUnwrap(fetched)
            XCTAssertNotNil(snapshot.details?.short_description)
            let review = try XCTUnwrap(snapshot.overall)
            XCTAssertTrue((0...100).contains(review.percent))
            XCTAssertGreaterThan(review.count,0)
            let cached = try XCTUnwrap(SteamStore.cached(id,directory:folder))
            XCTAssertEqual(cached.overall,review)
            let reused = await SteamStore.fetch(id,directory:folder)
            XCTAssertEqual(reused?.fetched,snapshot.fetched)
            print("Store verified: \(id), \(review.percent)% positive, \(review.count) reviews, cache round-trip")
        }
    }
}
