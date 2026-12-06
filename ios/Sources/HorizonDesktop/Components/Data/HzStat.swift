#if os(macOS)
import HorizonCore
import SwiftUI

/// A headline metric (web `Stat`): a caps label (xs, subtle, optional 14pt icon 6 before it), the value 2xl semibold
/// tabular with an optional unit (sm muted) and, at the trailing end, the change as an `HzDeltaPill`, all on the
/// value's baseline; under it a fluid 32 tall sparkline. Parts are 8 apart. `tone` colours the sparkline and the
/// change; without one the sparkline follows the change's sign (up or flat success, down danger).
public struct HzStat: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let label: String?
    let value: String
    let delta: Double?
    let unit: String?
    let spark: [Double]
    let tone: HzTone?
    let icon: HzIcon?
    @Environment(\.hzDesktopTheme) private var theme

    /// `delta` nil hides the change pill; `spark` with fewer than two points hides the trend.
    public init(label: String? = nil, value: String = "—", delta: Double? = nil, unit: String? = nil,
                spark: [Double] = [], tone: HzTone? = nil, icon: HzIcon? = nil) {
        self.label = label
        self.value = value
        self.delta = delta
        self.unit = unit
        self.spark = spark
        self.tone = tone
        self.icon = icon
    }

    /// The sparkline's tone: `tone`, else the change's sign (web `sparkTone`).
    public static func sparkTone(tone: HzTone?, delta: Double?) -> HzTone {
        tone ?? ((delta ?? 0) >= 0 ? .success : .danger)
    }

    private var valueStyle: HzDesktopTextStyle { HzDesktopTextStyle(hz.type.xxl, weight: T.Typography.Weight.semibold) }
    private var unitStyle: HzDesktopTextStyle { HzDesktopTextStyle(hz.type.sm) }
    private var pillStyle: HzDesktopTextStyle { HzDesktopTextStyle(hz.type.xs, weight: T.Typography.Weight.medium) }

    /// How far below the value row's top a box whose text baseline sits `baseline` below its own top goes so that
    /// the baselines meet (CSS `items-baseline`).
    private func baselineOffset(_ baseline: CGFloat) -> CGFloat {
        HzCSSLineMetrics(valueStyle).cssBaseline - baseline
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
            HStack(spacing: hz(T.Space.s6)) {
                if let icon { HzIconView(icon, size: 14) }
                if let label { Text(label).lineLimit(1).hzFont(.caps(hz.type.xs)) }
            }
            .foregroundStyle(theme.colors.fgSubtle)
            .hzAuditTag("stat.label")
            HStack(alignment: .top, spacing: hz(T.Space.s8)) {
                Text(value).font(valueStyle.tabularFont).hzFont(valueStyle)
                    .foregroundStyle(theme.colors.fg)
                    .lineLimit(1)
                if let unit {
                    Text(unit).hzFont(unitStyle).foregroundStyle(theme.colors.fgMuted)
                        .padding(.top, baselineOffset(HzCSSLineMetrics(unitStyle).cssBaseline))
                }
                Spacer(minLength: 0)
                if let delta {
                    // A flex box's baseline is its first item's: with an arrow that is the 12pt glyph, whose
                    // baseline is its bottom edge (16 below the pill's top: centred in 20); without one the text,
                    // its 14 line box centred (3 down).
                    let first = HzDeltaDirection(delta) == .flat
                        ? 3 + HzCSSLineMetrics(pillStyle).cssBaseline : 16
                    HzDeltaPill(delta: delta, tone: tone)
                        .padding(.top, baselineOffset(first))
                }
            }
            .hzAuditTag("stat.value")
            if spark.count > 1 {
                HzSparkline(spark, width: .fill, tone: Self.sparkTone(tone: tone, delta: delta), label: nil)
                    .hzAuditTag("stat.spark")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
#endif
