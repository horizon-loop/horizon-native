#if os(iOS)
import HorizonCore
import HorizonMobile
import HorizonMobileGallery
import SwiftUI
import XCTest

/// Renders every reference screen in its reference state at @2x, dark and light, into `ios/build/hz-shots/`
/// (`<screen>-<theme>.png`). Compare with `python3 tools/compare.py ios/build/hz-shots --out ios/build/hz-shots/sheets`.
@MainActor
final class ScreenshotTests: XCTestCase {
    static let outputDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build/hz-shots", isDirectory: true)

    func testRenderReferenceScreens() throws {
        try FileManager.default.createDirectory(at: Self.outputDirectory, withIntermediateDirectories: true)
        for shot in GalleryShot.allCases {
            for (name, theme) in [("dark", HzTheme.dark), ("light", HzTheme.light)] {
                let image = try render(shot, theme: theme)
                XCTAssertEqual(image.size, shot.size, "\(shot.rawValue)-\(name)")
                XCTAssertEqual(image.scale, 2)
                let url = Self.outputDirectory.appendingPathComponent("\(shot.rawValue)-\(name).png")
                try XCTUnwrap(image.pngData()).write(to: url)
            }
        }
    }

    /// The agent components as the web's phone shots frame them (`docs/design/reference/<shot>-<theme>.png`, 1x):
    /// rendered at 2x into the same directory, scored by the same `tools/compare.py` run.
    func testRenderAgentComponents() throws {
        try FileManager.default.createDirectory(at: Self.outputDirectory, withIntermediateDirectories: true)
        for shot in GalleryAgentShot.allCases {
            for name in shot.themes {
                let theme = name == "dark" ? HzTheme.dark : HzTheme.light
                let content = shot.view
                    .frame(width: shot.size.width, height: shot.size.height, alignment: .top)
                    .background(theme.colors.bg)
                    .hzStaticRendering()
                    .hzTheme(theme)
                let renderer = ImageRenderer(content: content)
                renderer.scale = 2
                renderer.isOpaque = true
                renderer.proposedSize = ProposedViewSize(shot.size)
                let image = try XCTUnwrap(renderer.uiImage, "\(shot.rawValue)-\(name) did not render")
                XCTAssertEqual(image.size, shot.size, "\(shot.rawValue)-\(name)")
                let url = Self.outputDirectory.appendingPathComponent("\(shot.rawValue)-\(name).png")
                try XCTUnwrap(image.pngData()).write(to: url)
            }
        }
    }

    /// `scale-<screen>-<scale>.png`: the components board, light, at every `HzScale`. The regular shot matches
    /// `components-light.png`.
    func testRenderScales() throws {
        try FileManager.default.createDirectory(at: Self.outputDirectory, withIntermediateDirectories: true)
        let shot = try XCTUnwrap(GalleryShot.allCases.first { $0.rawValue == "components" })
        for scale in HzScale.allCases {
            let image = try render(shot, theme: .light, scale: scale)
            let url = Self.outputDirectory.appendingPathComponent("scale-\(shot.rawValue)-\(scale.rawValue).png")
            try XCTUnwrap(image.pngData()).write(to: url)
        }
    }

    private func render(_ shot: GalleryShot, theme: HzTheme, scale: HzScale = .regular) throws -> UIImage {
        let content = shot.view
            .hzScale(scale)
            .safeAreaPadding(shot.safeArea)
            .frame(width: shot.size.width, height: shot.size.height, alignment: .top)
            .background(theme.colors.bg)
            .hzStaticRendering()
            .hzTheme(theme)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.isOpaque = true
        renderer.proposedSize = ProposedViewSize(shot.size)
        return try XCTUnwrap(renderer.uiImage, "\(shot.rawValue) did not render")
    }
}
#endif
