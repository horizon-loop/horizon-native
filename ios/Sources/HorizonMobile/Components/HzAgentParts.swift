#if os(iOS)
import HorizonCore
import SwiftUI

// The pieces the phone's agent components share (web `thread.tsx`, `OptionRow`): the shared data under this kit's
// names, the web tokens they use mapped onto the phone palette, the thread, the reply field and the answer rows.
// The phone draws the web's narrow layout (its column is under 512): 14 inside cards, 48 rows, 36 buttons.

public typealias HzThreadReply = HorizonCore.HzThreadReply
public typealias HzQuestionOption = HorizonCore.HzQuestionOption
public typealias HzQuestionEffort = HorizonCore.HzQuestionEffort
public typealias HzQuestionStatus = HorizonCore.HzQuestionStatus
public typealias HzQuestionLogic = HorizonCore.HzQuestionLogic
public typealias HzDecisionLogic = HorizonCore.HzDecisionLogic
public typealias HzFinding = HorizonCore.HzFinding
public typealias HzFindingSeverity = HorizonCore.HzFindingSeverity
public typealias HzFindingStatus = HorizonCore.HzFindingStatus
public typealias HzReviewFindingLogic = HorizonCore.HzReviewFindingLogic
public typealias HzBlueprintNode = HorizonCore.HzBlueprintNode
public typealias HzBlueprintGroup = HorizonCore.HzBlueprintGroup
public typealias HzBlueprintEdge = HorizonCore.HzBlueprintEdge
public typealias HzBlueprintEdgeKind = HorizonCore.HzBlueprintEdgeKind
public typealias HzBlueprintKind = HorizonCore.HzBlueprintKind
public typealias HzBlueprintStep = HorizonCore.HzBlueprintStep
public typealias HzBlueprintFlow = HorizonCore.HzBlueprintFlow
public typealias HzBlueprintDiagram = HorizonCore.HzBlueprintDiagram
public typealias HzBlueprintLayout = HorizonCore.HzBlueprintLayout
public typealias HzBlueprintLogic = HorizonCore.HzBlueprintLogic

/// The web's type steps at the narrow layout's sizes, in Geist.
enum HzAgentType {
    /// 11/14 (web `text-hz-xs`).
    static let xs = HzTypeStyle.sans(11, line: 14)
    /// 12/16 (`text-hz-sm`).
    static let sm = HzTypeStyle.sans(12, line: 16)
    /// 13/18 (`text-hz-base`).
    static let base = HzTypeStyle.sans(13, line: 18)
    /// 14/20 (`text-hz-md`).
    static let md = HzTypeStyle.sans(14, line: 20)
    /// `hz-caps`: mono 11, upper case, wide tracking.
    static let caps = HzTypeStyle(family: .mono, size: 11, lineHeight: 14, weight: 500, tracking: 1.32, uppercase: true)
}

extension HzColors {
    /// The web's `fg-subtle` on the phone: muted at 75%.
    var subtle: Color { muted.opacity(0.75) }
}

extension HzTheme {
    /// The web's `bg-hz-ai` (110°: ai-1, ai-2 at 55%, ai-3).
    var aiGradient: LinearGradient {
        LinearGradient(stops: [.init(color: colors.ai1, location: 0), .init(color: colors.ai2, location: 0.55),
                               .init(color: colors.ai3, location: 1)], startPoint: .leading, endPoint: .trailing)
    }
}

extension View {
    /// The agent cards' look: the phone's flat card (card fill, hairline ring).
    func hzAgentCard() -> some View { modifier(HzAgentCard()) }

    /// A 1pt line along the top edge, inside the box (web `hz-hairline-t`).
    func hzHairlineTop() -> some View { modifier(HzHairlineTop()) }
}

private struct HzAgentCard: ViewModifier {
    @Environment(\.hzMetrics) private var hz
    @Environment(\.hzTheme) private var theme

    func body(content: Content) -> some View {
        content.background { HzDepthPaint(depth: theme.depths.card, shape: RoundedRectangle(cornerRadius: hz(12))) }
    }
}

private struct HzHairlineTop: ViewModifier {
    @Environment(\.hzTheme) private var theme

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) { theme.colors.hair.frame(height: 1).allowsHitTesting(false) }
    }
}

/// Agent text with `inline code` (web `InlineText`): code in Geist Mono 12 on a press-tinted run, or plain mono in a
/// footnote. Wraps.
struct HzAgentText: View {
    let text: String
    let style: HzTypeStyle
    var color: Color?
    var plain = false
    @Environment(\.hzTheme) private var theme

    var body: some View {
        var out = AttributedString()
        for run in HzInlineCode.runs(text) {
            var piece = AttributedString(run.isCode && !plain ? "\u{2009}\(run.text)\u{2009}" : run.text)
            if run.isCode {
                piece.font = HzTypeStyle.mono(plain ? style.size : 12, line: style.lineHeight).font
                if !plain { piece.backgroundColor = theme.colors.press }
            }
            out += piece
        }
        return Text(out).hzFont(style)
            .foregroundStyle(color ?? theme.colors.fg)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(text)
    }
}

/// A round ghost icon button (the chevrons, send, fit), `size` across with a 44 target.
struct HzAgentIconButton: View {
    let icon: HzIcon
    let label: String
    var size: CGFloat = 24
    var iconSize: CGFloat = 14
    var color: Color?
    var isEnabled = true
    let action: () -> Void
    @Environment(\.hzTheme) private var theme

    var body: some View {
        Button(action: action) {
            HzIconView(icon, size: iconSize)
                .foregroundStyle(color ?? theme.colors.subtle)
                .frame(width: size, height: size)
                .contentShape(Rectangle().inset(by: -10))
        }
        .buttonStyle(HzPressStyle(shape: Circle()))
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
        .accessibilityLabel(label)
    }
}

/// The replies under a Question or a ReviewFinding (web `ThreadMessages`): a 20 avatar (the initial on press, or the
/// AI gradient with a sparkle), the name (12 semibold) and meta (11 subtle) 8 apart, the text (12/16) 1 below.
public struct HzThreadMessages: View {
    @Environment(\.hzMetrics) private var hz
    let replies: [HzThreadReply]
    @Environment(\.hzTheme) private var theme

    public init(_ replies: [HzThreadReply]) { self.replies = replies }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(10)) {
            ForEach(Array(replies.enumerated()), id: \.offset) { _, reply in
                HStack(alignment: .top, spacing: hz(10)) {
                    avatar(reply)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: hz(8)) {
                            Text(verbatim: reply.author).hzFont(HzAgentType.sm.weighted(600))
                                .foregroundStyle(theme.colors.fg)
                            if let meta = reply.meta {
                                Text(verbatim: meta).hzFont(HzAgentType.xs).foregroundStyle(theme.colors.subtle)
                            }
                        }
                        HzAgentText(text: reply.text, style: HzAgentType.sm)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func avatar(_ reply: HzThreadReply) -> some View {
        if reply.agent {
            HzIconView(.sparkles, size: hz(12)).foregroundStyle(theme.colors.accentFg)
                .frame(width: hz(20), height: hz(20))
                .background(Circle().fill(theme.aiGradient))
        } else {
            Text(verbatim: reply.initial).hzFont(.sans(10, line: 12, weight: 600))
                .foregroundStyle(theme.colors.muted)
                .frame(width: hz(20), height: hz(20))
                .background(Circle().fill(theme.colors.press))
        }
    }
}

/// A 34 tall sunken well with one line of text (web `hz-field`: field radius, 10 sideways, 13 text, subtle
/// placeholder), `trailing` inside its end.
struct HzAgentField<Trailing: View>: View {
    @Environment(\.hzMetrics) private var hz
    let placeholder: String
    @Binding var text: String
    var disabled = false
    var onSubmit: () -> Void = {}
    @ViewBuilder var trailing: Trailing
    @Environment(\.hzTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic

    var body: some View {
        HStack(spacing: hz(6)) {
            ZStack(alignment: .leading) {
                // An offscreen render cannot draw a UIKit text field: the placeholder or the text stands in.
                if text.isEmpty || isStatic {
                    Text(text.isEmpty ? placeholder : text)
                        .foregroundStyle(text.isEmpty ? theme.colors.subtle : theme.colors.fg)
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false).allowsHitTesting(false)
                }
                if !isStatic {
                    TextField("", text: $text)
                        .foregroundStyle(theme.colors.fg)
                        .tint(theme.colors.accent)
                        .submitLabel(.send)
                        .onSubmit(onSubmit)
                        .disabled(disabled)
                }
            }
            .hzFont(HzAgentType.base)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
            trailing
        }
        .padding(.horizontal, hz(10))
        .frame(height: hz(34))
        .background { HzDepthPaint(depth: theme.depths.sunken, shape: RoundedRectangle(cornerRadius: hz(8))) }
        .accessibilityLabel(placeholder)
    }
}

/// A one-line reply well (web `ReplyField`) with a 24 round send button; Send or Return sends and clears.
public struct HzReplyField: View {
    @Environment(\.hzMetrics) private var hz
    let placeholder: String
    let disabled: Bool
    let onSend: (String) -> Void
    @State private var text = ""

    public init(placeholder: String, disabled: Bool = false, onSend: @escaping (String) -> Void) {
        self.placeholder = placeholder
        self.disabled = disabled
        self.onSend = onSend
    }

    private func send() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onSend(trimmed)
        text = ""
    }

    public var body: some View {
        HzAgentField(placeholder: placeholder, text: $text, disabled: disabled, onSubmit: send) {
            HzAgentIconButton(icon: .paperPlane, label: "Send reply",
                              isEnabled: !disabled && !text.trimmingCharacters(in: .whitespaces).isEmpty, action: send)
                .padding(.trailing, hz(-4))
        }
    }
}

/// The agent cards' buttons (the web's narrow Button: 36 high, 16 sideways, 13 medium, 16 icons 6 from the label):
/// primary on ink, secondary raised, ghost bare. `trailing` puts the icon after the label; `busy` shows a spinner.
struct HzAgentButton: View {
    @Environment(\.hzMetrics) private var hz
    let title: String
    let variant: HzButtonVariant
    var icon: HzIcon?
    var trailing = false
    var busy = false
    var fullWidth = false
    let action: () -> Void
    @Environment(\.hzTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    init(_ title: String, variant: HzButtonVariant, icon: HzIcon? = nil, trailing: Bool = false, busy: Bool = false,
         fullWidth: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.variant = variant
        self.icon = icon
        self.trailing = trailing
        self.busy = busy
        self.fullWidth = fullWidth
        self.action = action
    }

    var body: some View {
        let primary = variant == .primary
        Button(action: action) {
            HStack(spacing: hz(6)) {
                if busy { ProgressView().controlSize(.small).tint(theme.colors.onInk) }
                if let icon, !trailing { HzIconView(icon, size: hz(16)) }
                Text(title).hzFont(HzAgentType.base.weighted(500)).lineLimit(1)
                if let icon, trailing { HzIconView(icon, size: hz(16)) }
            }
            .foregroundStyle(primary ? theme.colors.onInk : theme.colors.fg)
            .padding(.horizontal, hz(fullWidth ? 8 : 16))
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: hz(36))
            .background {
                switch variant {
                case .primary: HzDepthPaint(depth: theme.depths.ink, shape: Capsule())
                case .ghost: EmptyView()
                default: HzDepthPaint(depth: theme.depths.raised, shape: Capsule())
                }
            }
            .contentShape(Capsule())
            .opacity(isEnabled || busy ? 1 : 0.45)
        }
        .buttonStyle(HzPressStyle(shape: Capsule()))
        .hzAuditTag("button", radius: 18)
    }
}

/// The conversation block under a card: 12 above a hairline, then its content 10 apart.
struct HzThreadSection<Content: View>: View {
    @Environment(\.hzMetrics) private var hz
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: hz(10)) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, hz(12))
            .hzHairlineTop()
    }
}

/// The pick mark (web `Mark`): a 16 radio dot or checkbox, sunken when off, ink with a 6 dot or a 12 check when on.
struct HzPickMark: View {
    @Environment(\.hzMetrics) private var hz
    let on: Bool
    let multiple: Bool
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: multiple ? 6 : 8)
        ZStack {
            if on {
                if multiple {
                    HzIconView(.check, size: hz(12)).foregroundStyle(theme.colors.onInk)
                } else {
                    Circle().fill(theme.colors.onInk).frame(width: hz(6), height: hz(6))
                }
            }
        }
        .frame(width: hz(16), height: hz(16))
        .background { HzDepthPaint(depth: on ? theme.depths.ink : theme.depths.sunken, shape: shape) }
        .accessibilityHidden(true)
    }
}

/// One answer row (web `OptionRow`, narrow), shared by `HzQuestion` and `HzDecisionCard`: min 48, 12 sideways, 10
/// between; the mark, the label (13 medium), a ★ in the AI gradient for the recommendation, a 24 chevron when the
/// option has details; then, open, its trade-offs. The row picks; the chevron opens it alone. A picked row is tinted
/// with the accent at 7%.
struct HzOptionRow: View {
    @Environment(\.hzMetrics) private var hz
    let option: HzQuestionOption
    let on: Bool
    let multiple: Bool
    let disabled: Bool
    let open: Bool
    let onPick: () -> Void
    let onOpenChange: (Bool) -> Void
    @Environment(\.hzTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onPick) {
                HStack(spacing: hz(10)) {
                    HzPickMark(on: on, multiple: multiple)
                    Text(verbatim: option.label).hzFont(HzAgentType.base.weighted(500))
                        .foregroundStyle(theme.colors.fg).lineLimit(1)
                    if option.recommended {
                        Text("★").hzFont(HzAgentType.sm.weighted(500)).foregroundStyle(theme.aiGradient)
                            .accessibilityLabel("Recommended")
                    }
                    Spacer(minLength: 0)
                    if option.hasDetails {
                        HzAgentIconButton(icon: open ? .chevronUp : .chevronDown,
                                          label: "\(open ? "Hide" : "Show") trade-offs: \(option.label)") {
                            onOpenChange(!open)
                        }
                        .padding(.trailing, hz(-4))
                    }
                }
                .padding(.horizontal, hz(12))
                .frame(maxWidth: .infinity, minHeight: hz(48), alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(HzPressStyle(shape: Rectangle(), scales: false))
            .disabled(disabled)
            .accessibilityAddTraits(on ? [.isSelected] : [])
            if open { HzTradeOffs(option: option) }
        }
        .background(on ? theme.colors.accent.opacity(0.07) : .clear)
    }
}

/// An open row's body (web `TradeOffs`, narrow): 0 12 12, 8 apart: the description (12/16), the gains and costs in
/// one column (8 apart) in a box (bg fill, hairline ring, 8 radius, 10 12), and the footnote (11 subtle).
struct HzTradeOffs: View {
    @Environment(\.hzMetrics) private var hz
    let option: HzQuestionOption
    @Environment(\.hzTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: hz(8)) {
            if let description = option.description, !description.isEmpty {
                HzAgentText(text: description, style: HzAgentType.sm)
            }
            if !option.pros.isEmpty || !option.cons.isEmpty {
                VStack(alignment: .leading, spacing: hz(8)) {
                    if !option.pros.isEmpty { column("Gains", option.pros, pros: true) }
                    if !option.cons.isEmpty { column("Costs", option.cons, pros: false) }
                }
                .padding(.horizontal, hz(12))
                .padding(.vertical, hz(10))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: hz(8)).fill(theme.colors.bg))
                .overlay(RoundedRectangle(cornerRadius: hz(8)).strokeBorder(theme.colors.hair, lineWidth: 1))
            }
            if let footnote = option.footnote {
                HzAgentText(text: footnote, style: HzAgentType.xs, color: theme.colors.subtle, plain: true)
            }
        }
        .padding(.horizontal, hz(12))
        .padding(.bottom, hz(12))
    }

    private func column(_ caption: String, _ items: [String], pros: Bool) -> some View {
        VStack(alignment: .leading, spacing: hz(4)) {
            Text(caption).hzFont(HzAgentType.caps).foregroundStyle(theme.colors.subtle)
                .padding(.top, hz(3)).frame(height: hz(18), alignment: .top)
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: hz(6)) {
                    HzIconView(pros ? .check : .minus, size: hz(14))
                        .foregroundStyle(pros ? theme.colors.ok : theme.colors.subtle)
                        .padding(.top, 1)
                    Text(verbatim: item).hzFont(HzAgentType.sm).foregroundStyle(theme.colors.fg)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The rows' list: a 12 radius list with a hairline ring, rows split by hairlines.
struct HzOptionList<Content: View>: View {
    @Environment(\.hzMetrics) private var hz
    @ViewBuilder let content: Content
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz(12))
        _VariadicView.Tree(Separated(line: theme.colors.hair)) { content }
            .clipShape(shape)
            .overlay { shape.strokeBorder(theme.colors.hair, lineWidth: 1).allowsHitTesting(false) }
    }

    private struct Separated: _VariadicView_MultiViewRoot {
        let line: Color

        @ViewBuilder func body(children: _VariadicView.Children) -> some View {
            let first = children.first?.id
            VStack(spacing: 0) {
                ForEach(children) { child in
                    child.overlay(alignment: .top) {
                        if child.id != first { line.frame(height: 1).allowsHitTesting(false) }
                    }
                }
            }
        }
    }
}
#endif
