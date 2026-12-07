import AppKit
import HorizonCore
@testable import HorizonDesktop
import SwiftUI
import XCTest

/// Question's Tell me more (web `Question` `more`): the field opens under the row only while Tell me more is picked,
/// inside the row's card (12 at the sides, 10 under it); Send's label; callers that pass nothing keep the old look.
final class DesktopQuestionPaddingAuditTests: DesktopAuditTestCase {
    private func question(value: [String], allowMore: Bool = true, moreText: Binding<String>? = nil,
                          morePlaceholder: String = HzQuestionLogic.morePlaceholder) -> some View {
        HzQuestion(title: HzAgentDemo.notesTitle, description: HzAgentDemo.notesDescription,
                   options: HzAgentDemo.notes, allowMore: allowMore, value: .constant(value), moreText: moreText,
                   morePlaceholder: morePlaceholder, onSubmit: { _, _ in })
    }

    func testTellMeMoreFieldOpensUnderThePickedRow() throws {
        let tags = auditLayout(question(value: [HzQuestionLogic.more], moreText: .constant("How much slower?")),
                               width: 720)
        let card = try XCTUnwrap(tags["question.more"]?.frame)
        let field = try XCTUnwrap(tags["question.more.field"]?.frame)
        XCTAssertEqual(field.minX - card.minX, 12, accuracy: 0.5)
        XCTAssertEqual(card.maxX - field.maxX, 12, accuracy: 0.5)
        XCTAssertEqual(card.maxY - field.maxY, 10, accuracy: 0.5)
        XCTAssertGreaterThanOrEqual(field.minY - card.minY, 38)
        XCTAssertEqual(tags["question.more"]?.radius, HzDesktopMetrics.regular.radius.card)
    }

    func testTellMeMoreFieldHiddenUntilPicked() throws {
        let unpicked = auditLayout(question(value: ["sqlite"]), width: 720)
        XCTAssertNil(unpicked["question.more.field"])
        XCTAssertEqual(try XCTUnwrap(unpicked["question.more"]?.frame).height, 38, accuracy: 0.5)
        let noMore = auditLayout(question(value: [HzQuestionLogic.more], allowMore: false), width: 720)
        XCTAssertNil(noMore["question.more"])
        XCTAssertNil(noMore["question.more.field"])
    }

    func testTellMeMoreRules() {
        XCTAssertEqual(HzQuestionLogic.morePlaceholder, "What should the agent explain?")
        XCTAssertEqual(HzQuestionLogic.sendLabel(["sqlite"], allowMore: true, submitLabel: nil), "Send answer")
        XCTAssertEqual(HzQuestionLogic.sendLabel(["sqlite"], allowMore: true, submitLabel: "Choose"), "Choose")
        XCTAssertEqual(HzQuestionLogic.sendLabel(["more"], allowMore: true, submitLabel: "Choose"), "Ask")
        XCTAssertEqual(HzQuestionLogic.sendLabel(["more"], allowMore: false, submitLabel: nil), "Send answer")
        XCTAssertFalse(HzQuestionLogic.isAsking(["more"], allowMore: false))
        XCTAssertEqual(HzQuestionLogic.statusLine(.open, value: ["more"], multiple: false),
                       "Tell me more · not sent yet")
        XCTAssertEqual(HzQuestionLogic.answer(HzAgentDemo.notes, value: ["more"], otherText: ""), "Tell me more")
    }
}
