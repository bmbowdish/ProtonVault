import XCTest
import AppKit
@testable import ProtonVault
final class ArtworkQualityTests: XCTestCase {
    func testSquareThumbnailQualityAndRejection() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        func make(_ width:Int,_ height:Int) throws -> URL {
            let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:width,pixelsHigh:height,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0))
            let url = folder.appendingPathComponent("\(width).png")
            try XCTUnwrap(rep.representation(using:.png,properties:[:])).write(to:url)
            return url
        }
        XCTAssertNil(SteamArtwork.squareThumbnail(try make(32,32)))
        let image = try XCTUnwrap(SteamArtwork.squareThumbnail(try make(300,450)))
        XCTAssertEqual(image.representations.first?.pixelsWide,160)
        XCTAssertEqual(image.representations.first?.pixelsHigh,160)
        XCTAssertNil(SteamArtwork.squareThumbnail(try make(64,1000)))
        XCTAssertNil(SteamArtwork.squareThumbnail(folder.appendingPathComponent("missing.png")))
    }
}
