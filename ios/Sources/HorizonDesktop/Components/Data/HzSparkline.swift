#if os(macOS)
import HorizonCore
import SwiftUI

/// The geometry of a sparkline (web `Sparkline`): points inset 3 from every edge, spread evenly along x, the series'
/// minimum at the bottom and its maximum at the top (a flat series sits on the bottom line).
public enum HzSparklineMath {
    /// web: PAD.
    public static let pad: CGFloat = 3
    /// web: FLUID_W, the drawing width behind a fluid sparkline (stretched to the real width).
    public static let fluidWidth: CGFloat = 160

    /// The points of `data` in a `width` x `height` box.
    public static func points(_ data: [Double], width: CGFloat, height: CGFloat) -> [CGPoint] {
        guard let lo = data.min(), let hi = data.max() else { return [] }
        let span = hi - lo == 0 ? 1 : hi - lo
        let step = data.count > 1 ? (width - pad * 2) / CGFloat(data.count - 1) : 0
        return data.enumerated().map { i, v in
            CGPoint(x: pad + CGFloat(i) * step, y: pad + CGFloat(1 - (v - lo) / span) * (height - pad * 2))
        }
    }

    /// The points of a fluid (`"100%"`) sparkline drawn `width` wide: laid out in the 160 wide drawing box and
    /// stretched horizontally (the web's `preserveAspectRatio="none"`), so the side insets scale too.
    public static func fluidPoints(_ data: [Double], width: CGFloat, height: CGFloat) -> [CGPoint] {
        let k = width / fluidWidth
        return points(data, width: fluidWidth, height: height).map { CGPoint(x: $0.x * k, y: $0.y) }
    }

    /// The line through `points`.
    public static func line(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        points.dropFirst().forEach { path.addLine(to: $0) }
        return path
    }

    /// The area under the line, closed along the bottom edge (`height`).
    public static func area(_ points: [CGPoint], height: CGFloat) -> Path {
        var path = line(points)
        guard let first = points.first, let last = points.last, points.count > 1 else { return Path() }
        path.addLine(to: CGPoint(x: last.x, y: height))
        path.addLine(to: CGPoint(x: first.x, y: height))
        path.closeSubpath()
        return path
    }
}

/// How wide a sparkline is (web `width`): a fixed number of points, or the parent's width (`"100%"`: the line
/// stretches, its stroke stays 1.5).
public enum HzSparklineWidth: Sendable, Equatable {
    case fixed(CGFloat)
    case fill
}

/// Minimal trend line (web `Sparkline`): a 1.5 round-capped stroke in the tone's glyph colour (AI: the AI hues left
/// to right), an optional area fill fading from 28 % to transparent, and a 5 wide dot on the last point.
/// Fixed-width lines draw in over 600ms when they appear (`animate`), unless motion is reduced or the render is a
/// still (the references rest).
public struct HzSparkline: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let data: [Double]
    let width: HzSparklineWidth
    let height: CGFloat
    let tone: HzTone
    let area: Bool
    let animate: Bool
    let label: String?
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.hzStaticRendering) private var isStatic
    @State private var drawn: CGFloat = 0

    /// `label` is the accessible name (web `aria-label`, default "Trend"); nil marks it decorative (`aria-hidden`).
    public init(_ data: [Double], width: HzSparklineWidth = .fixed(120), height: CGFloat = 32, tone: HzTone = .accent,
                area: Bool = true, animate: Bool = true, label: String? = "Trend") {
        self.data = data
        self.width = width
        self.height = height
        self.tone = tone
        self.area = area
        self.animate = animate
        self.label = label
    }

    /// web: the draw-in runs on fixed-width lines only (dashes are measured in screen space under a stretched box).
    private var draws: Bool { animate && !reduceMotion && !isStatic && width != .fill }

    public var body: some View {
        Group {
            switch width {
            case .fixed(let w): chart(width: w).frame(width: w, height: height)
            case .fill: GeometryReader { chart(width: $0.size.width) }.frame(height: height)
            }
        }
        .onAppear {
            guard draws else { return }
            drawn = 0
            withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.6)) { drawn = 1 }
        }
        .accessibilityElement()
        .accessibilityHidden(label == nil)
        .accessibilityLabel(label ?? "")
        .accessibilityAddTraits(.isImage)
    }

    private func chart(width w: CGFloat) -> some View {
        let pts = width == .fill ? HzSparklineMath.fluidPoints(data, width: w, height: height)
            : HzSparklineMath.points(data, width: w, height: height)
        let c = theme.colors
        let color = tone.glyph(c)
        let top = pts.map(\.y).min() ?? 0
        let line = HzSparklineMath.line(pts).trim(from: 0, to: draws ? drawn : 1)
        return ZStack(alignment: .topLeading) {
            if area && pts.count > 1 {
                let hue = tone == .ai ? c.ai2 : color
                // The gradient spans the area's own bounding box (SVG objectBoundingBox): the highest point down.
                LinearGradient(colors: [hue.opacity(0.28), hue.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(width: w, height: max(0, height - top))
                    .offset(y: top)
                    .frame(width: w, height: height, alignment: .topLeading)
                    .mask { HzSparklineMath.area(pts, height: height).fill(.black) }
            }
            if let last = pts.last {
                let stroke = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                if tone == .ai {
                    line.stroke(LinearGradient(
                        stops: [.init(color: c.ai1, location: 0), .init(color: c.ai2, location: 0.55),
                                .init(color: c.ai3, location: 1)],
                        startPoint: .leading, endPoint: .trailing), style: stroke)
                } else {
                    line.stroke(color, style: stroke)
                }
                Circle().fill(tone == .ai ? c.ai3 : color)
                    .frame(width: hz(5), height: hz(5))
                    .position(last)
            }
        }
        .frame(width: w, height: height, alignment: .topLeading)
    }
}
#endif
