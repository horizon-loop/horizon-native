#if os(macOS)
import HorizonCore
import SwiftUI

/// What sits at the right end of a sidebar row: a short text (a count) or a keyboard shortcut drawn as keycaps.
public enum HzSidebarBadge: Sendable, Equatable {
    case text(String)
    case shortcut([String])
}

/// One sidebar row (web `SidebarItem`). Rows with `children` open and close instead of being selected.
public struct HzSidebarItem: Identifiable, Sendable, Equatable {
    public var id: String
    public var label: String
    public var icon: HzIcon?
    public var badge: HzSidebarBadge?
    public var children: [HzSidebarItem]
    public var defaultOpen: Bool

    public init(_ id: String, label: String, icon: HzIcon? = nil, badge: HzSidebarBadge? = nil,
                children: [HzSidebarItem] = [], defaultOpen: Bool = false) {
        self.id = id
        self.label = label
        self.icon = icon
        self.badge = badge
        self.children = children
        self.defaultOpen = defaultOpen
    }
}

/// A group of sidebar rows with an optional caps title (web `SidebarSection`).
public struct HzSidebarSection: Identifiable, Sendable, Equatable {
    public var id: String
    public var title: String?
    public var items: [HzSidebarItem]

    public init(_ id: String, title: String? = nil, items: [HzSidebarItem]) {
        self.id = id
        self.title = title
        self.items = items
    }

    /// The web's default sections: New chat and Search, then Workspace and Recents.
    public static let defaults: [HzSidebarSection] = [
        HzSidebarSection("top", items: [
            HzSidebarItem("new-chat", label: "New chat", icon: .plus),
            HzSidebarItem("search", label: "Search", icon: .search, badge: .shortcut(["⌘", "K"])),
        ]),
        HzSidebarSection("workspace", title: "Workspace", items: [
            HzSidebarItem("agents", label: "Agents", icon: .bot),
            HzSidebarItem("runs", label: "Runs", icon: .play),
            HzSidebarItem("datasets", label: "Datasets", icon: .database),
            HzSidebarItem("evals", label: "Evals", icon: .test),
        ]),
        HzSidebarSection("recents", title: "Recents", items: [
            HzSidebarItem("chat-flaky", label: "Fix flaky checkout test"),
            HzSidebarItem("chat-retry", label: "Explain retry backoff"),
            HzSidebarItem("chat-migration", label: "Draft schema migration plan"),
            HzSidebarItem("chat-cache", label: "Review cache invalidation"),
            HzSidebarItem("chat-query", label: "Profile a slow query"),
            HzSidebarItem("chat-release", label: "Summarize release notes"),
        ]),
    ]
}

/// App navigation (web `Sidebar`): a 48 tall header (slot + collapse button), sections of 36 tall rows (icon, label,
/// badge, disclosure chevron) with a raised highlight under the hovered row and the active row on `selected`, and a
/// footer slot under a hairline; panel colour, hairline on the right, 240 wide. `collapsed` turns it into a 48 wide
/// icons-only rail with tooltips (rows without icons and nested rows leave it; section titles become grooves).
/// Keyboard: Up/Down, Home/End move focus; Return/Space activate; Right/Left open/close a row with children.
public struct HzSidebar<Header: View, Footer: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let sections: [HzSidebarSection]
    let externalSelection: Binding<String?>?
    let externalCollapsed: Binding<Bool>?
    let highlighted: String?
    let header: (Bool) -> Header
    let footer: (Bool) -> Footer

    @State private var ownSelection: String?
    @State private var ownCollapsed: Bool
    @State private var openIds: Set<String>
    @State private var hovered: String?
    /// One raised highlight that glides from row to row (web `useGlide`).
    @Namespace private var glide
    @State private var focusId: String?
    @State private var keyboardFocus = false
    @FocusState private var hasFocus: Bool
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzStaticRendering) private var isStatic

    /// - Parameters:
    ///   - selection / collapsed: controlled state; when nil the sidebar keeps its own, starting at the defaults.
    ///   - highlighted: pins the hover highlight on a row (static mocks).
    ///   - header / footer: the slots, told whether the sidebar is collapsed.
    public init(sections: [HzSidebarSection] = HzSidebarSection.defaults, selection: Binding<String?>? = nil,
                defaultSelection: String? = nil, collapsed: Binding<Bool>? = nil, defaultCollapsed: Bool = false,
                highlighted: String? = nil, @ViewBuilder header: @escaping (Bool) -> Header,
                @ViewBuilder footer: @escaping (Bool) -> Footer) {
        self.sections = sections
        self.externalSelection = selection
        self.externalCollapsed = collapsed
        self.highlighted = highlighted
        self.header = header
        self.footer = footer
        _ownSelection = State(initialValue: defaultSelection)
        _ownCollapsed = State(initialValue: defaultCollapsed)
        _openIds = State(initialValue: Set(sections.flatMap { $0.items.filter(\.defaultOpen).map(\.id) }))
    }

    private var selection: String? { externalSelection?.wrappedValue ?? ownSelection }
    private var collapsed: Bool { externalCollapsed?.wrappedValue ?? ownCollapsed }
    private func select(_ id: String) {
        if let externalSelection { externalSelection.wrappedValue = id } else { ownSelection = id }
    }
    private func setCollapsed(_ value: Bool) {
        let apply = { if let externalCollapsed { externalCollapsed.wrappedValue = value } else { ownCollapsed = value } }
        if isStatic { apply() } else { withAnimation(.easeOut(duration: 0.2)) { apply() } }
    }

    private func visible(_ items: [HzSidebarItem]) -> [HzSidebarItem] {
        collapsed ? items.filter { $0.icon != nil } : items
    }

    /// Focus order: the visible rows, open children included.
    private var flat: [HzSidebarItem] {
        var out: [HzSidebarItem] = []
        func walk(_ items: [HzSidebarItem]) {
            for item in visible(items) {
                out.append(item)
                if !collapsed && !item.children.isEmpty && openIds.contains(item.id) { walk(item.children) }
            }
        }
        sections.forEach { walk($0.items) }
        return out
    }

    public var body: some View {
        VStack(spacing: 0) {
            headerBar
            // Still renders (ImageRenderer) cannot draw an NSScrollView: lay the rows out clipped instead.
            if isStatic {
                nav.fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top).clipped()
            } else {
                ScrollView(.vertical) { nav }
                    .scrollIndicators(.never)
                    .frame(maxHeight: .infinity)
            }
            footer(collapsed)
                .frame(maxWidth: .infinity, alignment: collapsed ? .center : .leading)
                .padding(hz(T.Space.s8))
                .hzAuditTag("sidebar.footer.content")
                .overlay(alignment: .top) { theme.colors.line.frame(height: 1) }
        }
        .frame(width: hz(collapsed ? 48 : 240)) // web: w-12 / w-60
        .frame(maxHeight: .infinity)
        .background(theme.colors.panel)
        .overlay(alignment: .trailing) { theme.colors.line.frame(width: 1) }
        .clipped()
    }

    private var headerBar: some View {
        let button = HzIconButton(.panelLeft, label: collapsed ? "Expand sidebar" : "Collapse sidebar", size: .sm) {
            setCollapsed(!collapsed)
        }
        return Group {
            if collapsed {
                VStack(spacing: hz(T.Space.s4)) {
                    button
                    header(true)
                }
                .fixedSize()
            } else {
                HStack(spacing: hz(T.Space.s4)) {
                    header(false).frame(maxWidth: .infinity, alignment: .leading)
                    button
                }
                .padding(.horizontal, hz(T.Space.s8))
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: hz(48)) // web: h-12
    }

    private var nav: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
            ForEach(sections) { section in
                let items = visible(section.items)
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
                        if let title = section.title {
                            if collapsed {
                                Color.clear.frame(height: 1)
                                    .hzBoxShadow([], fill: .gradient(theme.gradients.groove), in: Rectangle())
                                    .padding(.horizontal, hz(T.Space.s8))
                                    .padding(.vertical, hz(8.5)) // web: my-[8.5px] (rail groove in a 18 tall slot)
                            } else {
                                Text(title)
                                    .hzFont(.caps(hz.type.xs))
                                    .foregroundStyle(theme.colors.fgSubtle)
                                    .padding(.horizontal, hz(T.Space.s10))
                                    .padding(.top, hz(T.Space.s12))
                                    .padding(.bottom, hz(T.Space.s4))
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }
                        ForEach(items) { item in rows(item, depth: 0) }
                    }
                    .hzAuditTag("sidebar.section.\(section.id)")
                }
            }
        }
        .padding(.horizontal, hz(T.Space.s8))
        .padding(.bottom, hz(T.Space.s8))
        .focusable(interactions: .edit)
        .focused($hasFocus)
        .hzFocusScopeItem($hasFocus)
        .focusEffectDisabled()
        .onKeyPress(phases: .down, action: handleKey)
        .onChange(of: hasFocus) { _, f in if !f { keyboardFocus = false } }
    }

    private func rows(_ item: HzSidebarItem, depth: Int) -> AnyView {
        let open = !collapsed && !item.children.isEmpty && openIds.contains(item.id)
        return AnyView(VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
            row(item, depth: depth, open: open)
            if open {
                ForEach(item.children) { child in rows(child, depth: depth + 1) }
            }
        })
    }

    private func row(_ item: HzSidebarItem, depth: Int, open: Bool) -> some View {
        let active = selection == item.id
        let lit = (highlighted ?? hovered) == item.id
        let shape = RoundedRectangle(cornerRadius: hz.radius.key)
        let hasKids = !item.children.isEmpty
        let fg = active || lit ? theme.colors.fg : theme.colors.fgMuted
        let content = HStack(spacing: hz(T.Space.s10)) {
            if let icon = item.icon {
                HzIconView(icon, size: 16).hzAuditTag("sidebar.row.icon")
            }
            if !collapsed {
                Text(item.label).lineLimit(1)
                    .hzFont(HzDesktopTextStyle(hz.type.base,
                                               weight: active ? T.Typography.Weight.medium : T.Typography.Weight.regular))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hzAuditTag("sidebar.row.label")
                switch item.badge {
                case .text(let text):
                    Text(text).hzFont(HzDesktopTextStyle(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
                case .shortcut(let keys):
                    HzKbd(keys)
                case nil:
                    EmptyView()
                }
                if hasKids {
                    HzIconView(.chevronRight, size: 14)
                        .foregroundStyle(theme.colors.fgSubtle)
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
            }
        }
        .foregroundStyle(fg)
        .padding(.leading, collapsed ? 0 : depth > 0 ? hz(T.Space.s32) : hz(T.Space.s10))
        .padding(.trailing, collapsed ? 0 : hz(T.Space.s10))
        .frame(maxWidth: .infinity, alignment: collapsed ? .center : .leading)
        .frame(height: sizes.listRow)
        .background { if active { shape.fill(theme.colors.selected) } }
        .background {
            if lit && !active {
                Color.clear.hzRaisedHighlight(in: shape).matchedGeometryEffect(id: "hz.glide", in: glide)
            }
        }
        .hzAuditTag("sidebar.row", radius: hz.radius.key)
        .hzFocusRing(hasFocus && keyboardFocus && focusId == item.id, in: shape)
        .contentShape(Rectangle())
        .onHover { inside in
            // Leaving a row clears the highlight only if no other row took it in the same pass, so moving
            // between rows glides instead of hiding and reappearing.
            if inside {
                withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d2)) { hovered = item.id }
            } else {
                DispatchQueue.main.async { if hovered == item.id { hovered = nil } }
            }
        }
        .onTapGesture {
            keyboardFocus = false
            focusId = item.id
            activate(item)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.label)
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
        .accessibilityValue(hasKids && !collapsed ? (open ? "expanded" : "collapsed") : "")
        .accessibilityAction { activate(item) }
        return Group {
            if collapsed { content.hzTooltip(item.label, side: .trailing) } else { content }
        }
    }

    private func activate(_ item: HzSidebarItem) {
        if !item.children.isEmpty && !collapsed {
            if openIds.contains(item.id) { openIds.remove(item.id) } else { openIds.insert(item.id) }
        } else {
            select(item.id)
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let items = flat
        guard !items.isEmpty else { return .ignored }
        keyboardFocus = true
        let cur = items.firstIndex { $0.id == (focusId ?? selection) }
        func go(_ i: Int) { focusId = items[max(0, min(items.count - 1, i))].id }
        switch press.key {
        case .downArrow: go(cur.map { $0 + 1 } ?? 0)
        case .upArrow: go(cur.map { $0 - 1 } ?? 0)
        case .home: go(0)
        case .end: go(items.count - 1)
        case .return, .space:
            guard let cur else { go(0); return .handled }
            activate(items[cur])
        case .rightArrow:
            guard let cur, !collapsed, !items[cur].children.isEmpty else { return .ignored }
            openIds.insert(items[cur].id)
        case .leftArrow:
            guard let cur, !collapsed else { return .ignored }
            if openIds.contains(items[cur].id) {
                openIds.remove(items[cur].id)
            } else if let parent = items.first(where: { $0.children.contains { $0.id == items[cur].id } }) {
                focusId = parent.id
            }
        default: return .ignored
        }
        return .handled
    }
}
#endif
