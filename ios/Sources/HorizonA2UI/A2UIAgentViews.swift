#if os(macOS) || os(iOS)
import A2UICore
import A2UISwiftUI
import HorizonCore
#if os(macOS)
import HorizonDesktop
#else
import HorizonMobile
#endif
import JSONSchema
import SwiftUI

// Blueprint, Question, ReviewFinding and DecisionCard: the kit's own components (HorizonDesktop on macOS,
// HorizonMobile on iOS, the same API) with the A2UI props mapped onto them (web `views.tsx`).

/// `Blueprint`: `flow`, `step` and `level` are two-way; `onNodeClick` fires with `nodeId`.
struct A2UIBlueprint: View {
    let node: Node
    @State private var flow: String?
    @State private var step: Int?
    @State private var level: String?

    var body: some View {
        let props = A2UIAgentBindings(node: node)
        let diagram = A2UIAgent.diagram(node)
        HzBlueprint(diagram, flow: A2UIAgentActions.flow(props.text("flow", local: $flow), diagram),
                    step: props.step(local: $step), level: props.text("level", local: $level),
                    height: node.a2uiJSON("height")?.doubleValue.map { CGFloat($0) },
                    onNodeClick: A2UIAgentActions.nodeClick(node))
    }
}

/// `Question`: `value`, `otherText`, `moreText`, `status` and `thread` are two-way; `morePlaceholder` and
/// `submitLabel` name Tell me more's field and Send; Send writes `answered` and fires `onSubmit`; a reply is appended
/// to `thread` and fires `onReply` with its `text`.
struct A2UIQuestion: View {
    let node: Node
    @State private var value: [String]?
    @State private var other: String?
    @State private var more: String?
    @State private var status: String?
    @State private var thread: JSONValue?

    var body: some View {
        let props = A2UIAgentBindings(node: node)
        let statusBinding = props.text("status", local: $status, default: "open")
        let threadBinding = props.json("thread", local: $thread)
        HzQuestion(title: node.string(for: "title") ?? "", description: node.string(for: "description"),
                   options: A2UIAgent.options(node.a2uiJSON("options")),
                   multiple: node.bool(for: "multiple") ?? false, allowOther: node.bool(for: "allowOther") ?? false,
                   allowMore: node.bool(for: "allowMore") ?? false, value: props.strings("value", local: $value),
                   otherText: props.text("otherText", local: $other), moreText: props.text("moreText", local: $more),
                   morePlaceholder: Self.morePlaceholder(node), submitLabel: Self.submitLabel(node),
                   status: HzQuestionStatus(rawValue: statusBinding.wrappedValue) ?? .open,
                   thread: A2UIAgent.thread(threadBinding.wrappedValue), disabled: node.bool(for: "disabled") ?? false,
                   onSubmit: A2UIAgentActions.submit(node, status: statusBinding),
                   onReply: A2UIAgentActions.reply(node, thread: threadBinding))
    }

    /// `morePlaceholder`, else the kit's "What should the agent explain?".
    static func morePlaceholder(_ node: Node) -> String {
        node.string(for: "morePlaceholder") ?? HzQuestionLogic.morePlaceholder
    }

    /// `submitLabel` (nil: the kit's "Send answer").
    static func submitLabel(_ node: Node) -> String? { node.string(for: "submitLabel") }
}

/// `ReviewFinding`: `findings` and `active` are two-way; Apply fix writes `applying`, Dismiss `dismissed`, Reopen
/// `open`, a reply is appended to the finding's `replies`; each fires its action with `findingId` (and `text`).
struct A2UIReviewFinding: View {
    let node: Node
    @State private var findings: JSONValue?
    @State private var active: String?

    var body: some View {
        let props = A2UIAgentBindings(node: node)
        let json = props.json("findings", local: $findings)
        HzReviewFinding(findings: A2UIAgent.findings(json.wrappedValue), active: props.text("active", local: $active),
                        applyHint: node.string(for: "applyHint"), disabled: node.bool(for: "disabled") ?? false,
                        onApplyFix: A2UIAgentActions.finding(node, findings: json, action: "onApplyFix", status: "applying"),
                        onReply: A2UIAgentActions.findingReply(node, findings: json),
                        onDismiss: A2UIAgentActions.finding(node, findings: json, action: "onDismiss", status: "dismissed"),
                        onReopen: A2UIAgentActions.finding(node, findings: json, action: "onReopen", status: "open"))
    }
}

/// `DecisionCard`: Question's single-answer rows (the kit's `HzDecisionCard`); `value` is two-way (like the web
/// renderer, nothing is picked until it holds an option id); Confirm fires `onConfirm` with the choice in `value`.
struct A2UIDecisionCard: View {
    let node: Node
    @State private var value: String?

    var body: some View {
        let binding = A2UIAgentBindings(node: node).text("value", local: $value)
        HzDecisionCard(title: node.string(for: "title") ?? "", options: A2UIAgent.options(node.a2uiJSON("options")),
                       value: binding) { id in
            binding.wrappedValue = id
            node.a2uiPerform("onConfirm")
        }
    }
}
#endif
