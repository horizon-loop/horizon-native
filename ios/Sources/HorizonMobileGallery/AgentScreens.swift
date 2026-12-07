#if os(iOS)
import HorizonCore
import HorizonMobile
import SwiftUI

/// The agent components on the phone (pushed from Inbox): Blueprint, Question, ReviewFinding and DecisionCard with
/// the web's demo data, live.
struct AgentComponentsScreen: View {
    @Environment(\.hzTheme) private var theme
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HzNavBar("Agent components", onBack: { dismiss() })
            HzScroll {
                VStack(alignment: .leading, spacing: 0) {
                    HzSectionLabel("Blueprint", top: 8)
                    AgentShot.blueprint(level: "client")
                    HzSectionLabel("Question")
                    AgentShot.question
                    HzSectionLabel("Question: tell me more")
                    AgentShot.questionTellMeMore
                    HzSectionLabel("Review finding")
                    AgentShot.finding
                    HzSectionLabel("Decision card")
                    AgentShot.decision(nil)
                }
                .padding(.horizontal, HzTokens.Space.screenMargin)
                .padding(.bottom, HzTokens.Space.xxxl)
            }
        }
        .background(theme.colors.bg.ignoresSafeArea())
    }
}

/// The demo components as the web's playground draws them (its `fixtures.ts` data).
enum AgentShot {
    @MainActor static func blueprint(level: String) -> some View {
        HzBlueprint(HzAgentDemo.blueprint, defaultStep: HzAgentDemo.blueprintStep, defaultLevel: level)
    }

    @MainActor static var question: some View {
        HzQuestion(title: HzAgentDemo.questionTitle, description: HzAgentDemo.questionDescription,
                   options: HzAgentDemo.questionOptions, allowOther: true, allowMore: true,
                   defaultValue: HzAgentDemo.questionValue, thread: HzAgentDemo.questionThread, onReply: { _ in })
    }

    /// The web design-sync preview `TellMeMore`: Tell me more picked, its field filled, Send reads "Ask".
    @MainActor static var questionTellMeMore: some View {
        HzQuestion(title: HzAgentDemo.notesTitle, description: HzAgentDemo.notesDescription,
                   options: HzAgentDemo.notes, allowMore: true, defaultValue: [HzQuestionLogic.more],
                   defaultMoreText: HzAgentDemo.notesMoreText, onSubmit: { _, _ in })
    }

    @MainActor static var finding: some View {
        HzReviewFinding(findings: HzAgentDemo.findings, applyHint: HzAgentDemo.applyHint, onApplyFix: { _ in },
                        onReply: { _, _ in }, onDismiss: { _ in }, onReopen: { _ in })
    }

    @MainActor static func decision(_ value: String?) -> some View {
        HzDecisionCard(title: HzAgentDemo.decisionTitle, options: HzAgentDemo.decisions, defaultValue: value)
    }
}

/// The web's agent-component phone shots (`horizon-ui/screenshots/agent-components/*-phone-*`, copied to
/// `docs/design/reference`): the component 16 from the sides and 14 from the top of a 390 wide frame.
public enum GalleryAgentShot: String, CaseIterable, Sendable {
    case blueprint = "blueprint-phone"
    case blueprintOverview = "blueprint-phone-overview"
    case question = "question-phone"
    case finding = "finding-phone"
    case decision = "decisioncard-recommended-phone"
    case decisionOther = "decisioncard-other-phone"

    /// The reference's size in points.
    public var size: CGSize {
        switch self {
        case .blueprint, .blueprintOverview: return CGSize(width: 390, height: 624)
        case .question: return CGSize(width: 390, height: 852)
        case .finding: return CGSize(width: 390, height: 1031)
        case .decision, .decisionOther: return CGSize(width: 390, height: 482)
        }
    }

    /// The themes the web shot (the overview only in light).
    public var themes: [String] { self == .blueprintOverview ? ["light"] : ["dark", "light"] }

    @MainActor @ViewBuilder public var view: some View {
        Group {
            switch self {
            case .blueprint: AgentShot.blueprint(level: "client")
            case .blueprintOverview: AgentShot.blueprint(level: "")
            case .question: AgentShot.question
            case .finding: AgentShot.finding
            case .decision: AgentShot.decision(nil)
            case .decisionOther: AgentShot.decision("integration")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
    }
}
#endif
