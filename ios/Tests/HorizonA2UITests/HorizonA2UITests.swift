import A2UICore
import A2UISwiftUI
import BasicCatalog
@testable import HorizonA2UI
@testable import HorizonGenUIViews
import JSONSchema
import SwiftUI
import XCTest
#if os(iOS)
import HorizonMobile
#elseif os(macOS)
import HorizonDesktop
#endif

/// The catalogs and the fixtures (`Fixtures/*.json`: A2UI 1.0 message arrays; the HorizonUI ones are synced from
/// the web library by tools/sync-a2ui-catalog.py). Every fixture is rendered at 2x, dark and light, into
/// `ios/build/a2ui-shots/<ios|macos>/<fixture>-<theme>.png`: iOS at the phone width, macOS in the web fixture page's
/// frame (a 760pt column, 24pt padding) so horizon-ui's `npm run a2ui:parity` scores it against the web at one width.
@MainActor
final class HorizonA2UITests: XCTestCase {
    #if os(iOS)
    static let platform = "ios"
    static let width: CGFloat = 390
    #else
    static let platform = "macos"
    static let width: CGFloat = 760
    #endif

    static let outputDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build/a2ui-shots/\(platform)", isDirectory: true)

    func testBasicCatalogIsTheV10BasicCatalogWithHorizonViews() {
        let catalog = HorizonA2UI.basicCatalog()
        XCTAssertEqual(catalog.id, "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json")
        XCTAssertEqual(Set(catalog.components.keys), Set(V10BasicCatalog.components.map(\.name)))
        XCTAssertEqual(catalog.components.count, 18)
        for name in catalog.components.keys {
            XCTAssertNotNil(HorizonA2UIViews.builders[name], "no Horizon view for basic \(name)")
        }
        XCTAssertNotNil(catalog.functions["formatString"])
    }

    func testEveryHorizonCatalogComponentHasAView() {
        let catalog = HorizonA2UI.catalog()
        XCTAssertEqual(catalog.id, HorizonA2UI.catalogID)
        let missing = catalog.components.keys.filter { HorizonA2UIViews.builders[$0] == nil }.sorted()
        XCTAssertEqual(missing, [], "HorizonUI catalog components without a \(Self.platform) view")
        for name in HorizonA2UIViews.substitutes.keys {
            XCTAssertNotNil(HorizonA2UIViews.builders[name], "substitute listed for unknown component \(name)")
        }
    }

    func testBasicIconsResolveToLucideOutlines() {
        for name in ["accountCircle", "add", "warning", "volumeUp"] {
            XCTAssertNotNil(A2UIIcons.basic[name], name)
        }
        XCTAssertEqual(A2UIIcons.basic.count, 59)
        XCTAssertNotNil(A2UIIcons.elements(named: "GitBranch"), "HorizonUI icon names resolve")
    }

    #if os(iOS)
    /// Strong text is Geist SemiBold and inline code Geist Mono 13, as on Compose and the web (SwiftUI's own bold is
    /// Geist Bold and its code the body size, which set the phone's text wider than Android's).
    func testInlineMarkdownSetsStrongAndCodeLikeComposeAndTheWeb() {
        let string = A2UIMarkdownBlock.inline("a **b** `c` *d*", style: HzTokens.Typography.body)
        var fonts: [String: Font?] = [:]
        var intents: [String: InlinePresentationIntent?] = [:]
        for run in string.runs {
            let text = String(string[run.range].characters)
            fonts[text] = string[run.range].swiftUI.font
            intents[text] = run.inlinePresentationIntent
        }
        XCTAssertEqual(fonts["b"], HzTokens.Typography.body.weighted(600).font)
        XCTAssertEqual(fonts["c"], HzTokens.Typography.code.font)
        XCTAssertNil(intents["b"] ?? nil)
        XCTAssertNil(intents["c"] ?? nil)
        XCTAssertEqual(intents["d"] ?? nil, .emphasized, "emphasis is left to SwiftUI (upright: no Geist italic)")
        XCTAssertEqual(fonts["d"] ?? nil, nil)
        let heading = A2UIMarkdownBlock.inline("**x**", style: HzTokens.Typography.title)
        XCTAssertEqual(heading.runs.first.flatMap { heading[$0.range].swiftUI.font }, HzTokens.Typography.title.font)
    }
    #endif

    /// Question's Tell me more props: `moreText` writes the user's text back to its data path, `morePlaceholder`
    /// and `submitLabel` are read (bound or literal), and a Question without them keeps the kit's defaults.
    func testQuestionMoreTextWritesBackAndLabelsAreRead() async throws {
        let payload = try JSONDecoder().decode(JSONValue.self, from: Data("""
        [
          {"version": "1.0", "createSurface": {"surfaceId": "notes",
            "catalogId": "https://horizonui.dev/a2ui/v1/catalog.json"}},
          {"version": "1.0", "updateComponents": {"surfaceId": "notes", "components": [
            {"id": "root", "component": "Column", "children": ["asking", "plain"]},
            {"id": "asking", "component": "Question", "title": "Where should notes live?",
             "options": [{"id": "sqlite", "label": "SQLite"}], "allowMore": true, "value": ["more"],
             "moreText": {"@path": "/answer/more"}, "morePlaceholder": {"@path": "/copy/placeholder"},
             "submitLabel": "Pick this"},
            {"id": "plain", "component": "Question", "title": "Ship it?",
             "options": [{"id": "ship", "label": "Ship"}]}
          ]}},
          {"version": "1.0", "updateDataModel": {"surfaceId": "notes", "path": "/",
            "value": {"answer": {"more": ""}, "copy": {"placeholder": "Ask about the trade-off"}}}}
        ]
        """.utf8))
        let processor = MessageProcessor(catalogs: HorizonA2UI.catalogs())
        try processor.processMessages(payload)
        var surface: SurfaceViewModel?
        for _ in 0..<200 {
            surface = processor.surfaceGroupModel.allSurfaces()["notes"]
            if surface?.rootNode != nil { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let root = try XCTUnwrap(surface?.rootNode)
        func find(_ id: String, in node: Node) -> Node? {
            node.id == id ? node : node.allChildNodes.lazy.compactMap { find(id, in: $0) }.first
        }
        let asking = A2UINodeProps(node: try XCTUnwrap(find("asking", in: root)), catalogs: [:], defaultCatalogID: nil)
        let plain = A2UINodeProps(node: try XCTUnwrap(find("plain", in: root)), catalogs: [:], defaultCatalogID: nil)

        var local: String?
        let more = A2UIAgentBindings(node: asking).text("moreText", local: Binding(get: { local }, set: { local = $0 }))
        more.wrappedValue = "How much slower is search?"
        XCTAssertEqual(surface?.dataModel.get("/answer/more"), .string("How much slower is search?"))
        XCTAssertNil(local, "a bound moreText writes the data model, not local state")

        XCTAssertEqual(A2UIQuestion.morePlaceholder(asking), "Ask about the trade-off")
        XCTAssertEqual(A2UIQuestion.submitLabel(asking), "Pick this")
        XCTAssertEqual(A2UIQuestion.morePlaceholder(plain), "What should the agent explain?")
        XCTAssertNil(A2UIQuestion.submitLabel(plain))
    }

    /// A catalog "number" holding a whole number reads as an Int: `Column` `gap: 4` is 4 (16pt, the web's gap-4), not
    /// the default 3; a fraction is not an Int.
    func testWholeNumberPropsReadAsInt() async throws {
        let payload = try JSONDecoder().decode(JSONValue.self, from: Data("""
        [
          {"version": "1.0", "createSurface": {"surfaceId": "gaps",
            "catalogId": "https://horizonui.dev/a2ui/v1/catalog.json"}},
          {"version": "1.0", "updateComponents": {"surfaceId": "gaps", "components": [
            {"id": "root", "component": "Column", "gap": 4, "children": ["bar"]},
            {"id": "bar", "component": "ProgressBar", "value": 0.5}
          ]}}
        ]
        """.utf8))
        let processor = MessageProcessor(catalogs: HorizonA2UI.catalogs())
        try processor.processMessages(payload)
        var root: Node?
        for _ in 0..<200 {
            root = processor.surfaceGroupModel.allSurfaces()["gaps"]?.rootNode
            if root != nil { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let column = A2UINodeProps(node: try XCTUnwrap(root), catalogs: [:], defaultCatalogID: nil)
        XCTAssertEqual(column.int(for: "gap"), 4)
        let bar = try XCTUnwrap(column.children(for: "children").first)
        XCTAssertEqual(bar.double(for: "value"), 0.5)
        XCTAssertNil(bar.int(for: "value"))
    }

    /// A Row without weights is the web's flex row (`A2UIFlexRow`): two full-width fields (OpenUI drops `weight`) each
    /// take the web input's width, side by side on macOS; on the phone they don't fit side by side, so they stack.
    /// Weighted fields still share the row.
    func testWeightlessRowLaysOutLikeTheWebAndWeightedRowsShareTheWidth() async throws {
        func surface(_ id: String, _ weight: String) -> String {
            """
              {"version": "1.0", "createSurface": {"surfaceId": "\(id)",
                "catalogId": "https://horizonui.dev/a2ui/v1/catalog.json"}},
              {"version": "1.0", "updateComponents": {"surfaceId": "\(id)", "components": [
                {"id": "root", "component": "Row", "children": ["a", "b"]},
                {"id": "a", "component": "TextField", "value": "John"\(weight)},
                {"id": "b", "component": "TextField", "value": "Doe"\(weight)}
              ]}}
            """
        }
        let payload = try JSONDecoder().decode(JSONValue.self, from: Data(
            "[\(surface("plain", "")),\(surface("weighted", #", "weight": 1"#))]".utf8))
        let catalogs = HorizonA2UI.catalogs()
        let processor = MessageProcessor(catalogs: catalogs)
        try processor.processMessages(payload)
        var surfaces: [String: SurfaceViewModel] = [:]
        for _ in 0..<200 {
            surfaces = processor.surfaceGroupModel.allSurfaces()
            if surfaces.count == 2, surfaces.values.allSatisfy({ $0.rootNode != nil }) { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        let plain = try XCTUnwrap(size(of: Surface(viewModel: try XCTUnwrap(surfaces["plain"]), catalogs: catalogs)))
        let weighted = try XCTUnwrap(size(of: Surface(viewModel: try XCTUnwrap(surfaces["weighted"]), catalogs: catalogs)))
        #if os(macOS)
        let basis: CGFloat = 190 // the web's `<input>` well (A2UIFlexRow.inputBasis())
        XCTAssertEqual(plain.width, 2 * basis + 12, accuracy: 1, "two fields at the web input's width, 12 apart")
        XCTAssertEqual(weighted.width, Self.rowWidth, accuracy: 1, "weighted fields share the whole row")
        XCTAssertEqual(plain.height, weighted.height, accuracy: 1, "side by side")
        #else
        XCTAssertGreaterThan(plain.height, 1.8 * weighted.height, "two 190 fields do not fit a phone row: they stack")
        XCTAssertEqual(weighted.width, Self.rowWidth, accuracy: 1, "weighted fields share the whole row")
        #endif
    }

    /// The width the row test proposes: the fixture frame's content width (the phone's 390 less its 16 margins).
    #if os(iOS)
    static let rowWidth: CGFloat = 358
    #else
    static let rowWidth: CGFloat = 712
    #endif

    /// The laid-out size of [surface] proposed `rowWidth` (1x, light theme, static rendering).
    private func size(of surface: Surface) -> CGSize? {
        #if os(iOS)
        let content = surface.hzStaticRendering().hzTheme(HzTheme.light)
        #else
        let content = surface.hzStaticRendering().hzDesktopTheme(HzDesktopTheme.light)
        #endif
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: Self.rowWidth, height: nil)
        guard let image = renderer.cgImage else { return nil }
        return CGSize(width: image.width, height: image.height)
    }

    func testRenderFixtures() async throws {
        let urls = try XCTUnwrap(Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: "Fixtures"))
        XCTAssertFalse(urls.isEmpty)
        try FileManager.default.createDirectory(at: Self.outputDirectory, withIntermediateDirectories: true)
        for url in urls.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            try await render(fixture: url)
        }
    }

    private func render(fixture url: URL) async throws {
        let name = url.deletingPathExtension().lastPathComponent
        let payload = try JSONDecoder().decode(JSONValue.self, from: Data(contentsOf: url))
        let catalogs = HorizonA2UI.catalogs()
        let processor = MessageProcessor(catalogs: catalogs)
        let errors = ErrorLog()
        processor.outboundListener = { message in
            if case .error = message { errors.append("\(message)") }
        }
        try processor.processMessages(payload)

        var surfaces: [SurfaceViewModel] = []
        for _ in 0..<200 {
            surfaces = processor.surfaceGroupModel.allSurfaces().values.sorted { $0.surfaceID < $1.surfaceID }
            if !surfaces.isEmpty, surfaces.allSatisfy({ $0.rootNode != nil }) { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertFalse(surfaces.isEmpty, "\(name): no surface")
        XCTAssertEqual(errors.messages, [], "\(name): renderer errors")

        for surface in surfaces {
            XCTAssertNotNil(surface.rootNode, "\(name)/\(surface.surfaceID): no root")
            for dark in [true, false] {
                let file = surfaces.count == 1 ? name : "\(name)-\(surface.surfaceID)"
                let image = try XCTUnwrap(snapshot(Surface(viewModel: surface, catalogs: catalogs), dark: dark),
                                          "\(file) did not render")
                try write(image, to: Self.outputDirectory.appendingPathComponent("\(file)-\(dark ? "dark" : "light").png"))
            }
        }
    }

    #if os(iOS)
    private func snapshot(_ surface: Surface, dark: Bool) -> CGImage? {
        let theme = dark ? HzTheme.dark : HzTheme.light
        // fixedSize: the surface is laid out at its ideal height in both of ImageRenderer's passes; proposed the
        // measured height, the phone's fit-or-stack rows can answer differently and leave uncovered (black) bands.
        // The fill bleeds past the frame so the last pixel row of a fractional height is covered too.
        let content = surface
            .padding(HzTokens.Space.screenMargin)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: Self.width, alignment: .top)
            .background(theme.colors.bg.padding(-2))
            .hzStaticRendering()
            .hzTheme(theme)
            .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.isOpaque = true
        renderer.proposedSize = ProposedViewSize(width: Self.width, height: nil)
        return renderer.cgImage
    }
    #else
    private func snapshot(_ surface: Surface, dark: Bool) -> CGImage? {
        let theme = dark ? HzDesktopTheme.dark : HzDesktopTheme.light
        let content = surface
            .padding(HzDesktopTokens.Space.s24)
            .frame(width: Self.width, alignment: .top)
            .background(theme.colors.canvas)
            .hzStaticRendering()
            .hzDesktopTheme(theme)
            .environment(\.colorScheme, dark ? .dark : .light)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.isOpaque = true
        renderer.proposedSize = ProposedViewSize(width: Self.width, height: nil)
        return renderer.cgImage
    }
    #endif

    private func write(_ image: CGImage, to url: URL) throws {
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        try (data as Data).write(to: url)
    }
}

private final class ErrorLog: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [String] = []
    var messages: [String] { lock.withLock { stored } }
    func append(_ message: String) { lock.withLock { stored.append(message) } }
}
