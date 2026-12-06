#if os(iOS)
import A2UICore
import A2UISwiftUI
import HorizonMobile
import JSONSchema
import SwiftUI

// HorizonUI labels, people, metrics and data views on the phone: Badge, Tag, ResourceChip, Avatar, AvatarStack,
// StatusPill, DeltaPill, Stat, Sparkline, PropertyGrid, Timeline, Tree, ResourceTable, DataGrid.

/// `Badge`: an `HzTag`-style tinted pill (soft), or solid / outline, with an optional icon.
struct MobileBadge: View {
    let node: Node

    var body: some View {
        MobilePill(text: node.string(for: "label") ?? "", tone: MobileTone.of(node.string(for: "tone")),
                   variant: node.string(for: "variant") ?? "soft", icon: node.string(for: "icon"))
    }
}

/// `Tag`: a neutral chip with a categorical dot or an icon, removable when `onRemove` is set.
struct MobileTagChip: View {
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let label = node.string(for: "label") ?? ""
        let color = node.string(for: "color").map { MobileTone.category($0, theme) }
        if node.a2uiHasAction("onRemove") {
            MobileRemovableChip(title: label, dot: color, icon: node.string(for: "icon")) {
                node.a2uiPerform("onRemove")
            }
        } else {
            MobilePill(text: label, icon: node.string(for: "icon"), dot: color)
        }
    }
}

/// The initials of a name ("Ada Lovelace" → "AL").
enum MobileInitials {
    static func of(_ name: String) -> String {
        let words = name.split { $0 == " " || $0 == "-" || $0 == "_" || $0 == "." }
        let letters = words.prefix(2).compactMap(\.first)
        return String(letters.isEmpty ? Array(name.prefix(1)) : letters).uppercased()
    }
}

/// `ResourceChip`: a 36pt chip with a categorical monogram tile (or the avatar image) and the name; a button when
/// `onClick` is set.
struct MobileResourceChip: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let name = node.string(for: "name") ?? ""
        let color = MobileTone.category(node.string(for: "color"), theme)
        let chip = HStack(spacing: hz(8)) {
            ZStack {
                RoundedRectangle(cornerRadius: hz(6), style: .circular).fill(color.opacity(0.22))
                Text(node.string(for: "monogram") ?? MobileInitials.of(name))
                    .hzFont(.sans(11, line: 13, weight: 600)).foregroundStyle(color)
                if let url = node.string(for: "avatarUrl").flatMap(URL.init(string:)) {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                        .clipShape(RoundedRectangle(cornerRadius: hz(6), style: .circular))
                }
            }
            .frame(width: hz(22), height: hz(22))
            Text(name).hzFont(hz.type.chip).foregroundStyle(theme.colors.fg).lineLimit(1)
        }
        .padding(.leading, hz(7))
        .padding(.trailing, hz(14))
        .frame(height: hz.size.chip)
        .background(Capsule().fill(theme.colors.hover))
        .fixedSize()
        if node.a2uiHasAction("onClick") {
            Button { node.a2uiPerform("onClick") } label: { chip.frame(minHeight: hz.size.minTarget) }
                .buttonStyle(HzPressStyle(shape: Capsule()))
                .disabled(node.a2uiDisabled)
                .opacity(node.a2uiDisabled ? 0.5 : 1)
        } else {
            chip
        }
    }
}

/// A round avatar: the image, else initials on the AI gradient; `bot` draws the Bot glyph. Optional status dot.
struct MobileAvatarCircle: View {
    @Environment(\.hzMetrics) private var hz
    let name: String
    var src: String? = nil
    var size: CGFloat = 32
    var bot = false
    var status: String? = nil
    var ring: Color? = nil
    @Environment(\.hzTheme) private var theme

    var body: some View {
        ZStack {
            HzDepthPaint(depth: theme.depths.ai.fillOnly, shape: Circle())
            if bot {
                HzIconView(.bot, size: size * 0.55)
            } else {
                Text(MobileInitials.of(name)).hzFont(.sans(max(size * 0.38, 7), line: size * 0.5, weight: 600))
            }
            if let url = src.flatMap(URL.init(string:)) {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                    .clipShape(Circle())
            }
        }
        .foregroundStyle(theme.colors.accentFg)
        .frame(width: size, height: size)
        .overlay { if let ring { Circle().strokeBorder(ring, lineWidth: 2).padding(hz(-2)) } }
        .overlay(alignment: .bottomTrailing) {
            if let status {
                Circle().fill(statusColor(status))
                    .frame(width: max(size * 0.28, 6), height: max(size * 0.28, 6))
                    .overlay(Circle().strokeBorder(theme.colors.bg, lineWidth: 1.5))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(status.map { "\(name), \($0)" } ?? name)
    }

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "online": return theme.colors.ok
        case "busy": return theme.colors.risk
        case "away": return theme.colors.warn
        default: return theme.colors.muted
        }
    }
}

struct MobileAvatar: View {
    let node: Node

    var body: some View {
        MobileAvatarCircle(name: node.string(for: "name") ?? "", src: node.string(for: "src"),
                           size: CGFloat(node.double(for: "size") ?? 32), bot: node.bool(for: "bot") == true,
                           status: node.string(for: "status"))
    }
}

/// `AvatarStack`: overlapping avatars ringed in the background colour, then a "+N" chip.
struct MobileAvatarStack: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let people = node.a2uiList("people")
        let limit = max(node.int(for: "max") ?? node.double(for: "max").map(Int.init) ?? 4, 1)
        let size = CGFloat(node.double(for: "size") ?? 32)
        let shown = people.prefix(limit)
        HStack(spacing: -size * 0.3) {
            ForEach(Array(shown.enumerated()), id: \.offset) { _, person in
                MobileAvatarCircle(name: person.a2uiString("name") ?? "", src: person.a2uiString("src"), size: size,
                                   ring: theme.colors.bg)
            }
            if people.count > limit {
                Text("+\(people.count - limit)")
                    .hzFont(.sans(max(size * 0.36, 9), line: size * 0.5, weight: 600))
                    .foregroundStyle(theme.colors.fg)
                    .frame(minWidth: size, minHeight: size)
                    .padding(.horizontal, hz(4))
                    .background(Capsule().fill(theme.colors.hover))
                    .background(Capsule().fill(theme.colors.bg))
                    .overlay(Capsule().strokeBorder(theme.colors.bg, lineWidth: 2).padding(hz(-2)))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(people.compactMap { $0.a2uiString("name") }.joined(separator: ", "))
    }
}

/// `StatusPill`: an `HzTag` with the status dot (the busy arc while syncing), the label and the detail.
struct MobileStatusPill: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    private static let labels = ["ok": "OK", "syncing": "Syncing", "error": "Error", "warning": "Warning",
                                 "idle": "Idle", "ai": "AI"]

    var body: some View {
        let status = node.string(for: "status") ?? "idle"
        let tone = MobileTone.status(status)
        let (tint, fg) = theme.tone(tone)
        HStack(spacing: hz(6)) {
            if status == "syncing" {
                MobileSpinner(size: hz(12))
            } else {
                Circle().fill(fg).frame(width: hz.size.dot, height: hz.size.dot)
            }
            Text(node.string(for: "label") ?? Self.labels[status] ?? status).hzFont(hz.type.caption)
            if let detail = node.string(for: "detail"), !detail.isEmpty {
                Text(detail).hzFont(.mono(12, line: 16, weight: 500)).opacity(0.8)
            }
        }
        .lineLimit(1)
        .foregroundStyle(fg)
        .padding(.horizontal, hz(10))
        .frame(height: hz.size.tag)
        .background(Capsule().fill(tint))
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// `DeltaPill`: the value (mono) and its change as a tinted tag (up ok, down risk, unless a tone is given).
struct MobileDeltaPill: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let delta = node.double(for: "delta") ?? 0
        HStack(spacing: hz(8)) {
            Text(node.string(for: "value") ?? "").hzFont(hz.type.codeLarge).foregroundStyle(theme.colors.fg)
            MobilePill(text: MobileFormat.delta(delta), tone: MobileTone.of(node.string(for: "tone"),
                                                                            default: delta < 0 ? .risk : .ok),
                       mono: true)
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// `Stat`: label (with icon) over the value (title type) and unit, the change, and the trend line. Flat: it sits in
/// a card or a row of stats.
struct MobileStat: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let tone = MobileTone.of(node.string(for: "tone"), default: .accent)
        let spark = (node.a2uiJSON("spark")?.arrayValue ?? []).compactMap(\.doubleValue)
        VStack(alignment: .leading, spacing: hz.space.xs) {
            HStack(spacing: hz(6)) {
                if let icon = node.string(for: "icon") { MobileNamedIcon(name: icon, size: hz(14)) }
                Text(node.string(for: "label") ?? "").hzFont(hz.type.footnote).lineLimit(2)
            }
            .foregroundStyle(theme.colors.muted)
            HStack(alignment: .firstTextBaseline, spacing: hz(4)) {
                Text(node.string(for: "value") ?? "").hzFont(hz.type.title).foregroundStyle(theme.colors.fg)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if let unit = node.string(for: "unit") {
                    Text(unit).hzFont(hz.type.footnote).foregroundStyle(theme.colors.muted)
                }
            }
            if let delta = node.double(for: "delta") {
                Text(MobileFormat.delta(delta)).hzFont(hz.type.caption)
                    .foregroundStyle(theme.tone(MobileTone.of(node.string(for: "tone"),
                                                              default: delta < 0 ? .risk : .ok)).fg)
            }
            if spark.count > 1 {
                MobileSparkline(values: spark, color: MobileTone.solid(tone, theme), area: true, height: 28)
                    .padding(.top, hz.space.xs)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// `Sparkline`: the trend line in the tone's colour.
struct MobileSparklineView: View {
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        MobileSparkline(values: (node.a2uiJSON("data")?.arrayValue ?? []).compactMap(\.doubleValue),
                        color: MobileTone.solid(MobileTone.of(node.string(for: "tone"), default: .accent), theme),
                        area: node.bool(for: "area") == true, height: CGFloat(node.double(for: "height") ?? 32))
    }
}

/// `PropertyGrid`: key/value rows (key muted, value right, mono when asked) in a row group per `group`, each under
/// a section label that folds it when `collapsibleGroups`.
struct MobilePropertyGrid: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var folded: Set<String> = []
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let rows = node.a2uiList("rows")
        let names = rows.reduce(into: [String]()) { names, row in
            let name = row.a2uiString("group") ?? ""
            if !names.contains(name) { names.append(name) }
        }
        let collapsible = node.bool(for: "collapsibleGroups") == true
        VStack(alignment: .leading, spacing: 0) {
            ForEach(names, id: \.self) { name in
                if !name.isEmpty { header(name, collapsible: collapsible) }
                if !folded.contains(name) {
                    MobileRowGroup {
                        ForEach(Array(rows.filter { ($0.a2uiString("group") ?? "") == name }.enumerated()),
                                id: \.offset) { _, row in
                            line(row)
                        }
                    }
                }
            }
        }
    }

    private func header(_ name: String, collapsible: Bool) -> some View {
        Button {
            guard collapsible else { return }
            if folded.contains(name) { folded.remove(name) } else { folded.insert(name) }
        } label: {
            HStack(spacing: hz(6)) {
                HzSectionLabel(name, top: hz.space.md)
                if collapsible {
                    HzIconView(folded.contains(name) ? .chevronRight : .chevronDown, size: hz.size.iconXSmall)
                        .foregroundStyle(theme.colors.muted)
                        .padding(.top, hz.space.xs)
                }
            }
            .frame(minHeight: hz.size.minTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!collapsible)
    }

    private func line(_ row: JSONValue) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: hz.space.md) {
            Text(row.a2uiString("key") ?? "").hzFont(hz.type.body).foregroundStyle(theme.colors.muted)
                .lineLimit(1)
            Text(row.a2uiString("value") ?? "")
                .hzFont(row.a2uiBool("mono") ? .mono(15, line: 22, weight: 400) : hz.type.body)
                .foregroundStyle(theme.colors.fg)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, hz.space.lg)
        .padding(.vertical, hz.space.md)
        .frame(minHeight: hz.size.minTarget + 4)
        .accessibilityElement(children: .combine)
    }
}

/// `Timeline`: events on a 1pt rail, each with a status mark (or its icon), title, time and description.
struct MobileTimeline: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let items = node.a2uiList("items")
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .top, spacing: hz.space.md) {
                    VStack(spacing: hz(4)) {
                        mark(item).frame(width: hz(24), height: hz(24))
                        if index < items.count - 1 { theme.colors.hair.frame(width: 1).frame(maxHeight: .infinity) }
                    }
                    VStack(alignment: .leading, spacing: hz(2)) {
                        HStack(alignment: .firstTextBaseline, spacing: hz.space.sm) {
                            Text(item.a2uiString("title") ?? "").hzFont(hz.type.bodyStrong)
                                .foregroundStyle(theme.colors.fg)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if let time = item.a2uiString("time") {
                                Text(time).hzFont(.mono(12, line: 16, weight: 500)).foregroundStyle(theme.colors.muted)
                            }
                        }
                        if let description = item.a2uiString("description") { MobileCaption(text: description) }
                    }
                    .padding(.top, 1)
                    .padding(.bottom, index < items.count - 1 ? hz.space.lg : 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func mark(_ item: JSONValue) -> some View {
        let status = item.a2uiString("status")
        if let icon = item.a2uiString("icon") {
            let (tint, fg) = theme.tone(MobileTone.status(status))
            MobileNamedIcon(name: icon, size: hz(14)).foregroundStyle(fg)
                .frame(width: hz(24), height: hz(24)).background(Circle().fill(tint))
        } else {
            MobileStatusMark(status: status, size: hz(20))
        }
    }
}

/// `Tree`: 44pt rows indented 16 per level; folders open and close, a leaf selects (writing `selected`) and fires
/// `onActivate` with its `nodeId`. Git status letters and badges trail.
struct MobileTree: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var open: Set<String>?
    @State private var fallbackSelection: String?
    @Environment(\.hzTheme) private var theme

    private struct Line: Identifiable {
        let item: JSONValue
        let depth: Int
        var id: String { item.a2uiString("id") ?? "" }
        var isFolder: Bool { !(item.a2uiList("children").isEmpty) || (item.a2uiString("kind") ?? "").hasPrefix("folder") }
    }

    var body: some View {
        let expanded = open ?? Set(node.a2uiStrings("expanded"))
        let selected = node.string(for: "selected") ?? fallbackSelection
        let lines = flatten(node.a2uiList("nodes"), depth: 0, open: expanded)
        let guides = node.bool(for: "indentGuides") == true
        MobileCardIfNeeded {
            VStack(spacing: 0) {
                ForEach(lines) { line in row(line, open: expanded, selected: selected, guides: guides) }
            }
        }
    }

    private func flatten(_ items: [JSONValue], depth: Int, open: Set<String>) -> [Line] {
        items.flatMap { item -> [Line] in
            let line = Line(item: item, depth: depth)
            guard open.contains(line.id) else { return [line] }
            return [line] + flatten(item.a2uiList("children"), depth: depth + 1, open: open)
        }
    }

    private func row(_ line: Line, open expanded: Set<String>, selected: String?, guides: Bool) -> some View {
        let isOpen = expanded.contains(line.id)
        let isSelected = line.id == selected
        let status = line.item.a2uiString("status") ?? "none"
        let disabled = line.item.a2uiBool("disabled")
        return Button {
            if line.isFolder {
                var next = expanded
                if isOpen { next.remove(line.id) } else { next.insert(line.id) }
                open = next
            } else {
                fallbackSelection = line.id
                node.a2uiWrite("selected", .string(line.id))
                node.a2uiPerform("onActivate", attaching: ["nodeId": .string(line.id)])
            }
        } label: {
            HStack(spacing: hz(8)) {
                ForEach(0..<line.depth, id: \.self) { _ in
                    (guides ? theme.colors.hair : .clear).frame(width: 1).frame(maxHeight: .infinity)
                        .frame(width: hz(16), alignment: .center)
                }
                Group {
                    if line.isFolder {
                        HzIconView(isOpen ? .chevronDown : .chevronRight, size: hz.size.iconXSmall)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: hz(16))
                .foregroundStyle(theme.colors.muted)
                MobileNamedIcon(name: line.item.a2uiString("icon") ?? icon(line, open: isOpen),
                                size: hz.size.iconXSmall)
                    .foregroundStyle(line.isFolder ? theme.colors.accentText : theme.colors.muted)
                Text(line.item.a2uiString("label") ?? line.id)
                    .hzFont(line.isFolder ? hz.type.bodyStrong : .mono(14, line: 20, weight: 400))
                    .foregroundStyle(status == "deleted" || status == "ignored" ? theme.colors.muted : theme.colors.fg)
                    .strikethrough(status == "deleted")
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let meta = line.item.a2uiString("meta") {
                    Text(meta).hzFont(.mono(12, line: 16, weight: 500)).foregroundStyle(theme.colors.muted)
                }
                if let badge = line.item.a2uiString("badge") { MobilePill(text: badge) }
                if let letter = Self.letters[status] {
                    Text(letter).hzFont(.mono(12, line: 16, weight: 600))
                        .foregroundStyle(theme.tone(MobileTone.status(status == "added" ? "ok" : status)).fg)
                        .frame(width: hz(14))
                }
            }
            .padding(.horizontal, hz(12))
            .frame(height: hz.size.minTarget)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: hz.radius.field, style: .circular).fill(theme.colors.hover)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(HzPressStyle(shape: RoundedRectangle(cornerRadius: hz.radius.field), scales: false))
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(line.isFolder ? (isOpen ? "expanded" : "collapsed") : "")
    }

    private static let letters = ["modified": "M", "added": "A", "deleted": "D", "conflict": "!"]

    private func icon(_ line: Line, open: Bool) -> String {
        switch line.item.a2uiString("kind") ?? (line.isFolder ? "folder" : "file") {
        case "folder", "module", "source-folder", "test-folder", "resources": return open ? "FolderOpen" : "Folder"
        case "folder-open": return "FolderOpen"
        case "md": return "FileText"
        case "image": return "Image"
        case "git": return "GitBranch"
        case "lock": return "Lock"
        case "config", "env", "toml", "yaml": return "Settings"
        case "shell": return "Terminal"
        case "file": return "File"
        default: return "FileCode"
        }
    }
}

/// `ResourceTable`: one row per resource: status-tinted lead tile, name, mono type · updated · size, status tag.
struct MobileResourceTable: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node

    private static let labels = ["ok": "OK", "syncing": "Syncing", "warning": "Warning", "error": "Error"]

    var body: some View {
        MobileRowGroup(separatorInset: 60) {
            ForEach(Array(node.a2uiList("rows").enumerated()), id: \.offset) { _, row in
                let status = row.a2uiString("status") ?? "ok"
                let tone = MobileTone.status(status)
                HzRow(content: {
                    HStack(spacing: hz(12)) {
                        MobileLead(icon: Self.icon(row.a2uiString("type")), tone: tone)
                        HzRowText(row.a2uiString("name") ?? "",
                                  subtitle: [row.a2uiString("type"), row.a2uiString("updated"), row.a2uiString("size")]
                                      .compactMap { $0 }.joined(separator: " · "),
                                  subtitleStyle: .mono(13, line: 20, weight: 400))
                    }
                }, trailing: {
                    MobilePill(text: Self.labels[status] ?? status, tone: tone, dot: nil)
                })
                .accessibilityElement(children: .combine)
            }
        }
    }

    static func icon(_ type: String?) -> String {
        let type = (type ?? "").lowercased()
        if type.contains("bucket") || type.contains("storage") { return "Box" }
        if type.contains("db") || type.contains("database") || type.contains("sql") { return "Database" }
        if type.contains("job") || type.contains("cron") || type.contains("queue") { return "Clock" }
        if type.contains("function") || type.contains("lambda") { return "Zap" }
        return "Server"
    }
}

/// `DataGrid` on the phone: each row is a list row: the first column as the title, the other columns as a muted
/// line, the first right-aligned column trailing. Sortable columns become sort chips; selectable grids add a check
/// box per row (writing `selected`); a row tap fires `onRowActivate` with its `rowId`.
struct MobileDataGrid: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var sort: (key: String, ascending: Bool)?
    @State private var fallbackSelection: [String] = []
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let columns = node.a2uiList("columns")
        let initial = node.a2uiJSON("sort")
        let active = sort ?? initial.flatMap { json in
            json.a2uiString("key").map { ($0, json.a2uiString("dir") != "desc") }
        }
        let rows = sorted(node.a2uiList("rows"), by: active)
        let sortable = columns.filter { $0.a2uiBool("sortable") }
        VStack(alignment: .leading, spacing: hz.space.md) {
            if !sortable.isEmpty {
                A2UIFlowLayout(spacing: hz.space.sm) {
                    ForEach(Array(sortable.enumerated()), id: \.offset) { _, column in
                        let key = column.a2uiString("key") ?? ""
                        let on = active?.key == key
                        HzChip((column.a2uiString("header") ?? key) + (on ? (active!.ascending ? " ↑" : " ↓") : ""),
                               isOn: on) {
                            sort = (key, on ? !active!.ascending : true)
                        }
                    }
                }
            }
            if node.bool(for: "loading") == true {
                MobileRowGroup { ForEach(0..<3, id: \.self) { _ in placeholderRow } }
            } else {
                MobileRowGroup(separatorInset: node.bool(for: "selectable") == true ? 50 : 16) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        line(row, columns: columns)
                    }
                }
            }
        }
    }

    private var selection: [String] {
        node.a2uiJSON("selected")?.arrayValue?.compactMap(\.stringValue) ?? fallbackSelection
    }

    private func line(_ row: JSONValue, columns: [JSONValue]) -> some View {
        let id = row.a2uiString("id") ?? ""
        let first = columns.first
        let trailing = columns.dropFirst().first { $0.a2uiString("align") == "right" }
        let rest = columns.dropFirst().filter { $0.a2uiString("key") != trailing?.a2uiString("key") }
        let selectable = node.bool(for: "selectable") == true
        let isSelected = selection.contains(id)
        let compact = node.string(for: "density") == "compact"
        let activates = node.a2uiHasAction("onRowActivate")
        let subtitle = rest.compactMap { column in column.a2uiString("key").flatMap { row.a2uiString($0) } }
            .filter { !$0.isEmpty }.joined(separator: " · ")
        let content = HStack(spacing: hz(12)) {
            if selectable {
                Button { toggle(id) } label: {
                    MobileCheckMark(isOn: isSelected)
                        .frame(width: hz.size.minTarget - 18, height: hz.size.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isSelected ? "Deselect" : "Select")
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(first.flatMap { $0.a2uiString("key") }.flatMap { row.a2uiString($0) } ?? id)
                    .hzFont(first?.a2uiBool("mono") == true ? .mono(15, line: 22, weight: 500)
                        : hz.type.bodyStrong)
                    .foregroundStyle(theme.colors.fg)
                if !subtitle.isEmpty, !compact {
                    Text(subtitle).hzFont(hz.type.footnote).foregroundStyle(theme.colors.muted)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing, let value = trailing.a2uiString("key").flatMap({ row.a2uiString($0) }) {
                Text(value).hzFont(.mono(14, line: 20, weight: 500)).foregroundStyle(theme.colors.fg)
            }
            if activates {
                HzIconView(.chevronRight, size: hz.size.iconSmall).foregroundStyle(theme.colors.muted)
            }
        }
        .padding(.horizontal, hz(16))
        .padding(.vertical, compact ? 0 : hz(8))
        .frame(minHeight: compact ? hz.size.minTarget : hz.size.row)
        .background { if isSelected { theme.colors.hover } }
        .contentShape(Rectangle())
        return Button {
            if activates {
                node.a2uiPerform("onRowActivate", attaching: ["rowId": .string(id)])
            } else if selectable {
                toggle(id)
            }
        } label: { content }
            .buttonStyle(HzPressStyle(shape: Rectangle(), scales: false))
            .disabled(!activates && !selectable)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var placeholderRow: some View {
        VStack(alignment: .leading, spacing: hz(8)) {
            Capsule().fill(theme.colors.hover).frame(width: hz(160), height: hz(12))
            Capsule().fill(theme.colors.hover).frame(width: hz(100), height: hz(10))
        }
        .padding(.horizontal, hz(16))
        .frame(maxWidth: .infinity, minHeight: hz.size.row, alignment: .leading)
        .accessibilityLabel("Loading")
    }

    private func toggle(_ id: String) {
        var next = selection
        if let index = next.firstIndex(of: id) { next.remove(at: index) } else { next.append(id) }
        fallbackSelection = next
        node.a2uiWrite("selected", .array(next.map(JSONValue.string)))
    }

    private func sorted(_ rows: [JSONValue], by sort: (key: String, ascending: Bool)?) -> [JSONValue] {
        guard let sort else { return rows }
        return rows.sorted { lhs, rhs in
            let a = lhs[sort.key], b = rhs[sort.key]
            let ordered: Bool
            if let x = a?.doubleValue, let y = b?.doubleValue {
                ordered = x < y
            } else {
                ordered = (lhs.a2uiString(sort.key) ?? "")
                    .localizedStandardCompare(rhs.a2uiString(sort.key) ?? "") == .orderedAscending
            }
            return sort.ascending ? ordered : !ordered && (lhs.a2uiString(sort.key) != rhs.a2uiString(sort.key))
        }
    }
}
#endif
