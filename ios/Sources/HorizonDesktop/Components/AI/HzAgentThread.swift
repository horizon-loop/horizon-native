#if os(macOS)
import HorizonCore
import SwiftUI

// The pieces Question, ReviewFinding, Blueprint and DecisionCard share (web `thread.tsx` and the agent cards): the
// shared data under this kit's names, the card look, the thread of replies and the reply field.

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

extension View {
    /// The agent cards' look (web `bg-hz-surface shadow-hz-1 ring-1 ring-hz-line-soft rounded-hz-card`).
    func hzAgentCard() -> some View {
        modifier(HzThemed { theme, hz, content in
            content.hzBoxShadow([theme.ring(theme.colors.lineSoft)] + theme.shadows.elevation1,
                                fill: .color(theme.colors.surface), in: RoundedRectangle(cornerRadius: hz.radius.card))
        })
    }

    /// `hz-hairline-t`: a 1px line along the top edge, inside the box.
    func hzHairlineTop(_ color: KeyPath<HzDesktopColors, Color> = \.line) -> some View {
        modifier(HzThemed { theme, content in
            content.overlay(alignment: .top) { theme.colors[keyPath: color].frame(height: 1).allowsHitTesting(false) }
        })
    }
}

/// Agent text with `inline code` (web `InlineText`): wraps greedily; code sits on a hover-2 chip, or is plain mono
/// in a footnote (`plain`).
struct HzAgentText: View {
    let text: String
    let style: HzDesktopTextStyle
    var color: KeyPath<HzDesktopColors, Color> = \.fg
    var plain = false

    var body: some View {
        HzInlineText(spans: HzInlineCode.runs(text).map { $0.isCode ? .code($0.text) : .text($0.text) },
                     style: style, color: color, chip: plain ? nil : \.hover2)
            .accessibilityLabel(text)
    }
}

/// A 24 (or `size`) round ghost icon button: the agent cards' chevrons and the reply field's send.
struct HzRoundIconButton: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let icon: HzIcon
    let label: String
    var size: CGFloat = 24
    var iconSize: CGFloat = 14
    var isEnabled = true
    let action: () -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HzPressable(isEnabled: isEnabled, action: action) { interaction in
            HzIconView(icon, size: iconSize)
                .foregroundStyle(interaction.isHovered && isEnabled ? theme.colors.fg : theme.colors.fgSubtle)
                .frame(width: hz(size), height: hz(size))
                .background(Circle().fill(interaction.isHovered && isEnabled ? theme.colors.hover : .clear))
                .hzFocusRing(interaction.isFocused, in: Circle())
                .contentShape(Circle())
        }
        .accessibilityLabel(label)
    }
}

/// A round 26 button (web `Button size="sm"` with `w-hz-control-sm px-0`): the zoom, step and copy buttons.
func hzRoundButton(_ icon: HzIcon, label: String, variant: HzButtonVariant, isEnabled: Bool = true,
                   action: @escaping () -> Void) -> some View {
    HzButton(nil, variant: variant, size: .sm, state: nil, isLoading: false, fullWidth: false,
             leadingView: AnyView(HzButtonIcon(icon, size: .sm)), trailingView: nil,
             shape: HzButtonShape(isSquare: true, isPill: true), action: action)
        .disabled(!isEnabled)
        .accessibilityLabel(label)
}

/// The replies under a Question or a ReviewFinding (web `ThreadMessages`): a 20 avatar (the author's initial on
/// hover-2, or the AI gradient with a sparkle), the name (sm semibold) and meta (xs subtle) 8 apart, the text (sm)
/// 1 below; replies 10 apart.
public struct HzThreadMessages: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let replies: [HzThreadReply]
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ replies: [HzThreadReply]) { self.replies = replies }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s10)) {
            ForEach(Array(replies.enumerated()), id: \.offset) { _, reply in
                HStack(alignment: .top, spacing: hz(T.Space.s10)) {
                    avatar(reply)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(alignment: .firstTextBaseline, spacing: hz(T.Space.s8)) {
                            Text(verbatim: reply.author)
                                .hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.semibold))
                                .foregroundStyle(theme.colors.fg)
                            if let meta = reply.meta {
                                Text(verbatim: meta).hzFont(HzDesktopTextStyle(hz.type.xs))
                                    .foregroundStyle(theme.colors.fgSubtle)
                            }
                        }
                        HzAgentText(text: reply.text, style: HzDesktopTextStyle(hz.type.sm))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func avatar(_ reply: HzThreadReply) -> some View {
        if reply.agent {
            HzIconView(.sparkles, size: 12)
                .foregroundStyle(theme.colors.fgOnAccent)
                .frame(width: hz(20), height: hz(20))
                .hzBoxShadow([], fill: .gradient(theme.aiGradient), in: Circle())
        } else {
            Text(verbatim: reply.initial)
                .hzFont(HzDesktopTextStyle(family: .sans, size: 10, lineHeight: 12, weight: T.Typography.Weight.semibold))
                .foregroundStyle(theme.colors.fgMuted)
                .frame(width: hz(20), height: hz(20))
                .background(Circle().fill(theme.colors.hover2))
        }
    }
}

/// A one-line reply well (web `ReplyField`): an `HzTextField` with a 24 round send button inside its end. Return
/// sends (the text clears); Escape calls `onCancel`.
public struct HzReplyField: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let placeholder: String
    let label: String
    let disabled: Bool
    let autoFocus: Bool
    let onSend: (String) -> Void
    let onCancel: (() -> Void)?
    @State private var text = ""
    @State private var focusClaim: HzInitialFocusClaim?

    public init(placeholder: String, label: String? = nil, disabled: Bool = false, autoFocus: Bool = false,
                onSend: @escaping (String) -> Void, onCancel: (() -> Void)? = nil) {
        self.placeholder = placeholder
        self.label = label ?? placeholder
        self.disabled = disabled
        self.autoFocus = autoFocus
        self.onSend = onSend
        self.onCancel = onCancel
        _focusClaim = State(initialValue: autoFocus ? HzInitialFocusClaim() : nil)
    }

    private func send() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onSend(trimmed)
        text = ""
    }

    public var body: some View {
        HzTextField(placeholder, text: $text, size: .md, onSubmit: send) {
            HzRoundIconButton(icon: .send, label: "Send reply",
                              isEnabled: !disabled && !text.trimmingCharacters(in: .whitespaces).isEmpty, action: send)
                .padding(.trailing, -hz(T.Space.s4))
        }
        .disabled(disabled)
        .environment(\.hzInitialFocus, focusClaim)
        .onExitCommand { onCancel?() }
        .accessibilityLabel(label)
    }
}

/// The conversation block under a card: 12 above a line hairline, then its content 10 apart.
struct HzThreadSection<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s10)) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, hz(T.Space.s12))
            .hzHairlineTop()
    }
}

/// Reads this view's width (0 until measured; still renders stay 0): the agent cards switch to their narrow layout
/// under the web's container-query width.
struct HzMeasuredWidth: ViewModifier {
    @Binding var width: CGFloat

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
    }
}
#endif
