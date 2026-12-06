#if os(macOS)
import HorizonCore
import SwiftUI

/// Badge fills (web `variant`): a solid tone fill, the soft tint (default) or a tone outline.
public enum HzBadgeVariant: String, Sendable, CaseIterable { case solid, soft, outline }

/// Badge heights (web `size`): `sm` 16 (8 side padding, 10pt icons), `md` 22 (10 side padding, 12pt icons).
public enum HzBadgeSize: String, Sendable, CaseIterable {
    case sm, md

    var height: CGFloat { self == .sm ? 16 : 22 }
    var padding: CGFloat { self == .sm ? T.Space.s8 : T.Space.s10 }
    var icon: CGFloat { self == .sm ? 10 : 12 }
}

/// Small status label (web `Badge`): a pill of xs medium text, an optional leading icon 4 before it. Soft is the
/// tone's tint with its text colour; solid is the tone's fill with the on-fill text; outline is a 1pt tone ring with
/// the tone's text. The `ai` tone keeps body text and shows its hue on the icon only.
public struct HzBadge: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let text: String
    let tone: HzTone
    let variant: HzBadgeVariant
    let size: HzBadgeSize
    let icon: HzIcon?
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ text: String, tone: HzTone = .accent, variant: HzBadgeVariant = .soft, size: HzBadgeSize = .md,
                icon: HzIcon? = nil) {
        self.text = text
        self.tone = tone
        self.variant = variant
        self.size = size
        self.icon = icon
    }

    private var foreground: Color {
        let c = theme.colors
        switch variant {
        case .solid: return tone == .neutral ? c.onInk : c.onFill
        case .soft, .outline: return tone.foreground(c)
        }
    }

    private var outline: Color {
        let c = theme.colors
        return tone == .neutral ? c.lineStrong : tone.fill(c)
    }

    public var body: some View {
        HStack(spacing: hz(T.Space.s4)) {
            if let icon {
                HzIconView(icon, size: size.icon)
                    .foregroundStyle(tone == .ai && variant != .solid ? tone.glyph(theme.colors) : foreground)
                    .hzAuditTag("badge.icon")
            }
            Text(text)
                .hzFont(HzDesktopTextStyle(hz.type.xs, weight: T.Typography.Weight.medium))
                .lineLimit(1)
                .fixedSize()
                .hzAuditTag("badge.label")
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, hz(size.padding))
        .frame(height: hz(size.height))
        .background {
            switch variant {
            case .solid:
                if tone == .ai {
                    Color.clear.hzBoxShadow([], fill: .gradient(theme.aiGradient), in: Capsule())
                } else {
                    Capsule().fill(tone.fill(theme.colors))
                }
            case .soft: Capsule().fill(tone.tint(theme.colors))
            case .outline: Capsule().inset(by: 0.5).stroke(outline)
            }
        }
        .fixedSize()
        .hzAuditTag("badge", radius: hz(size.height) / 2)
        .accessibilityElement(children: .combine)
    }
}
#endif
