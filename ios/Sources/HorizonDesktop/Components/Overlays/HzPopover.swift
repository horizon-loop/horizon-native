#if os(macOS)
import HorizonCore
import SwiftUI

/// Where a popover's arrow sits along the panel edge facing the trigger: centred, or its middle `d` from the edge's
/// start (leading / top) or end.
public enum HzPopoverArrowPosition: Sendable, Equatable {
    case center, fromStart(CGFloat), fromEnd(CGFloat)
}

/// The popover surface (web `Popover` content): the overlay fill, card radius, elevation 3, `padding` inside (12;
/// a web `className="p-1.5"` makes it 6), `width` wide (nil: its content's width); with `arrow` a 14 × 7 pointer in
/// the overlay colour on the edge facing the trigger at `arrowPosition`. Use `.hzPopover` to anchor it to a trigger.
public struct HzPopoverPanel<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let width: CGFloat?
    let padding: CGFloat
    let arrow: HzOverlayPlacement.Side?
    let arrowPosition: HzPopoverArrowPosition
    let content: Content
    @Environment(\.hzDesktopTheme) private var theme

    /// `arrow` is the side of the trigger the panel sits on (the arrow is on the opposite edge, pointing back).
    public init(width: CGFloat? = 280, padding: CGFloat = HzDesktopTokens.Space.s12,
                arrow: HzOverlayPlacement.Side? = nil, arrowPosition: HzPopoverArrowPosition = .center,
                @ViewBuilder content: () -> Content) {
        self.width = width
        self.padding = padding
        self.arrow = arrow
        self.arrowPosition = arrowPosition
        self.content = content()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        content
            .hzAuditTag("popover.content")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(hz(padding))
            .frame(width: width.map { hz($0) })
            .foregroundStyle(theme.colors.fg)
            .hzBoxShadow(theme.shadows.elevation3, fill: .color(theme.colors.overlay), in: shape)
            .overlay(alignment: arrowAlignment) {
                if let arrow {
                    HzPopoverArrow(pointing: arrow.opposite)
                        .fill(theme.colors.overlay)
                        .frame(width: arrow.isVertical ? 14 : 7, height: arrow.isVertical ? 7 : 14)
                        .offset(arrowShift)
                }
            }
            .hzAuditTag("popover", radius: hz.radius.card)
    }

    /// Where the arrow sits on the panel: the edge facing the trigger; its middle, start or end.
    private var arrowAlignment: Alignment {
        guard let arrow else { return .center }
        switch (arrow, arrowPosition) {
        case (.bottom, .center): return .top
        case (.bottom, .fromStart): return .topLeading
        case (.bottom, .fromEnd): return .topTrailing
        case (.top, .center): return .bottom
        case (.top, .fromStart): return .bottomLeading
        case (.top, .fromEnd): return .bottomTrailing
        case (.trailing, .center): return .leading
        case (.trailing, .fromStart): return .topLeading
        case (.trailing, .fromEnd): return .bottomLeading
        case (.leading, .center): return .trailing
        case (.leading, .fromStart): return .topTrailing
        case (.leading, .fromEnd): return .bottomTrailing
        }
    }

    /// Pushes the arrow out of the panel by its depth, and along the edge to its position.
    private var arrowShift: CGSize {
        guard let arrow else { return .zero }
        let along: CGFloat
        switch arrowPosition {
        case .center: along = 0
        case .fromStart(let d): along = d - 7
        case .fromEnd(let d): along = 7 - d
        }
        switch arrow {
        case .bottom: return CGSize(width: along, height: -7)
        case .top: return CGSize(width: along, height: 7)
        case .trailing: return CGSize(width: -7, height: along)
        case .leading: return CGSize(width: 7, height: along)
        }
    }
}

extension HzOverlayPlacement.Side {
    var opposite: Self {
        switch self {
        case .top: return .bottom
        case .bottom: return .top
        case .leading: return .trailing
        case .trailing: return .leading
        }
    }

    var isVertical: Bool { self == .top || self == .bottom }
}

/// The Radix popover arrow: a triangle, base on the panel's edge, tip toward `pointing`.
struct HzPopoverArrow: Shape {
    let pointing: HzOverlayPlacement.Side

    func path(in r: CGRect) -> Path {
        var p = Path()
        switch pointing {
        case .top: p.addLines([CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY)])
        case .bottom: p.addLines([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.midX, y: r.maxY), CGPoint(x: r.maxX, y: r.minY)])
        case .leading: p.addLines([CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.midY), CGPoint(x: r.maxX, y: r.maxY)])
        case .trailing: p.addLines([CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.midY), CGPoint(x: r.minX, y: r.maxY)])
        }
        p.closeSubpath()
        return p
    }
}

extension View {
    /// An anchored panel opened from this view (web `Popover`): `HzPopoverPanel` on `side` of it, aligned `align`,
    /// 6 away (with `arrow` 8 plus the 7 of the arrow, as Radix; the arrow points at this view's middle), drawn by
    /// the nearest `hzOverlayHost()`. A click outside or Escape closes it (sets `isPresented` to false); the trigger
    /// toggles `isPresented` itself.
    /// `avoidCollisions: false` keeps the declared side and alignment (a popover pinned open in a mock).
    public func hzPopover<Content: View>(isPresented: Binding<Bool>, side: HzOverlayPlacement.Side = .bottom,
                                         align: HzOverlayPlacement.Align = .start, arrow: Bool = false,
                                         width: CGFloat? = 280, padding: CGFloat = HzDesktopTokens.Space.s12,
                                         avoidCollisions: Bool = true, accessibilityLabel: String = "Options",
                                         @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(HzPopoverModifier(isPresented: isPresented, side: side, align: align, arrow: arrow, width: width,
                                   padding: padding, avoidCollisions: avoidCollisions, label: accessibilityLabel,
                                   panel: content))
    }
}

private struct HzPopoverModifier<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    let side: HzOverlayPlacement.Side
    let align: HzOverlayPlacement.Align
    let arrow: Bool
    let width: CGFloat?
    let padding: CGFloat
    let avoidCollisions: Bool
    let label: String
    let panel: () -> Panel
    @State private var overlayID = UUID().uuidString
    /// The trigger's controls (focus returns there on close) and the panel's (focus moves in on open), as Radix.
    @State private var triggerScope = HzFocusScope()
    @State private var panelScope = HzFocusScope()

    func body(content: Content) -> some View {
        var placement = HzOverlayPlacement(.anchored(side: side, align: align), offset: arrow ? 8 + 7 : 6)
        placement.avoidCollisions = avoidCollisions
        return content
            .hzFocusScope(triggerScope)
            .onKeyPress(.escape) {
                guard isPresented else { return .ignored }
                isPresented = false
                return .handled
            }
            // Opened by the user: focus moves into the panel; closed: back to the trigger. A popover open on its
            // first render (a mock) leaves focus where it is (onChange does not fire for the initial value).
            .onChange(of: isPresented) { _, open in
                DispatchQueue.main.async { open ? panelScope.focusFirst() : triggerScope.focusFirst() }
            }
            .hzOverlay(id: "popover:\(overlayID)", isPresented: $isPresented, placement: placement) {
                HzPopoverEntry(side: side, align: align, arrow: arrow, width: width, padding: padding, label: label,
                               close: { isPresented = false }, content: panel)
                    .hzFocusScope(panelScope)
            }
    }
}

/// The panel as drawn in the overlay layer: the arrow aimed at the trigger's middle (known from the anchor size),
/// Escape closes it while focus is inside.
private struct HzPopoverEntry<Panel: View>: View {
    let side: HzOverlayPlacement.Side
    let align: HzOverlayPlacement.Align
    let arrow: Bool
    let width: CGFloat?
    let padding: CGFloat
    let label: String
    let close: () -> Void
    let content: () -> Panel
    @Environment(\.hzOverlayAnchorSize) private var anchorSize

    var body: some View {
        let half = (side.isVertical ? anchorSize.width : anchorSize.height) / 2
        let position: HzPopoverArrowPosition = switch align {
        case .center: .center
        case .start: .fromStart(half)
        case .end: .fromEnd(half)
        }
        HzPopoverPanel(width: width, padding: padding, arrow: arrow ? side : nil, arrowPosition: position) {
            content()
        }
            .focusSection()
            .onExitCommand(perform: close)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
    }
}
#endif
