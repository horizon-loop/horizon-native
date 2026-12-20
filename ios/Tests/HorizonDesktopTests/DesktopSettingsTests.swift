import AppKit
import HorizonDesktop
import SwiftUI
import XCTest

/// The settings screen's rules: fuzzy matching, settings tree filtering and breadcrumbs, the tree's keyboard, the
/// Modified state, the parameter panel's drafts, formatting and slider stepping, the xl dialog.
@MainActor
final class DesktopSettingsTests: DesktopAuditTestCase {
    // MARK: Fuzzy matching

    func testFuzzyMatchesSubsequencesAcrossWordStarts() {
        XCTAssertEqual(HzFuzzy.match("rate", in: "RateTable")?.ranges, [0..<4])
        XCTAssertNil(HzFuzzy.match("rate", in: "Reformat Code"), "a jump into another word needs its first letter")
        XCTAssertEqual(HzFuzzy.match("rt", in: "RateTable")?.ranges, [0..<1, 4..<5], "word starts win")
        XCTAssertEqual(HzFuzzy.match("", in: "Font"), HzFuzzyMatch(score: 0, ranges: []))
        XCTAssertNil(HzFuzzy.match("fonts", in: "Font"))
        XCTAssertEqual(HzFuzzy.match("FONT", in: "Font")?.ranges, [0..<4], "case-insensitive")
        let consecutive = HzFuzzy.match("mod", in: "Models")?.score ?? 0
        let scattered = HzFuzzy.match("mds", in: "Models")?.score ?? 0
        XCTAssertGreaterThan(consecutive, scattered)
    }

    // MARK: Settings tree

    func testFilterKeepsMatchesTheirAncestorsAndEverythingUnderAMatch() {
        let tree = HzSettingsNode.demo
        XCTAssertEqual(HzSettingsTree.filter(tree, query: "").map(\.id), tree.map(\.id), "no query: every node")

        let font = HzSettingsTree.filter(tree, query: "font")
        XCTAssertEqual(font.map(\.id), ["editor"], "the group of a matching page stays")
        XCTAssertEqual(font.first?.children.map(\.id), ["editor-font"])
        XCTAssertEqual(font.first?.labelMatches, [], "the group itself is not marked")
        XCTAssertEqual(font.first?.children.first?.labelMatches, [0..<4])

        let apollo = HzSettingsTree.filter(tree, query: "apollo")
        XCTAssertEqual(apollo.map(\.id), ["apollo"])
        XCTAssertEqual(apollo.first?.children.map(\.id), ["apollo-models", "apollo-context", "apollo-permissions"],
                       "everything under a matching group stays")

        let ext = HzSettingsTree.filter(tree, query: "ext")
        XCTAssertEqual(ext.first(where: { $0.id == "extensions" })?.badge, "12", "badges survive filtering")

        XCTAssertTrue(HzSettingsTree.filter(tree, query: "zzz").isEmpty)
    }

    func testBreadcrumbAndGroups() {
        let tree = HzSettingsNode.demo
        XCTAssertEqual(HzSettingsTree.path(to: "apollo-models", in: tree), ["Apollo", "Models"])
        XCTAssertEqual(HzSettingsTree.path(to: "build", in: tree), ["Build"])
        XCTAssertNil(HzSettingsTree.path(to: "missing", in: tree))
        XCTAssertEqual(HzSettingsTree.groupIDs(tree), ["workspace", "editor", "source", "apollo"])
    }

    func testTreeKeyboardMovesOpensClosesAndActivates() {
        let nodes = HzSettingsTree.filter(HzSettingsNode.demo, query: "")
        var expanded = Set(HzSettingsTree.groupIDs(HzSettingsNode.demo))
        var rows = HzTreeKeyboard.rows(nodes, expanded: expanded)
        XCTAssertEqual(rows.count, 6 + 2 + 4 + 2 + 3, "every group open")

        XCTAssertEqual(HzTreeKeyboard.effect(of: .downArrow, rows: rows, selected: "apollo-models"),
                       .select("apollo-context"))
        XCTAssertEqual(HzTreeKeyboard.effect(of: .upArrow, rows: rows, selected: "apollo-models"), .select("apollo"))
        XCTAssertEqual(HzTreeKeyboard.effect(of: .downArrow, rows: rows, selected: nil), .select("workspace"))
        XCTAssertEqual(HzTreeKeyboard.effect(of: .upArrow, rows: rows, selected: "workspace"), .select("workspace"),
                       "Up stops at the top")
        XCTAssertEqual(HzTreeKeyboard.effect(of: .end, rows: rows, selected: "workspace"),
                       .select("apollo-permissions"))
        XCTAssertEqual(HzTreeKeyboard.effect(of: .home, rows: rows, selected: "build"), .select("workspace"))
        XCTAssertEqual(HzTreeKeyboard.effect(of: .leftArrow, rows: rows, selected: "apollo-models"), .select("apollo"),
                       "Left on a page goes to its group")
        XCTAssertEqual(HzTreeKeyboard.effect(of: .leftArrow, rows: rows, selected: "apollo"),
                       .setOpen("apollo", false), "Left on an open group closes it")
        XCTAssertEqual(HzTreeKeyboard.effect(of: .rightArrow, rows: rows, selected: "apollo"),
                       .select("apollo-models"), "Right on an open group enters it")
        XCTAssertEqual(HzTreeKeyboard.effect(of: .return, rows: rows, selected: "build"), .activate("build"))
        XCTAssertNil(HzTreeKeyboard.effect(of: "x", rows: rows, selected: "build"), "letters go to typeahead")

        expanded.remove("editor")
        rows = HzTreeKeyboard.rows(nodes, expanded: expanded)
        XCTAssertFalse(rows.contains { $0.id == "editor-font" }, "a closed group hides its pages")
        XCTAssertEqual(HzTreeKeyboard.effect(of: .rightArrow, rows: rows, selected: "editor"),
                       .setOpen("editor", true))
        XCTAssertEqual(HzTreeKeyboard.effect(of: .downArrow, rows: rows, selected: "editor"), .select("extensions"))

        XCTAssertEqual(HzTreeKeyboard.typeahead("s", rows: rows, selected: "workspace-appearance"),
                       "workspace-shortcuts")
        XCTAssertEqual(HzTreeKeyboard.typeahead("s", rows: rows, selected: "workspace-shortcuts"), "source",
                       "repeating a letter cycles")
        XCTAssertEqual(HzTreeKeyboard.typeahead("bu", rows: rows, selected: "build"), "build",
                       "a word in progress keeps its row")
    }

    func testFilteredTreeKeyboardWalksOnlyTheResult() {
        let nodes = HzSettingsTree.filter(HzSettingsNode.demo, query: "mo")
        // While searching every group of the result is open.
        let rows = HzTreeKeyboard.rows(nodes, expanded: Set(nodes.map(\.id)))
        XCTAssertEqual(rows.map(\.id), ["source", "source-remotes", "apollo", "apollo-models", "apollo-permissions"])
        XCTAssertEqual(HzTreeKeyboard.effect(of: .downArrow, rows: rows, selected: "source-remotes"), .select("apollo"))
    }

    // MARK: Live search and keyboard

    private final class Probe {
        var search = ""
        var selected = "apollo-models"
    }

    /// The layout with its search and selection in state, mirrored into `probe`.
    private struct Host: View {
        let probe: Probe
        @State private var search = ""
        @State private var selected = "apollo-models"

        var body: some View {
            HzSettingsLayout(tree: HzSettingsNode.demo,
                             selected: Binding(get: { selected }, set: { selected = $0; probe.selected = $0 }),
                             search: Binding(get: { search }, set: { search = $0; probe.search = $0 })) { _ in
                Text("Page")
            }
        }
    }

    private func key(_ window: NSWindow, _ characters: String, code: UInt16) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0,
                                         windowNumber: window.windowNumber, context: nil, characters: characters,
                                         charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
            window.sendEvent(event)
        }
        RunLoop.main.run(until: Date().addingTimeInterval(0.15))
    }

    /// Typing in the search field filters the tree; Down moves into the tree, whose arrows then move the selection.
    func testTypingFiltersAndDownEntersTheTree() throws {
        let probe = Probe()
        let scope = HzFocusScope()
        let view = NSHostingView(rootView: Host(probe: probe).frame(width: 840, height: 660).hzFocusScope(scope)
            .hzDesktopTheme(.light))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 840, height: 660), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        window.makeKeyAndOrderFront(nil)
        defer { window.close() }
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        scope.focusFirst()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        XCTAssertTrue(window.firstResponder is NSTextView, "the search field takes focus first")

        for (ch, code) in [("f", UInt16(3)), ("o", 31), ("n", 45), ("t", 17)] { key(window, ch, code: code) }
        XCTAssertEqual(probe.search, "font")

        key(window, String(UnicodeScalar(NSDownArrowFunctionKey)!), code: 125)
        XCTAssertFalse(window.firstResponder is NSTextView, "Down leaves the field for the tree")
        key(window, String(UnicodeScalar(NSDownArrowFunctionKey)!), code: 125)
        XCTAssertEqual(probe.selected, "editor", "the filtered tree: Editor, then Font")
        key(window, String(UnicodeScalar(NSDownArrowFunctionKey)!), code: 125)
        XCTAssertEqual(probe.selected, "editor-font")
    }

    // MARK: Icons

    /// Laid out offscreen, the last row's label and the last iconed row's icon win their audit tags.
    private func treeTags(_ nodes: [HzTreeNode], open: Set<String>) -> [String: HzAuditShape] {
        auditLayout(HzTree(nodes: nodes, defaultExpanded: open, indentGuides: false), width: 240)
    }

    func testABarePageStartsOnItsIconedParentsLabel() throws {
        let tags = auditLayout(HzSettingsLayout(tree: [
            HzSettingsNode("ledger", label: "Ledger", children: [HzSettingsNode("forecast", label: "Forecast defaults")],
                           icon: .settings),
        ]) { _ in Text("Page") }.frame(width: 800, height: 300))
        // Ledger's icon (the only one), Forecast's label (the last row): the parent's label is 6 after its icon.
        let icon = try XCTUnwrap(tags["tree.icon"]).frame, label = try XCTUnwrap(tags["tree.label"]).frame
        XCTAssertEqual(label.minX, icon.maxX + 6, accuracy: 0.5)
    }

    func testTreeKeepsThe16StepUnlessABareRowSitsUnderAnIconedOne() throws {
        func labelX(_ nodes: [HzTreeNode], open: Set<String>) throws -> CGFloat {
            try XCTUnwrap(treeTags(nodes, open: open)["tree.label"]).frame.minX
        }
        func iconX(_ nodes: [HzTreeNode], open: Set<String>) throws -> CGFloat {
            try XCTUnwrap(treeTags(nodes, open: open)["tree.icon"]).frame.minX
        }
        let bare = [HzTreeNode("p", label: "Plain", children: [HzTreeNode("u", label: "Under", noIcon: true)],
                               noIcon: true)]
        XCTAssertEqual(try labelX(bare, open: ["p"]) - labelX(bare, open: []), 16, accuracy: 0.5,
                       "under a bare parent the 16 step stays")
        let iconed = [HzTreeNode("t", label: "Parent", icon: .settings,
                                 children: [HzTreeNode("i", label: "Iconed", icon: .palette)])]
        XCTAssertEqual(try iconX(iconed, open: ["t"]) - iconX(iconed, open: []), 16, accuracy: 0.5,
                       "an iconed child keeps the 16 step")
        let mixed = [HzTreeNode("t", label: "Parent", icon: .settings,
                                children: [HzTreeNode("b", label: "Bare", noIcon: true)])]
        let parentLabel = try labelX(mixed, open: [])
        XCTAssertEqual(try labelX(mixed, open: ["t"]), parentLabel, accuracy: 0.5, "a bare child starts on the label")
    }

    // MARK: Modified

    func testModifiedShowsTheBadge() {
        for modified in [true, false] {
            let tags = auditLayout(HzSettingsLayout(tree: HzSettingsNode.demo, defaultSelected: "apollo-models",
                                                    isModified: modified) { _ in Text("Page") }
                .frame(width: 840, height: 660))
            XCTAssertEqual(tags["settings.modified"] != nil, modified)
            XCTAssertNotNil(tags["settings.title"])
        }
    }

    // MARK: Parameter panel

    func testParameterDraftsFollowTheHostAndReset() {
        var drafts = HzParameterDrafts()
        XCTAssertEqual(drafts.number("temperature", given: 0.7), 0.7)
        drafts.setNumber("temperature", 1.2, given: 0.7)
        drafts.setFlag("stream", false, given: true)
        XCTAssertEqual(drafts.number("temperature", given: 0.7), 1.2, "an edit shows at once")
        XCTAssertFalse(drafts.flag("stream", given: true))
        XCTAssertEqual(drafts.number("temperature", given: 0.4), 0.4, "a host that changes the value wins")
        drafts.reset()
        XCTAssertTrue(drafts.isEmpty)
        XCTAssertEqual(drafts.number("temperature", given: 0.7), 0.7)
        XCTAssertTrue(drafts.flag("stream", given: true))
    }

    func testParameterFormatting() {
        let output = HzParameterField("maxOutput", label: "Maximum output", range: 1...64, step: 1, value: 16,
                                      format: { "\(Int($0))K tokens" })
        XCTAssertEqual(output.format(output.value), "16K tokens")
        let temperature = HzParameterField("temperature", label: "Temperature", range: 0...2, step: 0.1, value: 0.7)
        XCTAssertEqual(temperature.format(temperature.value), "0.7", "the default readout has one decimal")
        XCTAssertEqual(temperature.format(2), "2.0")
    }

    func testSliderSteps() {
        XCTAssertEqual(HzSlider.snap(0.73, in: 0...2, step: 0.1), 0.7)
        XCTAssertEqual(HzSlider.snap(0.7 + 0.1, in: 0...2, step: 0.1), 0.8, "no floating-point residue")
        XCTAssertEqual(HzSlider.snap(2.4, in: 0...2, step: 0.1), 2, "clamped to the range")
        XCTAssertEqual(HzSlider.snap(-1, in: 0...2, step: 0.1), 0)
        XCTAssertEqual(HzSlider.snap(16.4, in: 1...64, step: 1), 16)
        XCTAssertEqual(HzSlider.snap(16.6, in: 1...64, step: 1), 17)
        XCTAssertEqual(HzSlider.snap(1000, in: 1...64, step: 1), 64)
    }

    func testParameterPanelShowsAFieldPerSliderAndTheOptions() {
        let panel = HzParameterPanel(title: "Generation", fields: [
            HzParameterField("temperature", label: "Temperature", range: 0...2, step: 0.1, value: 0.7),
            HzParameterField("maxOutput", label: "Maximum output", range: 1...64, step: 1, value: 16),
        ], options: [HzParameterOption("stream", label: "Stream responses", isOn: true)])
        let tags = auditLayout(panel, width: 552)
        let temperature = tags["parameter.field.temperature"]?.frame ?? .zero
        let output = tags["parameter.field.maxOutput"]?.frame ?? .zero
        XCTAssertEqual(output.minY - temperature.maxY, 16, accuracy: 0.5, "fields 16 apart")
        XCTAssertNotNil(tags["parameter.options"])
        XCTAssertNil(auditLayout(HzParameterPanel(fields: []), width: 552)["parameter.options"],
                     "no options, no hairline group")
    }

    // MARK: Dialog

    func testDialogXLIs880Wide() {
        XCTAssertEqual(HzDialogSize.xl.width, 880)
        let tags = auditLayout(HzDialogPanel(title: "Settings", size: .xl) { Text("Body") })
        XCTAssertEqual(tags["dialog"]?.frame.width, 880)
        XCTAssertNil(tags["dialog.footer"], "no footer bar without footer content")
    }
}
