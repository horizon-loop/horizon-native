#if os(macOS)
import HorizonCore
import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

// The tray menu shared by HzDropdownMenu and hzContextMenu (web `overlays/Menu.tsx`, `inputs/list.ts`): a raised tray
// of 36pt rows with one raised highlight that follows the pointer and the keyboard, checkbox and radio rows,
// submenus, separators and group labels.

/// One option of a radio group in a menu.
public struct HzMenuOption: Identifiable, Sendable, Hashable {
    public let value: String
    public let label: String
    public var id: String { value }

    public init(_ value: String, _ label: String) {
        self.value = value
        self.label = label
    }
}

/// One entry of a menu (web `MenuItem`): an action, a checkbox, a radio group, a submenu, a separator or a label.
public struct HzMenuItem: Identifiable {
    public enum Kind {
        case action(icon: HzIcon?, shortcut: String?, isDisabled: Bool, isDanger: Bool, perform: () -> Void)
        case checkbox(isOn: Binding<Bool>, shortcut: String?)
        case radio(selection: Binding<String>, options: [HzMenuOption])
        /// `isInitiallyOpen` (web `defaultOpen`): the submenu opens with its menu (specimens, mocks).
        case submenu(icon: HzIcon?, items: [HzMenuItem], isInitiallyOpen: Bool)
        case separator
        case label
    }

    public let id: String
    public let label: String
    public let kind: Kind

    public init(id: String, label: String, kind: Kind) {
        self.id = id
        self.label = label
        self.kind = kind
    }

    /// An action row: leading icon, trailing shortcut text, disabled (dimmed, skipped by the keyboard), danger (red
    /// text and icon, never a fill).
    public static func item(_ id: String, _ label: String, icon: HzIcon? = nil, shortcut: String? = nil,
                            isDisabled: Bool = false, isDanger: Bool = false,
                            action: @escaping () -> Void = {}) -> HzMenuItem {
        HzMenuItem(id: id, label: label, kind: .action(icon: icon, shortcut: shortcut, isDisabled: isDisabled,
                                                       isDanger: isDanger, perform: action))
    }

    /// A row that toggles `isOn` and shows a check while on.
    public static func checkbox(_ id: String, _ label: String, isOn: Binding<Bool>,
                                shortcut: String? = nil) -> HzMenuItem {
        HzMenuItem(id: id, label: label, kind: .checkbox(isOn: isOn, shortcut: shortcut))
    }

    /// One row per option; the selected one shows a dot.
    public static func radio(_ id: String, selection: Binding<String>, options: [HzMenuOption]) -> HzMenuItem {
        HzMenuItem(id: id, label: "", kind: .radio(selection: selection, options: options))
    }

    /// A row that opens `items` beside it (pointer rest, click, Right, Return or Space).
    public static func submenu(_ id: String, _ label: String, icon: HzIcon? = nil, isInitiallyOpen: Bool = false,
                               items: [HzMenuItem]) -> HzMenuItem {
        HzMenuItem(id: id, label: label, kind: .submenu(icon: icon, items: items, isInitiallyOpen: isInitiallyOpen))
    }

    /// A groove between groups.
    public static func separator(_ id: String) -> HzMenuItem { HzMenuItem(id: id, label: "", kind: .separator) }

    /// A caps group label.
    public static func label(_ id: String, _ label: String) -> HzMenuItem {
        HzMenuItem(id: id, label: label, kind: .label)
    }
}

/// A flattened, navigable row of a panel.
private struct HzMenuRow {
    enum Lead { case none, blank, icon(HzIcon), check(Bool), radio(Bool) }

    let key: String
    let label: String
    let lead: Lead
    let shortcut: String?
    let isDisabled: Bool
    let isDanger: Bool
    let submenu: [HzMenuItem]?
    let opensInitially: Bool
    let perform: () -> Void
}

private enum HzMenuNode: Identifiable {
    case row(Int)
    case separator(String)
    case label(String, String)

    var id: String {
        switch self {
        case .row(let i): return "row.\(i)"
        case .separator(let id): return "sep.\(id)"
        case .label(let id, _): return "label.\(id)"
        }
    }
}

private func hzMenuLayout(_ items: [HzMenuItem]) -> (nodes: [HzMenuNode], rows: [HzMenuRow]) {
    // Every row gets the 16pt lead slot when any row has an icon, a check or a dot, so labels line up.
    let lead = items.contains {
        switch $0.kind {
        case .checkbox, .radio: return true
        case .action(let icon, _, _, _, _), .submenu(let icon, _, _): return icon != nil
        default: return false
        }
    }
    func slot(_ icon: HzIcon?) -> HzMenuRow.Lead { icon.map { .icon($0) } ?? (lead ? .blank : .none) }
    var nodes: [HzMenuNode] = []
    var rows: [HzMenuRow] = []
    func add(_ row: HzMenuRow) {
        nodes.append(.row(rows.count))
        rows.append(row)
    }
    for item in items {
        switch item.kind {
        case let .action(icon, shortcut, isDisabled, isDanger, perform):
            add(HzMenuRow(key: item.id, label: item.label, lead: slot(icon), shortcut: shortcut,
                          isDisabled: isDisabled, isDanger: isDanger, submenu: nil, opensInitially: false,
                          perform: perform))
        case let .checkbox(isOn, shortcut):
            add(HzMenuRow(key: item.id, label: item.label, lead: .check(isOn.wrappedValue), shortcut: shortcut,
                          isDisabled: false, isDanger: false, submenu: nil, opensInitially: false,
                          perform: { isOn.wrappedValue.toggle() }))
        case let .radio(selection, options):
            for option in options {
                add(HzMenuRow(key: "\(item.id).\(option.value)", label: option.label,
                              lead: .radio(selection.wrappedValue == option.value), shortcut: nil, isDisabled: false,
                              isDanger: false, submenu: nil, opensInitially: false,
                              perform: { selection.wrappedValue = option.value }))
            }
        case let .submenu(icon, subItems, isInitiallyOpen):
            add(HzMenuRow(key: item.id, label: item.label, lead: slot(icon), shortcut: nil, isDisabled: false,
                          isDanger: false, submenu: subItems, opensInitially: isInitiallyOpen, perform: {}))
        case .separator:
            nodes.append(.separator(item.id))
        case .label:
            nodes.append(.label(item.id, item.label))
        }
    }
    return (nodes, rows)
}

/// The menu tray (web `MenuPanel`): `hz-tray`, tray radius, 8 padding, at least 240 wide; rows 36 tall, 10 sideways,
/// 8 between parts, text md; a 16pt lead slot (icon muted, check, radio dot), the shortcut mono sm subtle 24 after
/// the label, a chevron on submenu rows; separators a groove centred in 18; group labels caps xs subtle.
///
/// One raised highlight (the keycap recipe) glides to the hovered or keyboard-highlighted row and rests on a
/// submenu's row while it is open. Keyboard (while the panel has focus): Up/Down (no wrap), Home/End, Return or
/// Space activates, Right opens a submenu and Left closes it, Escape closes the whole menu, typing jumps to the next
/// row starting with the typed text. Activating a row runs it and closes the menu.
public struct HzMenuPanel: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let items: [HzMenuItem]
    let takesFocus: Bool
    let onDismiss: (_ byKeyboard: Bool) -> Void
    let onCloseSubmenu: (() -> Void)?

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var highlighted: Int?
    @State private var openSubmenu: String?
    @State private var submenuTakesFocus = false
    @State private var hoverOpen: Task<Void, Never>?
    @State private var search = ""
    @State private var searchTime = Date.distantPast
    @FocusState private var focused: Bool
    @Namespace private var glide

    /// `highlightsFirst`: the first enabled row starts highlighted (Radix does so when the menu is opened from the
    /// keyboard); `nil` decides from the event that opened it. `onDismiss` runs when a row is activated or Escape is
    /// pressed (`byKeyboard`: focus should go back to the trigger).
    public init(items: [HzMenuItem], highlightsFirst: Bool? = nil, takesFocus: Bool = true,
                onDismiss: @escaping (_ byKeyboard: Bool) -> Void) {
        self.init(items: items, highlightsFirst: highlightsFirst, takesFocus: takesFocus, onDismiss: onDismiss,
                  onCloseSubmenu: nil)
    }

    init(items: [HzMenuItem], highlightsFirst: Bool?, takesFocus: Bool, onDismiss: @escaping (Bool) -> Void,
         onCloseSubmenu: (() -> Void)?) {
        self.items = items
        self.takesFocus = takesFocus
        self.onDismiss = onDismiss
        self.onCloseSubmenu = onCloseSubmenu
        let rows = hzMenuLayout(items).rows
        let initial = rows.first { $0.opensInitially && $0.submenu != nil }
        _openSubmenu = State(initialValue: initial?.key)
        // State keeps only the first value: the panel's first appearance, while the opening event is current.
        let first = highlightsFirst ?? HzMenuPanel.isKeyboardEvent
        _highlighted = State(initialValue: first ? rows.firstIndex { !$0.isDisabled } : nil)
    }

    /// Whether the event being handled is a key press.
    static var isKeyboardEvent: Bool {
        #if canImport(AppKit)
        let type = NSApp?.currentEvent?.type
        return type == .keyDown || type == .keyUp
        #else
        return false
        #endif
    }

    public var body: some View {
        let layout = hzMenuLayout(items)
        let rows = layout.rows
        let shown = openSubmenu.flatMap { key in rows.firstIndex { $0.key == key } } ?? highlighted
        VStack(alignment: .leading, spacing: 0) {
            ForEach(layout.nodes) { node in
                switch node {
                case .row(let index):
                    row(rows[index], index: index, highlighted: shown == index, rows: rows)
                case .separator(let id):
                    HzGroove(.horizontal)
                        .padding(.horizontal, hz(T.Space.s10))
                        .padding(.vertical, hz(8.5)) // web: my-[8.5px], one groove line centred in an 18px block
                        .hzAuditTag("menu.separator.\(id)")
                case .label(let id, let text):
                    Text(text)
                        .hzFont(.caps(hz.type.xs))
                        .foregroundStyle(theme.colors.fgSubtle)
                        .padding(.horizontal, hz(T.Space.s10))
                        .padding(.top, hz(T.Space.s8))
                        .padding(.bottom, hz(T.Space.s4))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .hzAuditTag("menu.label.\(id)")
                }
            }
        }
        .frame(minWidth: hz(240) - 2 * hz.trayPad, alignment: .leading) // web: min-w-[240px] (border box)
        .animation(isStatic || reduceMotion ? nil : T.Motion.out.animation(duration: T.Motion.d2), value: shown)
        .padding(hz.trayPad)
        .fixedSize()
        .foregroundStyle(theme.colors.fg)
        .hzTray(in: HzTrayShape(radius: .tray, metrics: hz))
        .hzAuditTag("menu", radius: hz.radius.tray)
        .contentShape(Rectangle())
        .onHover { inside in
            if !inside && openSubmenu == nil { highlighted = nil }
        }
        .focusable(interactions: .edit)
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { press in handleKey(press, rows: rows) }
        .onAppear { if takesFocus && !isStatic { focused = true } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    // MARK: Rows

    @ViewBuilder
    private func row(_ row: HzMenuRow, index: Int, highlighted isHighlighted: Bool, rows: [HzMenuRow]) -> some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.key)
        HStack(spacing: hz(T.Space.s8)) {
            lead(row)
            Text(row.label)
                .hzFont(HzDesktopTextStyle(hz.type.md))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let shortcut = row.shortcut {
                Text(shortcut)
                    .hzFont(HzDesktopTextStyle(hz.type.sm, family: .mono))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .padding(.leading, hz(T.Space.s24))
            }
            if row.submenu != nil {
                HzIconView(.chevronRight, size: 16).foregroundStyle(theme.colors.fgSubtle)
            }
        }
        .hzAuditTag("menu.row.\(index).content")
        .padding(.horizontal, hz(T.Space.s10))
        .frame(maxWidth: .infinity, minHeight: sizes.listRow, maxHeight: sizes.listRow, alignment: .leading)
        .foregroundStyle(row.isDanger ? theme.colors.dangerFg : theme.colors.fg)
        .background {
            if isHighlighted {
                Color.clear.hzRaisedHighlight(in: shape).matchedGeometryEffect(id: "highlight", in: glide)
            }
        }
        .hzAuditTag("menu.row.\(index)", radius: hz.radius.key)
        .hzDisabledLook(row.isDisabled)
        .contentShape(Rectangle())
        .onHover { inside in hover(index, inside: inside, rows: rows) }
        .onTapGesture { activate(index, rows: rows, byKeyboard: false) }
        .hzCursor(row.isDisabled ? .notAllowed : .arrow)
        .hzOverlay(id: "menu.sub.\(row.key)", isPresented: submenuBinding(row),
                   placement: HzOverlayPlacement(.submenu, offset: hz(T.Space.s4), alignOffset: -hz(T.Space.s8)),
                   modality: .attached) {
            HzMenuPanel(items: row.submenu ?? [], highlightsFirst: submenuTakesFocus, takesFocus: submenuTakesFocus,
                        onDismiss: onDismiss, onCloseSubmenu: {
                            openSubmenu = nil
                            focused = true
                        })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.label)
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isSelectedRow(row) ? .isSelected : [])
        .accessibilityAction { activate(index, rows: rows, byKeyboard: false) }
    }

    @ViewBuilder
    private func lead(_ row: HzMenuRow) -> some View {
        let slot = CGSize(width: 16, height: 16)
        switch row.lead {
        case .none:
            EmptyView()
        case .blank:
            Color.clear.frame(width: slot.width, height: slot.height)
        case .icon(let icon):
            HzIconView(icon, size: 16)
                .foregroundStyle(row.isDanger ? theme.colors.dangerFg : theme.colors.fgMuted)
                .frame(width: slot.width, height: slot.height)
        case .check(let on):
            ZStack { if on { HzIconView(.check, size: 16).foregroundStyle(theme.colors.fg) } }
                .frame(width: slot.width, height: slot.height)
        case .radio(let on):
            ZStack { if on { Circle().fill(theme.colors.fg).frame(width: hz(6), height: hz(6)) } }
                .frame(width: slot.width, height: slot.height)
        }
    }

    private func isSelectedRow(_ row: HzMenuRow) -> Bool {
        switch row.lead {
        case .check(let on), .radio(let on): return on
        default: return false
        }
    }

    private func submenuBinding(_ row: HzMenuRow) -> Binding<Bool> {
        guard row.submenu != nil else { return .constant(false) }
        return Binding(get: { openSubmenu == row.key }, set: { if !$0 && openSubmenu == row.key { openSubmenu = nil } })
    }

    // MARK: Pointer

    private func hover(_ index: Int, inside: Bool, rows: [HzMenuRow]) {
        hoverOpen?.cancel()
        guard inside else { return }
        let row = rows[index]
        if row.isDisabled {
            if openSubmenu == nil { highlighted = nil }
            return
        }
        if !isStatic { focused = true }
        highlighted = index
        if row.submenu != nil {
            guard openSubmenu != row.key else { return }
            // Radix opens a submenu once the pointer rests on its row for a moment.
            hoverOpen = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(100))
                if !Task.isCancelled { open(row.key, focus: false) }
            }
        } else if openSubmenu != nil {
            openSubmenu = nil
        }
    }

    private func open(_ key: String, focus: Bool) {
        submenuTakesFocus = focus
        openSubmenu = key
    }

    private func activate(_ index: Int, rows: [HzMenuRow], byKeyboard: Bool) {
        let row = rows[index]
        guard !row.isDisabled else { return }
        highlighted = index
        if row.submenu != nil {
            open(row.key, focus: byKeyboard)
            return
        }
        row.perform()
        onDismiss(byKeyboard)
    }

    // MARK: Keyboard

    private func handleKey(_ press: KeyPress, rows: [HzMenuRow]) -> KeyPress.Result {
        let enabled = rows.indices.filter { !rows[$0].isDisabled }
        guard !enabled.isEmpty else { return press.key == .escape ? dismiss() : .ignored }
        let current = highlighted.flatMap { enabled.firstIndex(of: $0) }
        // While a typeahead search is running, Space is part of it.
        if press.key == .space && Date().timeIntervalSince(searchTime) <= 1 {
            return typeahead(press, rows: rows, enabled: enabled)
        }
        switch press.key {
        case .downArrow:
            highlighted = current.map { enabled[min($0 + 1, enabled.count - 1)] } ?? enabled.first
        case .upArrow:
            highlighted = current.map { enabled[max($0 - 1, 0)] } ?? enabled.last
        case .home, .pageUp:
            highlighted = enabled.first
        case .end, .pageDown:
            highlighted = enabled.last
        case .return, .space:
            guard let highlighted else { return .handled }
            activate(highlighted, rows: rows, byKeyboard: true)
        case .rightArrow:
            if let highlighted, rows[highlighted].submenu != nil { activate(highlighted, rows: rows, byKeyboard: true) }
        case .leftArrow:
            guard let onCloseSubmenu else { return .ignored }
            onCloseSubmenu()
        case .escape:
            return dismiss()
        default:
            return typeahead(press, rows: rows, enabled: enabled)
        }
        if openSubmenu != nil, press.key != .rightArrow, press.key != .return, press.key != .space {
            openSubmenu = nil
        }
        return .handled
    }

    private func dismiss() -> KeyPress.Result {
        onDismiss(true)
        return .handled
    }

    /// Radix typeahead: typed characters within a second form a search; repeating one character cycles through the
    /// rows starting with it.
    private func typeahead(_ press: KeyPress, rows: [HzMenuRow], enabled: [Int]) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]),
              let character = press.characters.first, !character.isNewline,
              character.isLetter || character.isNumber || character.isPunctuation || character == " "
        else { return .ignored }
        let now = Date()
        search = now.timeIntervalSince(searchTime) > 1 ? String(character) : search + String(character)
        searchTime = now
        let lowered = search.lowercased()
        let needle = lowered.allSatisfy { $0 == lowered.first } ? String(lowered.prefix(1)) : lowered
        let start = highlighted.flatMap { enabled.firstIndex(of: $0) } ?? -1
        let wrapped = (0..<enabled.count).map { enabled[(start + 1 + $0) % enabled.count] }
        let candidates = needle.count == 1 ? wrapped.filter { $0 != highlighted } + [highlighted].compactMap { $0 }
            : [highlighted].compactMap { $0 } + wrapped.filter { $0 != highlighted }
        if let match = candidates.first(where: { rows[$0].label.lowercased().hasPrefix(needle) }) {
            highlighted = match
            if openSubmenu != nil { openSubmenu = nil }
        }
        return .handled
    }
}
#endif
