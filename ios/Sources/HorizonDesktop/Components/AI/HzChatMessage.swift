#if os(macOS)
import HorizonCore
import SwiftUI

/// Who wrote a chat turn (web `ChatMessageData["role"]`).
public enum HzChatRole: String, Sendable, CaseIterable { case user, assistant, system, tool }

/// A reader's rating of an answer (web `"up" | "down"`).
public enum HzChatFeedback: String, Sendable, CaseIterable { case up, down }

/// One chat turn (web `ChatMessageData`).
public struct HzChatMessageData: Identifiable, Sendable, Equatable {
    public let id: String
    public var role: HzChatRole
    /// Markdown for assistant messages; plain text for user messages.
    public var content: String?
    /// The host is still receiving text: caret and tail fade.
    public var streaming: Bool
    /// Assistant only, above the content.
    public var thinking: HzThoughtTraceData?
    /// Between thinking and content.
    public var toolCalls: [HzToolRunData]
    public var attachments: [HzAttachment]
    public var createdAt: String?
    public var model: String?
    public var error: String?

    public init(id: String, role: HzChatRole, content: String? = nil, streaming: Bool = false,
                thinking: HzThoughtTraceData? = nil, toolCalls: [HzToolRunData] = [],
                attachments: [HzAttachment] = [], createdAt: String? = nil, model: String? = nil,
                error: String? = nil) {
        self.id = id
        self.role = role
        self.content = content
        self.streaming = streaming
        self.thinking = thinking
        self.toolCalls = toolCalls
        self.attachments = attachments
        self.createdAt = createdAt
        self.model = model
        self.error = error
    }
}

/// What a chat message shows, apart from the view.
public enum HzChatMessageLogic {
    /// The answer block shows when there is content or text is still arriving.
    public static func showsAnswer(_ m: HzChatMessageData) -> Bool { !(m.content ?? "").isEmpty || m.streaming }

    /// Copy / Retry / rating show once a finished answer has content and no error.
    public static func showsActions(_ m: HzChatMessageData) -> Bool {
        !m.streaming && !(m.content ?? "").isEmpty && m.error == nil
    }
}

/// One chat turn (web `ChatMessage`): the user's bubble (attachments above, time below, right-aligned, at most 85 %
/// wide), the assistant's block (24 bot avatar 12 before a column 8 apart: name / model / time header, thought
/// trace, tool-run group, streamed Markdown answer, error alert, and a Copy / Retry / rating row that shows while
/// the pointer is over the message), a centred system pill, or a tool turn indented under the avatar.
public struct HzChatMessage: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let message: HzChatMessageData
    let assistantName: String
    let onCopy: ((String) -> Void)?
    let onRetry: (() -> Void)?
    let onFeedback: ((HzChatFeedback) -> Void)?

    @State private var feedback: HzChatFeedback?
    @State private var hovered = false
    /// This message's identity for the focused-actions value (message ids need not be unique across threads).
    @State private var actionsID = UUID()
    @FocusedValue(\.hzChatActions) private var focusedActions
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ message: HzChatMessageData, assistantName: String = "Apollo", onCopy: ((String) -> Void)? = nil,
                onRetry: (() -> Void)? = nil, onFeedback: ((HzChatFeedback) -> Void)? = nil) {
        self.message = message
        self.assistantName = assistantName
        self.onCopy = onCopy
        self.onRetry = onRetry
        self.onFeedback = onFeedback
    }

    static let body = HzDesktopTextStyle(T.Typography.md)
    private var bodyStyle: HzDesktopTextStyle { hz(Self.body) }

    public var body: some View {
        switch message.role {
        case .system: system
        case .user: user
        case .tool: tool
        case .assistant: assistant
        }
    }

    // MARK: System, user, tool

    private var system: some View {
        Text(message.content ?? "")
            .hzFont(HzDesktopTextStyle(hz.type.sm))
            .foregroundStyle(theme.colors.fgMuted)
            .padding(.horizontal, hz(T.Space.s12))
            .padding(.vertical, hz(T.Space.s4))
            .background(Capsule().fill(theme.colors.hover2))
            .frame(maxWidth: .infinity)
    }

    private var user: some View {
        VStack(alignment: .trailing, spacing: hz(T.Space.s6)) {
            if !message.attachments.isEmpty {
                HzFractionWidth(fraction: 0.85) {
                    HzChipFlow(spacing: hz(T.Space.s6)) {
                        ForEach(message.attachments) { HzAttachmentChip($0) }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Attachments")
                }
            }
            if let content = message.content, !content.isEmpty {
                HzFractionWidth(fraction: 0.85) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(content.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                            HzInlineText(spans: [.text(line)], style: bodyStyle)
                        }
                    }
                    .hzAuditTag("chat.bubble.text")
                    .padding(.horizontal, hz(14)) // web: px-3.5
                    .padding(.vertical, hz(T.Space.s10))
                    .background(UnevenRoundedRectangle(topLeadingRadius: hz.radius.card,
                                                       bottomLeadingRadius: hz.radius.card,
                                                       bottomTrailingRadius: hz.radius.chip,
                                                       topTrailingRadius: hz.radius.card)
                        .fill(theme.colors.hover2))
                    .hzAuditTag("chat.bubble", radius: hz.radius.card)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("You: \(content)")
            }
            if let createdAt = message.createdAt {
                Text(createdAt).hzFont(HzDesktopTextStyle(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var tool: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
            if !message.toolCalls.isEmpty { HzToolRunGroup(message.toolCalls) }
            if let content = message.content, !content.isEmpty {
                HzScrollArea {
                    Text(content)
                        .hzFont(HzDesktopTextStyle(hz.type.sm, family: .mono))
                        .foregroundStyle(theme.colors.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, hz(T.Space.s12))
                        .padding(.vertical, hz(T.Space.s8))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: hz(160)) // web: max-h-40
                .background(theme.colors.inset, in: RoundedRectangle(cornerRadius: hz.radius.key))
            }
        }
        .padding(.leading, hz(36)) // web: pl-9, under the assistant's text column
    }

    // MARK: Assistant

    private var assistant: some View {
        HStack(alignment: .top, spacing: hz(T.Space.s12)) {
            HzAvatar(assistantName, size: hz(24), bot: true)
                .padding(.top, hz(T.Space.s2))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
                header
                if let thinking = message.thinking { HzThoughtTrace(thinking) }
                if !message.toolCalls.isEmpty { HzToolRunGroup(message.toolCalls) }
                if HzChatMessageLogic.showsAnswer(message) {
                    HzStreamedAnswer(message.content ?? "", streaming: message.streaming)
                        .hzAuditTag("chat.answer")
                }
                if let error = message.error { errorAlert(error) }
                if HzChatMessageLogic.showsActions(message) { actions }
            }
            .foregroundStyle(theme.colors.fg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .hzAuditTag("chat.assistant.body")
        }
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(assistantName)
        .hzAuditTag("chat.assistant")
    }

    private var header: some View {
        HStack(spacing: hz(T.Space.s8)) {
            Text(assistantName)
                .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                .hzAuditTag("chat.header.name")
            if let model = message.model {
                Text(model).hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                    .foregroundStyle(theme.colors.fgMuted)
            }
            if let createdAt = message.createdAt {
                Text(createdAt).hzFont(HzDesktopTextStyle(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
            }
        }
        .lineLimit(1)
        .frame(height: hz(24))
        .hzAuditTag("chat.header")
    }

    /// web `InlineAlert tone="danger"`: the danger tint and ring, card radius, 12 padding, the error glyph 10
    /// before a semibold title over the message and a Retry button.
    private func errorAlert(_ error: String) -> some View {
        HStack(alignment: .top, spacing: hz(T.Space.s10)) {
            HzIconView(.error, size: 16).padding(.top, hz(T.Space.s2)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
                Text("\(assistantName) could not finish")
                    .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.semibold))
                HzChipFlow(spacing: hz(T.Space.s8)) {
                    HzInlineText(spans: [.text(error)], style: HzDesktopTextStyle(hz.type.base), color: nil)
                    if let onRetry { HzButton("Retry", size: .sm, leading: .refresh, action: onRetry) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(theme.colors.dangerFg)
        .padding(hz(T.Space.s12))
        .background(theme.colors.dangerTint, in: RoundedRectangle(cornerRadius: hz.radius.card))
        .overlay {
            RoundedRectangle(cornerRadius: hz.radius.card).inset(by: 0.5).stroke(theme.colors.danger.opacity(0.25))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }

    /// web: `-ml-1 gap-0.5`, transparent until the pointer is over the message or a key in it has keyboard focus
    /// (`group-hover`, `focus-within`); it keeps its space either way.
    private var actions: some View {
        HStack(spacing: hz(T.Space.s2)) {
            HzIconButton(.copy, label: "Copy", size: .sm) { onCopy?(message.content ?? "") }
            if let onRetry { HzIconButton(.refresh, label: "Retry", size: .sm, action: onRetry) }
            HzIconButton(.thumbsUp, label: "Good response", size: .sm, isSelected: feedback == .up) { choose(.up) }
            HzIconButton(.thumbsDown, label: "Bad response", size: .sm, isSelected: feedback == .down) {
                choose(.down)
            }
        }
        .focusedValue(\.hzChatActions, actionsID)
        .padding(.leading, -hz(T.Space.s4))
        .opacity(hovered || focusedActions == actionsID ? 1 : 0)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Message actions")
    }

    private func choose(_ value: HzChatFeedback) {
        feedback = value
        onFeedback?(value)
    }
}

/// The message whose action row holds keyboard focus (published by the focused key's ancestors).
private struct HzChatActionsKey: FocusedValueKey {
    typealias Value = UUID
}

extension FocusedValues {
    fileprivate var hzChatActions: UUID? {
        get { self[HzChatActionsKey.self] }
        set { self[HzChatActionsKey.self] = newValue }
    }
}

/// Offers its child `fraction` of the width (its border box: padding included, so fit-content text wraps at the
/// cap) and puts it at the trailing edge: the web's `max-w-[85%]` in an `items-end` column.
struct HzFractionWidth: Layout {
    let fraction: CGFloat

    private func cap(_ width: CGFloat?) -> CGFloat? { width.flatMap { $0.isFinite ? $0 * fraction : nil } }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(ProposedViewSize(width: cap(proposal.width), height: nil))
        return CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? size.width, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let size = child.sizeThatFits(ProposedViewSize(width: cap(bounds.width), height: nil))
        child.place(at: CGPoint(x: bounds.maxX - size.width, y: bounds.minY),
                    proposal: ProposedViewSize(width: size.width, height: size.height))
    }
}

extension HzChatMessageData {
    /// The web's `DEMO_ANSWER`: the refactor summary with a heading, a list, a Kotlin block and a table.
    public static let demoAnswer = """
    I moved the rate handling in **InvoiceService.kt** onto `RateTable`. `post()` now fails fast when a rate is \
    missing instead of falling back to 1.0.

    ### What changed

    - Removed the inline rate map and the `defaultRate` fallback
    - `post()` calls `rateTable.lookup(currency)` and throws `MissingRateException`
    - Added a test for the missing-rate path

    ```kotlin
    fun post(invoice: Invoice): Receipt {
        val rate = rateTable.lookup(invoice.currency)
            ?: throw MissingRateException(invoice.currency)
        return ledger.record(invoice, rate)
    }
    ```

    | File | Change |
    |---|---|
    | InvoiceService.kt | use RateTable |
    | InvoiceServiceTest.kt | missing-rate test |
    """

    /// The web's `DEMO_MESSAGES`: the user's request with its file, then Apollo's answer after a settled
    /// three-step trace and two tool calls.
    public static let demo: [HzChatMessageData] = [
        HzChatMessageData(id: "m1", role: .user,
                          content: "Refactor InvoiceService to use RateTable and fail fast when a rate is missing.",
                          attachments: [HzAttachment(id: "a1", name: "InvoiceService.kt", kind: .kotlin,
                                                     tokens: 1850)],
                          createdAt: "10:42"),
        HzChatMessageData(id: "m2", role: .assistant, content: demoAnswer,
                          thinking: HzThoughtTraceData(steps: [
                              HzThoughtStep("read", label: "Reading InvoiceService.kt", status: .done),
                              HzThoughtStep("find", label: "Finding RateTable usages", status: .done),
                              HzThoughtStep("plan", label: "Planning the edit", status: .done),
                          ], elapsedMs: 8000),
                          toolCalls: [
                              HzToolRunData(id: "t1", tool: "read_file", title: "Read InvoiceService.kt",
                                            status: .success, durationMs: 120),
                              HzToolRunData(id: "t2", tool: "edit_file", title: "Edit InvoiceService.kt",
                                            status: .success, durationMs: 340),
                          ],
                          createdAt: "10:42", model: "Apollo Deep"),
    ]
}
#endif
