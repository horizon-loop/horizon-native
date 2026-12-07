#if os(macOS)
import HorizonCore
import SwiftUI

// Question (web `Question`, "Compact rows") and its row piece, which DecisionCard shares (web `OptionRow`).

/// The pick mark (web `Mark`): a 16 radio dot or checkbox in a well, ink-filled when on (a 6 on-ink dot, or a 12
/// check on the chip radius).
struct HzPickMark: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let on: Bool
    let multiple: Bool
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: multiple ? hz.radius.chip : 8)
        ZStack {
            if on {
                if multiple {
                    HzIconView(.check, size: 12).foregroundStyle(theme.colors.onInk)
                } else {
                    Circle().fill(theme.colors.onInk).frame(width: hz(6), height: hz(6))
                }
            }
        }
        .frame(width: hz(16), height: hz(16))
        .hzBoxShadow(on ? theme.shadows.fill : theme.shadows.well, fill: on ? theme.inkFill : .color(theme.colors.well),
                     in: shape)
        .accessibilityHidden(true)
    }
}

/// "★ Recommended" in the AI text gradient (web `text-hz-ai`); narrow rows keep the star alone.
struct HzRecommendedMark: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let narrow: Bool
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let style = HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.medium)
        Text(narrow ? "★" : "★ Recommended").hzFont(style).fixedSize()
            .foregroundStyle(LinearGradient(stops: [.init(color: theme.colors.aiText1, location: 0),
                                                    .init(color: theme.colors.aiText2, location: 0.55),
                                                    .init(color: theme.colors.aiText3, location: 1)],
                                            startPoint: .leading, endPoint: .trailing))
            .accessibilityLabel("Recommended")
    }
}

/// One answer row (web `OptionRow`), shared by `HzQuestion` and `HzDecisionCard`: the row (min 40, narrow 48; 12
/// sideways, 10 between) with the mark, the label (base medium), the star, the description (sm muted, truncated;
/// hidden narrow and on the open row), "Your pick" on the open picked row of a single-answer list and a 24 chevron
/// when the option has details; then, open, its trade-offs. The whole row picks; the chevron opens it alone. A
/// picked row is tinted with the accent at 7%.
struct HzOptionRow: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let option: HzQuestionOption
    let on: Bool
    let multiple: Bool
    let disabled: Bool
    let open: Bool
    let narrow: Bool
    let onPick: () -> Void
    let onOpenChange: (Bool) -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HzPressable(isEnabled: !disabled, action: onPick) { interaction in
                HStack(spacing: hz(T.Space.s10)) {
                    HzPickMark(on: on, multiple: multiple)
                    Text(verbatim: option.label)
                        .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                        .foregroundStyle(theme.colors.fg)
                        .lineLimit(1).fixedSize()
                    if option.recommended { HzRecommendedMark(narrow: narrow) }
                    // web: the flex-1 span stays when it is empty, pushing "Your pick" and the chevron to the end.
                    ZStack(alignment: .leading) {
                        Color.clear.frame(height: 0)
                        if let description = option.description, !open, !narrow {
                            Text(verbatim: description).hzFont(HzDesktopTextStyle(hz.type.sm))
                                .foregroundStyle(theme.colors.fgMuted)
                                .lineLimit(1).truncationMode(.tail)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if on && open && !multiple && !narrow {
                        Text("Your pick").hzFont(HzDesktopTextStyle(hz.type.xs))
                            .foregroundStyle(theme.colors.fgSubtle).fixedSize()
                    }
                    if option.hasDetails {
                        HzRoundIconButton(icon: open ? .chevronUp : .chevronDown,
                                          label: "\(open ? "Hide" : "Show") trade-offs: \(option.label)") {
                            onOpenChange(!open)
                        }
                        .padding(.trailing, -hz(T.Space.s4))
                    }
                }
                .hzAuditTag("option.row.content")
                .padding(.horizontal, hz(T.Space.s12))
                .frame(maxWidth: .infinity, minHeight: hz(narrow ? 48 : 40), alignment: .leading)
                .hzFocusRing(interaction.isFocused, in: Rectangle())
                .contentShape(Rectangle())
            }
            .hzAuditTag("option.row")
            .accessibilityLabel(option.label)
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            .accessibilityValue(on ? "picked" : "")
            if open { HzTradeOffs(option: option, narrow: narrow) }
        }
        .background(on ? theme.colors.accent.opacity(0.07) : .clear)
    }
}

/// An open row's body (web `TradeOffs`): 0 12 12 38 (narrow 0 12 12 12), 8 apart: the description (sm), the gains
/// and costs in a panel box (key radius, line-soft ring, 10 12; two columns 12 apart, narrow one column 8 apart) and
/// the footnote (xs subtle, code in plain mono).
struct HzTradeOffs: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let option: HzQuestionOption
    let narrow: Bool
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
            if let description = option.description, !description.isEmpty {
                HzAgentText(text: description, style: HzDesktopTextStyle(hz.type.sm))
            }
            if !option.pros.isEmpty || !option.cons.isEmpty {
                Group {
                    if narrow {
                        VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
                            if !option.pros.isEmpty { column("Gains", option.pros, pros: true) }
                            if !option.cons.isEmpty { column("Costs", option.cons, pros: false) }
                        }
                    } else {
                        HStack(alignment: .top, spacing: hz(T.Space.s12)) {
                            column("Gains", option.pros, pros: true)
                            column("Costs", option.cons, pros: false)
                        }
                    }
                }
                .padding(.horizontal, hz(T.Space.s12))
                .padding(.vertical, hz(T.Space.s10))
                .frame(maxWidth: .infinity, alignment: .leading)
                .hzBoxShadow([theme.ring(theme.colors.lineSoft)], fill: .color(theme.colors.panel),
                             in: RoundedRectangle(cornerRadius: hz.radius.key))
            }
            if let footnote = option.footnote {
                HzAgentText(text: footnote, style: HzDesktopTextStyle(hz.type.xs), color: \.fgSubtle, plain: true)
            }
        }
        .padding(.leading, narrow ? hz(T.Space.s12) : 38)
        .padding(.trailing, hz(T.Space.s12))
        .padding(.bottom, hz(T.Space.s12))
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func column(_ caption: String, _ items: [String], pros: Bool) -> some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
            if !items.isEmpty {
                // web: an inline caption in the box's base line box (18 tall), its baseline 3 lower than its own.
                Text(caption).hzFont(.caps(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
                    .padding(.top, hz(3)).frame(height: hz(18), alignment: .top)
                VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: hz(T.Space.s6)) {
                            HzIconView(pros ? .check : .minus, size: 14)
                                .foregroundStyle(pros ? theme.colors.success : theme.colors.fgSubtle)
                                .padding(.top, 1)
                            HzWrappedText(item, style: HzDesktopTextStyle(hz.type.sm))
                                .foregroundStyle(theme.colors.fg)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// The rows' list: one card-radius list with a 1px line ring, rows split by line hairlines (web `rounded-hz-card
/// ring-1 ring-hz-line`, `[&+&]:hz-hairline-t`).
struct HzOptionList<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    @ViewBuilder let content: Content
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        VStack(spacing: 0) { HzRowsSeparated { content } }
            .clipShape(shape)
            .overlay { shape.inset(by: -0.5).stroke(theme.colors.line, lineWidth: 1).allowsHitTesting(false) }
            .hzAuditTag("option.list", radius: hz.radius.card)
    }
}

/// Stacks its children with a 1px line hairline on top of every child but the first.
private struct HzRowsSeparated<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        _VariadicView.Tree(Separated(line: theme.colors.line)) { content }
    }

    private struct Separated: _VariadicView_MultiViewRoot {
        let line: Color

        @ViewBuilder func body(children: _VariadicView.Children) -> some View {
            let last = children.first?.id
            ForEach(children) { child in
                child.overlay(alignment: .top) {
                    if child.id != last { line.frame(height: 1).allowsHitTesting(false) }
                }
            }
        }
    }
}

/// A question for the user (web `Question`): one answer (radio rows) or several (checkbox rows). Each option opens to
/// its gains and costs, the recommendation is starred; Other takes free text and Tell me more asks the agent first.
/// Send answers it; the thread under it carries the conversation; an answered question collapses to its answer.
///
/// The card: surface, elevation 1 with a line-soft ring, card radius, 16 in (narrow 14), parts 12 apart. Under 512
/// wide it takes the narrow layout (taller rows, the star alone, a 36 Send). Cmd-Return sends from anywhere in it;
/// the arrow keys move between the answers of a single-answer question.
///
/// `value`, `otherText`, `moreText` and `status` are controlled when bound; without a `status` Send answers in place.
/// Picking Tell me more opens a field under it for what the user wants explained (Return asks) and Send reads "Ask";
/// `submitLabel` names Send otherwise.
public struct HzQuestion: View {
    @Environment(\.hzDesktopMetrics) private var hz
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
    @State private var width: CGFloat = 0
    @Environment(\.hzDesktopTheme) private var theme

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
    private var narrow: Bool { width > 0 && width < 512 }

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
        VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            header(answered: answered)
            if isOpen {
                VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
                    VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
                        rows
                        if allowMore { more }
                    }
                    .opacity(disabled ? 0.45 : 1)
                    if !answered { footer }
                    conversation(answered: answered)
                }
            }
        }
        .hzAuditTag("question.content")
        .padding(narrow ? 14 : hz(T.Space.s16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzAgentCard()
        .hzAuditTag("question", radius: hz.radius.card)
        .modifier(HzMeasuredWidth(width: $width))
        .onChange(of: answered) { _, now in if now && statusProp != nil { isOpen = false } }
        .onKeyPress(.return, phases: .down) { press in
            guard press.modifiers.contains(.command) || press.modifiers.contains(.control) else { return .ignored }
            submit()
            return .handled
        }
        .onKeyPress(keys: [.upArrow, .downArrow], phases: .down) { press in
            guard !multiple, !locked, !options.isEmpty else { return .ignored }
            let ids = options.map(\.id) + (allowOther ? [HzQuestionLogic.other] : [])
            let current = ids.firstIndex { value.contains($0) } ?? -1
            let next = press.key == .downArrow ? min(current + 1, ids.count - 1) : max(current - 1, 0)
            pick(ids[next])
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func header(answered: Bool) -> some View {
        let replies = HzThreadEcho.shown(thread, echo: echo).count
        let answer = HzQuestionLogic.answer(options, value: value, otherText: other)
        return HStack(alignment: answered ? .center : .top, spacing: hz(T.Space.s10)) {
            Group {
                if answered {
                    HzIconView(.check, size: 12).foregroundStyle(theme.colors.onFill)
                        .frame(width: hz(18), height: hz(18))
                        .background(Circle().fill(theme.colors.success))
                } else {
                    Circle().inset(by: 0.75)
                        .stroke(theme.colors.lineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        .frame(width: hz(18), height: hz(18))
                        .padding(.top, 1)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                HzWrappedText(title, style: HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                    .foregroundStyle(theme.colors.fg)
                    .accessibilityAddTraits(.isHeader)
                if answered {
                    Text(HzQuestionLogic.answeredLine(replies: replies)).hzFont(HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(theme.colors.fgMuted)
                } else if let description {
                    HzWrappedText(description, style: HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(theme.colors.fgMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if answered && !answer.isEmpty {
                HStack(spacing: hz(T.Space.s4)) {
                    HzIconView(.check, size: 11)
                    Text(verbatim: answer).hzFont(HzDesktopTextStyle(hz.type.xs, weight: T.Typography.Weight.medium))
                        .lineLimit(1).truncationMode(.tail)
                }
                .foregroundStyle(theme.colors.successFg)
                .padding(.horizontal, hz(7))
                .frame(height: hz(18))
                .background(Capsule().fill(theme.colors.successTint))
                .frame(maxWidth: max(0, width * 0.45 - hz(30)), alignment: .trailing)
                .fixedSize(horizontal: width == 0, vertical: false)
            }
            HzRoundIconButton(icon: isOpen ? .chevronUp : .chevronDown,
                              label: isOpen ? "Collapse question" : "Expand question") { isOpen.toggle() }
                .padding(.trailing, -hz(T.Space.s4))
                .padding(.top, answered ? 0 : -2)
        }
        .hzAuditTag("question.header")
    }

    private var rows: some View {
        HzOptionList {
            ForEach(options) { option in
                HzOptionRow(option: option, on: value.contains(option.id), multiple: multiple, disabled: locked,
                            open: option.hasDetails && expanded == option.id, narrow: narrow,
                            onPick: { pick(option.id) }, onOpenChange: { expanded = $0 ? option.id : nil })
            }
            if allowOther { otherRow }
        }
    }

    private var otherRow: some View {
        let on = value.contains(HzQuestionLogic.other)
        return HStack(spacing: hz(T.Space.s10)) {
            HzPressable(isEnabled: !locked, action: { pick(HzQuestionLogic.other) }) { interaction in
                HStack(spacing: hz(T.Space.s10)) {
                    HzPickMark(on: on, multiple: multiple)
                    Text("Other").hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                        .foregroundStyle(theme.colors.fg).fixedSize()
                }
                .frame(maxHeight: .infinity)
                .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.chip))
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Other")
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            HzTextField("Your own answer", text: Binding(get: { other }, set: setOther), size: .md, onSubmit: submit)
                .agentField()
                .disabled(locked)
                .padding(.vertical, hz(T.Space.s4))
                .accessibilityLabel("Your own answer")
        }
        .padding(.horizontal, hz(T.Space.s12))
        .frame(maxWidth: .infinity, minHeight: hz(narrow ? 48 : 40), alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(on ? theme.colors.accent.opacity(0.07) : .clear)
    }

    /// Tell me more: the row (a pill), and under it once picked the field for what the user wants explained (the
    /// pill becomes a card: 12 in, 10 under the field, like the web's `px-3 pb-2.5`).
    private var more: some View {
        let on = value.contains(HzQuestionLogic.more)
        let shape = RoundedRectangle(cornerRadius: asking ? hz.radius.card : hz(19))
        return VStack(alignment: .leading, spacing: 0) {
            HzPressable(isEnabled: !locked, action: { pick(HzQuestionLogic.more) }) { interaction in
                HStack(spacing: hz(T.Space.s8)) {
                    HzPickMark(on: on, multiple: false)
                    HzIconView(.chat, size: 14).foregroundStyle(theme.colors.fgMuted)
                    Text("Tell me more").hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.semibold))
                        .foregroundStyle(theme.colors.fg).fixedSize()
                    if !narrow {
                        Text("None of these yet: the agent answers before you pick.")
                            .hzFont(HzDesktopTextStyle(hz.type.sm)).foregroundStyle(theme.colors.fgMuted)
                            .lineLimit(1).truncationMode(.tail)
                    }
                }
                .padding(.horizontal, hz(T.Space.s12))
                .frame(maxWidth: .infinity, minHeight: hz(38), alignment: .leading)
                .hzFocusRing(interaction.isFocused, in: shape)
                .contentShape(shape)
            }
            .accessibilityLabel("Tell me more")
            .accessibilityHint("None of these yet: the agent answers before you pick.")
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            if asking {
                HzTextField(morePlaceholder, text: Binding(get: { moreText }, set: setMore), size: .md,
                            onSubmit: submit)
                    .agentField()
                    .disabled(locked)
                    .accessibilityLabel(HzQuestionLogic.morePlaceholder)
                    .hzAuditTag("question.more.field", radius: hz.radius.field)
                    .padding(.horizontal, hz(T.Space.s12))
                    .padding(.bottom, hz(T.Space.s10))
            }
        }
        .hzBoxShadow([theme.ring(theme.colors.line)] + theme.shadows.elevation1, fill: .color(theme.colors.surface),
                     in: shape)
        .hzAuditTag("question.more", radius: asking ? hz.radius.card : hz(19))
    }

    private var footer: some View {
        HStack(spacing: hz(T.Space.s8)) {
            Text(HzQuestionLogic.statusLine(status, value: value, multiple: multiple))
                .hzFont(HzDesktopTextStyle(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            HzButton(HzQuestionLogic.sendLabel(value, allowMore: allowMore, submitLabel: submitLabel),
                     variant: .primary, size: narrow ? .lg : .sm, isLoading: status == .sending, action: submit)
                .disabled(disabled || !HzQuestionLogic.isReady(value, otherText: other))
        }
    }

    @ViewBuilder private func conversation(answered: Bool) -> some View {
        let shown = HzThreadEcho.shown(thread, echo: echo)
        let canReply = onReply != nil && !answered
        if !shown.isEmpty || canReply {
            HzThreadSection {
                Text("Conversation").hzFont(.caps(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
                if !shown.isEmpty { HzThreadMessages(shown) }
                if canReply {
                    HzReplyField(placeholder: "Reply to the agent…", label: "Reply to the agent", disabled: disabled) {
                        echo = HzThreadEcho.adding($0, to: thread, echo: echo)
                        onReply?($0)
                    }
                }
            }
        }
    }
}

/// A choice for the user to make (web `DecisionCard`): Question's single-answer case with Question's rows. A card
/// (surface, elevation 1, card radius, 16 in, 12 between) titled with a 16 AI sparkle and the title (md semibold);
/// the rows (the recommended one starred and picked at first, the picked row open, picking a row opens it); Confirm
/// at the end, disabled with nothing picked. `value` is controlled when bound.
public struct HzDecisionCard: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let title: String
    let options: [HzQuestionOption]
    let externalValue: Binding<String>?
    let onConfirm: (String) -> Void

    @State private var ownValue: String
    @State private var open: String?
    @State private var width: CGFloat = 0
    @Environment(\.hzDesktopTheme) private var theme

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
    private var narrow: Bool { width > 0 && width < 512 }

    private func pick(_ id: String) {
        if let externalValue { externalValue.wrappedValue = id } else { ownValue = id }
        open = id
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            HStack(spacing: hz(T.Space.s6)) {
                HzIconView(.sparkles, size: 16).foregroundStyle(theme.colors.ai2)
                Text(verbatim: title)
                    .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                    .foregroundStyle(theme.colors.fg)
                    .accessibilityAddTraits(.isHeader)
            }
            HzOptionList {
                ForEach(options) { option in
                    HzOptionRow(option: option, on: value == option.id, multiple: false, disabled: false,
                                open: open == option.id, narrow: narrow, onPick: { pick(option.id) },
                                onOpenChange: { open = $0 ? option.id : nil })
                }
            }
            .onKeyPress(keys: [.upArrow, .downArrow], phases: .down) { press in
                let ids = options.map(\.id)
                guard !ids.isEmpty else { return .ignored }
                let current = ids.firstIndex(of: value) ?? -1
                pick(ids[press.key == .downArrow ? min(current + 1, ids.count - 1) : max(current - 1, 0)])
                return .handled
            }
            HStack {
                Spacer(minLength: 0)
                HzButton("Confirm", variant: .primary, size: narrow ? .lg : .sm) { onConfirm(value) }
                    .disabled(value.isEmpty)
            }
        }
        .hzAuditTag("decision.content")
        .padding(narrow ? 14 : hz(T.Space.s16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzSurface(.card, in: RoundedRectangle(cornerRadius: hz.radius.card))
        .hzAuditTag("decision", radius: hz.radius.card)
        .modifier(HzMeasuredWidth(width: $width))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}
#endif
