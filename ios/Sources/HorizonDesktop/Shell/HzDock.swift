#if os(macOS)
import HorizonCore
import SwiftUI

/// One tool-window launcher in an `HzDockBar` (web `StripeItem`): an icon with a tooltip, an optional count badge.
public struct HzDockBarItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let label: String
    public let icon: HzIcon
    public let badge: Int?
    public let isDisabled: Bool

    public init(_ id: String, label: String, icon: HzIcon, badge: Int? = nil, isDisabled: Bool = false) {
        self.id = id
        self.label = label
        self.icon = icon
        self.badge = badge
        self.isDisabled = isDisabled
    }

    /// The same item without its badge (a frame's default stripes show no counts).
    public var withoutBadge: HzDockBarItem { HzDockBarItem(id, label: label, icon: icon, isDisabled: isDisabled) }

    /// The web's left stripe: project views on top (Files, History, Outline), tool windows at the bottom (Console,
    /// Issues with 3).
    public static let demoLeft: (top: [HzDockBarItem], bottom: [HzDockBarItem]) = (
        [HzDockBarItem("files", label: "Files", icon: .folderTree),
         HzDockBarItem("history", label: "History", icon: .gitCommit),
         HzDockBarItem("outline", label: "Outline", icon: .tree)],
        [HzDockBarItem("console", label: "Console", icon: .terminal),
         HzDockBarItem("issues", label: "Issues", icon: .warning, badge: 3)]
    )

    /// The web's right stripe: Apollo, Database and Build on top, Notifications (2) at the bottom.
    public static let demoRight: (top: [HzDockBarItem], bottom: [HzDockBarItem]) = (
        [HzDockBarItem("apollo", label: "Apollo", icon: .sparkles),
         HzDockBarItem("database", label: "Database", icon: .database),
         HzDockBarItem("build", label: "Build", icon: .build)],
        [HzDockBarItem("notifications", label: "Notifications", icon: .bell, badge: 2)]
    )
}

/// The side of the window a dock bar runs along; its tooltips open toward the content.
public enum HzDockSide: String, Sendable, CaseIterable { case left, right }

/// What a click on a dock bar item means (web `DockBar`): with one active tool window, the clicked item becomes it,
/// or closes it when it already was; with several pressed, the click reports whether the item should now be pressed.
public enum HzDockBarSelection {
    /// The open tool window (nil: none) after clicking `id` while `active` is open.
    public static func activating(_ id: String, active: String?) -> String? { active == id ? nil : id }
}

/// The slim tool-window launcher on the canvas (web `DockBar`): 44 wide, 32pt buttons 4 apart from 4 below the top,
/// `top` items first and `bottom` items at the end. The open (pressed) items are raised highlights; the rest are muted
/// icons that tint on hover. One Tab stop; Up and Down move between the buttons.
///
/// Uncontrolled it keeps one active item (`defaultActive`); `active` controls that; `pressed` (several open at
/// once) hands every click to `onPress(id, next)`.
public struct HzDockBar: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let side: HzDockSide
    let top: [HzDockBarItem]
    let bottom: [HzDockBarItem]
    let external: Binding<String?>?
    let pressed: Set<String>?
    let onPress: (String, Bool) -> Void

    @State private var own: String?
    @State private var roving = HzRovingFocus(axis: .vertical, loops: true)

    public init(side: HzDockSide = .left, top: [HzDockBarItem], bottom: [HzDockBarItem] = [],
                active: Binding<String?>? = nil, defaultActive: String? = nil, pressed: Set<String>? = nil,
                onPress: @escaping (String, Bool) -> Void = { _, _ in }) {
        self.side = side
        self.top = top
        self.bottom = bottom
        self.external = active
        self.pressed = pressed
        self.onPress = onPress
        _own = State(initialValue: defaultActive)
    }

    private var active: String? { external?.wrappedValue ?? own }

    private func isOn(_ id: String) -> Bool { pressed?.contains(id) ?? (active == id) }

    private func click(_ id: String) {
        let on = isOn(id)
        if pressed != nil {
            onPress(id, !on)
        } else {
            let next = HzDockBarSelection.activating(id, active: active)
            if let external { external.wrappedValue = next } else { own = next }
            onPress(id, !on)
        }
    }

    /// The dock bar width (web `w-11`).
    public static var width: CGFloat { 44 }

    public var body: some View {
        VStack(spacing: hz(T.Space.s4)) {
            ForEach(top) { button($0) }
            Spacer(minLength: 0)
            ForEach(bottom) { button($0) }
        }
        .padding(.vertical, hz(T.Space.s4))
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .hzRovingFocus(roving)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(side == .left ? "Left tool windows" : "Right tool windows")
    }

    private func button(_ item: HzDockBarItem) -> some View {
        HzDockBarButton(item: item, isOn: isOn(item.id), side: side) { click(item.id) }
            .disabled(item.isDisabled)
    }
}

private struct HzDockBarButton: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let item: HzDockBarItem
    let isOn: Bool
    let side: HzDockSide
    let action: () -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.field)
        HzPressable(rovingID: item.id, action: action) { interaction in
            HzIconView(item.icon, size: 16)
                .foregroundStyle(isOn || interaction.isHovered ? theme.colors.fg : theme.colors.fgMuted)
                .frame(width: hz(32), height: hz(32)) // web: size-8
                .background {
                    if isOn {
                        Color.clear.hzBoxShadow(theme.shadows.key,
                                                fill: interaction.isHovered ? theme.keyHoverFill : theme.keyFill,
                                                in: shape)
                    } else if interaction.isHovered {
                        shape.fill(theme.colors.hover)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if let badge = item.badge {
                        // web: Counter at -right-0.5 -top-0.5, h-3.5 min-w-3.5 px-0.5.
                        HzCountBubble(badge, minSide: 14, padding: hz(T.Space.s2)).offset(x: hz(2), y: hz(-2))
                    }
                }
                .hzFocusRing(interaction.isFocused, in: shape)
                .hzDisabledLook(!interaction.isEnabled)
                .hzAuditTag("dock.\(item.id)", radius: hz.radius.field)
        }
        .accessibilityLabel(item.badge.map { "\(item.label), \($0)" } ?? item.label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .hzTooltip(item.label, side: side == .left ? .trailing : .leading)
    }
}

// MARK: Dock panel

/// A tab of an `HzDockPanel` (web `DockPanelTab`).
public struct HzDockPanelTab: Identifiable, Sendable, Equatable {
    public let id: String
    public let label: String
    public let count: Int?

    public init(_ id: String, label: String, count: Int? = nil) {
        self.id = id
        self.label = label
        self.count = count
    }
}

/// The floating tool-window panel (web `DockPanel`): a 40 tall header (the title sm semibold 14 from the leading
/// edge, the actions 8 from the trailing one, 4 apart), optional underline tabs, a scrolling body. On its own it is a
/// panel-coloured card (elevation 1); inside an `HzAppFrame` slot it renders flush and the slot owns that chrome.
///
/// The header ends with `actions` and a Hide button (a minus) that calls `onHide` and, in a frame, collapses the
/// slot.
public struct HzDockPanel<Actions: View, Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let title: String
    let tabs: [HzDockPanelTab]
    let externalTab: Binding<String>?
    let onHide: () -> Void
    let actions: Actions
    let content: Content

    @State private var ownTab: String
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzFramePanel) private var frame

    /// `onHide` comes last so the first trailing closure is always `actions` (or `content` without actions).
    public init(_ title: String, tabs: [HzDockPanelTab] = [], activeTab: Binding<String>? = nil,
                defaultActiveTab: String? = nil, @ViewBuilder actions: () -> Actions,
                @ViewBuilder content: () -> Content, onHide: @escaping () -> Void = {}) {
        self.title = title
        self.tabs = tabs
        self.externalTab = activeTab
        self.onHide = onHide
        self.actions = actions()
        self.content = content()
        _ownTab = State(initialValue: defaultActiveTab ?? tabs.first?.id ?? "")
    }

    private var tab: Binding<String> { externalTab ?? $ownTab }

    public var body: some View {
        let panel = VStack(alignment: .leading, spacing: 0) {
            header
            if !tabs.isEmpty {
                HzTabs(items: tabs.map { HzTabItem($0.id, $0.label, count: $0.count) }, selection: tab,
                       variant: .underline, size: .sm, label: "\(title) views")
                    .listInset(hz(T.Space.s10))
            }
            HzScrollArea { content.frame(maxWidth: .infinity, alignment: .topLeading) }
                .hzAuditTag("dock.panel.body")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        if frame == nil {
            panel
                .clipShape(RoundedRectangle(cornerRadius: hz.radius.card))
                .hzBoxShadow(theme.shadows.elevation1, fill: .color(theme.colors.panel),
                             in: RoundedRectangle(cornerRadius: hz.radius.card))
                .hzAuditTag("dock.panel", radius: hz.radius.card)
        } else {
            panel.hzAuditTag("dock.panel")
        }
    }

    private var header: some View {
        HStack(spacing: hz(T.Space.s4)) {
            Text(title)
                .hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.semibold))
                .foregroundStyle(theme.colors.fg)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .hzAuditTag("dock.header.title")
            Spacer(minLength: 0)
            actions
            HzIconButton(.minus, label: "Hide", size: .sm) {
                onHide()
                frame?.hide()
            }
            .hzAuditTag("dock.header.hide")
        }
        .padding(.leading, hz(14)) // web: pl-3.5
        .padding(.trailing, hz(T.Space.s8))
        .frame(height: hz(40))
        .hzAuditTag("dock.header")
    }
}

extension HzDockPanel where Actions == EmptyView {
    /// A panel whose header has only the Hide button.
    public init(_ title: String, tabs: [HzDockPanelTab] = [], activeTab: Binding<String>? = nil,
                defaultActiveTab: String? = nil, @ViewBuilder content: () -> Content,
                onHide: @escaping () -> Void = {}) {
        self.init(title, tabs: tabs, activeTab: activeTab, defaultActiveTab: defaultActiveTab,
                  actions: { EmptyView() }, content: content, onHide: onHide)
    }
}
#endif
