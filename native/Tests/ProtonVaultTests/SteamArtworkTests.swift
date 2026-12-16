import XCTest
@testable import ProtonVault

final class SteamArtworkTests: XCTestCase {
    func testNestedSteamArtworkAndLegacyFallback() throws {
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let app = root.appendingPathComponent("302510")
        let nested = app.appendingPathComponent(String(repeating: "a", count: 40))
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        let hero = nested.appendingPathComponent("library_hero.jpg")
        let capsule = nested.appendingPathComponent("library_capsule.jpg")
        let icon = app.appendingPathComponent(String(repeating: "b", count: 40) + ".jpg")
        for file in [hero, capsule, icon] { try Data().write(to: file) }
        let heroes = SteamArtwork.candidates(appid: "302510", kind: .hero, cache: root)
        XCTAssertTrue(heroes.contains { $0.path.hasSuffix("/" + nested.lastPathComponent + "/library_hero.jpg") })
        XCTAssertTrue(heroes.contains(root.appendingPathComponent("302510_library_hero.jpg")))
        let icons = SteamArtwork.candidates(appid: "302510", kind: .icon, cache: root)
        XCTAssertEqual(icons.first?.lastPathComponent, icon.lastPathComponent)
        let large = SteamArtwork.candidates(appid: "302510", kind: .largeIcon, cache: root)
        XCTAssertFalse(large.contains(icon))
        XCTAssertTrue(large.contains { $0.path.hasSuffix("/" + nested.lastPathComponent + "/library_capsule.jpg") })
        XCTAssertTrue(icons.contains { $0.path.hasSuffix("/" + nested.lastPathComponent + "/library_capsule.jpg") })
        XCTAssertTrue(SteamArtwork.candidates(appid: "../other", kind: .hero, cache: root).isEmpty)
    }
}
