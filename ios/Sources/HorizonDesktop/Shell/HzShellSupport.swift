#if os(macOS)
import CoreText
import HorizonCore
import SwiftUI

/// A scrolling region (web `overflow-auto`). Its content is at least as large as the viewport along the scrolling
/// axes and is offered the viewport's size there, so a flexible child fills it (`h-full`: a terminal, a chat) while
/// a taller one scrolls. Still renders (`hzStaticRendering`, where an NSScrollView cannot be drawn) show the content
/// clipped at the top-leading corner, as the scroller shows it at rest. No visible scroll bars (the web's are
/// overlay bars that show while scrolling).
struct HzScrollArea<Content: View>: View {
    let axes: Axis.Set
    let content: Content
    @Environment(\.hzStaticRendering) private var isStatic

    init(_ axes: Axis.Set = .vertical, @ViewBuilder content: () -> Content) {
        self.axes = axes
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            let fill = HzViewportFill(width: axes.contains(.horizontal) ? proxy.size.width : nil,
                                      height: axes.contains(.vertical) ? proxy.size.height : nil) { content }
            if isStatic {
                fill.frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading).clipped()
            } else {
                ScrollView(axes) { fill }.scrollIndicators(.automatic)
            }
        }
    }
}

/// Lays its child out at least `width` and `height` large (nil: the proposal) and is at least that large itself:
/// along those axes the child is offered the larger of its ideal size and the minimum, so a flexible child fills the
/// minimum and a larger one keeps its natural size (never squeezed into the viewport).
struct HzViewportFill: Layout {
    let width: CGFloat?
    let height: CGFloat?

    private func offer(_ proposal: ProposedViewSize, _ child: LayoutSubview) -> ProposedViewSize {
        let across = ProposedViewSize(width: width == nil ? proposal.width : nil,
                                      height: height == nil ? proposal.height : nil)
        let ideal = child.sizeThatFits(across)
        return ProposedViewSize(width: width.map { max($0, ideal.width) } ?? proposal.width,
                                height: height.map { max($0, ideal.height) } ?? proposal.height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let size = child.sizeThatFits(offer(proposal, child))
        return CGSize(width: max(size.width, width ?? 0), height: max(size.height, height ?? 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
}

extension HzDesktopTextStyle {
    /// The style's face slanted the way Chrome synthesises italic for a family without an italic face (Skia's fake
    /// italic: a horizontal skew of 1/4). Neither Inter nor JetBrains Mono ships italics here or on the web.
    public var obliqueFont: Font {
        HzDesktopFonts.register()
        var skew = CGAffineTransform(a: 1, b: 0, c: 0.25, d: 1, tx: 0, ty: 0)
        return Font(CTFontCreateWithName(postScriptName as CFString, size, &skew))
    }

    /// The advance of one character cell of a monospaced style (the CSS `ch` unit).
    var cellWidth: CGFloat { width(of: "0") }
}

/// One line of text at its exact advance (Chrome lays labels out at fractional widths; a plain `Text` rounds up and
/// rows of labels drift apart). `oblique` slants it the way Chrome synthesises italic.
struct HzLabel: View {
    let text: String
    let style: HzDesktopTextStyle
    let oblique: Bool

    init(_ text: String, _ style: HzDesktopTextStyle, oblique: Bool = false) {
        self.text = text
        self.style = style
        self.oblique = oblique
    }

    var body: some View {
        Group {
            if oblique {
                Text(verbatim: text).font(style.obliqueFont).hzFont(style)
            } else {
                Text(verbatim: text).hzFont(style)
            }
        }
        .lineLimit(1)
        .hzExactWidth(style.width(of: text))
    }
}

/// What an `HzAppFrame` slot tells the panel inside it (web `FramePanelContext`): the slot owns the floating-panel
/// chrome (radius, shadow, fill), so the panel renders flush, and `hide` collapses the slot.
struct HzFramePanel {
    let hide: () -> Void
}

private struct HzFramePanelKey: EnvironmentKey {
    static let defaultValue: HzFramePanel? = nil
}

extension EnvironmentValues {
    var hzFramePanel: HzFramePanel? {
        get { self[HzFramePanelKey.self] }
        set { self[HzFramePanelKey.self] = newValue }
    }
}

/// The compact count bubble (web `Counter`, neutral): at least `minSide` across, 10pt semibold tabular, muted on the
/// hover-2 tint, a pill; above `max` it shows `max+`.
struct HzCountBubble: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let count: Int
    let minSide: CGFloat
    let padding: CGFloat
    let max: Int
    @Environment(\.hzDesktopTheme) private var theme

    init(_ count: Int, minSide: CGFloat = 16, padding: CGFloat = T.Space.s4, max: Int = 99) {
        self.count = count
        self.minSide = minSide
        self.padding = padding
        self.max = max
    }

    var body: some View {
        let style = HzDesktopTextStyle(size: 10, lineHeight: 10, weight: T.Typography.Weight.semibold)
        Text(count > max ? "\(max)+" : "\(count)")
            .font(HzFontRegistry.font(postScriptName: style.postScriptName, size: style.size, features: ["tnum"]))
            .hzFont(style)
            .foregroundStyle(theme.colors.fgMuted)
            .padding(.horizontal, hz(padding))
            .frame(minWidth: hz(minSide), minHeight: hz(minSide), maxHeight: hz(minSide))
            .background(Capsule().fill(theme.colors.hover2))
    }
}

extension View {
    /// The web's `hz-ai-shimmer` text: a muted → AI-ink gradient three times the text's width sweeps across it every
    /// 2.4s. At rest (reduced motion, still renders) the gradient sits at its start, as the web's reduced-motion
    /// references show it (the animation ends after 1ms and falls back to `background-position: 0`): muted ink at the
    /// leading edge reaching nearly `ai-text-1` at the trailing one.
    public func hzAIShimmer() -> some View {
        modifier(HzAIShimmer())
    }
}

private struct HzAIShimmer: ViewModifier {
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The gradient over `[start, start + 3]` text widths (web stops 0, 35, 50, 65, 100 %).
    private func gradient(start: CGFloat) -> LinearGradient {
        let c = theme.colors
        return LinearGradient(stops: [
            .init(color: c.fgMuted, location: 0), .init(color: c.aiText1, location: 0.35),
            .init(color: c.aiText2, location: 0.5), .init(color: c.aiText3, location: 0.65),
            .init(color: c.fgMuted, location: 1),
        ], startPoint: UnitPoint(x: start, y: 0.5), endPoint: UnitPoint(x: start + 3, y: 0.5))
    }

    func body(content: Content) -> some View {
        if isStatic || reduceMotion {
            content.foregroundStyle(gradient(start: 0))
        } else {
            TimelineView(.animation) { context in
                let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
                // web: background-position 200% → −200% of (width − 3 widths): the image moves 4 widths left per
                // cycle, starting one width left (offsets are taken modulo the 3-width tile).
                content.foregroundStyle(gradient(start: -(1 + 4 * phase).truncatingRemainder(dividingBy: 3)))
            }
        }
    }
}
#endif
