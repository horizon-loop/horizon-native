#if os(macOS)
import HorizonCore
import SwiftUI

/// One page or group of an `HzSettingsLayout` tree (web `SettingsNode`); `badge` shows as a small neutral badge.
/// `icon` is drawn before the label like an `HzTree` row's icon (16, 6 from the label, the row's text colour); a node
/// without one keeps no icon slot.
public struct HzSettingsNode: Identifiable, Sendable, Equatable {
    public var id: String
    public var label: String
    public var children: [HzSettingsNode]
    public var badge: String?
    public var icon: HzIcon?

    public init(_ id: String, label: String, children: [HzSettingsNode] = [], badge: String? = nil,
                icon: HzIcon? = nil) {
        self.id = id
        self.label = label
        self.children = children
        self.badge = badge
        self.icon = icon
    }
}

extension HzSettingsNode {
    /// The web's default tree (`DEFAULT_TREE`): Workspace, Editor, Extensions, Source control, Build and Apollo.
    public static let demo: [HzSettingsNode] = [
        HzSettingsNode("workspace", label: "Workspace", children: [
            HzSettingsNode("workspace-appearance", label: "Appearance"),
            HzSettingsNode("workspace-shortcuts", label: "Shortcuts"),
        ]),
        HzSettingsNode("editor", label: "Editor", children: [
            HzSettingsNode("editor-general", label: "General"),
            HzSettingsNode("editor-font", label: "Font"),
            HzSettingsNode("editor-theme", label: "Theme"),
            HzSettingsNode("editor-formatting", label: "Formatting"),
        ]),
        HzSettingsNode("extensions", label: "Extensions", badge: "12"),
        HzSettingsNode("source", label: "Source control", children: [
            HzSettingsNode("source-git", label: "Git"),
            HzSettingsNode("source-remotes", label: "Remotes"),
        ]),
        HzSettingsNode("build", label: "Build"),
        HzSettingsNode("apollo", label: "Apollo", children: [
            HzSettingsNode("apollo-models", label: "Models"),
            HzSettingsNode("apollo-context", label: "Context"),
            HzSettingsNode("apollo-permissions", label: "Permissions"),
        ]),
    ]

    /// The web's default page (`DEFAULT_SELECTED`): Apollo › Models.
    public static let demoSelected = "apollo-models"
}

/// The settings tree's rules (web `SettingsLayout` helpers): groups, breadcrumb paths and search filtering.
public enum HzSettingsTree {
    /// The ids of every node with children, depth first.
    public static func groupIDs(_ nodes: [HzSettingsNode]) -> [String] {
        nodes.flatMap { $0.children.isEmpty ? [] : [$0.id] + groupIDs($0.children) }
    }

    static func groupIDs(_ nodes: [HzTreeNode]) -> [String] {
        nodes.flatMap { $0.children.isEmpty ? [] : [$0.id] + groupIDs($0.children) }
    }

    /// The labels from the root down to node `id` (the page title's breadcrumb), nil when it is not in the tree.
    public static func path(to id: String, in nodes: [HzSettingsNode]) -> [String]? {
        for node in nodes {
            if node.id == id { return [node.label] }
            if let hit = path(to: id, in: node.children) { return [node.label] + hit }
        }
        return nil
    }

    /// The tree rows for `query` (trimmed by the caller): every node when it is empty; otherwise the nodes that
    /// fuzzy-match it, have a matching descendant, or sit under a matching node, with the matched characters marked.
    public static func filter(_ nodes: [HzSettingsNode], query: String) -> [HzTreeNode] {
        filter(nodes, query, underMatch: false)
    }

    private static func filter(_ nodes: [HzSettingsNode], _ query: String, underMatch: Bool) -> [HzTreeNode] {
        nodes.compactMap { node in
            let match = query.isEmpty ? nil : HzFuzzy.match(query, in: node.label)
            let kids = filter(node.children, query, underMatch: underMatch || match != nil)
            if !query.isEmpty && !underMatch && match == nil && kids.isEmpty { return nil }
            return HzTreeNode(node.id, label: node.label, icon: node.icon, children: kids, badge: node.badge,
                              labelMatches: match?.ranges ?? [], noIcon: node.icon == nil)
        }
    }
}

/// Settings window body (web `SettingsLayout`), a surface card (elevation 1, card radius):
/// - left, a 240 panel-coloured column: the small search field 10 in, then the page tree (icons only where a node
///   has one, no indent guides). Typing filters the tree (fuzzy, matches marked) and shows every group open; Down
///   moves into the tree;
///   nothing found shows "No settings match". The tree keeps its own expanded groups (all open at first).
/// - right, the page: a 48 header 24 in with the breadcrumb title (lg semibold; parents muted, " › " subtle) and the
///   warning "Modified" badge 10 after it while `isModified`; the page content (scrolling; 24 in, 8 from the
///   header); a 56 footer under a hairline with Cancel (ghost), Apply (secondary, enabled while modified) and OK
///   (primary), 8 apart at the trailing end, 24 in.
public struct HzSettingsLayout<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let tree: [HzSettingsNode]
    let externalSelected: Binding<String>?
    let externalSearch: Binding<String>?
    let isModified: Bool
    let searchState: HzControlState?
    let onCancel: () -> Void
    let onApply: () -> Void
    let onOK: () -> Void
    let content: (String) -> Content

    @State private var ownSelected: String
    @State private var ownSearch = ""
    @State private var open: Set<String>
    @State private var known: Set<String>
    @FocusState private var treeFocused: Bool
    @Environment(\.hzDesktopTheme) private var theme

    /// - Parameters:
    ///   - selected / search: controlled state; nil keeps it inside, starting at `defaultSelected` (else the first
    ///     node) and an empty search.
    ///   - isModified: shows the Modified badge and enables Apply.
    ///   - searchState: the search field's static look (mocks and still renders).
    ///   - content: the page for the selected node id.
    public init(tree: [HzSettingsNode], selected: Binding<String>? = nil, defaultSelected: String? = nil,
                search: Binding<String>? = nil, isModified: Bool = false, searchState: HzControlState? = nil,
                onCancel: @escaping () -> Void = {}, onApply: @escaping () -> Void = {},
                onOK: @escaping () -> Void = {}, @ViewBuilder content: @escaping (String) -> Content) {
        self.tree = tree
        self.externalSelected = selected
        self.externalSearch = search
        self.isModified = isModified
        self.searchState = searchState
        self.onCancel = onCancel
        self.onApply = onApply
        self.onOK = onOK
        self.content = content
        let groups = Set(HzSettingsTree.groupIDs(tree))
        _ownSelected = State(initialValue: defaultSelected ?? tree.first?.id ?? "")
        _open = State(initialValue: groups)
        _known = State(initialValue: groups)
    }

    private var selectedBinding: Binding<String> { externalSelected ?? $ownSelected }
    private var searchBinding: Binding<String> { externalSearch ?? $ownSearch }

    /// The aside's width (web `w-60`).
    static var asideWidth: CGFloat { 240 }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        HStack(spacing: 0) {
            aside
            page
        }
        .clipShape(shape)
        .hzBoxShadow(theme.shadows.elevation1, fill: .color(theme.colors.surface), in: shape)
        .hzAuditTag("settings", radius: hz.radius.card)
        .onChange(of: HzSettingsTree.groupIDs(tree)) { _, groups in
            // Groups that appear when `tree` changes start open; ones the user closed stay closed.
            let fresh = Set(groups).subtracting(known)
            known.formUnion(fresh)
            open.formUnion(fresh)
        }
    }

    // MARK: Aside

    private var aside: some View {
        let query = searchBinding.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let nodes = HzSettingsTree.filter(tree, query: query)
        return VStack(spacing: 0) {
            HzTextField("Search settings", text: searchBinding, size: .sm, state: searchState, leading: .search,
                        clearable: true)
                .onKeyPress(.downArrow) {
                    guard !nodes.isEmpty else { return .ignored }
                    treeFocused = true
                    return .handled
                }
                .hzAuditTag("settings.search.field")
                .padding(hz(T.Space.s10))
                .hzAuditTag("settings.search")
            HzScrollArea {
                if !nodes.isEmpty {
                    HzTree(nodes: nodes, expanded: expandedBinding(query: query, nodes: nodes),
                           selected: Binding(get: { selectedBinding.wrappedValue },
                                             set: { if let id = $0 { selectedBinding.wrappedValue = id } }),
                           indentGuides: false, accessibilityLabel: "Settings pages",
                           isFocused: $treeFocused)
                } else if !query.isEmpty {
                    Text("No settings match \u{201C}\(query)\u{201D}")
                        .hzFont(HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(theme.colors.fgSubtle)
                        .padding(.horizontal, hz(T.Space.s16))
                        .padding(.vertical, hz(T.Space.s12))
                }
            }
        }
        .frame(width: hz(Self.asideWidth))
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.colors.panel)
        .hzAuditTag("settings.aside")
    }

    /// While searching every group of the result shows open and toggles are ignored (web: `shownGroups`).
    private func expandedBinding(query: String, nodes: [HzTreeNode]) -> Binding<Set<String>> {
        if query.isEmpty { return $open }
        let all = Set(HzSettingsTree.groupIDs(nodes))
        return Binding(get: { all }, set: { _ in })
    }

    // MARK: Page

    private var page: some View {
        VStack(spacing: 0) {
            header
            HzScrollArea {
                content(selectedBinding.wrappedValue)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .hzAuditTag("settings.content.body")
                    .padding(.horizontal, hz(T.Space.s24))
                    .padding(.top, hz(T.Space.s8))
                    .padding(.bottom, hz(T.Space.s24))
            }
            .hzAuditTag("settings.content")
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var header: some View {
        let path = HzSettingsTree.path(to: selectedBinding.wrappedValue, in: tree) ?? []
        return HStack(spacing: hz(T.Space.s10)) {
            title(path)
                .hzFont(HzDesktopTextStyle(hz.type.lg, weight: T.Typography.Weight.semibold))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(path.joined(separator: ", "))
                .hzAuditTag("settings.title")
            if isModified {
                HzBadge("Modified", tone: .warning, size: .sm).hzAuditTag("settings.modified")
            }
        }
        .hzAuditTag("settings.header.content")
        .padding(.horizontal, hz(T.Space.s24))
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: hz(48)) // web: h-12
        .hzAuditTag("settings.header")
    }

    private func title(_ path: [String]) -> Text {
        var text = Text("")
        for (i, part) in path.enumerated() {
            if i > 0 { text = text + Text(" \u{203A} ").foregroundStyle(theme.colors.fgSubtle) }
            text = text + Text(part).foregroundStyle(i < path.count - 1 ? theme.colors.fgMuted : theme.colors.fg)
        }
        return text
    }

    private var footer: some View {
        HStack(spacing: hz(T.Space.s8)) {
            HzButton("Cancel", variant: .ghost, action: onCancel)
            HzButton("Apply", variant: .secondary, action: onApply).disabled(!isModified)
            HzButton("OK", variant: .primary, action: onOK)
        }
        .hzAuditTag("settings.footer.content")
        .padding(.horizontal, hz(T.Space.s24))
        .frame(maxWidth: .infinity, alignment: .trailing)
        .frame(height: hz(56)) // web: h-14
        .overlay(alignment: .top) { theme.colors.line.frame(height: 1) }
        .hzAuditTag("settings.footer")
    }
}
#endif
