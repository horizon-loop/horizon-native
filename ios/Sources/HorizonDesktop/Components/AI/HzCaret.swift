#if os(macOS)
import HorizonCore
import SwiftUI

/// The 2pt streaming caret (web `Caret`): an AI-hue bar 16 tall, 2 after the text, its bottom 2 below the baseline.
/// Solid while text arrives; `idle` (waiting for the first token) blinks, on for the first half of every 1.05s,
/// unless motion is reduced. Decorative (hidden from accessibility).
public struct HzCaret: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let idle: Bool
    let lineStyle: HzDesktopTextStyle?

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.hzStaticRendering) private var isStatic

    /// `lineStyle` is the text the caret follows (its baseline places the bar); default md body text.
    public init(idle: Bool = false, lineStyle: HzDesktopTextStyle? = nil) {
        self.idle = idle
        self.lineStyle = lineStyle
    }

    /// Whether the blinking caret shows at `time` seconds (web `hz-caret`: `steps(1)`, on 0–45 %, off 50–95 %).
    public static func isVisible(idle: Bool, at time: TimeInterval) -> Bool {
        guard idle else { return true }
        return time.truncatingRemainder(dividingBy: 1.05) / 1.05 < 0.5
    }

    public var body: some View {
        let lineStyle = self.lineStyle ?? HzDesktopTextStyle(hz.type.md)
        let baseline = HzCSSLineMetrics(lineStyle).cssBaseline
        Group {
            if idle && !reduceMotion && !isStatic {
                TimelineView(.periodic(from: .now, by: 0.525)) { context in
                    bar.opacity(Self.isVisible(idle: true, at: context.date.timeIntervalSinceReferenceDate) ? 1 : 0)
                }
            } else {
                bar
            }
        }
        .padding(.leading, hz(T.Space.s2)) // web: ml-0.5
        .padding(.top, baseline - hz(14)) // web: h-4 on the baseline, translate-y-0.5
        .frame(height: lineStyle.lineHeight, alignment: .top)
        .hzAuditTag("caret")
        .accessibilityHidden(true)
    }

    private var bar: some View { theme.colors.ai2.frame(width: hz(2), height: hz(16)) }
}
#endif
