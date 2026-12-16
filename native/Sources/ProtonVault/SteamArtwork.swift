import AppKit
import Foundation
import ImageIO
import SwiftUI

enum SteamArtwork {
    enum Kind { case icon, hero, largeIcon }
    private static let imageCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 128
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()
    static func invalidate() { imageCache.removeAllObjects() }

    static func candidates(appid: String, kind: Kind, cache: URL) -> [URL] {
        guard !appid.isEmpty, appid.allSatisfy({ $0.isASCII && $0.isNumber }) else { return [] }
        let fm = FileManager.default
        let folder = cache.appendingPathComponent(appid, isDirectory: true)
        let children = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey], options: [.skipsHiddenFiles])) ?? []
        // Steam's newer cache uses one content-hash subdirectory per asset.
        let nested = children.filter {
            $0.lastPathComponent.range(of: #"^[a-fA-F0-9]{40,64}$"#, options: .regularExpression) != nil &&
            (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
        }.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a == b ? $0.path < $1.path : a > b
        }
        let names: [String]
        switch kind {
        case .hero: names = ["library_hero.jpg", "library_hero.png", "header.jpg", "header.png", "library_capsule.jpg", "library_600x900.jpg"]
        case .icon: names = ["icon.jpg", "icon.png", "library_capsule.jpg", "library_600x900.jpg", "library_capsule.png", "header.jpg"]
        case .largeIcon: names = ["icon.png", "icon.jpg", "library_600x900.jpg", "library_capsule.jpg", "library_capsule.png", "header.jpg", "header.png", "library_hero.jpg"]
        }
        var result: [URL] = []
        if kind == .icon {
            // Steam often stores the small client icon as a hash-named JPG.
            result += children.filter {
                $0.lastPathComponent.range(of: #"^[a-fA-F0-9]{40,64}\.(jpg|png)$"#, options: .regularExpression) != nil
            }.sorted { $0.path < $1.path }
        }
        for name in names {
            result.append(folder.appendingPathComponent(name))
            result += nested.map { $0.appendingPathComponent(name) }
            result.append(cache.appendingPathComponent(appid + "_" + name))
        }
        return result
    }

    static func squareThumbnail(_ url: URL, pixels: Int = 160) -> NSImage? {
        guard pixels > 0, pixels <= 512,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let w = properties[kCGImagePropertyPixelWidth] as? Int,
              let h = properties[kCGImagePropertyPixelHeight] as? Int,
              min(w,h) >= 128, max(w,h) <= 16384 else { return nil }
        let maxPixel = min(2048, Int(ceil(Double(max(w,h)) / Double(min(w,h)) * Double(pixels))))
        guard let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ] as CFDictionary) else { return nil }
        let side = min(decoded.width, decoded.height)
        guard side >= 1, let cropped = decoded.cropping(to: CGRect(x:(decoded.width-side)/2,y:(decoded.height-side)/2,width:side,height:side)),
              let context = CGContext(data:nil,width:pixels,height:pixels,bitsPerComponent:8,bytesPerRow:pixels*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(cropped,in:CGRect(x:0,y:0,width:pixels,height:pixels))
        guard let output = context.makeImage() else { return nil }
        let rep = NSBitmapImageRep(cgImage: output)
        rep.size = NSSize(width: pixels, height: pixels)
        let image = NSImage(size: rep.size)
        image.addRepresentation(rep)
        return image
    }
    static func decodedHero(_ url: URL) -> NSImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 1920,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        let rep = NSBitmapImageRep(cgImage: image)
        let result = NSImage(size: rep.size)
        result.addRepresentation(rep)
        return result
    }
    static func cached(appid: String, kind: Kind) -> NSImage? {
        imageCache.object(forKey: (appid + ":" + String(describing: kind)) as NSString)
    }
    static func image(appid: String, kind: Kind) -> NSImage? {
        let cache = Vault.steam.appendingPathComponent("appcache/librarycache")
        let key = (appid + ":" + String(describing: kind)) as NSString
        if let image = imageCache.object(forKey: key) { return image }
        let image = candidates(appid: appid, kind: kind, cache: cache).lazy.compactMap { url in
            kind == .largeIcon ? squareThumbnail(url) : (kind == .hero ? decodedHero(url) : NSImage(contentsOf: url))
        }.first { $0.isValid }
        if let image {
            let cost = image.representations.map { $0.pixelsWide * $0.pixelsHigh * 4 }.max() ?? 102400
            imageCache.setObject(image, forKey: key, cost: cost)
        }
        return image
    }
}

/// Decoding and filesystem traversal run on a serial utility queue, never during layout.
private let artworkWorker = DispatchQueue(label: "ProtonVault.artwork", qos: .userInitiated)
struct AsyncSteamArt<Placeholder: View>: View {
    let appid: String
    let kind: SteamArtwork.Kind
    @ViewBuilder let placeholder: () -> Placeholder
    @State private var loaded: NSImage?
    var body: some View {
        GeometryReader { proxy in
            if let image = loaded ?? SteamArtwork.cached(appid: appid, kind: kind) {
                Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height).clipped()
            } else {
                placeholder().frame(width: proxy.size.width, height: proxy.size.height)
            }
        }.task(id: appid + ":" + String(describing: kind)) {
            if let cached = SteamArtwork.cached(appid: appid, kind: kind) { loaded = cached; return }
            let image = await withCheckedContinuation { continuation in
                artworkWorker.async { continuation.resume(returning: SteamArtwork.image(appid: appid, kind: kind)) }
            }
            guard !Task.isCancelled else { return }
            loaded = image
        }
    }
}
