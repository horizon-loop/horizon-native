#if os(macOS)
import HorizonCore
import SwiftUI

/// Web `PlanItem` `status`.
public enum HzPlanStatus: String, Sendable, CaseIterable {
    case pending, active, done, skipped, failed

    /// What a screen reader hears before the label (web `STATUS_TEXT`).
    public var text: String {
        switch self {
        case .pending: return "Pending"
        case .active: return "In progress"
        case .done: return "Done"
        case .skipped: return "Skipped"
        case .failed: return "Failed"
        }
    }

    /// Done and skipped steps count as resolved.
    public var isResolved: Bool { self == .done || self == .skipped }
}

/// One step of an `HzPlanChecklist` (web `PlanItem`); `children` are sub-steps (list variant only).
public struct HzPlanItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let label: String
    public let status: HzPlanStatus
    public let detail: String?
    public let children: [HzPlanItem]

    public init(_ id: String, _ label: String, status: HzPlanStatus = .pending, detail: String? = nil,
                children: [HzPlanItem] = []) {
        self.id = id
        self.label = label
        self.status = status
        self.detail = detail
        self.children = children
    }
}

/// Web `PlanChecklist` `variant`.
public enum HzPlanVariant: String, Sendable, CaseIterable { case list, capsules }

/// The pure rules of `HzPlanChecklist`.
public enum HzPlanChecklistLogic {
    /// The resolved (done or skipped) top-level steps.
    public static func resolved(_ items: [HzPlanItem]) -> Int { items.filter(\.status.isResolved).count }

    /// Whether a top-level step is running (the progress bar turns AI).
    public static func isLive(_ items: [HzPlanItem]) -> Bool { items.contains { $0.status == .active } }

    /// "2 of 5".
    public static func count(_ items: [HzPlanItem]) -> String { "\(resolved(items)) of \(items.count)" }

    /// What a step reads as: "In progress: Update the call sites".
    public static func spoken(_ item: HzPlanItem) -> String { "\(item.status.text): \(item.label)" }
}

/// A plan as a checklist (web `ai/PlanChecklist.tsx`), 10 between header and steps. The header: a `listChecks` (16,
/// muted) and the title (`base` medium), 6 apart, with "N of M" (`sm` muted, tabular) on the heading's baseline (the
/// icon's bottom edge, as CSS synthesises it), over an xs `HzProgressBar` of the done and skipped steps 6 below (AI
/// while a step is active, else ink). `.list`: rows 4 above and below, a 20 status mark 1 down and 10 before the
/// label (`base`; pending muted, active shimmering, skipped subtle and struck through) over its detail (`sm` muted);
/// sub-steps hang 4 in from a 1px `line-strong` rail 10 in, 12 after it. `.capsules`: 28 tall pills (at most 256
/// wide, 8 / 12 padding, 6 gap, `sm`) tinted by status, wrapping 6 apart. With `onToggle` every step is a button
/// reporting its id (rows tint `hover-2` under the pointer, capsules darken 5 %); the host decides what a toggle
/// means.
public struct HzPlanChecklist: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let items: [HzPlanItem]
    let title: String?
    let variant: HzPlanVariant
    let onToggle: ((String) -> Void)?
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ items: [HzPlanItem], title: String? = nil, variant: HzPlanVariant = .list,
                onToggle: ((String) -> Void)? = nil) {
        self.items = items
        self.title = title
        self.variant = variant
        self.onToggle = onToggle
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s10)) {
            header
            switch variant {
            case .list:
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(items) { HzPlanRow(item: $0, depth: 0, onToggle: onToggle) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(title ?? "")
            case .capsules:
                HzChipFlow(spacing: hz(T.Space.s6)) {
                    ForEach(items) { HzPlanCapsule(item: $0, onToggle: onToggle) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(title ?? "")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzAuditTag("plan")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
            HStack(alignment: .firstTextBaseline, spacing: hz(T.Space.s12)) {
                HStack(spacing: hz(T.Space.s6)) {
                    HzIconView(.listChecks, size: 16).foregroundStyle(theme.colors.fgMuted)
                    if let title {
                        Text(verbatim: title)
                            .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                            .foregroundStyle(theme.colors.fg)
                            .lineLimit(1)
                    }
                }
                // CSS `items-baseline`: the heading's first item is the icon, which has no baseline, so the row
                // uses its bottom edge (the icon is centred in the heading's line).
                .alignmentGuide(.firstTextBaseline) { ($0.height + 16) / 2 }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                HzTabularText(HzPlanChecklistLogic.count(items), HzDesktopTextStyle(hz.type.sm))
                    .foregroundStyle(theme.colors.fgMuted)
            }
            HzProgressBar(value: Double(HzPlanChecklistLogic.resolved(items)), total: Double(max(1, items.count)),
                          tone: HzPlanChecklistLogic.isLive(items) ? .ai : .neutral, size: .xs,
                          label: "\(title ?? "") progress".trimmingCharacters(in: .whitespaces))
        }
    }
}

/// A step's label: pending muted, active the AI shimmer, skipped subtle and struck through, else ink.
private struct HzPlanLabel: View {
    let item: HzPlanItem
    let style: HzDesktopTextStyle
    let color: Color
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        switch item.status {
        case .active:
            Text(verbatim: item.label).hzFont(style).hzAIShimmer()
        case .skipped:
            Text(verbatim: item.label).strikethrough(color: theme.colors.fgSubtle).hzFont(style)
                .foregroundStyle(theme.colors.fgSubtle)
        default:
            Text(verbatim: item.label).hzFont(style).foregroundStyle(color)
        }
    }
}

/// One list row and its sub-steps (on a `line-strong` rail).
private struct HzPlanRow: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let item: HzPlanItem
    let depth: Int
    let onToggle: ((String) -> Void)?
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let onToggle {
                HzPressable(action: { onToggle(item.id) }) { interaction in
                    row
                        .background(RoundedRectangle(cornerRadius: hz.radius.key)
                            .fill(interaction.isHovered ? theme.colors.hover2 : .clear))
                        .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.key))
                }
                .accessibilityLabel(HzPlanChecklistLogic.spoken(item))
            } else {
                row
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(HzPlanChecklistLogic.spoken(item))
            }
            if !item.children.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(item.children) { HzPlanRow(item: $0, depth: depth + 1, onToggle: onToggle) }
                }
                .padding(.leading, hz(13)) // web: border-l (1) + pl-3
                .overlay(alignment: .leading) { theme.colors.lineStrong.frame(width: 1) }
                .padding(.leading, hz(T.Space.s10)) // web: ml-2.5
            }
        }
    }

    private var row: some View {
        HStack(alignment: .top, spacing: hz(T.Space.s10)) {
            HzPlanMark(status: item.status, small: false)
                .padding(.top, 1) // web: mt-px
            VStack(alignment: .leading, spacing: 0) {
                HzPlanLabel(item: item, style: HzDesktopTextStyle(hz.type.base),
                            color: item.status == .pending ? theme.colors.fgMuted : theme.colors.fg)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = item.detail {
                    Text(verbatim: detail).hzFont(HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(theme.colors.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, hz(T.Space.s4))
        .padding(.leading, depth > 0 ? hz(T.Space.s4) : 0)
        .contentShape(Rectangle())
        .hzAuditTag("plan.step")
    }
}

/// One capsule: 28 tall, at most 256 wide, the 16 mark and the `sm` label, tinted by status.
private struct HzPlanCapsule: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let item: HzPlanItem
    let onToggle: ((String) -> Void)?
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        if let onToggle {
            HzPressable(action: { onToggle(item.id) }) { interaction in
                pill
                    .brightness(interaction.isHovered ? -0.05 : 0)
                    .hzFocusRing(interaction.isFocused, in: Capsule())
            }
            .accessibilityLabel(HzPlanChecklistLogic.spoken(item))
        } else {
            pill
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(HzPlanChecklistLogic.spoken(item))
        }
    }

    private var colors: (fill: Color, fg: Color) {
        let c = theme.colors
        switch item.status {
        case .active: return (HzTone.ai.tint(c), c.fg)
        case .done: return (HzTone.success.tint(c), HzTone.success.foreground(c))
        case .failed: return (HzTone.danger.tint(c), HzTone.danger.foreground(c))
        case .skipped: return (c.hover2, c.fgSubtle)
        case .pending: return (c.hover2, c.fgMuted)
        }
    }

    private var pill: some View {
        HStack(spacing: hz(T.Space.s6)) {
            HzPlanMark(status: item.status, small: true).hzAuditTag("plan.capsule.mark")
            HzPlanLabel(item: item, style: HzDesktopTextStyle(hz.type.sm), color: colors.fg)
                .hzAuditTag("plan.capsule.label")
                .lineLimit(1).truncationMode(.tail)
        }
        .padding(.leading, hz(T.Space.s8))
        .padding(.trailing, hz(T.Space.s12))
        .frame(height: hz(28))
        .frame(maxWidth: hz(256), alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
        .background(Capsule().fill(colors.fill))
        .hzAuditTag("plan.capsule", radius: 14)
    }
}

/// The round status mark of a plan step (web `Mark`), 20 (16 when `small`): done a `success` disc with a 12 (10)
/// `on-fill` check, active a 16 (14) AI spinner, failed the `error` glyph in `danger-fg`, skipped a `line-strong`
/// ring around a `minus`, pending an empty ring.
struct HzPlanMark: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let status: HzPlanStatus
    let small: Bool
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let box: CGFloat = small ? 16 : 20
        let glyph: CGFloat = small ? 10 : 12
        Group {
            switch status {
            case .done:
                HzPlanCheck()
                    .stroke(theme.colors.onFill,
                            style: StrokeStyle(lineWidth: 3.5 * hz(glyph) / 24, lineCap: .round, lineJoin: .round))
                    .frame(width: hz(glyph), height: hz(glyph))
                    .frame(width: hz(box), height: hz(box))
                    .background(Circle().fill(theme.colors.success))
            case .active:
                HzSpinner(size: small ? 14 : 16, tone: .ai)
            case .failed:
                HzIconView(.error, size: box).foregroundStyle(HzTone.danger.foreground(theme.colors))
            case .skipped:
                HzIconView(.minus, size: glyph).foregroundStyle(theme.colors.fgSubtle)
                    .frame(width: hz(box), height: hz(box))
                    .overlay(Circle().strokeBorder(theme.colors.lineStrong, lineWidth: 1))
            case .pending:
                Circle().strokeBorder(theme.colors.lineStrong, lineWidth: 1)
            }
        }
        .frame(width: hz(box), height: hz(box))
        .accessibilityHidden(true)
    }
}

/// Web `DrawCheck`: the plan's own check, `M5 12.5 9.5 17 19 7.5` in a 24 box (its stroke draws in on the web; at
/// rest here).
private struct HzPlanCheck: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 5 * s, y: rect.minY + 12.5 * s))
        path.addLine(to: CGPoint(x: rect.minX + 9.5 * s, y: rect.minY + 17 * s))
        path.addLine(to: CGPoint(x: rect.minX + 19 * s, y: rect.minY + 7.5 * s))
        return path
    }
}
#endif
