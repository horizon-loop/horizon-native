#if os(macOS)
import HorizonCore
import SwiftUI

/// The tool the bottom panel shows (web `BottomTool`): the left stripe's Console or Issues.
public enum HzBottomTool: String, Sendable, CaseIterable { case console, issues }

/// Which tool windows of an `HzAppFrame` are open, and the rules its default dock bars follow (web `AppFrame`):
/// left "files" is the left panel, left "console" and "issues" are the bottom panel (pressing the other one while it
/// is open switches the tool and keeps the panel), right "apollo" is the right panel.
public struct HzToolWindows: Sendable, Equatable {
    public var leftOpen: Bool
    public var rightOpen: Bool
    public var bottomOpen: Bool
    public var bottomTool: HzBottomTool

    public init(leftOpen: Bool = true, rightOpen: Bool = true, bottomOpen: Bool = true,
                bottomTool: HzBottomTool = .console) {
        self.leftOpen = leftOpen
        self.rightOpen = rightOpen
        self.bottomOpen = bottomOpen
        self.bottomTool = bottomTool
    }

    /// A click on left-stripe item `id`; `next` is whether it should now be pressed.
    public mutating func pressLeft(_ id: String, next: Bool) {
        switch id {
        case "files": leftOpen = next
        case HzBottomTool.console.rawValue, HzBottomTool.issues.rawValue:
            if next, let tool = HzBottomTool(rawValue: id), tool != bottomTool { bottomTool = tool }
            bottomOpen = next
        default: break
        }
    }

    /// A click on right-stripe item `id`.
    public mutating func pressRight(_ id: String, next: Bool) {
        if id == "apollo" { rightOpen = next }
    }

    /// The left stripe items shown pressed: Files while the left panel shows, the bottom tool while that shows.
    public func pressedLeft(hasLeft: Bool, hasBottom: Bool) -> Set<String> {
        var out: Set<String> = []
        if hasLeft { out.insert("files") }
        if hasBottom { out.insert(bottomTool.rawValue) }
        return out
    }

    /// The right stripe items shown pressed.
    public func pressedRight(hasRight: Bool) -> Set<String> { hasRight ? ["apollo"] : [] }
}

/// The keyboard regions of an `HzAppFrame`, in F6 order (web: the `data-region` order).
public enum HzFrameRegion: String, Sendable, CaseIterable {
    case titleBar, leftStripe, left, editor, bottom, right, rightStripe, status
}

/// One focus scope per frame region, so F6 and Shift-F6 can move between them.
@MainActor
final class HzFrameRegions {
    private(set) var scopes: [HzFrameRegion: HzFocusScope] = [:]

    func scope(_ region: HzFrameRegion) -> HzFocusScope {
        if let scope = scopes[region] { return scope }
        let scope = HzFocusScope()
        scopes[region] = scope
        return scope
    }

    /// The region holding keyboard focus.
    var focused: HzFrameRegion? { HzFrameRegion.allCases.first { scopes[$0]?.current != nil } }

    /// The region F6 (or Shift-F6) moves to from `from`: the next one with something to focus, wrapping; from
    /// outside every region, the first (or last).
    static func next(from: HzFrameRegion?, forward: Bool, focusable: Set<HzFrameRegion>) -> HzFrameRegion? {
        let stops = HzFrameRegion.allCases.filter(focusable.contains)
        guard !stops.isEmpty else { return nil }
        guard let from, let at = stops.firstIndex(of: from) else { return forward ? stops.first : stops.last }
        return stops[(at + (forward ? 1 : -1) + stops.count) % stops.count]
    }

    /// Moves focus into the next region (its first control). Returns false when no region has one.
    @discardableResult
    func cycle(forward: Bool) -> Bool {
        let focusable = Set(scopes.filter { !$0.value.tabOrder.isEmpty }.keys)
        guard let target = Self.next(from: focused, forward: forward, focusable: focusable) else { return false }
        scopes[target]?.focusFirst()
        return true
    }
}

/// How an `HzAppFrame` sits: filling a real window (`window`), or as the web's floating mock window with the window
/// radius and elevation 4 (`embedded`, previews and screenshots).
public enum HzAppFrameStyle: String, Sendable, CaseIterable { case window, embedded }

/// The whole-window IDE shell (web `AppFrame`): the title bar, a dock bar at each side, the floating tool-window
/// panels on the canvas 6 apart, the editor, and the status bar. The left (280, 200–480), right (380, 280–640) and
/// bottom (220, 120–480) panels resize with bare `HzSplitPane` dividers and slide open and shut. Panels are panel
/// coloured cards (elevation 1, card radius); the editor is a surface card.
///
/// The default dock bars drive the panels (`HzToolWindows`): a stripe item shows pressed while its panel is open and
/// clicking it toggles the panel; `onToolWindowPress` reports every click (wire the items the frame does not map). A
/// panel's Hide button (`HzDockPanel`) collapses its slot. Pass `EmptyView` for a panel the window does not have.
/// F6 and Shift-F6 move keyboard focus between the regions (title bar, stripes, panels, editor, status bar).
public struct HzAppFrame<TitleBar: View, Left: View, Right: View, Bottom: View, Editor: View, StatusBar: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let externalState: Binding<HzToolWindows>?
    let externalLeftWidth: Binding<CGFloat>?
    let externalRightWidth: Binding<CGFloat>?
    let externalBottomHeight: Binding<CGFloat>?
    let leftStripe: (top: [HzDockBarItem], bottom: [HzDockBarItem])
    let rightStripe: (top: [HzDockBarItem], bottom: [HzDockBarItem])
    let onToolWindowPress: (HzDockSide, String, Bool) -> Void
    let style: HzAppFrameStyle
    let titleBar: TitleBar
    let left: Left
    let right: Right
    let bottom: (HzBottomTool) -> Bottom
    let editor: Editor
    let statusBar: StatusBar

    @State private var ownState: HzToolWindows
    @State private var ownLeftWidth: CGFloat = 280
    @State private var ownRightWidth: CGFloat = 380
    @State private var ownBottomHeight: CGFloat = 220
    @State private var regions = HzFrameRegions()
    @Environment(\.hzDesktopTheme) private var theme

    /// The web's default stripes, without their demo counts.
    public static var defaultLeftStripe: (top: [HzDockBarItem], bottom: [HzDockBarItem]) {
        (HzDockBarItem.demoLeft.top.map(\.withoutBadge), HzDockBarItem.demoLeft.bottom.map(\.withoutBadge))
    }

    public static var defaultRightStripe: (top: [HzDockBarItem], bottom: [HzDockBarItem]) {
        (HzDockBarItem.demoRight.top.map(\.withoutBadge), HzDockBarItem.demoRight.bottom.map(\.withoutBadge))
    }

    /// - Parameters:
    ///   - toolWindows: which panels are open, controlled; nil keeps it internally, starting with every given
    ///     panel open and the Console tool.
    ///   - leftWidth / rightWidth / bottomHeight: panel sizes, controlled; nil keeps them internally.
    public init(toolWindows: Binding<HzToolWindows>? = nil, leftWidth: Binding<CGFloat>? = nil,
                rightWidth: Binding<CGFloat>? = nil, bottomHeight: Binding<CGFloat>? = nil,
                leftStripe: (top: [HzDockBarItem], bottom: [HzDockBarItem]) = defaultLeftStripe,
                rightStripe: (top: [HzDockBarItem], bottom: [HzDockBarItem]) = defaultRightStripe,
                onToolWindowPress: @escaping (HzDockSide, String, Bool) -> Void = { _, _, _ in },
                style: HzAppFrameStyle = .window,
                @ViewBuilder titleBar: () -> TitleBar, @ViewBuilder left: () -> Left,
                @ViewBuilder right: () -> Right, @ViewBuilder bottom: @escaping (HzBottomTool) -> Bottom,
                @ViewBuilder editor: () -> Editor, @ViewBuilder statusBar: () -> StatusBar) {
        self.externalState = toolWindows
        self.externalLeftWidth = leftWidth
        self.externalRightWidth = rightWidth
        self.externalBottomHeight = bottomHeight
        self.leftStripe = leftStripe
        self.rightStripe = rightStripe
        self.onToolWindowPress = onToolWindowPress
        self.style = style
        self.titleBar = titleBar()
        self.left = left()
        self.right = right()
        self.bottom = bottom
        self.editor = editor()
        self.statusBar = statusBar()
        _ownState = State(initialValue: HzToolWindows(leftOpen: true, rightOpen: Right.self != EmptyView.self,
                                                      bottomOpen: Bottom.self != EmptyView.self))
    }

    private var state: HzToolWindows { externalState?.wrappedValue ?? ownState }

    private func update(_ change: (inout HzToolWindows) -> Void) {
        var next = state
        change(&next)
        if let externalState { externalState.wrappedValue = next } else { ownState = next }
    }

    private func binding(_ external: Binding<CGFloat>?, _ own: Binding<CGFloat>) -> Binding<CGFloat> {
        external ?? own
    }

    private var hasLeft: Bool { Left.self != EmptyView.self && state.leftOpen }
    private var hasRight: Bool { Right.self != EmptyView.self && state.rightOpen }
    private var hasBottom: Bool { Bottom.self != EmptyView.self && state.bottomOpen }

    public var body: some View {
        let frame = VStack(spacing: 0) {
            titleBar.region(.titleBar, regions)
            HStack(spacing: hz(T.Space.s6)) {
                HzDockBar(side: .left, top: leftStripe.top, bottom: leftStripe.bottom,
                          pressed: state.pressedLeft(hasLeft: hasLeft, hasBottom: hasBottom)) { id, next in
                    update { $0.pressLeft(id, next: next) }
                    onToolWindowPress(.left, id, next)
                }
                .region(.leftStripe, regions)
                columns
                HzDockBar(side: .right, top: rightStripe.top, bottom: rightStripe.bottom,
                          pressed: state.pressedRight(hasRight: hasRight)) { id, next in
                    update { $0.pressRight(id, next: next) }
                    onToolWindowPress(.right, id, next)
                }
                .region(.rightStripe, regions)
            }
            .padding(.horizontal, hz(T.Space.s6))
            .frame(maxHeight: .infinity)
            statusBar.region(.status, regions)
        }
        .frame(maxWidth: .infinity, minHeight: hz(480), maxHeight: .infinity)
        .onKeyPress(keys: [Self.f6]) { press in
            regions.cycle(forward: !press.modifiers.contains(.shift)) ? .handled : .ignored
        }
        switch style {
        case .window:
            frame.background(theme.colors.canvas)
        case .embedded:
            frame
                .clipShape(RoundedRectangle(cornerRadius: hz.radius.window))
                .hzBoxShadow(theme.shadows.elevation4, fill: .color(theme.colors.canvas),
                             in: RoundedRectangle(cornerRadius: hz.radius.window))
        }
    }

    /// F6 (the function key's private-use character, as AppKit reports it).
    static var f6: KeyEquivalent { KeyEquivalent(Character(UnicodeScalar(0xF709)!)) }

    private var columns: some View {
        HzSplitPane(.horizontal, size: binding(externalLeftWidth, $ownLeftWidth), min: 200, max: 480,
                    fixed: .first, bare: true, collapsed: !hasLeft, animated: true, label: "Resize left panel") {
            slot(.left, fill: theme.colors.panel, open: hasLeft, hide: { update { $0.leftOpen = false } }) { left }
        } second: {
            HzSplitPane(.horizontal, size: binding(externalRightWidth, $ownRightWidth), min: 280, max: 640,
                        fixed: .second, bare: true, collapsed: !hasRight, animated: true,
                        label: "Resize right panel") {
                HzSplitPane(.vertical, size: binding(externalBottomHeight, $ownBottomHeight), min: 120, max: 480,
                            fixed: .second, bare: true, collapsed: !hasBottom, animated: true,
                            label: "Resize bottom panel") {
                    slot(.editor, fill: theme.colors.surface, open: true, hide: nil) { editor }
                } second: {
                    slot(.bottom, fill: theme.colors.panel, open: hasBottom,
                         hide: { update { $0.bottomOpen = false } }) { bottom(state.bottomTool) }
                }
            } second: {
                slot(.right, fill: theme.colors.panel, open: hasRight, hide: { update { $0.rightOpen = false } }) {
                    right
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// A panel slot: the floating-panel chrome around its content; closed slots render nothing (their content's
    /// state resets on reopen, as the web unmounts them).
    @ViewBuilder private func slot<Content: View>(_ region: HzFrameRegion, fill: Color, open: Bool,
                                                  hide: (() -> Void)?,
                                                  @ViewBuilder content: () -> Content) -> some View {
        if open {
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .environment(\.hzFramePanel, hide.map { hide in
                    HzFramePanel(hide: {
                        // Focus inside the closing panel moves to its stripe first (or it would fall out of the
                        // window).
                        if regions.focused == region {
                            regions.scope(region == .right ? .rightStripe : .leftStripe).focusFirst()
                        }
                        hide()
                    })
                })
                .clipShape(RoundedRectangle(cornerRadius: hz.radius.card))
                .hzBoxShadow(theme.shadows.elevation1, fill: .color(fill),
                             in: RoundedRectangle(cornerRadius: hz.radius.card))
                .region(region, regions)
                .hzAuditTag("frame.\(region.rawValue)", radius: hz.radius.card)
        } else {
            Color.clear
        }
    }
}

extension View {
    /// Makes this view a frame region (its own focus scope).
    @MainActor fileprivate func region(_ region: HzFrameRegion, _ regions: HzFrameRegions) -> some View {
        hzFocusScope(regions.scope(region))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(region.rawValue)
    }
}
#endif
