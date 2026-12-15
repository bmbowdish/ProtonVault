import AppKit
import WebKit
import Foundation

// Render the existing ProtonVault SVG into a sharp macOS icon master.
// This script uses the WKWebView SVG engine on the main run loop.
guard CommandLine.arguments.count == 3 else {
    fatalError("Usage: swift SVGIconRenderer.swift source.svg output.png")
}

final class Renderer: NSObject, WKNavigationDelegate {
    let output: URL
    let app: NSApplication
    let web: WKWebView
    var finished = false
    var success = false
    init(output: URL) {
        self.output = output
        self.app = NSApplication.shared
        self.web = WKWebView(frame: NSRect(x: 0, y: 0, width: 1024, height: 1024))
        super.init()
        web.navigationDelegate = self
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        let config = WKSnapshotConfiguration()
        config.rect = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        config.snapshotWidth = NSNumber(value: 1024)
        webView.takeSnapshot(with: config) { [self] image, error in
            defer { finished = true; app.stop(nil) }
            guard error == nil, let image,
                  let tiff = image.tiffRepresentation,
                  let bitmap = NSBitmapImageRep(data: tiff),
                  let data = bitmap.representation(using: .png, properties: [:]) else {
                fputs("Unable to rasterize SVG: \(error?.localizedDescription ?? "no image")\n", stderr)
                return
            }
            do { try data.write(to: output, options: .atomic); success = true }
            catch { fputs("Unable to write image: \(error)\n", stderr) }
        }
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        fputs("WebKit failed: \(error)\n", stderr)
        finished = true
        app.stop(nil)
    }
}

let sourceURL = URL(fileURLWithPath: CommandLine.arguments[1]).standardizedFileURL
let outputURL = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
let svg = try String(contentsOf: sourceURL, encoding: .utf8)
guard svg.contains("<svg"), svg.contains("</svg>") else { fatalError("Invalid SVG source") }
let html = """
<!doctype html><meta charset="utf-8">
<style>
*{box-sizing:border-box}
html,body{margin:0;width:1024px;height:1024px;background:transparent;overflow:hidden}
.tile{position:relative;margin:48px;width:928px;height:928px;overflow:hidden;
border-radius:205px;background:linear-gradient(145deg,#18294e,#071026);
border:3px solid rgba(61,163,255,.32)}
.tile svg{position:absolute;width:74%;height:74%;left:13%;top:13%;display:block}
</style><div class="tile">\(svg)</div>
"""
let renderer = Renderer(output: outputURL)
renderer.web.loadHTMLString(html, baseURL: sourceURL.deletingLastPathComponent())
renderer.app.run()
guard renderer.success, FileManager.default.fileExists(atPath: outputURL.path) else {
    fatalError("SVG rasterization produced no output")
}
print("Rendered logo: \(outputURL.path)")
