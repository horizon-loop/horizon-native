#if OpenUI
import CoreGraphics
import Foundation
@testable import HorizonGenUIViews
@testable import HorizonOpenUI
import ImageIO
import OpenUI
import OpenUILang
import SwiftUI
import XCTest
#if os(iOS)
import HorizonMobile
#elseif os(macOS)
import HorizonDesktop
#endif

/// HorizonOpenUI against the web library's contract (`Fixtures`, synced from horizon-ui's `openui/` by
/// tools/sync-openui.py):
/// 1. the exported spec is `library.json`, except for the three kinds of difference OpenUI's Swift runtime cannot
///    express (`SpecDifference`);
/// 2. OpenUI's own spec 1.0 conformance cases pass at program level through OpenUILang (`InteractionTests` runs the
///    interaction cases through the runtime);
/// 3. HorizonUI's fixtures, whole and streamed, give lang-core's `expected.json`;
/// 4. every HorizonUI fixture renders, at 2x, dark and light, into `ios/build/openui-shots/<ios|macos>/<fixture>-<theme>.png`
///    in the A2UI fixture shots' frame, and is scored against the same platform's A2UI shot of the same fixture
///    (`ios/build/a2ui-shots`, written by HorizonA2UITests: run it first). Scores go to `scores.json` there.
@MainActor
final class HorizonOpenUITests: XCTestCase {
    #if os(iOS)
    static let platform = "ios"
    static let width: CGFloat = 390
    #else
    static let platform = "macos"
    static let width: CGFloat = 760
    #endif

    static let build = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("build", isDirectory: true)
    static let shots = build.appendingPathComponent("openui-shots/\(platform)", isDirectory: true)
    static let a2uiShots = build.appendingPathComponent("a2ui-shots/\(platform)", isDirectory: true)

    static func fixtures() throws -> URL {
        try XCTUnwrap(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
    }

    static func text(_ path: String) throws -> String {
        try String(contentsOf: fixtures().appendingPathComponent(path), encoding: .utf8)
    }

    // MARK: 1. The spec

    /// `HorizonOpenUI.library`'s spec is the web's `library.json`. Each difference must be one of the three kinds the
    /// runtime cannot express (`SpecDifference.Kind`); any other fails.
    func testExportedSpecIsTheWebLibrary() throws {
        let exported = try CanonicalJSON(json: HorizonOpenUI.library.specJSON)
        let web = try CanonicalJSON(json: Self.text("library.json"))
        let differences = SpecDifference.all(web: web, exported: exported)
        var counts: [SpecDifference.Kind: Int] = [:]
        var components: [SpecDifference.Kind: Set<String>] = [:]
        for difference in differences {
            guard let kind = difference.kind else {
                XCTFail("spec differs at \(difference.path): web \(difference.web), Swift \(difference.exported)")
                continue
            }
            counts[kind, default: 0] += 1
            let component = difference.path.split(separator: ".").dropFirst(difference.path.hasPrefix("schema.") ? 2 : 1).first
            components[kind, default: []].insert(component.map(String.init) ?? "?")
        }
        print("openui spec: \(differences.count) allowed differences: " + SpecDifference.Kind.allCases
            .map { "\(counts[$0] ?? 0) \($0) (\(components[$0]?.count ?? 0) components)" }.joined(separator: ", "))
        XCTAssertEqual(Set(counts.keys), Set(SpecDifference.Kind.allCases), "every allowed kind still occurs; drop the ones that no longer do")
    }

    func testEveryComponentHasAView() {
        let names = HorizonOpenUI.library.componentNames
        XCTAssertEqual(names.count, 67)
        let media: Set = ["Video", "AudioPlayer"]
        XCTAssertEqual(names.filter { HzGenUIViews.builders[$0] == nil && !media.contains($0) }, [],
                       "components without a \(Self.platform) view")
        XCTAssertEqual(Set(HorizonOpenUI.components.keys), Set(names))
        for name in HorizonOpenUI.substitutes.keys {
            XCTAssertTrue(names.contains(name), "substitute listed for unknown component \(name)")
        }
        print("openui substitutes (\(Self.platform)): " + HorizonOpenUI.substitutes.keys.sorted().joined(separator: ", "))
    }

    // MARK: 2. OpenUI's spec 1.0 cases (program level)

    /// The cases OpenUILang 1.3.0 fails, and how. Each must still fail (a fixed one fails the test: drop it here).
    static let knownSpecFailures = [
        "actions/011-action-list-is-data": "OpenUILang reports type-mismatch for a plain list of actions "
            + "(`[@Set(...), @ToAssistant(...)]`) in an ActionExpression prop and drops the prop; lang-core keeps the list as data",
    ]

    func testSpecConformanceProgramCases() throws {
        let root = try Self.fixtures().appendingPathComponent("spec-1.0")
        let runner = try Canonical(spec: Self.text("spec-1.0/library.json"), functions: [
            "Upper": LibraryFunction { args in .string((args["text"].map { $0.toJSString().string } ?? "").uppercased()) },
        ])
        var passed = 0, roundtrips = 0
        let cases = try caseFolders(root)
        for (id, files) in cases {
            let diffs = try files["validation.json"].map(Canonical.runValidation) ?? runner.run(files, id: id)
            if diffs.isEmpty { passed += 1 }
            if let known = Self.knownSpecFailures[id] {
                XCTExpectFailure("\(id): \(known)", strict: true) {
                    XCTAssertTrue(diffs.isEmpty, "\(id)\n  " + diffs.joined(separator: "\n  "))
                }
            } else {
                XCTAssertTrue(diffs.isEmpty, "\(id)\n  " + diffs.joined(separator: "\n  "))
            }
            if id.contains("-roundtrip-") { roundtrips += 1 }
        }
        print("openui spec-1.0: \(passed)/\(cases.count) program cases pass, \(Self.knownSpecFailures.count) known "
              + "OpenUILang failure (\(roundtrips) roundtrip case checked at program level only: OpenUILang has no "
              + "jsonToOpenUI serializer)")
        XCTAssertEqual(cases.count, 59)
    }

    // MARK: 3. HorizonUI's fixtures

    /// Each fixture through the parser built from the web's `library.json` and from `HorizonOpenUI.library`'s own spec.
    func testHorizonFixturesMatchLangCore() throws {
        let root = try Self.fixtures().appendingPathComponent("fixtures")
        let runners = try [
            ("library.json", Canonical(spec: Self.text("fixtures/library.json"))),
            ("HorizonOpenUI.library", Canonical(spec: HorizonOpenUI.library.specJSON)),
        ]
        let cases = try caseFolders(root)
        XCTAssertEqual(cases.filter { $0.id.hasPrefix("program/") }.count, 9)
        XCTAssertEqual(cases.filter { $0.id.hasPrefix("streaming/") }.count, 27)
        for (label, runner) in runners {
            var passed = 0
            for (id, files) in cases {
                let diffs = try runner.run(files, id: id)
                if diffs.isEmpty { passed += 1 } else { XCTFail("\(label) \(id)\n  " + diffs.joined(separator: "\n  ")) }
            }
            print("openui fixtures (\(label)): \(passed)/\(cases.count) pass (program: whole; streaming: streamed and batch)")
        }
    }

    // MARK: 4. Shots

    func testRenderFixtures() async throws {
        let root = try Self.fixtures().appendingPathComponent("fixtures/program")
        try FileManager.default.createDirectory(at: Self.shots, withIntermediateDirectories: true)
        var scores: [String: Double?] = [:]
        for folder in try FileManager.default.contentsOfDirectory(atPath: root.path).sorted() {
            let program = root.appendingPathComponent(folder).appendingPathComponent("input.oui")
            guard FileManager.default.fileExists(atPath: program.path) else { continue }
            // `001-approval-card` is the A2UI fixture `approval-card`.
            let name = String(folder.drop { $0.isNumber }.dropFirst())
            let source = try String(contentsOf: program, encoding: .utf8)
            for dark in [true, false] {
                let file = "\(name)-\(dark ? "dark" : "light")"
                let errors = RenderErrors()
                let image = try await snapshot(source, dark: dark, errors: errors)
                XCTAssertEqual(errors.messages, [], "\(file): the renderer reported errors")
                try write(image, to: Self.shots.appendingPathComponent("\(file).png"))
                XCTAssertGreaterThan(ShotScore.inkShare(image), 0.005, "\(file) is blank")
                let reference = Self.a2uiShots.appendingPathComponent("\(file).png")
                guard let a2ui = ShotScore.load(reference) else {
                    scores[file] = .some(nil)
                    continue
                }
                let score = ShotScore.score(image, a2ui)
                scores[file] = score
                XCTAssertLessThan(score, 0.5, "\(file) differs from the A2UI shot in \(Int(score * 100))% of its pixels")
            }
        }
        let report = scores.sorted { $0.key < $1.key }
            .map { "\($0.key): " + ($0.value.map { String(format: "%.2f%%", $0 * 100) } ?? "no A2UI shot") }
        print("openui shots vs a2ui (\(Self.platform), target <= 1%):\n  " + report.joined(separator: "\n  "))
        let json = Dictionary(uniqueKeysWithValues: scores.map { ($0.key, $0.value.map { $0 as Any } ?? NSNull()) })
        try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
            .write(to: Self.shots.appendingPathComponent("scores.json"))
    }

    /// The message rendered by an `ImageRenderer`, kept alive until two passes in a row agree: the view's session
    /// takes the text on the next main-actor turn, so the first pass is empty.
    private func snapshot(_ source: String, dark: Bool, errors: RenderErrors) async throws -> CGImage {
        let message = OpenUIView(source, isStreaming: false).openUILibrary(HorizonOpenUI.library)
            .onOpenUIError { errors.messages += $0.map { "\($0.code.rawValue) \($0.statementId ?? "-"): \($0.message)" } }
        #if os(iOS)
        let theme = dark ? HzTheme.dark : HzTheme.light
        let content = message
            .padding(HzTokens.Space.screenMargin)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: Self.width, alignment: .top)
            .background(theme.colors.bg.padding(-2))
            .hzStaticRendering()
            .hzTheme(theme)
            .environment(\.colorScheme, dark ? .dark : .light)
        #else
        let theme = dark ? HzDesktopTheme.dark : HzDesktopTheme.light
        let content = message
            .padding(HzDesktopTokens.Space.s24)
            .frame(width: Self.width, alignment: .top)
            .background(theme.colors.canvas)
            .hzStaticRendering()
            .hzDesktopTheme(theme)
            .environment(\.colorScheme, dark ? .dark : .light)
        #endif
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.isOpaque = true
        renderer.proposedSize = ProposedViewSize(width: Self.width, height: nil)
        var last: CGImage?
        for _ in 0..<60 {
            let image = renderer.cgImage
            if let image, let last, ShotScore.score(image, last) == 0, ShotScore.inkShare(image) > 0.005 { return image }
            last = image
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        return try XCTUnwrap(last, "nothing rendered")
    }

    private func write(_ image: CGImage, to url: URL) throws {
        let data = NSMutableData()
        let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(destination))
        try (data as Data).write(to: url)
    }
}

/// What `onOpenUIError` reported while a fixture rendered.
@MainActor
private final class RenderErrors {
    var messages: [String] = []
}

// MARK: - Spec differences

/// One place where the exported spec differs from the web's `library.json`, and the allowed kind it is (nil: not
/// allowed). OpenUI's Swift runtime (1.3.0) cannot express these three:
struct SpecDifference {
    enum Kind: String, CaseIterable, CustomStringConvertible {
        /// An optional action prop prints `ActionExpression` in its signature; the web's zod `.optional()` of the
        /// action schema prints the expanded type (`{type: "open_url", url: string} | ...`). The schema is the same
        /// `$ref` to `ActionExpression` on both.
        case actionSignature
        /// A child slot (`child`, `children`, `actions`, ...) exports `{}` (any value) where the web writes an `anyOf`
        /// of every component's `$ref`: the runtime's "any component" type (`OpenUIChild`, `OpenUIChildren`,
        /// `OpenUIEntry`) has no schema of its own. The parser then reads a string there as text instead of a type
        /// mismatch; the web's stricter slots stay the contract.
        case childSlot
        /// DataGrid rows are `Record<string, any>` (`[String: OpenUIValue]`): the runtime's objects are closed, and the
        /// web's open `{id, ...cells}` object would drop the cells.
        case dataGridRows

        var description: String { rawValue }
    }

    let path: String
    let web: CanonicalJSON
    let exported: CanonicalJSON
    let kind: Kind?

    /// The differences, at the deepest place each one can be named.
    static func all(web: CanonicalJSON, exported: CanonicalJSON) -> [SpecDifference] {
        var out: [SpecDifference] = []
        walk(web, exported, path: [], into: &out)
        return out
    }

    private static func walk(_ web: CanonicalJSON, _ exported: CanonicalJSON, path: [String], into out: inout [SpecDifference]) {
        guard web != exported else { return }
        if let kind = schemaKind(web, exported, path: path) {
            out.append(SpecDifference(path: path.joined(separator: "."), web: web, exported: exported, kind: kind))
            return
        }
        switch (web, exported) {
        case (.object(let a), .object(let b)):
            for key in Set(a.keys).union(b.keys).sorted() {
                walk(a[key] ?? .null, b[key] ?? .null, path: path + [key], into: &out)
            }
        case (.array(let a), .array(let b)) where a.count == b.count:
            for (index, pair) in zip(a, b).enumerated() { walk(pair.0, pair.1, path: path + ["\(index)"], into: &out) }
        case (.string(let a), .string(let b)) where path.count == 3 && path[0] == "components" && path[2] == "signature":
            out += signature(a, b, component: path[1], path: path.joined(separator: "."))
        default:
            out.append(SpecDifference(path: path.joined(separator: "."), web: web, exported: exported, kind: nil))
        }
    }

    /// `schema.$defs.<Component>.properties.<prop>[...]`: a child slot, or DataGrid's row type.
    private static func schemaKind(_ web: CanonicalJSON, _ exported: CanonicalJSON, path: [String]) -> Kind? {
        guard path.count >= 5, path[0] == "schema", path[1] == "$defs", path[3] == "properties" else { return nil }
        if case .object(let members) = exported, members.isEmpty, let refs = web["anyOf"]?.arrayValue,
           case .object(let slot) = web, slot.count == 1, refs.count == 67,
           refs.allSatisfy({ $0["$ref"]?.stringValue?.hasPrefix("#/$defs/") == true }) {
            return .childSlot
        }
        if path[2] == "DataGrid", path[4] == "rows", path.count == 6, path[5] == "items",
           web["properties"]?["id"] != nil, web["additionalProperties"] == .object([:]),
           exported["propertyNames"] != nil, exported["additionalProperties"] == .object([:]) {
            return .dataGridRows
        }
        return nil
    }

    /// A signature's params, compared one by one: an action prop printed `ActionExpression` against the web's
    /// expanded type, DataGrid's `rows` as a record.
    private static func signature(_ web: String, _ exported: String, component: String, path: String) -> [SpecDifference] {
        let a = params(web), b = params(exported)
        guard a.head == b.head, a.params.count == b.params.count else {
            return [SpecDifference(path: path, web: .string(web), exported: .string(exported), kind: nil)]
        }
        return zip(a.params, b.params).compactMap { webParam, swiftParam in
            guard webParam != swiftParam else { return nil }
            let name = webParam.prefix { $0 != ":" }
            var kind: Kind?
            if name == swiftParam.prefix(while: { $0 != ":" }) {
                if swiftParam == "\(name): ActionExpression", webParam.hasPrefix("\(name): {type: \"open_url\"") {
                    kind = .actionSignature
                } else if component == "DataGrid", name == "rows",
                          swiftParam == "rows: Record<string, any>[]", webParam.hasPrefix("rows: {id: string") {
                    kind = .dataGridRows
                }
            }
            return SpecDifference(path: "\(path)(\(name))", web: .string(webParam), exported: .string(swiftParam), kind: kind)
        }
    }

    /// `Name(a: T, b?: U)` as `Name` and its params, split at the top-level commas.
    private static func params(_ signature: String) -> (head: Substring, params: [String]) {
        guard let open = signature.firstIndex(of: "("), signature.hasSuffix(")") else { return (Substring(signature), []) }
        var params: [String] = [], current = "", depth = 0
        for character in signature[signature.index(after: open)..<signature.index(before: signature.endIndex)] {
            switch character {
            case "{", "[", "(", "<": depth += 1
            case "}", "]", ")", ">": depth -= 1
            default: break
            }
            if character == ",", depth == 0 {
                params.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { params.append(current.trimmingCharacters(in: .whitespaces)) }
        return (signature[..<open], params)
    }
}

// MARK: - Shot scores

/// The measure of tools/compare.py and horizon-ui's scripts/a2ui-parity.py: the share of pixels whose largest channel
/// difference exceeds 24/255. Shots are not resized: the shorter is extended with its own last row's left pixel (its
/// canvas), so a height difference counts as differing rows.
enum ShotScore {
    struct Pixels {
        let width: Int, height: Int
        let bytes: [UInt8]

        init(_ image: CGImage) {
            width = image.width
            height = image.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            self.bytes = bytes
        }

        /// Row 0 is the top; past the last row, the canvas.
        func pixel(_ x: Int, _ y: Int) -> (UInt8, UInt8, UInt8) {
            let row = min(y, height - 1), column = y < height ? min(x, width - 1) : 0
            let i = (row * width + column) * 4
            return (bytes[i], bytes[i + 1], bytes[i + 2])
        }
    }

    static func score(_ a: CGImage, _ b: CGImage) -> Double {
        let p = Pixels(a), q = Pixels(b)
        let width = max(p.width, q.width), height = max(p.height, q.height)
        var hits = 0
        for y in 0..<height {
            for x in 0..<width {
                let s = p.pixel(x, y), t = q.pixel(x, y)
                let d = max(abs(Int(s.0) - Int(t.0)), abs(Int(s.1) - Int(t.1)), abs(Int(s.2) - Int(t.2)))
                if d > 24 { hits += 1 }
            }
        }
        return Double(hits) / Double(width * height)
    }

    /// The share of pixels that differ from the top-left one (the canvas): ~0 for a blank shot.
    static func inkShare(_ image: CGImage) -> Double {
        let p = Pixels(image)
        let canvas = p.pixel(0, 0)
        var ink = 0
        for y in 0..<p.height {
            for x in 0..<p.width {
                let s = p.pixel(x, y)
                if max(abs(Int(s.0) - Int(canvas.0)), abs(Int(s.1) - Int(canvas.1)), abs(Int(s.2) - Int(canvas.2))) > 24 {
                    ink += 1
                }
            }
        }
        return Double(ink) / Double(p.width * p.height)
    }

    static func load(_ url: URL) -> CGImage? {
        guard FileManager.default.fileExists(atPath: url.path),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}
#endif
