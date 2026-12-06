import AppKit
import HorizonCore
import HorizonDesktop
import HorizonDesktopGallery
import SwiftUI
import XCTest

/// Renders at @2x, light and dark, into `ios/build/hz-desktop-shots/`:
///   - every reference story at its manifest crop size, as `<story-id>-<theme>.png` (score them with
///     `python3 tools/compare.py --desktop ios/build/hz-desktop-shots --out <dir>`);
///   - every token page 1280 wide at its natural height, as `<page>-<theme>.png`.
/// Run from the repository root: `xcodebuild test -scheme HorizonDesktop -destination 'platform=macOS'`. To render
/// only some stories, pass id prefixes: `TEST_RUNNER_HZ_STORY=button,key xcodebuild test …`.
@MainActor
final class DesktopScreenshotTests: XCTestCase {
    static let iosDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let outputDirectory = iosDirectory.appendingPathComponent("build/hz-desktop-shots", isDirectory: true)
    static let manifest = iosDirectory.deletingLastPathComponent()
        .appendingPathComponent("docs/desktop/reference/manifest.json")

    private var storyFilter: [String]? {
        ProcessInfo.processInfo.environment["HZ_STORY"].map { $0.split(separator: ",").map(String.init) }
    }

    func testRenderStories() throws {
        try FileManager.default.createDirectory(at: Self.outputDirectory, withIntermediateDirectories: true)
        for story in DesktopStories.all where storyFilter?.contains(where: { story.id.hasPrefix($0) }) ?? true {
            for theme in [HzDesktopTheme.light, .dark] {
                let name = "\(story.id)-\(theme.name)"
                let size = story.size(theme)
                let image = try render(story.view(theme), width: size.width, height: size.height, name: name)
                XCTAssertEqual(image.width, Int(size.width * 2), name)
                XCTAssertEqual(image.height, Int(size.height * 2), name)
                try write(image, name)
            }
        }
    }

    /// `scale-<scale>-<theme>.png`: an open dropdown menu, the button sizes and a tree, each in its story's box, at
    /// every `HzScale`. The regular row matches the story shots pixel for pixel.
    func testRenderScales() throws {
        guard storyFilter == nil || storyFilter!.contains("scale-") else { return }
        try FileManager.default.createDirectory(at: Self.outputDirectory, withIntermediateDirectories: true)
        let stories = ["dropdown-menu", "button-sizes", "tree"].compactMap { id in DesktopStories.all.first { $0.id == id } }
        XCTAssertEqual(stories.count, 3)
        for scale in HzScale.allCases {
            for theme in [HzDesktopTheme.light, .dark] {
                let name = "scale-\(scale.rawValue)-\(theme.name)"
                let sizes = stories.map { $0.size(theme) }
                let width = sizes.reduce(0) { $0 + $1.width }, height = sizes.map(\.height).max() ?? 0
                let row = HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(stories.enumerated()), id: \.offset) { index, story in
                        story.view(theme).hzDesktopScale(scale)
                            .frame(width: sizes[index].width, height: sizes[index].height, alignment: .topLeading)
                    }
                }
                try write(try render(row, width: width, height: height, name: name), name)
            }
        }
    }

    /// Every manifest story (wave 1, shell, wave 2, screens) exists natively and renders at its crop size, and no
    /// native story is missing from the manifest.
    func testStoriesMatchManifest() throws {
        let data = try Data(contentsOf: Self.manifest)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let stories = try XCTUnwrap(json["stories"] as? [String: [String: Any]])
        let native = Dictionary(uniqueKeysWithValues: DesktopStories.all.map { ($0.id, $0) })
        XCTAssertEqual(Set(native.keys), Set(stories.keys), "native stories and manifest differ")
        for (id, entry) in stories {
            guard let story = native[id] else {
                XCTFail("\(entry["wave"] ?? "") story \(id) has no native rendering")
                continue
            }
            XCTAssertEqual(story.section, entry["section"] as? String, id)
            let css = try XCTUnwrap(entry["css"] as? [String: Any], id)
            for theme in [HzDesktopTheme.light, .dark] {
                let size = (css[theme.name] as? [String: Any]) ?? css
                let expected = CGSize(width: try XCTUnwrap(size["width"] as? Double, id),
                                      height: try XCTUnwrap(size["height"] as? Double, id))
                XCTAssertEqual(story.size(theme), expected, "\(id) \(theme.name)")
            }
        }
    }

    func testRenderGalleryPages() throws {
        guard storyFilter == nil else { return }
        try FileManager.default.createDirectory(at: Self.outputDirectory, withIntermediateDirectories: true)
        for page in DesktopGalleryPage.allCases where page.storySections.isEmpty {
            for theme in [HzDesktopTheme.light, .dark] {
                let name = "\(page.rawValue)-\(theme.name)"
                let image = try render(page.view.background(theme.colors.canvas).hzDesktopTheme(theme),
                                       width: DesktopGalleryPage.shotWidth, height: nil, name: name)
                XCTAssertEqual(image.width, Int(DesktopGalleryPage.shotWidth * 2), name)
                XCTAssertGreaterThan(image.height, 200, name)
                try write(image, name)
            }
        }
    }

    /// The canvas colour lands in the PNG bytes exactly as the token's sRGB value (no colour management on the way:
    /// the files carry no ICC profile, so the bytes are what tools/compare.py reads).
    func testCanvasPixelMatchesToken() throws {
        for theme in [HzDesktopTheme.light, .dark] {
            let page = DesktopGalleryPage.colors.view.background(theme.colors.canvas).hzDesktopTheme(theme)
            let bitmap = NSBitmapImageRep(cgImage: try render(page, width: DesktopGalleryPage.shotWidth, height: nil,
                                                              name: "colors"))
            XCTAssertEqual(bitmap.bitsPerSample, 8)
            var pixel = [Int](repeating: 0, count: bitmap.samplesPerPixel)
            bitmap.getPixel(&pixel, atX: 4, y: 4)
            let expected = theme.colors.canvas.resolve(in: EnvironmentValues())
            for (channel, value) in zip(pixel, [expected.red, expected.green, expected.blue]) {
                XCTAssertEqual(Double(channel), Double(value) * 255, accuracy: 1.5, theme.name)
            }
        }
    }

    private func render<V: View>(_ view: V, width: CGFloat, height: CGFloat?, name: String) throws -> CGImage {
        let renderer = ImageRenderer(content: view.frame(width: width, height: height, alignment: .topLeading)
            .hzStaticRendering())
        renderer.proposedSize = ProposedViewSize(width: width, height: height)
        // Grayscale anti-aliasing without CoreText's stem darkening ("font smoothing"): what the web root asks of the
        // browser (`-webkit-font-smoothing: antialiased`) and what the gallery app sets for itself
        // (`HzDesktopFonts.useWebFontSmoothing()`).
        var image: CGImage?
        renderer.render { size, draw in
            let w = Int((size.width * 2).rounded()), h = Int((size.height * 2).rounded())
            guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            context.scaleBy(x: 2, y: 2)
            context.setShouldSmoothFonts(false)
            context.setAllowsFontSmoothing(false)
            context.setShouldAntialias(true)
            context.setAllowsAntialiasing(true)
            context.setShouldSubpixelPositionFonts(true)
            context.setShouldSubpixelQuantizeFonts(false)
            draw(context)
            image = context.makeImage()
        }
        return try XCTUnwrap(image, "\(name) did not render")
    }

    private func write(_ image: CGImage, _ name: String) throws {
        let png = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]), name)
        try png.write(to: Self.outputDirectory.appendingPathComponent("\(name).png"))
    }
}
