#if os(macOS)
import HorizonCore
import SwiftUI

/// Which way a change went (web `DeltaPill`): up, down, or flat (zero).
public enum HzDeltaDirection: String, Sendable, CaseIterable {
    case up, down, flat

    public init(_ delta: Double) {
        self = delta > 0 ? .up : delta < 0 ? .down : .flat
    }

    /// The tone a change shows when none is given: up success, down danger, flat neutral.
    public var tone: HzTone {
        switch self {
        case .up: return .success
        case .down: return .danger
        case .flat: return .neutral
        }
    }

    /// The arrow before the percentage; a flat change has none.
    public var icon: HzIcon? {
        switch self {
        case .up: return .arrowUp
        case .down: return .arrowDown
        case .flat: return nil
        }
    }

    /// The magnitude as the web prints it (`Math.abs(delta).toFixed(1)%`): the sign is the arrow.
    public static func percent(_ delta: Double) -> String {
        // JS `toFixed` rounds halves up (4.25 → "4.3"); printf rounds them to even.
        String(format: "%.1f%%", (abs(delta) * 10).rounded(.toNearestOrAwayFromZero) / 10)
    }
}

extension HzDesktopTextStyle {
    /// The style's face with tabular figures (`hz-tabular`: `font-variant-numeric: tabular-nums`). Apply before
    /// `hzFont(_:)`, which keeps an inner font.
    var tabularFont: Font {
        HzDesktopFonts.register()
        return HzFontRegistry.font(postScriptName: postScriptName, size: size, features: ["tnum"])
    }
}

/// A metric value with its change (web `DeltaPill`): a 20 tall pill on the hover tint, 8 sideways; the optional value
/// mono xs in the foreground, 6 before the change: an arrow (12) and the percentage, xs medium tabular, 2 apart, in
/// `tone` or the sign's tone (up success, down danger, zero neutral with no arrow). The AI tone colours the arrow
/// with the AI hue and keeps the text ink.
public struct HzDeltaPill: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let value: String?
    let delta: Double
    let tone: HzTone?
    @Environment(\.hzDesktopTheme) private var theme

    public init(value: String? = nil, delta: Double = 0, tone: HzTone? = nil) {
        self.value = value
        self.delta = delta
        self.tone = tone
    }

    public var body: some View {
        let direction = HzDeltaDirection(delta)
        let shown = tone ?? direction.tone
        let style = HzDesktopTextStyle(hz.type.xs, weight: T.Typography.Weight.medium)
        HStack(spacing: hz(T.Space.s6)) {
            if let value, !value.isEmpty {
                Text(value)
                    .font(HzDesktopTextStyle(hz.type.xs, family: .mono).tabularFont)
                    .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                    .foregroundStyle(theme.colors.fg)
            }
            HStack(spacing: hz(T.Space.s2)) {
                if let icon = direction.icon {
                    HzIconView(icon, size: 12)
                        .foregroundStyle(tone == .ai ? HzTone.ai.glyph(theme.colors) : shown.foreground(theme.colors))
                }
                Text(HzDeltaDirection.percent(delta)).font(style.tabularFont).hzFont(style)
            }
            .foregroundStyle(shown.foreground(theme.colors))
            .hzAuditTag("delta.change")
        }
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, hz(T.Space.s8))
        .frame(height: hz(20)) // web: h-5
        .background(Capsule().fill(theme.colors.hover))
        .hzAuditTag("delta", radius: 10)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([value, direction == .flat ? nil : direction.rawValue, HzDeltaDirection.percent(delta)]
            .compactMap { $0 }.joined(separator: " "))
    }
}
#endif
