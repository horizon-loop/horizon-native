#if os(iOS)
import HorizonCore
import HorizonMobile
import SwiftUI
import XCTest

/// The HorizonUI padding audit (P2–P6) on every container component: lay it out offscreen, read the tagged frames,
/// check the rules.
@MainActor
final class PaddingAuditTests: XCTestCase {
    private final class Box { var tags: [String: HzAuditShape] = [:] }

    private func layout<V: View>(_ view: V, width: CGFloat = 358) -> [String: HzAuditShape] {
        let box = Box()
        let renderer = ImageRenderer(content: view
            .frame(width: width)
            .hzAuditCollect { box.tags = $0 }
            .hzStaticRendering()
            .hzTheme(.dark))
        renderer.scale = 2
        _ = renderer.uiImage
        return box.tags
    }

    private func assertPadding(_ name: String, _ tags: [String: HzAuditShape], outer: String, items: [String],
                               rule: HzPaddingRule, file: StaticString = #filePath, line: UInt = #line) {
        guard let container = tags[outer] else {
            return XCTFail("\(name): no `\(outer)` frame (tags: \(tags.keys.sorted()))", file: file, line: line)
        }
        let shapes = items.compactMap { tags[$0] }
        XCTAssertEqual(shapes.count, items.count, "\(name): missing item frames (tags: \(tags.keys.sorted()))",
                       file: file, line: line)
        let violations = HzPaddingAudit.audit(outer: container, items: shapes, rule: rule)
        XCTAssert(violations.isEmpty, "padding rules broken in `\(name)`:\n"
            + violations.map { "  - \($0)" }.joined(separator: "\n"), file: file, line: line)
    }

    /// Question's Tell me more: the field opens under the picked row, inside its 12-radius card (12 at the sides and
    /// under it); unpicked (or without allowMore) there is no field and the row stays a 38 pill.
    func testQuestionTellMeMore() throws {
        func question(_ value: [String], allowMore: Bool = true) -> HzQuestion {
            HzQuestion(title: HzAgentDemo.notesTitle, options: HzAgentDemo.notes, allowMore: allowMore,
                       value: .constant(value), moreText: .constant("How much slower?"), onSubmit: { _, _ in })
        }
        let asking = layout(question([HzQuestionLogic.more]))
        let card = try XCTUnwrap(asking["question.more"]?.frame)
        let field = try XCTUnwrap(asking["question.more.field"]?.frame)
        XCTAssertEqual(field.minX - card.minX, 12, accuracy: 0.5)
        XCTAssertEqual(card.maxX - field.maxX, 12, accuracy: 0.5)
        XCTAssertEqual(card.maxY - field.maxY, 12, accuracy: 0.5)
        XCTAssertEqual(asking["question.more"]?.radius, 12)
        let unpicked = layout(question(["sqlite"]))
        XCTAssertNil(unpicked["question.more.field"])
        XCTAssertEqual(try XCTUnwrap(unpicked["question.more"]?.frame).height, 38, accuracy: 0.5)
        XCTAssertNil(layout(question([HzQuestionLogic.more], allowMore: false))["question.more"])
    }

    func testTabBar() {
        let items = [HzTabItem("Agents", icon: .bot), HzTabItem("Runs", icon: .activity),
                     HzTabItem("Inbox", icon: .inbox, badge: "2"), HzTabItem("Settings", icon: .gear)]
        let tags = layout(HzTabBar(items, selection: .constant(0)))
        assertPadding("tab bar", tags, outer: "tabbar", items: (0..<4).map { "tabbar.tab.\($0)" }, rule: .uniform)
        XCTAssertEqual(tags["tabbar"]?.frame.height, HzTokens.Size.tabBar)
    }

    func testSegmented() {
        let tags = layout(HzSegmented(["Changes", "Files", "Tests"], selection: .constant(1)))
        assertPadding("segmented", tags, outer: "segmented", items: (0..<3).map { "segmented.item.\($0)" },
                      rule: .uniform)
    }

    func testComposer() {
        let tags = layout(HzComposer("Ask Apollo…"))
        assertPadding("composer", tags, outer: "composer",
                      items: ["composer.attach", "composer.field", "composer.send"], rule: .uniform)
    }

    func testActionBar() {
        let tags = layout(HzActionBar(secondary: HzButton("Request changes", variant: .secondary) {},
                                      primary: HzButton("Approve", icon: .check) {}))
        assertPadding("action bar", tags, outer: "actionbar", items: ["actionbar.item.0", "actionbar.item.1"],
                      rule: .uniform)
        XCTAssertEqual(tags["actionbar"]?.frame.height, HzTokens.Size.actionBar)
    }

    func testButtons() {
        for variant in HzButtonVariant.allCases {
            for size in [HzButtonSize.regular, .small] {
                for icon in [nil, HzIcon.spark] {
                    let tags = layout(HzButton("Approve", variant: variant, size: size, icon: icon) {}.fixedSize())
                    assertPadding("button \(variant) \(size) icon \(icon != nil)", tags, outer: "button",
                                  items: ["button.content"], rule: .control)
                }
            }
        }
    }

    func testChips() {
        for (on, count) in [(true, nil), (false, "2" as String?)] {
            let tags = layout(HzChip("Failed", isOn: on, count: count).fixedSize())
            assertPadding("chip on \(on)", tags, outer: "chip", items: ["chip.content"], rule: .control)
        }
    }

    func testRows() {
        let rows: [(String, AnyView)] = [
            ("title", AnyView(HzRow("Approvals", lead: HzRowLead(.shieldCheck, tone: .accent)) {
                HzSwitch(isOn: .constant(true))
            })),
            ("title + subtitle", AnyView(HzRow("Retry webhooks with backoff", subtitle: "PR #212 opened",
                                              lead: HzRowLead(.check, tone: .ok), chevron: .chevronRight))),
            ("no lead", AnyView(HzRow("Auto-approve read-only tools") { HzSwitch(isOn: .constant(false)) })),
            ("tag", AnyView(HzRow("Fix flaky invoice test", subtitle: "billing-service · step 3 of 7",
                                  lead: HzRowLead(.bot, tone: .ai)) { HzTag("4m", tone: .accent, dot: true) })),
        ]
        for (name, row) in rows {
            let tags = layout(row)
            let items = ["row.lead", "row.text", "row.trailing"].filter { tags[$0] != nil }
            assertPadding("row \(name)", tags, outer: "row", items: items, rule: .row)
            XCTAssertGreaterThanOrEqual(tags["row"]?.frame.height ?? 0, HzTokens.Size.row)
        }
    }

    func testSwitch() {
        // The pill key sits at one end (not centred along x) but the round track pads it evenly top and bottom and its
        // corner follows the track's: 11 − 3 = 8.
        let rule = HzPaddingRule(uniform: false, centredY: true, centredX: false, boundaryOverGap: false,
                                 concentric: true)
        for on in [true, false] {
            let tags = layout(HzSwitch(isOn: .constant(on)).fixedSize())
            assertPadding("switch on \(on)", tags, outer: "switch", items: ["switch.knob"], rule: rule)
            let knob = tags["switch.knob"]?.frame ?? .zero, slot = tags["switch"]?.frame ?? .zero
            XCTAssertEqual(on ? slot.maxX - knob.maxX : knob.minX - slot.minX, HzTokens.Size.switchPadding,
                           accuracy: 0.01)
        }
    }

    func testToast() {
        let tags = layout(HzToast("Deploy #4821 rolled back", icon: .retry, actionTitle: "Undo"))
        assertPadding("toast", tags, outer: "toast", items: ["toast.icon", "toast.text", "toast.action"], rule: .row)
    }
}
#endif
