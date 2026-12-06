#if os(macOS)
import HorizonCore
import SwiftUI

/// Where one step of a thought trace is (web `ThoughtStep["status"]`).
public enum HzThoughtStepStatus: String, Sendable, CaseIterable {
    case pending, active, done

    /// The spoken status (web `STEP_STATUS_TEXT`).
    public var spoken: String {
        switch self {
        case .pending: return "Pending"
        case .active: return "In progress"
        case .done: return "Completed"
        }
    }
}

/// One step of the agent's working (web `ThoughtStep`).
public struct HzThoughtStep: Identifiable, Sendable, Equatable {
    public let id: String
    public var label: String
    public var detail: String?
    public var status: HzThoughtStepStatus

    public init(_ id: String, label: String, detail: String? = nil, status: HzThoughtStepStatus) {
        self.id = id
        self.label = label
        self.detail = detail
        self.status = status
    }
}

/// A source the agent looked at (web `ThoughtSource`): a link when the URL is safe, else a plain chip.
public struct HzThoughtSource: Sendable, Equatable {
    public var title: String
    public var url: String?
    /// Shown before the title (web `favicon`); default the globe.
    public var icon: HzIcon

    public init(_ title: String, url: String? = nil, icon: HzIcon = .globe) {
        self.title = title
        self.url = url
        self.icon = icon
    }
}

/// The body a thought trace shows (web `variant`): a status list, streamed prose, source chips, or a code box.
public enum HzThoughtTraceVariant: String, Sendable, CaseIterable { case steps, reasoning, search, coding }

/// A thought trace's content as data (web `ThoughtTraceProps` without callbacks), for `HzChatMessageData.thinking`.
public struct HzThoughtTraceData: Sendable, Equatable {
    public var variant: HzThoughtTraceVariant
    public var steps: [HzThoughtStep]
    public var reasoning: String
    public var sources: [HzThoughtSource]
    public var code: String
    public var elapsedMs: Int?
    public var defaultCollapsed: Bool

    public init(variant: HzThoughtTraceVariant = .steps, steps: [HzThoughtStep] = [], reasoning: String = "",
                sources: [HzThoughtSource] = [], code: String = "", elapsedMs: Int? = nil,
                defaultCollapsed: Bool = false) {
        self.variant = variant
        self.steps = steps
        self.reasoning = reasoning
        self.sources = sources
        self.code = code
        self.elapsedMs = elapsedMs
        self.defaultCollapsed = defaultCollapsed
    }
}

/// The trace's header and visibility rules (web `ThoughtTrace`), apart from the view.
public enum HzThoughtTraceLogic {
    /// Settled ("Thought for …"): every step done for `steps`; for the other variants, an elapsed time was given.
    public static func isSettled(_ data: HzThoughtTraceData) -> Bool {
        data.variant == .steps ? data.steps.allSatisfy { $0.status == .done } : data.elapsedMs != nil
    }

    /// `8s`, `1m 5s` (at least one second; web `formatElapsed`).
    public static func formatElapsed(_ ms: Int) -> String {
        let s = max(1, Int((Double(ms) / 1000).rounded()))
        return s < 60 ? "\(s)s" : "\(s / 60)m \(s % 60)s"
    }

    /// The header: "Thinking…" while busy, then "Thought for 8s" (or "Thought" without a time).
    public static func label(_ data: HzThoughtTraceData) -> String {
        guard isSettled(data) else { return "Thinking…" }
        return data.elapsedMs.map { "Thought for \(formatElapsed($0))" } ?? "Thought"
    }

    /// The body shows while expanded; reasoning stays visible collapsed (clamped to 4 lines).
    public static func showsBody(_ variant: HzThoughtTraceVariant, collapsed: Bool) -> Bool {
        !collapsed || variant == .reasoning
    }
}

/// The agent's visible working (web `ThoughtTrace`): a 28 tall header button (sparkle, "Thinking…" shimmer or
/// "Thought for 8s", a chevron that turns when open) over one of four bodies: a status list on a hairline rail,
/// italic reasoning, source chips or a code box. Return / Space on the focused header collapse and expand it.
public struct HzThoughtTrace: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let data: HzThoughtTraceData
    let externalCollapsed: Binding<Bool>?
    let onCollapsedChange: ((Bool) -> Void)?

    @State private var ownCollapsed: Bool
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.hzStaticRendering) private var isStatic

    public init(_ data: HzThoughtTraceData, collapsed: Binding<Bool>? = nil,
                onCollapsedChange: ((Bool) -> Void)? = nil) {
        self.data = data
        self.externalCollapsed = collapsed
        self.onCollapsedChange = onCollapsedChange
        _ownCollapsed = State(initialValue: data.defaultCollapsed)
    }

    public init(variant: HzThoughtTraceVariant = .steps, steps: [HzThoughtStep] = [], reasoning: String = "",
                sources: [HzThoughtSource] = [], code: String = "", elapsedMs: Int? = nil,
                collapsed: Binding<Bool>? = nil, defaultCollapsed: Bool = false,
                onCollapsedChange: ((Bool) -> Void)? = nil) {
        self.init(HzThoughtTraceData(variant: variant, steps: steps, reasoning: reasoning, sources: sources,
                                     code: code, elapsedMs: elapsedMs, defaultCollapsed: defaultCollapsed),
                  collapsed: collapsed, onCollapsedChange: onCollapsedChange)
    }

    private var isCollapsed: Bool { externalCollapsed?.wrappedValue ?? ownCollapsed }
    private var settled: Bool { HzThoughtTraceLogic.isSettled(data) }

    private var text: HzDesktopTextStyle { HzDesktopTextStyle(hz.type.base) }

    private func toggle() {
        let next = !isCollapsed
        withAnimation(reduceMotion ? nil : .easeOut(duration: T.Motion.d2)) {
            if let externalCollapsed { externalCollapsed.wrappedValue = next } else { ownCollapsed = next }
        }
        onCollapsedChange?(next)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
            header
            if HzThoughtTraceLogic.showsBody(data.variant, collapsed: isCollapsed) {
                Group {
                    switch data.variant {
                    case .steps: steps
                    case .reasoning: reasoning
                    case .search: search
                    case .coding: coding
                    }
                }
                .padding(.leading, data.variant == .steps ? 0 : hz(T.Space.s6))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzAuditTag("thought")
        .accessibilityElement(children: .contain)
    }

    // MARK: Header

    private var header: some View {
        HzPressable(action: toggle) { interaction in
            HStack(spacing: hz(T.Space.s6)) {
                sparkle.hzAuditTag("thought.header.icon")
                Group {
                    if settled {
                        Text(HzThoughtTraceLogic.label(data)).foregroundStyle(theme.colors.fgMuted)
                    } else {
                        Text(HzThoughtTraceLogic.label(data)).hzAIShimmer()
                    }
                }
                .hzFont(text.weighted(T.Typography.Weight.medium))
                .fixedSize()
                .hzAuditTag("thought.header.label")
                HzIconView(.chevronDown, size: 16)
                    .foregroundStyle(theme.colors.fgSubtle)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 180))
            }
            .padding(.trailing, hz(T.Space.s6))
            .frame(height: hz(28))
            .contentShape(Rectangle())
            .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.control))
            .hzAuditTag("thought.header")
        }
        .fixedSize()
        .accessibilityLabel(HzThoughtTraceLogic.label(data))
        .accessibilityValue(isCollapsed ? "Collapsed" : "Expanded")
    }

    @ViewBuilder private var sparkle: some View {
        let icon = HzIconView(.sparkle, size: 16).foregroundStyle(theme.colors.ai2)
        if settled || reduceMotion || isStatic {
            icon
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3) / 3
                icon.rotationEffect(.degrees(t * 360)) // web: hz-animate-spin, 3s
            }
        }
    }

    // MARK: Bodies

    /// web: `ml-1.5 border-l border-hz-line-strong pl-4`, steps 10 apart; a 16 icon slot 8 before the label.
    private var steps: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s10)) {
            ForEach(data.steps) { step in
                HStack(alignment: .top, spacing: hz(T.Space.s8)) {
                    stepIcon(step.status).frame(width: hz(16), height: hz(16)).hzAuditTag("thought.step.icon")
                    VStack(alignment: .leading, spacing: 0) {
                        stepLabel(step)
                        if let detail = step.detail {
                            HzInlineText(spans: [.text(detail)], style: HzDesktopTextStyle(hz.type.sm),
                                         color: \.fgMuted)
                        }
                    }
                    .hzAuditTag("thought.step.label")
                }
                .hzAuditTag("thought.step")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(step.status.spoken): \(step.label)" + (step.detail.map { ", \($0)" } ?? ""))
            }
        }
        .padding(.leading, hz(T.Space.s16) + 1) // web: pl-4 inside the 1px border
        .overlay(alignment: .leading) { theme.colors.lineStrong.frame(width: 1) }
        .padding(.leading, hz(T.Space.s6))
        .hzAuditTag("thought.steps")
    }

    @ViewBuilder private func stepLabel(_ step: HzThoughtStep) -> some View {
        switch step.status {
        case .active: HzInlineText(spans: [.text(step.label)], style: text, color: nil).hzAIShimmer()
        case .done: HzInlineText(spans: [.text(step.label)], style: text, color: \.fg)
        case .pending: HzInlineText(spans: [.text(step.label)], style: text, color: \.fgMuted)
        }
    }

    @ViewBuilder private func stepIcon(_ status: HzThoughtStepStatus) -> some View {
        switch status {
        case .active: HzSpinner(size: 14, tone: .ai)
        case .done: HzIconView(.check, size: 16).foregroundStyle(theme.colors.success)
        case .pending: Circle().fill(theme.colors.fgSubtle).frame(width: hz(6), height: hz(6))
        }
    }

    /// web: md italic muted prose, clamped to 4 lines while collapsed, with the caret while it streams.
    private var reasoning: some View {
        let style = HzDesktopTextStyle(hz.type.md)
        return HzInlineText(spans: [.emphasis([.text(data.reasoning)])], style: style, color: \.fgMuted,
                            caret: settled ? nil : data.reasoning.isEmpty, fadeTail: !settled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(maxHeight: isCollapsed ? 4 * style.lineHeight : nil, alignment: .top)
            .clipped()
    }

    /// web: "N sources" (sm muted) over 24 tall pill chips (hover-2, 10 sideways, globe 14), 6 apart.
    private var search: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
            Text("\(data.sources.count) \(data.sources.count == 1 ? "source" : "sources")")
                .hzFont(HzDesktopTextStyle(hz.type.sm))
                .foregroundStyle(theme.colors.fgMuted)
            HzChipFlow(spacing: hz(T.Space.s6)) {
                ForEach(Array(data.sources.enumerated()), id: \.offset) { _, source in
                    HzSourceChip(url: source.url, horizontalPadding: hz(T.Space.s10)) {
                        HzIconView(source.icon, size: 14).foregroundStyle(theme.colors.fgSubtle)
                        Text(source.title).hzFont(HzDesktopTextStyle(hz.type.sm)).lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
            }
        }
    }

    /// web: a code box on the inset well (card radius, 12 × 8), kotlin colours, the caret while it types.
    private var coding: some View {
        let style = HzDesktopTextStyle(family: .mono, size: hz.type.sm.size, lineHeight: 20)
        let lines = HzSyntax.highlight(data.code, language: .kotlin)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                HStack(spacing: 0) {
                    line.tokens.reduce(Text(verbatim: "")) { text, token in
                        text + Text(verbatim: token.text).foregroundColor(token.kind.color(theme.colors))
                    }
                    .hzFont(style)
                    .fixedSize()
                    if !settled && index == lines.count - 1 { HzCaret(idle: data.code.isEmpty, lineStyle: style) }
                }
                .frame(height: style.lineHeight)
            }
        }
        .padding(.horizontal, hz(T.Space.s12))
        .padding(.vertical, hz(T.Space.s8))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.colors.inset, in: RoundedRectangle(cornerRadius: hz.radius.card))
    }
}

/// A source pill (web `SourceChip`): a link (pointer, hover tint, focus ring, opens in the browser) when the URL is
/// safe, a plain chip otherwise. 24 tall, at most 224 wide, hover-2 fill, sm text, 6 between its parts.
struct HzSourceChip<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let url: String?
    let horizontalPadding: CGFloat
    let content: Content
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.openURL) private var openURL

    init(url: String?, horizontalPadding: CGFloat, @ViewBuilder content: () -> Content) {
        self.url = url
        self.horizontalPadding = horizontalPadding
        self.content = content()
    }

    private func chip(hovered: Bool) -> some View {
        HStack(spacing: hz(T.Space.s6)) { content }
            .foregroundStyle(theme.colors.fg)
            .padding(.horizontal, horizontalPadding)
            .frame(height: hz(24))
            .frame(maxWidth: hz(224))
            .fixedSize()
            .background(Capsule().fill(hovered ? theme.colors.hover : theme.colors.hover2))
    }

    var body: some View {
        if let url, HzMarkdownParser.isSafeURL(url), let target = URL(string: url) {
            HzPressable(cursor: .pointer, action: { openURL(target) }) { interaction in
                chip(hovered: interaction.isHovered)
                    .hzFocusRing(interaction.isFocused, in: Capsule())
            }
            .accessibilityAddTraits(.isLink)
        } else {
            chip(hovered: false)
        }
    }
}

/// Chips left to right, wrapping, `spacing` apart across and `lineSpacing` (default `spacing`) down (web
/// `flex flex-wrap gap-*`).
struct HzChipFlow: Layout {
    let spacing: CGFloat
    var lineSpacing: CGFloat?

    private func rows(_ subviews: Subviews, width: CGFloat) -> [[(Int, CGRect)]] {
        var rows: [[(Int, CGRect)]] = [[]]
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            // A flex item is its max-content width, at most the container's (a long text item wraps).
            let size = subview.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if x > 0 && x + size.width > width + 0.01 {
                y += rowHeight + (lineSpacing ?? spacing)
                x = 0
                rowHeight = 0
                rows.append([])
            }
            rows[rows.count - 1].append((index, CGRect(origin: CGPoint(x: x, y: y), size: size)))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = rows(subviews, width: proposal.width ?? .infinity).flatMap { $0.map(\.1) }
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in rows(subviews, width: bounds.width) {
            for (index, frame) in row {
                subviews[index].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                                      proposal: ProposedViewSize(frame.size))
            }
        }
    }
}
#endif
