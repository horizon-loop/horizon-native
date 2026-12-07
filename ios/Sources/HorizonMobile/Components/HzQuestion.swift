#if os(iOS)
import HorizonCore
import SwiftUI

/// A question for the user (web `Question`, its narrow layout): one answer (radio rows) or several (checkbox rows).
/// Each option opens to its gains and costs, the recommendation is starred; Other takes free text and Tell me more
/// asks the agent first. Send answers it; the thread under it carries the conversation; an answered question
/// collapses to its answer (a success mark, "Answered · N replies", the answer in a success tag, a chevron to reopen
/// it read-only).
///
/// The card: the phone's flat card, 12 radius, 14 inside, parts 12 apart; rows 48, Send 36.
/// `value`, `otherText`, `moreText` and `status` are controlled when bound; without a `status` Send answers in place.
/// Picking Tell me more opens a field under it for what the user wants explained (Return asks) and Send reads "Ask";
/// `submitLabel` names Send otherwise.
public struct HzQuestion: View {
    @Environment(\.hzMetrics) private var hz
    let title: String
    let description: String?
    let options: [HzQuestionOption]
    let multiple: Bool
    let allowOther: Bool
    let allowMore: Bool
    let externalValue: Binding<[String]>?
    let externalOther: Binding<String>?
    let externalMore: Binding<String>?
    let morePlaceholder: String
    let submitLabel: String?
    let statusProp: HzQuestionStatus?
    let thread: [HzThreadReply]
    let disabled: Bool
    let onSubmit: (([String], String?) -> Void)?
    let onReply: ((String) -> Void)?

    @State private var ownValue: [String]
    @State private var ownOther = ""
    @State private var ownMore: String
    @State private var sent = false
    @State private var isOpen: Bool
    @State private var expanded: String?
    @State private var echo: HzThreadEcho?
    @Environment(\.hzTheme) private var theme

    public init(title: String, description: String? = nil, options: [HzQuestionOption], multiple: Bool = false,
                allowOther: Bool = false, allowMore: Bool = false, value: Binding<[String]>? = nil,
                defaultValue: [String] = [], otherText: Binding<String>? = nil, moreText: Binding<String>? = nil,
                defaultMoreText: String = "", morePlaceholder: String = HzQuestionLogic.morePlaceholder,
                submitLabel: String? = nil, status: HzQuestionStatus? = nil,
                thread: [HzThreadReply] = [], disabled: Bool = false, defaultOpen: Bool? = nil,
                onSubmit: (([String], String?) -> Void)? = nil, onReply: ((String) -> Void)? = nil) {
        self.title = title
        self.description = description
        self.options = options
        self.multiple = multiple
        self.allowOther = allowOther
        self.allowMore = allowMore
        self.externalValue = value
        self.externalOther = otherText
        self.externalMore = moreText
        self.morePlaceholder = morePlaceholder
        self.submitLabel = submitLabel
        self.statusProp = status
        self.thread = thread
        self.disabled = disabled
        self.onSubmit = onSubmit
        self.onReply = onReply
        let start = value?.wrappedValue ?? defaultValue
        _ownValue = State(initialValue: start)
        _ownMore = State(initialValue: defaultMoreText)
        _isOpen = State(initialValue: defaultOpen ?? (status != .answered))
        _expanded = State(initialValue: HzQuestionLogic.initiallyOpen(options, value: start, multiple: multiple))
    }

    private var value: [String] { externalValue?.wrappedValue ?? ownValue }
    private var other: String { externalOther?.wrappedValue ?? ownOther }
    private var moreText: String { externalMore?.wrappedValue ?? ownMore }
    private var asking: Bool { HzQuestionLogic.isAsking(value, allowMore: allowMore) }
    private var status: HzQuestionStatus { statusProp ?? (sent ? .answered : .open) }
    private var locked: Bool { disabled || status != .open }

    private func setValue(_ next: [String]) {
        if let externalValue { externalValue.wrappedValue = next } else { ownValue = next }
    }

    private func setOther(_ text: String) {
        if let externalOther { externalOther.wrappedValue = text } else { ownOther = text }
        if let next = HzQuestionLogic.typingOther(text, in: value, multiple: multiple) { setValue(next) }
    }

    private func setMore(_ text: String) {
        if let externalMore { externalMore.wrappedValue = text } else { ownMore = text }
    }

    private func pick(_ id: String) {
        guard !locked else { return }
        HzHaptics.selection()
        setValue(HzQuestionLogic.picking(id, in: value, multiple: multiple))
        expanded = HzQuestionLogic.opening(after: id, in: options, multiple: multiple, current: expanded)
    }

    private func submit() {
        guard !locked, HzQuestionLogic.isReady(value, otherText: other) else { return }
        if statusProp == nil {
            sent = true
            isOpen = false
        }
        let trimmed = other.trimmingCharacters(in: .whitespacesAndNewlines)
        onSubmit?(value, value.contains(HzQuestionLogic.other) ? trimmed : nil)
    }

    public var body: some View {
        let answered = status == .answered
        VStack(alignment: .leading, spacing: hz(12)) {
            header(answered: answered)
            if isOpen {
                VStack(alignment: .leading, spacing: hz(12)) {
                    HzOptionList {
                        ForEach(options) { option in
                            HzOptionRow(option: option, on: value.contains(option.id), multiple: multiple,
                                        disabled: locked, open: option.hasDetails && expanded == option.id,
                                        onPick: { pick(option.id) }, onOpenChange: { expanded = $0 ? option.id : nil })
                        }
                        if allowOther { otherRow }
                    }
                    if allowMore { more }
                }
                .opacity(disabled ? 0.45 : 1)
                if !answered { footer }
                conversation(answered: answered)
            }
        }
        .hzAuditTag("question.content")
        .padding(hz(14))
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzAgentCard()
        .hzAuditTag("question", radius: 12)
        .onChange(of: answered) { _, now in if now && statusProp != nil { isOpen = false } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func header(answered: Bool) -> some View {
        let replies = HzThreadEcho.shown(thread, echo: echo).count
        let answer = HzQuestionLogic.answer(options, value: value, otherText: other)
        return HStack(alignment: answered ? .center : .top, spacing: hz(10)) {
            Group {
                if answered {
                    HzIconView(.check, size: hz(12)).foregroundStyle(theme.colors.accentFg)
                        .frame(width: hz(18), height: hz(18))
                        .background(Circle().fill(theme.colors.ok))
                } else {
                    Circle().inset(by: 0.75)
                        .stroke(theme.colors.grab, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        .frame(width: hz(18), height: hz(18))
                        .padding(.top, 1)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title).hzFont(HzAgentType.md.weighted(600)).foregroundStyle(theme.colors.fg)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if answered {
                    Text(HzQuestionLogic.answeredLine(replies: replies)).hzFont(HzAgentType.sm)
                        .foregroundStyle(theme.colors.muted)
                } else if let description {
                    Text(verbatim: description).hzFont(HzAgentType.sm).foregroundStyle(theme.colors.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if answered && !answer.isEmpty {
                HStack(spacing: hz(4)) {
                    HzIconView(.check, size: hz(11))
                    Text(verbatim: answer).hzFont(HzAgentType.xs.weighted(500)).lineLimit(1)
                }
                .foregroundStyle(theme.colors.okFg)
                .padding(.horizontal, hz(7))
                .frame(height: hz(18))
                .background(Capsule().fill(theme.colors.okTint))
                .frame(maxWidth: hz(150), alignment: .trailing)
            }
            HzAgentIconButton(icon: isOpen ? .chevronUp : .chevronDown,
                              label: isOpen ? "Collapse question" : "Expand question") { isOpen.toggle() }
                .padding(.trailing, hz(-4))
                .padding(.top, answered ? 0 : -2)
        }
    }

    private var otherRow: some View {
        let on = value.contains(HzQuestionLogic.other)
        return HStack(spacing: hz(10)) {
            Button { pick(HzQuestionLogic.other) } label: {
                HStack(spacing: hz(10)) {
                    HzPickMark(on: on, multiple: multiple)
                    Text("Other").hzFont(HzAgentType.base.weighted(500)).foregroundStyle(theme.colors.fg)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(locked)
            .accessibilityAddTraits(on ? [.isSelected] : [])
            HzAgentField(placeholder: "Your own answer", text: Binding(get: { other }, set: setOther),
                         disabled: locked, onSubmit: submit) { EmptyView() }
                .padding(.vertical, hz(4))
        }
        .padding(.horizontal, hz(12))
        .frame(maxWidth: .infinity, minHeight: hz(48), alignment: .leading)
        .background(on ? theme.colors.accent.opacity(0.07) : .clear)
    }

    /// Tell me more: the row (a pill), and under it once picked the field for what the user wants explained (the
    /// pill becomes a 12-radius card: 12 around the field, like the phone's even container padding).
    private var more: some View {
        let on = value.contains(HzQuestionLogic.more)
        let shape = RoundedRectangle(cornerRadius: asking ? 12 : hz(19))
        return VStack(alignment: .leading, spacing: 0) {
            Button { pick(HzQuestionLogic.more) } label: {
                HStack(spacing: hz(8)) {
                    HzPickMark(on: on, multiple: false)
                    HzIconView(.chat, size: hz(14)).foregroundStyle(theme.colors.muted)
                    Text("Tell me more").hzFont(HzAgentType.sm.weighted(600)).foregroundStyle(theme.colors.fg)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, hz(12))
                .frame(maxWidth: .infinity, minHeight: hz(38))
                .contentShape(shape)
            }
            .buttonStyle(HzPressStyle(shape: shape, scales: false))
            .disabled(locked)
            .accessibilityHint("None of these yet: the agent answers before you pick.")
            .accessibilityAddTraits(on ? [.isSelected] : [])
            if asking {
                HzAgentField(placeholder: morePlaceholder, text: Binding(get: { moreText }, set: setMore),
                             disabled: locked, onSubmit: submit) { EmptyView() }
                    .accessibilityLabel(HzQuestionLogic.morePlaceholder)
                    .hzAuditTag("question.more.field", radius: hz(8))
                    .padding(.horizontal, hz(12))
                    .padding(.bottom, hz(12))
            }
        }
        .background { HzDepthPaint(depth: theme.depths.card, shape: shape) }
        .hzAuditTag("question.more", radius: asking ? 12 : hz(19))
    }

    private var footer: some View {
        HStack(spacing: hz(8)) {
            Text(HzQuestionLogic.statusLine(status, value: value, multiple: multiple))
                .hzFont(HzAgentType.xs).foregroundStyle(theme.colors.subtle).lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            HzAgentButton(status == .sending ? "Sending…"
                              : HzQuestionLogic.sendLabel(value, allowMore: allowMore, submitLabel: submitLabel),
                          variant: .primary, busy: status == .sending, action: submit)
                .disabled(disabled || status != .open || !HzQuestionLogic.isReady(value, otherText: other))
        }
    }

    @ViewBuilder private func conversation(answered: Bool) -> some View {
        let shown = HzThreadEcho.shown(thread, echo: echo)
        let canReply = onReply != nil && !answered
        if !shown.isEmpty || canReply {
            HzThreadSection {
                Text("Conversation").hzFont(HzAgentType.caps).foregroundStyle(theme.colors.subtle)
                if !shown.isEmpty { HzThreadMessages(shown) }
                if canReply {
                    HzReplyField(placeholder: "Reply to the agent…", disabled: disabled) {
                        echo = HzThreadEcho.adding($0, to: thread, echo: echo)
                        onReply?($0)
                    }
                }
            }
        }
    }
}

/// A choice for the user to make (web `DecisionCard`, narrow): Question's single-answer case with Question's rows. The
/// flat card (14 inside, 12 between) titled with a 16 AI sparkle and the title (14 semibold); the rows (the
/// recommended one starred and picked at first, the picked row open, picking a row opens it); Confirm (36) at the
/// end, disabled with nothing picked. `value` is controlled when bound.
public struct HzDecisionCard: View {
    @Environment(\.hzMetrics) private var hz
    let title: String
    let options: [HzQuestionOption]
    let externalValue: Binding<String>?
    let onConfirm: (String) -> Void

    @State private var ownValue: String
    @State private var open: String?
    @Environment(\.hzTheme) private var theme

    /// `options` use `label` for the web option's `title`; without `value` the recommended option (else the first)
    /// starts picked.
    public init(title: String, options: [HzQuestionOption], value: Binding<String>? = nil,
                defaultValue: String? = nil, onConfirm: @escaping (String) -> Void = { _ in }) {
        self.title = title
        self.options = options
        self.externalValue = value
        self.onConfirm = onConfirm
        let start = value?.wrappedValue ?? defaultValue ?? HzDecisionLogic.initialValue(options)
        _ownValue = State(initialValue: start)
        _open = State(initialValue: start.isEmpty ? nil : start)
    }

    private var value: String { externalValue?.wrappedValue ?? ownValue }

    private func pick(_ id: String) {
        HzHaptics.selection()
        if let externalValue { externalValue.wrappedValue = id } else { ownValue = id }
        open = id
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(12)) {
            HStack(spacing: hz(6)) {
                HzIconView(.sparkles, size: hz(16)).foregroundStyle(theme.colors.ai2)
                Text(verbatim: title).hzFont(HzAgentType.md.weighted(600)).foregroundStyle(theme.colors.fg)
                    .accessibilityAddTraits(.isHeader)
            }
            HzOptionList {
                ForEach(options) { option in
                    HzOptionRow(option: option, on: value == option.id, multiple: false, disabled: false,
                                open: open == option.id, onPick: { pick(option.id) },
                                onOpenChange: { open = $0 ? option.id : nil })
                }
            }
            HStack {
                Spacer(minLength: 0)
                HzAgentButton("Confirm", variant: .primary) { onConfirm(value) }
                    .disabled(value.isEmpty)
            }
        }
        .hzAuditTag("decision.content")
        .padding(hz(14))
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzAgentCard()
        .hzAuditTag("decision", radius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
#endif
