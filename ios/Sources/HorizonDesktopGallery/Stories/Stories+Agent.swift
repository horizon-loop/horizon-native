#if os(macOS)
import HorizonCore
import HorizonDesktop
import SwiftUI

// Blueprint, Question, ReviewFinding and DecisionCard (sections ai-blueprint, ai-question, ai-review-finding,
// ai-insights): the web's agent-component screenshots (`horizon-ui/screenshots/agent-components/*-desktop-*`).

extension DesktopStories {
    @MainActor static var agentStories: [DesktopStory] {
        [
            DesktopStory("blueprint", section: "ai-blueprint", width: 840, height: 574) {
                AgentShotFrame { HzBlueprint(HzAgentDemo.blueprint, defaultStep: HzAgentDemo.blueprintStep) { _ in } }
            },
            DesktopStory("blueprint-opened", section: "ai-blueprint", width: 840, height: 580) {
                AgentShotFrame {
                    HzBlueprint(HzAgentDemo.blueprint, defaultStep: HzAgentDemo.blueprintStep, defaultLevel: "client")
                }
            },
            DesktopStory("question", section: "ai-question", width: 776, height: 1054) {
                AgentShotFrame {
                    VStack(spacing: T.Space.s12) {
                        HzQuestion(title: HzAgentDemo.questionTitle, description: HzAgentDemo.questionDescription,
                                   options: HzAgentDemo.questionOptions, allowOther: true, allowMore: true,
                                   defaultValue: HzAgentDemo.questionValue, thread: HzAgentDemo.questionThread,
                                   onReply: { _ in })
                        HzQuestion(title: HzAgentDemo.platformsTitle, description: HzAgentDemo.platformsDescription,
                                   options: HzAgentDemo.platforms, multiple: true, defaultValue: ["web", "android"],
                                   onSubmit: { _, _ in })
                        HzQuestion(title: HzAgentDemo.flagTitle, options: HzAgentDemo.flag, value: .constant(["ship"]),
                                   status: .answered, thread: [HzThreadReply(author: "You", text: "Ship it.")])
                    }
                }
            },
            DesktopStory("review-finding", section: "ai-review-finding", width: 776, height: 989) {
                AgentShotFrame {
                    HzReviewFinding(findings: HzAgentDemo.findings, applyHint: HzAgentDemo.applyHint,
                                    onApplyFix: { _ in }, onReply: { _, _ in }, onDismiss: { _ in }, onReopen: { _ in })
                }
            },
            DesktopStory("decision-card", section: "ai-insights", width: 776, height: 408) {
                AgentShotFrame { HzDecisionCard(title: HzAgentDemo.decisionTitle, options: HzAgentDemo.decisions) }
            },
            DesktopStory("decision-card-other", section: "ai-insights", width: 776, height: 408) {
                AgentShotFrame {
                    HzDecisionCard(title: HzAgentDemo.decisionTitle, options: HzAgentDemo.decisions,
                                   defaultValue: "integration")
                }
            },
        ]
    }

    /// The web design-sync `Question` preview `TellMeMore`: Tell me more picked, its field filled, Send reads "Ask".
    @MainActor static var agentGalleryStories: [DesktopStory] {
        [
            DesktopStory("question-tell-me-more", section: "ai-question", width: 776, height: 330) {
                AgentShotFrame {
                    HzQuestion(title: HzAgentDemo.notesTitle, description: HzAgentDemo.notesDescription,
                               options: HzAgentDemo.notes, allowMore: true, defaultValue: [HzQuestionLogic.more],
                               defaultMoreText: HzAgentDemo.notesMoreText, onSubmit: { _, _ in })
                }
            },
        ]
    }
}

/// The web's agent-component shots: the component on the canvas, 28 from the sides and 22 from the top.
private struct AgentShotFrame<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        content
            .padding(.horizontal, 28)
            .padding(.top, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(theme.colors.canvas)
    }
}
#endif
