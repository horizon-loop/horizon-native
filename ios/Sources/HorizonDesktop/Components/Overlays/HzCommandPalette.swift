#if os(macOS)
import AppKit
import HorizonCore
import SwiftUI

/// One command palette result (web `CommandItem`): a file (`kind` draws its file icon), a symbol or an action.
public struct HzCommandItem: Identifiable {
    public var id: String
    public var label: String
    public var group: String?
    public var kind: HzFileKind?
    public var icon: HzIcon?
    /// The icon in the AI hue (the web's `text-hz-ai` on Ask Apollo's sparkles).
    public var aiIcon: Bool
    /// Right-aligned mono caps metadata.
    public var detail: String?
    /// Keycaps shown as mono text at the right, e.g. ["⌘", "D"].
    public var shortcut: [String]?
    public var onSelect: (() -> Void)?

    public init(_ id: String, label: String, group: String? = nil, kind: HzFileKind? = nil, icon: HzIcon? = nil,
                aiIcon: Bool = false, detail: String? = nil, shortcut: [String]? = nil,
                onSelect: (() -> Void)? = nil) {
        self.id = id
        self.label = label
        self.group = group
        self.kind = kind
        self.icon = icon
        self.aiIcon = aiIcon
        self.detail = detail
        self.shortcut = shortcut
        self.onSelect = onSelect
    }

    /// The web's default items: seven Files, six Symbols, seven Actions.
    public static let defaults: [HzCommandItem] = [
        HzCommandItem("f1", label: "InvoiceService.kt", group: "Files", kind: .kotlin, detail: "billing"),
        HzCommandItem("f2", label: "RateTable.kt", group: "Files", kind: .kotlin, detail: "billing"),
        HzCommandItem("f3", label: "ledger.ts", group: "Files", kind: .ts, detail: "core"),
        HzCommandItem("f4", label: "schema.sql", group: "Files", kind: .sql, detail: "db"),
        HzCommandItem("f5", label: "package.json", group: "Files", kind: .json, detail: "root"),
        HzCommandItem("f6", label: "README.md", group: "Files", kind: .md, detail: "root"),
        HzCommandItem("f7", label: "billing-rates", group: "Files", kind: .folder, detail: "4 files"),
        HzCommandItem("s1", label: "InvoiceService", group: "Symbols", icon: .box, detail: "class"),
        HzCommandItem("s2", label: "computeRate", group: "Symbols", icon: .hash, detail: "function"),
        HzCommandItem("s3", label: "RateTable", group: "Symbols", icon: .box, detail: "class"),
        HzCommandItem("s4", label: "parseLedger", group: "Symbols", icon: .hash, detail: "function"),
        HzCommandItem("s5", label: "LedgerEntry", group: "Symbols", icon: .type, detail: "type"),
        HzCommandItem("s6", label: "DEFAULT_CURRENCY", group: "Symbols", icon: .hash, detail: "constant"),
        HzCommandItem("a1", label: "New file", group: "Actions", icon: .plus, shortcut: ["⌘", "N"]),
        HzCommandItem("a2", label: "Open settings", group: "Actions", icon: .settings, shortcut: ["⌘", ","]),
        HzCommandItem("a3", label: "Toggle sidebar", group: "Actions", icon: .panelLeft),
        HzCommandItem("a4", label: "Ask Apollo", group: "Actions", icon: .sparkles, aiIcon: true, shortcut: ["⌘", "J"]),
        HzCommandItem("a5", label: "Duplicate", group: "Actions", icon: .copyPlus, shortcut: ["⌘", "D"]),
        HzCommandItem("a6", label: "Pin to sidebar", group: "Actions", icon: .pin, shortcut: ["⌥", "P"]),
        HzCommandItem("a7", label: "Export…", group: "Actions", icon: .share, shortcut: ["⇧", "⌘", "E"]),
    ]

    /// The web's default result-type tabs.
    public static let defaultTabs = ["All", "Files", "Symbols", "Actions"]
}

/// The filtering, grouping and keyboard model of a command palette (web `CommandPalette`): the current tab ("All",
/// the first, shows everything; any other keeps its group), the query fuzzy-matched against labels (`HzFuzzy`; with
/// a query, rows sort by score, ties keeping their order), rows grouped in the items' group order, and the active row
/// (the first after any change; Up/Down move it, wrapping; Tab / Shift-Tab cycle the tabs).
public struct HzCommandPaletteModel {
    public struct Row {
        public let item: HzCommandItem
        /// Matched character spans of the label, for highlighting.
        public let ranges: [Range<Int>]
        /// Position in the flat list.
        public let index: Int
    }

    public struct Section {
        public let group: String
        public let rows: [Row]
    }

    public let items: [HzCommandItem]
    public let tabs: [String]
    public private(set) var tab: String
    public private(set) var query: String
    public private(set) var active: Int
    public private(set) var sections: [Section] = []
    public private(set) var flat: [Row] = []

    public init(items: [HzCommandItem], tabs: [String], query: String = "") {
        self.items = items
        self.tabs = tabs
        self.tab = tabs.first ?? ""
        self.query = query
        self.active = -1
        rebuild()
    }

    public var activeItem: HzCommandItem? { active >= 0 && active < flat.count ? flat[active].item : nil }

    public mutating func setQuery(_ query: String) {
        guard query != self.query else { return }
        self.query = query
        rebuild()
    }

    public mutating func setTab(_ tab: String) {
        guard tabs.contains(tab), tab != self.tab else { return }
        self.tab = tab
        rebuild()
    }

    /// Tab / Shift-Tab: the next or previous tab, wrapping; false (Tab not taken) with fewer than two tabs.
    @discardableResult
    public mutating func cycleTab(forward: Bool) -> Bool {
        guard tabs.count > 1 else { return false }
        let i = max(0, tabs.firstIndex(of: tab) ?? 0)
        setTab(tabs[(i + (forward ? 1 : -1) + tabs.count) % tabs.count])
        return true
    }

    /// Up / Down: moves the active row, wrapping (from none: Down to the first, Up to the last).
    public mutating func move(by delta: Int) {
        guard !flat.isEmpty else { return }
        active = active < 0 ? (delta > 0 ? 0 : flat.count - 1) : (active + delta + flat.count) % flat.count
    }

    public mutating func setActive(_ index: Int) {
        if index >= 0 && index < flat.count { active = index }
    }

    private mutating func rebuild() {
        let filtered = tab.isEmpty || tab == tabs.first ? items : items.filter { $0.group == tab }
        var scored: [(item: HzCommandItem, ranges: [Range<Int>], score: Double, order: Int)] = []
        for (order, item) in filtered.enumerated() {
            if let m = HzFuzzy.match(query, in: item.label) { scored.append((item, m.ranges, m.score, order)) }
        }
        if !query.isEmpty {
            scored.sort { $0.score != $1.score ? $0.score > $1.score : $0.order < $1.order }
        }
        var groups: [String] = []
        for item in filtered where !groups.contains(item.group ?? "") { groups.append(item.group ?? "") }
        var sections: [Section] = []
        var flat: [Row] = []
        for group in groups {
            var rows: [Row] = []
            for s in scored where (s.item.group ?? "") == group {
                let row = Row(item: s.item, ranges: s.ranges, index: flat.count)
                rows.append(row)
                flat.append(row)
            }
            if !rows.isEmpty { sections.append(Section(group: group, rows: rows)) }
        }
        self.sections = sections
        self.flat = flat
        self.active = flat.isEmpty ? -1 : 0
    }
}

/// The command palette panel (web `CommandPalette` body in its tray): a 560 wide tray (radius 16, 8 in) holding a 48
/// tall search well (17pt magnifier, lg input, the ⌘K keycap when `hotkey`), the result-type tabs (28 tall pills, the
/// current one a raised key), the results (at most 420 tall, scrolling): per group a caps label with its count, then
/// 40 tall rows (icon 16 muted, the label with matched letters semibold and underlined in success, and at the end
/// the ↵ keycap on the active row, else the shortcut as mono text, else the detail in caps), an empty state when
/// nothing matches, and the footer. The input keeps focus: Up/Down move the active row, Return runs it and closes,
/// Tab / Shift-Tab cycle the tabs, Escape closes. Hovering a row makes it active; a click runs it.
public struct HzCommandPalette: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let items: [HzCommandItem]
    let tabs: [String]
    @Binding var query: String
    let placeholder: String
    let hotkey: Bool
    let footer: String?
    let onClose: () -> Void

    @State private var model: HzCommandPaletteModel
    @State private var inputFocused = false
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzStaticRendering) private var isStatic

    public init(items: [HzCommandItem] = HzCommandItem.defaults, tabs: [String] = HzCommandItem.defaultTabs,
                query: Binding<String>, placeholder: String = "Search files, symbols and actions",
                hotkey: Bool = true, footer: String? = "↵ open · esc close", onClose: @escaping () -> Void = {}) {
        self.items = items
        self.tabs = tabs
        self._query = query
        self.placeholder = placeholder
        self.hotkey = hotkey
        self.footer = footer
        self.onClose = onClose
        _model = State(initialValue: HzCommandPaletteModel(items: items, tabs: tabs, query: query.wrappedValue))
    }

    private func run(_ row: HzCommandPaletteModel.Row?) {
        guard let row else { return }
        row.item.onSelect?()
        onClose()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            field
            if !tabs.isEmpty { tabStrip }
            results
            if model.flat.isEmpty { empty }
            if let footer {
                Text(footer)
                    .hzFont(HzDesktopTextStyle(hz.type.sm))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .padding(.horizontal, hz(T.Space.s12))
                    .padding(.top, hz(T.Space.s8))
                    .padding(.bottom, hz(T.Space.s4))
                    .hzAuditTag("palette.footer")
            }
        }
        .padding(hz(T.Space.s8))
        .frame(width: hz(560))
        .hzTray(in: RoundedRectangle(cornerRadius: hz.radius.tray))
        .hzAuditTag("palette", radius: hz.radius.tray)
        .foregroundStyle(theme.colors.fg)
        .onChange(of: query) { _, q in model.setQuery(q) }
        .onChange(of: items.map(\.id) + ["|"] + tabs) { _, _ in
            model = HzCommandPaletteModel(items: items, tabs: tabs, query: query)
        }
        .onAppear {
            model.setQuery(query)
            if !isStatic { DispatchQueue.main.async { inputFocused = true } }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Command palette")
    }

    private var field: some View {
        HStack(spacing: hz(T.Space.s12)) {
            HzIconView(.search, size: 17).foregroundStyle(theme.colors.fgSubtle)
            ZStack(alignment: .leading) {
                if isStatic {
                    Text(query.isEmpty ? placeholder : query)
                        .hzFont(HzDesktopTextStyle(hz.type.lg))
                        .foregroundStyle(query.isEmpty ? theme.colors.fgSubtle : theme.colors.fg)
                        .lineLimit(1)
                } else {
                    HzPaletteInput(text: $query, placeholder: placeholder, isFocused: $inputFocused,
                                   style: HzDesktopTextStyle(hz.type.lg), theme: theme) { key in
                        handle(key)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if hotkey { HzKbd(["⌘K"], size: .md) }
        }
        .padding(.leading, hz(T.Space.s16))
        .padding(.trailing, hz(T.Space.s8))
        .frame(height: hz(48)) // web: h-12
        .hzBoxShadow(inputFocused ? theme.shadows.focus : theme.shadows.well,
                     fill: .color(inputFocused ? theme.colors.surface : theme.colors.well),
                     in: RoundedRectangle(cornerRadius: hz.radius.card))
        .hzAuditTag("palette.field", radius: hz.radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Search")
    }

    private var tabStrip: some View {
        HStack(spacing: hz(T.Space.s4)) {
            ForEach(tabs, id: \.self) { t in
                let selected = t == model.tab
                HzPressable(focusable: false, action: { model.setTab(t) }) { interaction in
                    Text(t)
                        .hzFont(HzDesktopTextStyle(hz.type.base))
                        .foregroundStyle(selected || interaction.isHovered ? theme.colors.fg : theme.colors.fgMuted)
                        .padding(.horizontal, hz(T.Space.s12))
                        .frame(height: hz(28)) // web: h-7
                        .background {
                            if selected { Color.clear.hzRaisedHighlight(in: Capsule()) }
                        }
                }
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, hz(T.Space.s4))
        .padding(.top, hz(T.Space.s8))
        .hzAuditTag("palette.tabs")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Result type")
    }

    /// The list's natural height: a 30 tall label per named group (12 + 14 + 4) and the rows.
    private var listHeight: CGFloat {
        model.sections.reduce(0) { sum, s in
            sum + (s.group.isEmpty ? 0 : 30) + CGFloat(s.rows.count) * sizes.paletteRow
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(model.sections.enumerated()), id: \.offset) { si, section in
                if !section.group.isEmpty {
                    HStack {
                        Text(section.group)
                        Spacer(minLength: 0)
                        Text("\(section.rows.count)")
                    }
                    .hzFont(.caps(hz.type.xs))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .padding(.horizontal, hz(T.Space.s12))
                    .padding(.top, hz(T.Space.s12))
                    .padding(.bottom, hz(T.Space.s4))
                    .accessibilityAddTraits(.isHeader)
                    .hzAuditTag("palette.group.\(si)")
                }
                ForEach(section.rows, id: \.item.id) { row($0) }
            }
        }
    }

    private var results: some View {
        let height = min(listHeight, 420) // web: max-h-[420px]
        return Group {
            // Still renders cannot draw an NSScrollView: the list shows clipped at the top, as at rest.
            if isStatic {
                list.frame(height: height, alignment: .top).clipped()
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) { list }
                        .scrollIndicators(.never)
                        .onChange(of: model.active) { _, active in
                            if active >= 0 { proxy.scrollTo(model.flat[active].item.id) }
                        }
                }
                .frame(height: height)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Results")
    }

    private func row(_ row: HzCommandPaletteModel.Row) -> some View {
        let active = row.index == model.active
        let shape = RoundedRectangle(cornerRadius: hz.radius.key)
        return HStack(spacing: hz(T.Space.s12)) {
            if let icon = row.item.icon {
                HzIconView(icon, size: 16)
                    .foregroundStyle(row.item.aiIcon ? theme.colors.ai2 : theme.colors.fgMuted)
                    .hzAuditTag("palette.row.icon")
            } else if let kind = row.item.kind {
                HzFileIcon(kind, size: hz(16)).hzAuditTag("palette.row.icon")
            }
            highlighted(row.item.label, row.ranges)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hzAuditTag("palette.row.label")
            if active {
                HzKbd(["↵"], size: .md)
            } else if let shortcut = row.item.shortcut {
                Text(shortcut.joined())
                    .hzFont(HzDesktopTextStyle(hz.type.sm, family: .mono))
                    .foregroundStyle(theme.colors.fgSubtle)
            } else if let detail = row.item.detail {
                Text(detail).hzFont(.caps(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
            }
        }
        .padding(.horizontal, hz(T.Space.s12))
        .frame(height: sizes.paletteRow)
        .background { if active { Color.clear.hzRaisedHighlight(in: shape) } }
        .hzAuditTag("palette.row", radius: hz.radius.key)
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            if case .active = phase, !active { model.setActive(row.index) }
        }
        .onTapGesture { run(row) }
        .id(row.item.id)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.item.label)
        .accessibilityValue(row.item.detail ?? row.item.shortcut?.joined() ?? "")
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { run(row) }
    }

    /// web `Highlight`: matched spans semibold, underlined in the success colour.
    private func highlighted(_ label: String, _ ranges: [Range<Int>]) -> some View {
        let style = HzDesktopTextStyle(size: 14.5, lineHeight: 20) // web: text-[14.5px]
        let strong = style.weighted(T.Typography.Weight.semibold)
        let chars = Array(label)
        var text = Text("")
        var at = 0
        for r in ranges.sorted(by: { $0.lowerBound < $1.lowerBound }) where r.lowerBound >= at && r.upperBound <= chars.count {
            if r.lowerBound > at { text = text + Text(String(chars[at..<r.lowerBound])) }
            text = text + Text(String(chars[r])).font(strong.font).underline(true, color: theme.colors.success)
            at = r.upperBound
        }
        if at < chars.count { text = text + Text(String(chars[at...])) }
        return text.hzFont(style).foregroundStyle(theme.colors.fg)
    }

    private var empty: some View {
        VStack(spacing: hz(T.Space.s8)) {
            HzIconView(.search, size: 20)
                .foregroundStyle(theme.colors.fgMuted)
                .frame(width: hz(40), height: hz(40))
                .background(theme.colors.hover2, in: RoundedRectangle(cornerRadius: hz.radius.card))
            Text("No results for “\(query)”")
                .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                .foregroundStyle(theme.colors.fg)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, hz(T.Space.s16))
        .padding(.vertical, hz(T.Space.s24))
        .frame(maxWidth: .infinity)
    }

    private func handle(_ key: HzPaletteInput.Key) -> Bool {
        switch key {
        case .up: model.move(by: -1)
        case .down: model.move(by: 1)
        case .enter: run(model.activeItem.map { _ in model.flat[model.active] })
        case .tab(let forward): return model.cycleTab(forward: forward)
        case .escape: onClose()
        }
        return true
    }
}

/// The palette's input: a borderless single-line AppKit field in the web's face whose Up, Down, Return, Tab and
/// Escape go to the palette before the field editor acts on them (SwiftUI's `TextField` keeps the arrows).
struct HzPaletteInput: NSViewRepresentable {
    enum Key { case up, down, enter, escape, tab(forward: Bool) }

    @Binding var text: String
    let placeholder: String
    @Binding var isFocused: Bool
    let style: HzDesktopTextStyle
    let theme: HzDesktopTheme
    let onKey: (Key) -> Bool

    func makeNSView(context: Context) -> NSTextField {
        HzDesktopFonts.register()
        let field = HzPaletteNSField()
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.usesSingleLineMode = true
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.delegate = context.coordinator
        field.onFocus = { focused in DispatchQueue.main.async { isFocused = focused } }
        field.setAccessibilityLabel("Search")
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        let font = NSFont(name: style.postScriptName, size: style.size) ?? .systemFont(ofSize: style.size)
        field.font = font
        field.textColor = NSColor(theme.colors.fg)
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .font: font, .foregroundColor: NSColor(theme.colors.fgSubtle),
        ])
        if field.stringValue != text { field.stringValue = text }
        if isFocused, let window = field.window, window.firstResponder !== field.currentEditor() {
            window.makeFirstResponder(field)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: HzPaletteInput

        init(_ parent: HzPaletteInput) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            parent.text = field.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
            // An input method composing text keeps its keys (web `isComposing`).
            if textView.hasMarkedText() { return false }
            switch selector {
            case #selector(NSResponder.moveUp(_:)): return parent.onKey(.up)
            case #selector(NSResponder.moveDown(_:)): return parent.onKey(.down)
            case #selector(NSResponder.insertNewline(_:)): return parent.onKey(.enter)
            case #selector(NSResponder.cancelOperation(_:)): return parent.onKey(.escape)
            case #selector(NSResponder.insertTab(_:)): return parent.onKey(.tab(forward: true))
            case #selector(NSResponder.insertBacktab(_:)): return parent.onKey(.tab(forward: false))
            default: return false
            }
        }
    }
}

/// Reports when it becomes (or stops being, through its field editor) the first responder.
private final class HzPaletteNSField: NSTextField {
    var onFocus: ((Bool) -> Void)?

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok { onFocus?(true) }
        return ok
    }

    override func textDidEndEditing(_ notification: Notification) {
        super.textDidEndEditing(notification)
        onFocus?(false)
    }
}

extension View {
    /// A command palette (web `CommandPalette` as a dialog) over this view while `isPresented`: a scrim over the
    /// nearest `hzOverlayHost()`, the panel centred 18 % down. A click on the scrim, Escape, or running a row closes
    /// it; focus returns to where it was. With `hotkey`, ⌘K toggles it. The query is kept when it closes.
    public func hzCommandPalette(isPresented: Binding<Bool>, query: Binding<String>,
                                 items: [HzCommandItem] = HzCommandItem.defaults,
                                 tabs: [String] = HzCommandItem.defaultTabs,
                                 placeholder: String = "Search files, symbols and actions", hotkey: Bool = true,
                                 footer: String? = "↵ open · esc close") -> some View {
        modifier(HzCommandPaletteModifier(isPresented: isPresented, query: query, items: items, tabs: tabs,
                                          placeholder: placeholder, hotkey: hotkey, footer: footer))
    }
}

private struct HzCommandPaletteModifier: ViewModifier {
    let isPresented: Binding<Bool>
    let query: Binding<String>
    let items: [HzCommandItem]
    let tabs: [String]
    let placeholder: String
    let hotkey: Bool
    let footer: String?
    @State private var overlayID = UUID().uuidString
    /// The covered region's controls: focus returns to the one that had it when the palette opened.
    @State private var openerScope = HzFocusScope()

    func body(content: Content) -> some View {
        content
            .hzFocusScope(openerScope)
            .blur(radius: isPresented.wrappedValue ? 2 : 0) // web: the scrim's backdrop-blur-[2px]
            .background {
                if hotkey {
                    Button("Command palette") { isPresented.wrappedValue.toggle() }
                        .keyboardShortcut("k", modifiers: .command)
                        .opacity(0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .onChange(of: isPresented.wrappedValue) { _, open in
                if !open { DispatchQueue.main.async { openerScope.restoreLast() } }
            }
            .hzOverlay(id: "palette:\(overlayID)", isPresented: isPresented, placement: .centered,
                       modality: .scrim(dismissible: true), order: 100) {
                HzCommandPaletteStage {
                    HzCommandPalette(items: items, tabs: tabs, query: query, placeholder: placeholder,
                                     hotkey: hotkey, footer: footer) { isPresented.wrappedValue = false }
                }
            }
    }
}

/// Fills the host region and puts the palette 18 % down, centred (web `top-[18vh] mx-auto`).
private struct HzCommandPaletteStage<Content: View>: View {
    let content: Content
    @Environment(\.hzOverlayAnchorSize) private var host

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
            .padding(.top, (host.height * 0.18).rounded())
            .frame(width: host.width, height: host.height, alignment: .top)
    }
}
#endif
