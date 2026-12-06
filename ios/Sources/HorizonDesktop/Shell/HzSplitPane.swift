#if os(macOS)
import HorizonCore
import SwiftUI

/// Which pane of an `HzSplitPane` the size belongs to; the other one fills the rest.
public enum HzSplitPaneFixed: String, Sendable, CaseIterable { case first, second }

/// The divider arithmetic of `HzSplitPane` (web `SplitPane`): sizes clamp to `min...max`; a drag adds the pointer
/// travel, arrow keys step 16, Home and End jump to `min` and `max`. With `fixed == .second` the sized pane sits after
/// the divider, so moving the divider right (or down) shrinks it.
public struct HzSplitPaneMath: Sendable, Equatable {
    public let min: CGFloat
    public let max: CGFloat
    public let fixed: HzSplitPaneFixed

    /// One arrow key press (web: 16px).
    public static let step: CGFloat = 16

    public init(min: CGFloat, max: CGFloat, fixed: HzSplitPaneFixed) {
        self.min = min
        self.max = Swift.max(min, max)
        self.fixed = fixed
    }

    private var sign: CGFloat { fixed == .second ? -1 : 1 }

    public func clamp(_ size: CGFloat) -> CGFloat { Swift.min(max, Swift.max(min, size)) }

    /// The size after dragging the divider `delta` points along the axis from where a drag began at `start`.
    public func dragged(from start: CGFloat, by delta: CGFloat) -> CGFloat { clamp(start + sign * delta) }

    /// The size after a key press on the focused divider, or nil when the key does not resize.
    public func keyed(_ key: KeyEquivalent, from size: CGFloat) -> CGFloat? {
        let current = clamp(size)
        switch key {
        case .rightArrow, .downArrow: return clamp(current + Self.step * sign)
        case .leftArrow, .upArrow: return clamp(current - Self.step * sign)
        case .home: return min
        case .end: return max
        default: return nil
        }
    }
}

/// Two resizable panes (web `SplitPane`): `size` belongs to the `fixed` pane, the other fills the rest. The divider
/// is a 1pt line with a 6pt hit area that turns accent on hover, focus and drag; drag it, or focus it (Tab) and use the
/// arrow keys (16 a press), Home (`min`) and End (`max`).
///
/// `bare` is the floating-panel layout (`HzAppFrame`): the panes are not padded and the divider is a 6pt clear gap
/// that shows a 2pt accent line on hover and drag and the focus ring on keyboard focus. Otherwise each pane pads 12
/// and tints its content muted (the content sets its own text style). `collapsed` hides the sized pane and its
/// divider (the pane slides shut when `animated`, unless motion is reduced).
public struct HzSplitPane<First: View, Second: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let axis: Axis
    let external: Binding<CGFloat>?
    let math: HzSplitPaneMath
    let bare: Bool
    let collapsed: Bool
    let animated: Bool
    let label: String
    let first: First
    let second: Second

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var own: CGFloat
    @State private var dragStart: CGFloat?
    @State private var hovered = false
    @FocusState private var focused: Bool

    /// - Parameters:
    ///   - axis: `.horizontal` puts the panes side by side, `.vertical` stacks them.
    ///   - size: the fixed pane's size, controlled; nil keeps it internally, starting at `defaultSize`.
    ///   - label: the divider's accessible name ("Resize sidebar").
    public init(_ axis: Axis = .horizontal, size: Binding<CGFloat>? = nil, defaultSize: CGFloat = 280,
                min: CGFloat = 160, max: CGFloat = 640, fixed: HzSplitPaneFixed = .first, bare: Bool = false,
                collapsed: Bool = false, animated: Bool = false, label: String = "Resize",
                @ViewBuilder first: () -> First, @ViewBuilder second: () -> Second) {
        self.axis = axis
        self.external = size
        self.math = HzSplitPaneMath(min: min, max: max, fixed: fixed)
        self.bare = bare
        self.collapsed = collapsed
        self.animated = animated
        self.label = label
        self.first = first()
        self.second = second()
        _own = State(initialValue: defaultSize)
    }

    private var horizontal: Bool { axis == .horizontal }
    private var size: CGFloat { math.clamp(external?.wrappedValue ?? own) }

    private func set(_ value: CGFloat) {
        if let external { external.wrappedValue = value } else { own = value }
    }

    public var body: some View {
        let sized = collapsed ? 0 : size
        let layout = horizontal ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        let animates = animated && dragStart == nil && !reduceMotion && !isStatic
        layout {
            pane(.first, AnyView(first), sized: sized)
            if !collapsed { divider.zIndex(1) }
            pane(.second, AnyView(second), sized: sized)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(animates ? T.Motion.out.animation(duration: T.Motion.d2) : nil, value: sized)
    }

    @ViewBuilder private func pane(_ which: HzSplitPaneFixed, _ content: AnyView, sized: CGFloat) -> some View {
        let body = paneBody(content, which)
        if which == math.fixed {
            // The content keeps the open size and the pane clips it from the divider's side, so closing slides it
            // out instead of squeezing it.
            let edge: Alignment = which == .first ? (horizontal ? .trailing : .bottom) : (horizontal ? .leading : .top)
            body
                .frame(width: horizontal ? size : nil, height: horizontal ? nil : size)
                .frame(width: horizontal ? sized : nil, height: horizontal ? nil : sized, alignment: edge)
                .frame(maxWidth: horizontal ? nil : .infinity, maxHeight: horizontal ? .infinity : nil)
                .clipped()
                .allowsHitTesting(!collapsed)
                .accessibilityHidden(collapsed)
                .hzAuditTag("split.\(which.rawValue)")
        } else {
            body
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .hzAuditTag("split.\(which.rawValue)")
        }
    }

    @ViewBuilder private func paneBody(_ content: AnyView, _ which: HzSplitPaneFixed) -> some View {
        if bare {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            content
                .foregroundStyle(theme.colors.fgMuted)
                .hzAuditTag("split.\(which.rawValue).content")
                .padding(hz(T.Space.s12))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: Divider

    private var divider: some View {
        let lit = hovered || focused || dragStart != nil
        let thickness: CGFloat = bare ? 6 : 1
        return Group {
            if bare {
                Color.clear
                    .overlay {
                        Capsule().fill(theme.colors.accent)
                            .frame(width: horizontal ? 2 : nil, height: horizontal ? nil : 2)
                            .opacity(lit ? 1 : 0)
                    }
                    .hzFocusRing(focused && !isStatic, in: Capsule())
                    .contentShape(Rectangle())
            } else {
                (lit ? theme.colors.accent : theme.colors.line)
                    // web: the hit area runs from 2 before the line to 4 after it.
                    .overlay(alignment: horizontal ? .leading : .top) {
                        Color.clear
                            .frame(width: horizontal ? 6 : nil, height: horizontal ? nil : 6)
                            .offset(x: horizontal ? -2 : 0, y: horizontal ? 0 : -2)
                            .contentShape(Rectangle())
                    }
            }
        }
        .frame(width: horizontal ? thickness : nil, height: horizontal ? nil : thickness)
        .onHover { hovered = $0 }
        .hzCursor(horizontal ? .resizeLeftRight : .resizeUpDown)
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { value in
                let start = dragStart ?? size
                if dragStart == nil { dragStart = start }
                set(math.dragged(from: start, by: horizontal ? value.translation.width : value.translation.height))
            }
            .onEnded { _ in dragStart = nil })
        .focusable(interactions: .activate)
        .focused($focused)
        .hzFocusScopeItem($focused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end]) { press in
            guard let next = math.keyed(press.key, from: size) else { return .ignored }
            set(next)
            return .handled
        }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(size.rounded()))")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(math.clamp(size + HzSplitPaneMath.step))
            case .decrement: set(math.clamp(size - HzSplitPaneMath.step))
            @unknown default: break
            }
        }
        .hzAuditTag("split.divider")
    }
}
#endif
