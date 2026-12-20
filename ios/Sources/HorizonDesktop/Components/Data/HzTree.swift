#if os(macOS)
import HorizonCore
import SwiftUI

/// Version-control status of a tree entry: the label colour (deleted is also struck through, ignored is subtle).
public enum HzTreeStatus: String, Sendable, CaseIterable { case none, modified, added, deleted, conflict, ignored }

/// One entry of an `HzTree` (web `TreeNode`). `children` non-empty makes it expandable. `badge` shows as a small
/// neutral `HzBadge` at the row's end; `labelMatches` emphasises those character spans of the label (web `Highlight`:
/// a search hit). `noIcon` leaves the row's icon slot out (web `noIcon`); such a row under a parent with an icon
/// starts its label on the parent's label.
public struct HzTreeNode: Identifiable, Sendable, Equatable {
    public var id: String
    public var label: String
    public var kind: HzFileKind
    public var icon: HzIcon?
    public var children: [HzTreeNode]
    public var status: HzTreeStatus
    public var meta: String?
    public var badge: String?
    public var disabled: Bool
    public var labelMatches: [Range<Int>]
    public var noIcon: Bool

    public init(_ id: String, label: String, kind: HzFileKind = .file, icon: HzIcon? = nil,
                children: [HzTreeNode] = [], status: HzTreeStatus = .none, meta: String? = nil,
                badge: String? = nil, disabled: Bool = false, labelMatches: [Range<Int>] = [],
                noIcon: Bool = false) {
        self.id = id
        self.label = label
        self.kind = kind
        self.icon = icon
        self.children = children
        self.status = status
        self.meta = meta
        self.badge = badge
        self.disabled = disabled
        self.labelMatches = labelMatches
        self.noIcon = noIcon
    }
}

extension HzTreeNode {
    private static let p = "kotlin-service/src/main/kotlin/com/horizonloop/billing"

    /// The web's demo project (`DEFAULT_NODES`).
    public static let demo: [HzTreeNode] = [
        HzTreeNode("kotlin-service", label: "kotlin-service", kind: .module, children: [
            HzTreeNode("kotlin-service/src", label: "src", kind: .folder, children: [
                HzTreeNode("kotlin-service/src/main", label: "main", kind: .folder, children: [
                    HzTreeNode("kotlin-service/src/main/kotlin", label: "kotlin", kind: .sourceFolder, children: [
                        HzTreeNode("\(p)/Application.kt", label: "Application.kt", kind: .kotlin),
                        HzTreeNode("\(p)/InvoiceService.kt", label: "InvoiceService.kt", kind: .kotlin,
                                   status: .modified),
                        HzTreeNode("\(p)/PaymentGateway.kt", label: "PaymentGateway.kt", kind: .kotlin,
                                   status: .added),
                        HzTreeNode("\(p)/LegacyClient.kt", label: "LegacyClient.kt", kind: .kotlin, status: .deleted),
                    ]),
                    HzTreeNode("kotlin-service/src/main/resources", label: "resources", kind: .resources, children: [
                        HzTreeNode("kotlin-service/src/main/resources/application.yaml", label: "application.yaml",
                                   kind: .yaml),
                    ]),
                ]),
                HzTreeNode("kotlin-service/src/test", label: "test", kind: .testFolder, children: [
                    HzTreeNode("kotlin-service/src/test/InvoiceServiceTest.kt", label: "InvoiceServiceTest.kt",
                               kind: .kotlin, status: .conflict),
                ]),
            ]),
            HzTreeNode("kotlin-service/build", label: "build", kind: .folder, children: [
                HzTreeNode("kotlin-service/build/classes", label: "classes", kind: .folder),
            ], status: .ignored),
            HzTreeNode("kotlin-service/build.config", label: "build.config", kind: .config),
            HzTreeNode("kotlin-service/README.md", label: "README.md", kind: .md),
        ]),
    ]
    /// The demo's expanded folders (`DEFAULT_EXPANDED`).
    public static let demoExpanded: Set<String> = [
        "kotlin-service", "kotlin-service/src", "kotlin-service/src/main", "kotlin-service/src/main/kotlin",
        "kotlin-service/src/main/resources",
    ]
    /// The demo's selected file (`DEFAULT_SELECTED`).
    public static let demoSelected = "\(p)/InvoiceService.kt"
}

/// File and project tree (web `Tree`): rows `sizes.row` tall indented 12 + 16 per level, a chevron, the file icon
/// (`showsIcons: false`, or a node's `noIcon`, leaves the icon slot out; a row without one under a row with one starts
/// its label on the parent's, web `childPad`), the label in its VCS colour, meta and badge
/// on the right; indent guides under open folders; a raised highlight under the hovered row; the selection in
/// `selected` (focused) or `selected-inactive` (`focused: false`).
/// Keyboard (selection follows focus): Up/Down, Home/End, Right opens or enters, Left closes or goes to the parent,
/// Return activates, Space selects, typing jumps to a matching label.
public struct HzTree: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let nodes: [HzTreeNode]
    let externalExpanded: Binding<Set<String>>?
    let externalSelected: Binding<String?>?
    let focused: Bool
    let indentGuides: Bool
    let showsIcons: Bool
    let highlighted: String?
    let label: String
    let onActivate: (HzTreeNode) -> Void
    let externalFocus: FocusState<Bool>.Binding?

    @State private var ownExpanded: Set<String>
    @State private var ownSelected: String?
    @State private var hovered: String?
    /// One raised highlight that glides from row to row (web `useGlide`).
    @Namespace private var glide
    @State private var keyboardFocus = false
    @State private var typed = (text: "", at: Date.distantPast)
    @FocusState private var ownFocus: Bool
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzStaticRendering) private var isStatic

    /// - Parameters:
    ///   - expanded / selected: controlled state; when nil the tree keeps its own, starting at the defaults.
    ///   - highlighted: pins the hover highlight on a row (static mocks and screenshots).
    ///   - accessibilityLabel: the tree's name (web `aria-label`).
    ///   - isFocused: the tree's keyboard focus, for a host that moves focus into it (a search field's Down arrow).
    public init(nodes: [HzTreeNode], expanded: Binding<Set<String>>? = nil, defaultExpanded: Set<String> = [],
                selected: Binding<String?>? = nil, defaultSelected: String? = nil, focused: Bool = true,
                indentGuides: Bool = true, showsIcons: Bool = true, highlighted: String? = nil,
                accessibilityLabel: String = "Tree", isFocused: FocusState<Bool>.Binding? = nil,
                onActivate: @escaping (HzTreeNode) -> Void = { _ in }) {
        self.nodes = nodes
        self.externalExpanded = expanded
        self.externalSelected = selected
        self.focused = focused
        self.indentGuides = indentGuides
        self.showsIcons = showsIcons
        self.highlighted = highlighted
        self.label = accessibilityLabel
        self.externalFocus = isFocused
        self.onActivate = onActivate
        _ownExpanded = State(initialValue: defaultExpanded)
        _ownSelected = State(initialValue: defaultSelected)
    }

    private var focus: FocusState<Bool>.Binding { externalFocus ?? $ownFocus }
    private var hasFocus: Bool { focus.wrappedValue }

    private var expanded: Set<String> { externalExpanded?.wrappedValue ?? ownExpanded }
    private var selected: String? { externalSelected?.wrappedValue ?? ownSelected }
    private func setExpanded(_ value: Set<String>) {
        if let externalExpanded { externalExpanded.wrappedValue = value } else { ownExpanded = value }
    }
    private func select(_ id: String) {
        if let externalSelected { externalSelected.wrappedValue = id } else { ownSelected = id }
    }

    struct Flat { let node: HzTreeNode; let depth: Int; let parent: String?; let pad: CGFloat; let y: CGFloat }
    struct Guide { let x: CGFloat; let top: CGFloat; let bottom: CGFloat }

    private func isOpen(_ node: HzTreeNode) -> Bool {
        !node.children.isEmpty && !node.disabled && expanded.contains(node.id)
    }

    /// The visible rows with their tops, and the indent guides.
    private func layout() -> ([Flat], [Guide]) {
        var rows: [Flat] = []
        var guides: [Guide] = []
        var y: CGFloat = 0
        func walk(_ list: [HzTreeNode], _ depth: Int, _ parent: HzTreeNode?, _ parentPad: CGFloat) {
            for (i, node) in list.enumerated() {
                if depth == 0 && i > 0 { y += 1 } // web: gap-px between top-level entries
                let pad = Self.childPad(parentPad, parentIcon: parent.map(hasIcon) ?? false, node: node)
                rows.append(Flat(node: node, depth: depth, parent: parent?.id, pad: pad, y: y))
                y += sizes.row
                if isOpen(node) {
                    let top = y
                    walk(node.children, depth + 1, node, pad)
                    guides.append(Guide(x: hz(pad + 8), top: top, bottom: y))
                }
            }
        }
        walk(nodes, 0, nil, Self.rootParentPad)
        return (rows, guides)
    }

    private func hasIcon(_ node: HzTreeNode) -> Bool { showsIcons && !node.noIcon }

    /// The parent padding of the root rows: they start 12 in (web `INDENT_BASE`).
    static let rootParentPad: CGFloat = 12 - 16

    /// Web `childPad`: a row's start padding, one 16 step past its parent row's `parentPad`. A row without an icon
    /// under a parent with one goes 6 further (a 16 icon and its 6 gap, less the step), so its label starts on the
    /// parent's label.
    static func childPad(_ parentPad: CGFloat, parentIcon: Bool, node: HzTreeNode) -> CGFloat {
        parentPad + 16 + (parentIcon && node.noIcon ? 16 + 6 - 16 : 0)
    }

    public var body: some View {
        let (rows, guides) = layout()
        ZStack(alignment: .topLeading) {
            if indentGuides {
                ForEach(Array(guides.enumerated()), id: \.offset) { _, g in
                    theme.colors.lineSoft.frame(width: 1, height: g.bottom - g.top).offset(x: g.x, y: g.top)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.node.id) { index, flat in
                    row(flat).padding(.top, flat.depth == 0 && index > 0 ? 1 : 0)
                }
            }
        }
        .padding(hz(T.Space.s6))
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .focusable(interactions: .edit)
        .focused(focus)
        .hzFocusScopeItem(focus)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { press in handleKey(press, rows) }
        .onChange(of: hasFocus) { _, f in if !f { keyboardFocus = false } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func row(_ flat: Flat) -> some View {
        let node = flat.node
        let open = isOpen(node)
        let isSel = selected == node.id
        let lit = !node.disabled && (highlighted ?? hovered) == node.id
        let shape = RoundedRectangle(cornerRadius: hz.radius.chip)
        let color: Color = {
            switch node.status {
            case .none: return theme.colors.fg
            case .modified: return theme.colors.vcsModified
            case .added: return theme.colors.vcsAdded
            case .deleted: return theme.colors.vcsDeleted
            case .conflict: return theme.colors.vcsConflict
            case .ignored: return theme.colors.fgSubtle
            }
        }()
        return HStack(spacing: hz(T.Space.s6)) {
            Group {
                if !node.children.isEmpty {
                    HzIconView(.chevronRight, size: 12)
                        .foregroundStyle(theme.colors.fgSubtle)
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .frame(width: hz(16), height: hz(16))
                        .contentShape(Rectangle())
                        .onTapGesture { if !node.disabled { toggle(node.id, !open) } }
                } else {
                    Color.clear.frame(width: hz(16), height: hz(16))
                }
            }
            if hasIcon(node) {
                Group {
                    if let icon = node.icon {
                        HzIconView(icon, size: 16)
                    } else {
                        HzFileIcon(open && node.kind == .folder ? .folderOpen : node.kind)
                    }
                }
                .hzAuditTag("tree.icon")
            }
            labelText(node).strikethrough(node.status == .deleted).lineLimit(1)
                .hzFont(HzDesktopTextStyle(hz.type.base))
                .foregroundStyle(color)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hzAuditTag("tree.label")
            if let meta = node.meta {
                Text(meta).hzFont(HzDesktopTextStyle(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
            }
            if let badge = node.badge {
                HzBadge(badge, tone: .neutral, size: .sm)
            }
        }
        .padding(.leading, hz(flat.pad))
        .padding(.trailing, hz(T.Space.s8))
        .frame(height: sizes.row)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isSel { shape.fill(focused ? theme.colors.selected : theme.colors.selectedInactive) }
        }
        .background {
            if lit {
                Color.clear.hzRaisedHighlight(in: shape).matchedGeometryEffect(id: "hz.glide", in: glide)
            }
        }
        .hzAuditTag("tree.row", radius: hz.radius.chip)
        .hzFocusRing(isSel && hasFocus && keyboardFocus, in: shape)
        .hzDisabledLook(node.disabled)
        .contentShape(Rectangle())
        .onHover { inside in
            // Leaving a row clears the highlight only if no other row took it in the same pass, so moving
            // between rows glides instead of hiding and reappearing.
            if inside {
                withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d2)) { hovered = node.id }
            } else {
                DispatchQueue.main.async { if hovered == node.id { hovered = nil } }
            }
        }
        .gesture(TapGesture(count: 2).onEnded {
            guard !node.disabled else { return }
            if !node.children.isEmpty { toggle(node.id, !open) }
            onActivate(node)
        })
        .simultaneousGesture(TapGesture().onEnded {
            guard !node.disabled else { return }
            keyboardFocus = false
            focus.wrappedValue = true
            select(node.id)
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(node.status == .none ? node.label : "\(node.label) (\(node.status.rawValue))")
        .accessibilityAddTraits(isSel ? [.isSelected, .isButton] : .isButton)
        .accessibilityValue(node.children.isEmpty ? "" : open ? "expanded" : "collapsed")
    }

    /// The label, its `labelMatches` spans semibold and underlined in the success colour (web `Highlight`).
    private func labelText(_ node: HzTreeNode) -> Text {
        guard !node.labelMatches.isEmpty else { return Text(node.label) }
        let chars = Array(node.label)
        let strong = HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.semibold).font
        var text = Text("")
        var at = 0
        for r in node.labelMatches {
            let lo = min(max(r.lowerBound, at), chars.count), hi = min(r.upperBound, chars.count)
            guard lo < hi else { continue }
            if lo > at { text = text + Text(String(chars[at..<lo])) }
            text = text + Text(String(chars[lo..<hi])).font(strong).underline(true, color: theme.colors.success)
            at = hi
        }
        if at < chars.count { text = text + Text(String(chars[at...])) }
        return text
    }

    private func toggle(_ id: String, _ open: Bool) {
        var set = expanded
        if open { set.insert(id) } else { set.remove(id) }
        if isStatic { setExpanded(set) } else { withAnimation(.easeOut(duration: 0.15)) { setExpanded(set) } }
    }

    private func handleKey(_ press: KeyPress, _ rows: [Flat]) -> KeyPress.Result {
        if press.modifiers.contains(.command) || press.modifiers.contains(.control) || press.modifiers.contains(.option) {
            return .ignored
        }
        let visible = rows.map { flat in
            HzTreeKeyboard.Row(id: flat.node.id, label: flat.node.label, parent: flat.parent,
                               hasChildren: !flat.node.children.isEmpty, isOpen: isOpen(flat.node),
                               isDisabled: flat.node.disabled)
        }
        guard visible.contains(where: { !$0.isDisabled }) else { return .ignored }
        keyboardFocus = true
        if let effect = HzTreeKeyboard.effect(of: press.key, rows: visible, selected: selected) {
            switch effect {
            case .select(let id): select(id)
            case .setOpen(let id, let open): toggle(id, open)
            case .activate(let id): if let node = rows.first(where: { $0.node.id == id })?.node { onActivate(node) }
            case .none: break
            }
            return .handled
        }
        guard visible.contains(where: { $0.id == selected && !$0.isDisabled }) else { return .ignored }
        let ch = press.characters.lowercased()
        guard ch.count == 1, ch.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return .ignored }
        let now = Date()
        typed.text = now.timeIntervalSince(typed.at) > 0.7 ? ch : typed.text + ch
        typed.at = now
        if let hit = HzTreeKeyboard.typeahead(typed.text, rows: visible, selected: selected) { select(hit) }
        return .handled
    }
}

/// The keyboard rules of `HzTree` (web `Tree` `onKeyDown`) over its visible rows; selection follows focus.
public enum HzTreeKeyboard {
    /// One visible row, top to bottom.
    public struct Row: Equatable, Sendable {
        public let id: String
        public let label: String
        public let parent: String?
        public let hasChildren: Bool
        public let isOpen: Bool
        public let isDisabled: Bool

        public init(id: String, label: String, parent: String? = nil, hasChildren: Bool = false,
                    isOpen: Bool = false, isDisabled: Bool = false) {
            self.id = id
            self.label = label
            self.parent = parent
            self.hasChildren = hasChildren
            self.isOpen = isOpen
            self.isDisabled = isDisabled
        }
    }

    /// What a key does.
    public enum Effect: Equatable, Sendable {
        case select(String)
        case setOpen(String, Bool)
        case activate(String)
        /// Handled, nothing changes (Space on a row, Right on an open group with no enabled first child).
        case none
    }

    /// The visible rows of `nodes` with `expanded` groups open, in order.
    public static func rows(_ nodes: [HzTreeNode], expanded: Set<String>) -> [Row] {
        var out: [Row] = []
        func walk(_ list: [HzTreeNode], _ parent: String?) {
            for node in list {
                let open = !node.children.isEmpty && !node.disabled && expanded.contains(node.id)
                out.append(Row(id: node.id, label: node.label, parent: parent, hasChildren: !node.children.isEmpty,
                               isOpen: open, isDisabled: node.disabled))
                if open { walk(node.children, node.id) }
            }
        }
        walk(nodes, nil)
        return out
    }

    /// The effect of `key` with `selected` the current row: Up/Down move over the enabled rows (from nothing: the
    /// first), Home/End jump to the ends; Right opens a closed group or enters an open one; Left closes an open group
    /// or goes to the parent; Return activates; Space selects the first row when nothing is selected. Nil for keys
    /// the rules leave alone (typing jumps by `typeahead`).
    public static func effect(of key: KeyEquivalent, rows: [Row], selected: String?) -> Effect? {
        let enabled = rows.filter { !$0.isDisabled }
        guard !enabled.isEmpty else { return nil }
        let cur = enabled.firstIndex { $0.id == selected }
        func at(_ i: Int) -> Effect { .select(enabled[max(0, min(enabled.count - 1, i))].id) }
        switch key {
        case .downArrow: return at(cur.map { $0 + 1 } ?? 0)
        case .upArrow: return at(cur.map { $0 - 1 } ?? 0)
        case .home: return at(0)
        case .end: return at(enabled.count - 1)
        default: break
        }
        guard let cur else { return key == .return || key == .space ? at(0) : nil }
        let row = enabled[cur]
        switch key {
        case .rightArrow:
            if row.hasChildren && !row.isOpen { return .setOpen(row.id, true) }
            if row.hasChildren, let i = rows.firstIndex(where: { $0.id == row.id }), i + 1 < rows.count,
               !rows[i + 1].isDisabled { return .select(rows[i + 1].id) }
            return Effect.none
        case .leftArrow:
            if row.hasChildren && row.isOpen { return .setOpen(row.id, false) }
            if let parent = row.parent { return .select(parent) }
            return Effect.none
        case .return: return .activate(row.id)
        case .space: return Effect.none
        default: return nil
        }
    }

    /// The row typing `typed` (lowercased) jumps to: the next enabled row whose label starts with it, searching after
    /// the current row for a first character (so repeating it cycles) and from the current row while a word builds.
    public static func typeahead(_ typed: String, rows: [Row], selected: String?) -> String? {
        let enabled = rows.filter { !$0.isDisabled }
        guard let cur = enabled.firstIndex(where: { $0.id == selected }) else { return nil }
        let start = min(cur + (typed.count == 1 ? 1 : 0), enabled.count)
        let order = enabled[start...] + enabled[..<start]
        return order.first { $0.label.lowercased().hasPrefix(typed) }?.id
    }
}
#endif
