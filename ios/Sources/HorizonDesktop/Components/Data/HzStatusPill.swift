#if os(macOS)
import HorizonCore
import SwiftUI

/// Web `StatusPill` `status`.
public enum HzStatusPillStatus: String, Sendable, CaseIterable {
    case ok, syncing, warning, error, ai, idle

    /// The status glyph.
    public var icon: HzIcon {
        switch self {
        case .ok: return .success
        case .syncing: return .synced
        case .warning: return .warning
        case .error: return .error
        case .ai: return .sparkles
        case .idle: return .circle
        }
    }

    /// The glyph's colour: ok `success`, syncing and warning `warning`, error `danger`, ai `ai-2`, idle `fg-subtle`.
    public func color(_ c: HzDesktopColors) -> Color {
        switch self {
        case .ok: return c.success
        case .syncing, .warning: return c.warning
        case .error: return c.danger
        case .ai: return c.ai2
        case .idle: return c.fgSubtle
        }
    }

    /// The pill's text: "label · detail" (either may be missing), upper-cased.
    public static func text(label: String?, detail: String?) -> String {
        ((label ?? "") + (detail.map { " · \($0)" } ?? "")).uppercased()
    }
}

/// Keycap status readout (web `data/StatusPill.tsx`): a 34 tall `hz-key` capsule (12 / 16 padding, 10 gap) holding
/// the status glyph (16, stroke 1.8; syncing turns every 2.4s, at rest under reduced motion and in still renders)
/// and "LABEL · DETAIL" in `hz-caps` at 12.5 on 16 with 0.14em tracking, muted (`ai`: the AI shimmer).
public struct HzStatusPill: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let status: HzStatusPillStatus
    let label: String?
    let detail: String?
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ status: HzStatusPillStatus, label: String? = nil, detail: String? = nil) {
        self.status = status
        self.label = label
        self.detail = detail
    }

    static let textStyle = HzDesktopTextStyle(family: .mono, size: 12.5, lineHeight: 16,
                                              weight: T.Typography.Weight.caps, tracking: 0.14)

    public var body: some View {
        let text = HzStatusPillStatus.text(label: label, detail: detail)
        HStack(spacing: hz(T.Space.s10)) {
            glyph.hzAuditTag("statuspill.icon")
            Group {
                if status == .ai {
                    Text(verbatim: text).hzFont(Self.textStyle).hzAIShimmer()
                } else {
                    Text(verbatim: text).hzFont(Self.textStyle).foregroundStyle(theme.colors.fgMuted)
                }
            }
            .lineLimit(1)
            // Chrome's fractional advance: a Text rounds its width up, and a row of pills drifts apart.
            .hzExactWidth(Self.textStyle.width(of: text))
            .hzAuditTag("statuspill.label")
        }
        .padding(.leading, hz(T.Space.s12))
        .padding(.trailing, hz(T.Space.s16))
        .frame(height: hz(34))
        .hzKeycap(in: Capsule())
        .fixedSize()
        .hzAuditTag("statuspill", radius: 17)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }

    @ViewBuilder private var glyph: some View {
        let icon = HzIconView(status.icon, size: 16, strokeWidth: 1.8).foregroundStyle(status.color(theme.colors))
        if status == .syncing && !isStatic && !reduceMotion {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
                icon.rotationEffect(.degrees(t * 360))
            }
        } else {
            icon
        }
    }
}
#endif
