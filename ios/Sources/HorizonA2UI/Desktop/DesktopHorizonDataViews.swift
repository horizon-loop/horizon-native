#if os(macOS)
import A2UICore
import A2UISwiftUI
import HorizonCore
import HorizonDesktop
import JSONSchema
import SwiftUI

// HorizonUI data display: Badge, Tag, ResourceChip, Avatar, AvatarStack, StatusPill, DeltaPill, Stat, Sparkline,
// PropertyGrid, Timeline, Tree, ResourceTable, DataGrid.

private typealias T = HzDesktopTokens

/// `Badge`: HzBadge.
struct DesktopBadge: View {
    let node: Node

    var body: some View {
        HzBadge(node.string(for: "label") ?? "", tone: DesktopProps.tone(node.string(for: "tone")) ?? .accent,
                variant: node.string(for: "variant").flatMap(HzBadgeVariant.init(rawValue:)) ?? .soft,
                size: node.string(for: "size").flatMap(HzBadgeSize.init(rawValue:)) ?? .md,
                icon: DesktopProps.icon(node.string(for: "icon")))
    }
}

/// `Tag`: a neutral chip with an optional categorical dot, icon and remove button (`onRemove`).
struct DesktopTag: View {
    let node: Node

    var body: some View {
        DesktopTagChip(label: node.string(for: "label") ?? "", color: node.string(for: "color"),
                       icon: node.string(for: "icon"),
                       onRemove: node.a2uiHasAction("onRemove") ? { node.a2uiPerform("onRemove") } : nil)
    }
}

/// The web `Tag`: 22 high, hover-2 capsule, text sm muted, 12 glyphs.
struct DesktopTagChip: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let label: String
    var color: String?
    var icon: String?
    var onRemove: (() -> Void)?
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HStack(spacing: hz(T.Space.s4)) {
            if let color { Circle().fill(DesktopProps.category(color, theme.colors)).frame(width: hz(6), height: hz(6)) }
            if let icon { DesktopGlyph(name: icon, size: hz(12)) }
            Text(label).lineLimit(1)
            if let onRemove {
                HzPressable(action: onRemove) { interaction in
                    HzIconView(.close, size: 12)
                        .foregroundStyle(interaction.isHovered ? theme.colors.fg : theme.colors.fgSubtle)
                        .frame(width: hz(14), height: hz(14))
                        .hzFocusRing(interaction.isFocused, in: Circle())
                }
                .padding(.trailing, -hz(T.Space.s2))
                .accessibilityLabel("Remove \(label)")
            }
        }
        .hzFont(HzDesktopTextStyle(hz.type.sm))
        .foregroundStyle(theme.colors.fgMuted)
        .padding(.horizontal, hz(T.Space.s10))
        .frame(height: hz(22))
        .background(Capsule().fill(theme.colors.hover2))
        .fixedSize()
    }
}

/// `ResourceChip`: a keycap chip with a categorical monogram (or the avatar image) and the name; `onClick` makes
/// it a button.
struct DesktopResourceChip: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let name = node.string(for: "name") ?? ""
        if node.a2uiHasAction("onClick") {
            HzPressable(isEnabled: !node.a2uiDisabled, cursor: .pointer, action: { node.a2uiPerform("onClick") }) { interaction in
                chip(name, hovered: interaction.isHovered, down: interaction.isPressed)
                    .hzFocusRing(interaction.isFocused, in: Capsule())
                    .hzDisabledLook(!interaction.isEnabled)
            }
            .accessibilityLabel(name)
        } else {
            chip(name, hovered: false, down: false).accessibilityElement(children: .combine)
        }
    }

    private func chip(_ name: String, hovered: Bool, down: Bool) -> some View {
        let tile = RoundedRectangle(cornerRadius: hz.radius.chip)
        return HStack(spacing: hz(T.Space.s6)) {
            ZStack {
                tile.fill(DesktopProps.category(node.string(for: "color") ?? "cat-2", theme.colors))
                Text(node.string(for: "monogram") ?? HzAvatar.initials(name))
                    .font(.custom(HzDesktopTextStyle(hz.type.xs).postScriptName, size: hz(9)).weight(.semibold))
                    .foregroundStyle(theme.colors.onFill)
                if let url = node.string(for: "avatarUrl").flatMap(URL.init(string:)) {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                }
            }
            .frame(width: hz(20), height: hz(20))
            .clipShape(tile)
            Text(name).hzFont(HzDesktopTextStyle(hz.type.sm)).foregroundStyle(theme.colors.fg).lineLimit(1)
        }
        .padding(.leading, hz(T.Space.s2))
        .padding(.trailing, hz(T.Space.s8))
        .frame(height: hz(24))
        .hzKeycap(hovered: hovered, down: down, in: Capsule())
        .fixedSize()
    }
}

/// `Avatar`: HzAvatar; a `src` image covers the initials once it loads.
struct DesktopAvatar: View {
    let node: Node

    var body: some View {
        DesktopAvatarFace(name: node.string(for: "name") ?? "", src: node.string(for: "src"),
                          size: CGFloat(node.int(for: "size") ?? 24),
                          status: node.string(for: "status").flatMap(HzAvatarStatus.init(rawValue:)),
                          bot: node.bool(for: "bot") ?? false)
    }
}

struct DesktopAvatarFace: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let name: String
    var src: String?
    var size: CGFloat
    var status: HzAvatarStatus?
    var bot = false

    var body: some View {
        HzAvatar(name, size: size, status: status, bot: bot)
            .overlay {
                if let url = src.flatMap(URL.init(string:)) {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill().frame(width: hz(size), height: hz(size)).clipShape(Circle())
                    } placeholder: { Color.clear }
                    .allowsHitTesting(false)
                }
            }
    }
}

/// `AvatarStack`: up to `max` (3) avatars overlapping by 6 with a surface ring, then a +N counter.
struct DesktopAvatarStack: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let people = node.a2uiItems("people")
        let limit = max(node.int(for: "max") ?? 3, 0)
        let size = CGFloat(node.int(for: "size") ?? 24)
        let extra = people.count - min(limit, people.count)
        HStack(spacing: hz(-6)) {
            ForEach(Array(people.prefix(limit).enumerated()), id: \.offset) { _, person in
                DesktopAvatarFace(name: person["name"]?.stringValue ?? "", src: person["src"]?.stringValue, size: size)
                    .background(Circle().fill(theme.colors.surface).padding(hz(-2)))
            }
            if extra > 0 {
                Text("+\(extra)")
                    .font(.custom(HzDesktopTextStyle(hz.type.xs).postScriptName, size: max(size * 0.4, 8)).weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(theme.colors.fgMuted)
                    .frame(width: hz(size), height: hz(size))
                    .background(Circle().fill(theme.colors.hover2))
                    .background(Circle().fill(theme.colors.surface).padding(hz(-2)))
                    .accessibilityLabel("\(extra) more")
            }
        }
        .fixedSize()
        .accessibilityElement(children: .contain)
    }
}

/// `StatusPill`: HzStatusPill.
struct DesktopStatusPill: View {
    let node: Node

    var body: some View {
        HzStatusPill(node.string(for: "status").flatMap(HzStatusPillStatus.init(rawValue:)) ?? .ok,
                     label: node.string(for: "label"), detail: node.string(for: "detail"))
    }
}

/// `DeltaPill`: HzDeltaPill.
struct DesktopDeltaPill: View {
    let node: Node

    var body: some View {
        HzDeltaPill(value: node.string(for: "value"), delta: node.double(for: "delta") ?? 0,
                    tone: DesktopProps.tone(node.string(for: "tone")))
    }
}

/// `Stat`: HzStat.
struct DesktopStat: View {
    let node: Node

    var body: some View {
        HzStat(label: node.string(for: "label"), value: node.string(for: "value") ?? "—",
               delta: node.double(for: "delta"), unit: node.string(for: "unit"),
               spark: DesktopProps.numbers(node.a2uiJSON("spark")), tone: DesktopProps.tone(node.string(for: "tone")),
               icon: DesktopProps.icon(node.string(for: "icon")))
    }
}

/// `Sparkline`: HzSparkline filling the width.
struct DesktopSparkline: View {
    let node: Node

    var body: some View {
        HzSparkline(DesktopProps.numbers(node.a2uiJSON("data")), width: .fill,
                    height: CGFloat(node.double(for: "height") ?? 32),
                    tone: DesktopProps.tone(node.string(for: "tone")) ?? .accent, area: node.bool(for: "area") ?? true,
                    animate: node.bool(for: "animate") ?? true,
                    label: node.explicitAccessibilityAttributes?.label ?? "Trend")
    }
}

/// `PropertyGrid`: key (2/5, muted) and value rows on hairlines, grouped under caps headers that toggle their rows
/// when `collapsibleGroups`.
struct DesktopPropertyGrid: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @State private var closed: Set<String> = []
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes

    private struct RowGroup: Identifiable {
        let name: String?
        var rows: [JSONValue]
        var id: String { name ?? "" }
    }

    var body: some View {
        var groups: [RowGroup] = []
        for row in node.a2uiItems("rows") {
            let name = row["group"]?.stringValue
            if let index = groups.firstIndex(where: { $0.name == name }) {
                groups[index].rows.append(row)
            } else {
                groups.append(RowGroup(name: name, rows: [row]))
            }
        }
        let collapsible = node.bool(for: "collapsibleGroups") ?? false
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(groups) { group in
                if let name = group.name {
                    header(name, collapsible: collapsible)
                }
                if group.name == nil || !collapsible || !closed.contains(group.id) {
                    ForEach(Array(group.rows.enumerated()), id: \.offset) { _, row in rowView(row) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func header(_ name: String, collapsible: Bool) -> some View {
        let label = HStack(spacing: hz(T.Space.s4)) {
            if collapsible {
                HzIconView(closed.contains(name) ? .chevronRight : .chevronDown, size: 12)
            }
            Text(name)
                .hzFont(HzDesktopTextStyle.caps(hz.type.xs))
            Spacer(minLength: 0)
        }
        .foregroundStyle(theme.colors.fgSubtle)
        .padding(.horizontal, hz(T.Space.s8))
        .frame(height: sizes.row)
        .overlay(alignment: .bottom) { theme.colors.line.frame(height: 1) }
        if collapsible {
            HzPressable(action: { closed.formSymmetricDifference([name]) }) { _ in label.contentShape(Rectangle()) }
                .accessibilityLabel(name)
                .accessibilityValue(closed.contains(name) ? "collapsed" : "expanded")
        } else {
            label.accessibilityAddTraits(.isHeader)
        }
    }

    private func rowView(_ row: JSONValue) -> some View {
        let mono = row["mono"]?.boolValue ?? false
        return DesktopKeyValueRow(keyFraction: 0.4, spacing: hz(T.Space.s12)) {
            Text(row["key"]?.stringValue ?? "").foregroundStyle(theme.colors.fgMuted).lineLimit(1)
            Text(row["value"].map(DesktopProps.display) ?? "")
                .hzFont(HzDesktopTextStyle(hz.type.base, family: mono ? .mono : .sans))
                .monospacedDigit()
                .foregroundStyle(theme.colors.fg)
                .lineLimit(1)
        }
        .hzFont(HzDesktopTextStyle(hz.type.base))
        .padding(.horizontal, hz(T.Space.s8))
        .frame(height: sizes.row)
        .overlay(alignment: .bottom) { theme.colors.line.frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

/// Two cells: the first takes `keyFraction` of the width (web `w-2/5`), the second the rest after `spacing`.
struct DesktopKeyValueRow: Layout {
    let keyFraction: CGFloat
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }.reduce(spacing, +),
                      height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let keyWidth = bounds.width * keyFraction
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            let width = index == 0 ? keyWidth : max(bounds.maxX - x, 0)
            subview.place(at: CGPoint(x: x, y: bounds.midY), anchor: .leading,
                          proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + spacing
        }
    }
}

/// `Timeline`: status nodes (16) on a 1pt rail; title md medium with a mono time, description sm muted.
struct DesktopTimeline: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let items = node.a2uiItems("items")
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let status = item["status"]?.stringValue ?? "pending"
                HStack(alignment: .top, spacing: hz(T.Space.s12)) {
                    mark(status, icon: item["icon"]?.stringValue).padding(.top, hz(2))
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline, spacing: hz(T.Space.s12)) {
                            Text(item["title"]?.stringValue ?? "")
                                .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.medium))
                                .foregroundStyle(status == "pending" ? theme.colors.fgMuted : theme.colors.fg)
                            Spacer(minLength: 0)
                            if let time = item["time"]?.stringValue {
                                Text(time).hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono)).monospacedDigit()
                                    .foregroundStyle(theme.colors.fgSubtle)
                            }
                        }
                        if let description = item["description"]?.stringValue {
                            Text(description).hzFont(HzDesktopTextStyle(hz.type.sm)).foregroundStyle(theme.colors.fgMuted)
                        }
                    }
                }
                .padding(.bottom, index < items.count - 1 ? hz(T.Space.s20) : 0)
                .background(alignment: .topLeading) {
                    if index < items.count - 1 {
                        theme.colors.line.frame(width: 1).padding(.top, hz(16)).offset(x: hz(7.5))
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func mark(_ status: String, icon: String?) -> some View {
        let glyph: String? = icon ?? (status == "done" ? "Check" : status == "error" ? "Close" : nil)
        ZStack {
            switch status {
            case "done": Circle().fill(theme.colors.success)
            case "active": Circle().fill(theme.colors.accent)
            case "error": Circle().fill(theme.colors.danger)
            default: Circle().fill(theme.colors.surface).overlay(Circle().inset(by: 0.5).stroke(theme.colors.lineStrong))
            }
            if let glyph {
                DesktopGlyph(name: glyph, size: hz(10), strokeWidth: 2.4)
                    .foregroundStyle(status == "pending" ? theme.colors.fgSubtle : theme.colors.onFill)
            }
        }
        .frame(width: hz(16), height: hz(16))
        .hzRingPulse(status == "active", color: theme.colors.accent)
    }
}

/// `Tree`: HzTree; the selection writes `selected`, `onActivate` fires with the node's id as `nodeId`.
struct DesktopTree: View {
    let node: Node
    @State private var local: String?

    var body: some View {
        let selected = node.a2uiText("selected", local: $local)
        HzTree(nodes: node.a2uiItems("nodes").map(Self.treeNode),
               defaultExpanded: Set(DesktopProps.strings(node.a2uiJSON("expanded"))),
               selected: Binding(get: { selected.wrappedValue.isEmpty ? nil : selected.wrappedValue },
                                 set: { selected.wrappedValue = $0 ?? "" }),
               focused: false, indentGuides: node.bool(for: "indentGuides") ?? true,
               accessibilityLabel: node.explicitAccessibilityAttributes?.label ?? "Tree") { tree in
            node.a2uiPerform("onActivate", attaching: ["nodeId": .string(tree.id)])
        }
    }

    static func treeNode(_ json: JSONValue) -> HzTreeNode {
        let label = json["label"]?.stringValue ?? ""
        let children = json["children"]?.arrayValue?.map(treeNode) ?? []
        let kind = json["kind"]?.stringValue.flatMap(HzFileKind.init(rawValue:))
            ?? (children.isEmpty ? HzFileKind.from(name: label) : .folder)
        return HzTreeNode(json["id"]?.stringValue ?? label, label: label, kind: kind,
                          icon: DesktopProps.icon(json["icon"]?.stringValue), children: children,
                          status: json["status"]?.stringValue.flatMap(HzTreeStatus.init(rawValue:)) ?? .none,
                          meta: json["meta"]?.stringValue, badge: json["badge"]?.stringValue,
                          disabled: json["disabled"]?.boolValue ?? false)
    }
}

/// One `DataGrid` / `ResourceTable` row: its id and fields.
struct DesktopGridRow: Identifiable {
    let id: String
    let fields: JSONValue

    init(_ json: JSONValue, index: Int) {
        id = json["id"]?.stringValue ?? json["id"]?.intValue.map(String.init) ?? String(index)
        fields = json
    }

    func value(_ key: String) -> HzGridValue {
        switch fields[key] {
        case .integer(let int)?: return .number(Double(int))
        case .number(let number)?: return .number(number)
        case let value?: return .text(DesktopProps.display(value))
        case nil: return .text("")
        }
    }
}

/// `ResourceTable`: a compact HzDataGrid (name, type, status dot, updated, size).
struct DesktopResourceTable: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @Environment(\.hzDesktopTheme) private var theme

    private static let statuses: [String: (HzStatusDotStatus, String)] = [
        "ok": (.success, "Healthy"), "warning": (.warning, "Degraded"), "error": (.error, "Failing"),
        "syncing": (.syncing, "Syncing"),
    ]

    var body: some View {
        let rows = node.a2uiItems("rows").enumerated().map { DesktopGridRow($1, index: $0) }
        HzDataGrid(columns: [
            HzDataGridColumn("name", header: "Name", minWidth: 160, sortable: true, mono: true, value: { $0.value("name") }),
            HzDataGridColumn("type", header: "Type", width: 110, value: { $0.value("type") }),
            HzDataGridColumn("status", header: "Status", width: 120, value: { .text(Self.status($0).1) }) { row in
                let (dot, label) = Self.status(row)
                HStack(spacing: hz(T.Space.s6)) {
                    HzStatusDot(dot, pulse: dot == .syncing)
                    Text(label).foregroundStyle(theme.colors.fgMuted)
                }
            },
            HzDataGridColumn("updated", header: "Updated", width: 110, value: { $0.value("updated") }),
            HzDataGridColumn("size", header: "Size", width: 90, align: .right, mono: true,
                             value: { $0.fields["size"] == nil ? .text("-") : $0.value("size") }),
        ], rows: rows, density: .compact, accessibilityLabel: "Resources")
    }

    private static func status(_ row: DesktopGridRow) -> (HzStatusDotStatus, String) {
        statuses[row.fields["status"]?.stringValue ?? "ok"] ?? (.success, "Healthy")
    }
}

/// `DataGrid`: HzDataGrid over the JSON rows; `selected` is two-way, `onRowActivate` fires with `rowId`.
struct DesktopDataGrid: View {
    let node: Node
    @State private var local: [String]?

    var body: some View {
        let columns = node.a2uiItems("columns").map { column in
            let key = column["key"]?.stringValue ?? ""
            return HzDataGridColumn<DesktopGridRow>(
                key, header: column["header"]?.stringValue ?? key,
                width: column["width"]?.doubleValue.map { CGFloat($0) },
                minWidth: column["minWidth"]?.doubleValue.map { CGFloat($0) },
                align: column["align"]?.stringValue.flatMap(HzColumnAlign.init(rawValue:)) ?? .left,
                sortable: column["sortable"]?.boolValue ?? false, mono: column["mono"]?.boolValue ?? false,
                value: { $0.value(key) })
        }
        let rows = node.a2uiItems("rows").enumerated().map { DesktopGridRow($1, index: $0) }
        let sort = node.a2uiJSON("sort")
        let selected = node.a2uiStrings("selected", local: $local)
        HzDataGrid(columns: columns, rows: rows,
                   defaultSort: sort?["key"]?.stringValue.map {
                       HzSortState($0, sort?["dir"]?.stringValue == "desc" ? .desc : .asc)
                   },
                   selectable: node.bool(for: "selectable") ?? false,
                   selection: Binding(get: { Set(selected.wrappedValue) },
                                      set: { new in selected.wrappedValue = rows.map(\.id).filter(new.contains) }),
                   resizableColumns: node.bool(for: "resizableColumns") ?? false,
                   stickyHeader: node.bool(for: "stickyHeader") ?? true,
                   density: node.string(for: "density") == "compact" ? .compact : .comfortable,
                   maxHeight: node.double(for: "maxHeight").map { CGFloat($0) },
                   loading: node.bool(for: "loading") ?? false,
                   accessibilityLabel: node.explicitAccessibilityAttributes?.label,
                   onRowActivate: node.a2uiHasAction("onRowActivate") ? { row in
                       node.a2uiPerform("onRowActivate", attaching: ["rowId": .string(row.id)])
                   } : nil)
    }
}
#endif
