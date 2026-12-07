#if OpenUI
import OpenUI
import SwiftUI
import XCTest

/// What OpenUI's Swift runtime 1.3.0 cannot decode in a component's props (HorizonOpenUI's doc comment lists the
/// HorizonUI props it hits): an inline object that holds a list of inline objects, and a child component inside an
/// item of a list, decode to nil, so the item is dropped. Values made by the host decode (`_openUIMake`), and so do
/// two-way props (DiffReview `files`, ReviewFinding `findings`). Strict expected failures: when a runtime update
/// decodes them, this test fails; drop the expectation then.
@MainActor
final class RuntimeLimitTests: XCTestCase {
    func testNestedInlineObjectsInProps() async throws {
        LimitProbe.seen = nil
        let program = """
        root = Probe([{id: "a", steps: [{text: "y"}]}], [{id: "b", tags: ["q"]}], [{title: "A", child: t}])
        t = ProbeText("hi")
        """
        let library = OpenUILibrary(root: LimitProbe.self, components: [LimitProbe.self, LimitText.self])
        let renderer = ImageRenderer(content: OpenUIView(program, isStreaming: false).openUILibrary(library).frame(width: 200))
        for _ in 0..<40 where LimitProbe.seen == nil {
            _ = renderer.cgImage
            try await Task.sleep(nanoseconds: 25_000_000)
        }
        let seen = try XCTUnwrap(LimitProbe.seen, "the probe never drew")
        XCTAssertEqual(seen.flats, 1, "an object holding a list of strings decodes")
        XCTExpectFailure("OpenUI 1.3.0: an inline object holding a list of inline objects decodes to nil", strict: true) {
            XCTAssertEqual(seen.flows, 1)
        }
        XCTExpectFailure("OpenUI 1.3.0: a child component in a list item decodes to nil", strict: true) {
            XCTAssertEqual(seen.tabs, 1)
        }
    }
}

@OpenUIModel(.inline)
struct LimitStep {
    var text: String
}

@OpenUIModel(.inline)
struct LimitFlow {
    var id: String
    var steps: [LimitStep]
}

@OpenUIModel(.inline)
struct LimitFlat {
    var id: String
    var tags: [String]
}

@OpenUIModel(.inline)
struct LimitTab {
    var title: String
    var child: OpenUIEntry
}

/// Records how many items of each list prop decoded.
@OpenUIName("Probe")
@OpenUIComponent
struct LimitProbe: View {
    var flows: [LimitFlow]
    var flats: [LimitFlat]
    var tabs: [LimitTab]

    static var seen: (flows: Int, flats: Int, tabs: Int)?

    var body: some View {
        let _ = Self.seen = (flows.count, flats.count, tabs.count)
        Text("probe")
    }
}

@OpenUIName("ProbeText")
@OpenUIComponent
struct LimitText: View {
    var text: String
    var body: some View { Text(text) }
}
#endif
