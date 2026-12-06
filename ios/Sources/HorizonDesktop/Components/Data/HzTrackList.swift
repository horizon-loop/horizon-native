#if os(macOS)
import HorizonCore
import SwiftUI

/// The keys of the web's roving lists and grids (`useRoving`, plus the grid's page keys).
public enum HzListKey: Sendable, CaseIterable {
    case up, down, home, end, pageUp, pageDown

    /// The list key for a key press, if it is one.
    public init?(_ key: KeyEquivalent) {
        switch key {
        case .upArrow: self = .up
        case .downArrow: self = .down
        case .home: self = .home
        case .end: self = .end
        case .pageUp: self = .pageUp
        case .pageDown: self = .pageDown
        default: return nil
        }
    }
}

/// The web's roving keyboard model for vertical lists and grids (`useRoving`, ruling R59): arrows move one item and
/// clamp at the ends, Home and End jump to them, Page Up and Page Down move a page; disabled items are skipped and
/// never take the tab stop.
public enum HzListNavigation {
    /// The tab stop: the focused item, else the selected one, else the first enabled item.
    public static func tabStop<ID: Hashable>(focused: ID?, selected: ID?, in ids: [ID],
                                             isDisabled: (ID) -> Bool = { _ in false }) -> ID? {
        let enabled = ids.filter { !isDisabled($0) }
        return [focused, selected].compactMap { $0 }.first(where: enabled.contains) ?? enabled.first
    }

    /// The item `key` moves to from `current` (`page` items per page). A `current` that is missing or disabled acts
    /// as the first enabled item. Nil when every item is disabled.
    public static func target<ID: Hashable>(_ key: HzListKey, from current: ID?, in ids: [ID], page: Int = 1,
                                            isDisabled: (ID) -> Bool = { _ in false }) -> ID? {
        let enabled = ids.filter { !isDisabled($0) }
        guard !enabled.isEmpty else { return nil }
        let cur = current.flatMap { enabled.firstIndex(of: $0) } ?? 0
        let last = enabled.count - 1
        let step = max(1, page)
        let to: Int
        switch key {
        case .home: to = 0
        case .end: to = last
        case .up: to = cur - 1
        case .down: to = cur + 1
        case .pageUp: to = cur - step
        case .pageDown: to = cur + step
        }
        return enabled[min(last, max(0, to))]
    }
}

/// One row of an `HzTrackList` (web `TrackItem`).
public struct HzTrackItem: Identifiable, Sendable, Equatable {
    public var id: String
    public var label: String
    /// Leading icon; nil shows the folder (16, subtle).
    public var icon: HzIcon?
    public var description: String?
    public var trailing: String?
    public var disabled: Bool

    public init(_ id: String, label: String, icon: HzIcon? = nil, description: String? = nil,
                trailing: String? = nil, disabled: Bool = false) {
        self.id = id
        self.label = label
        self.icon = icon
        self.description = description
        self.trailing = trailing
        self.disabled = disabled
    }

    /// The web's demo projects (`DEFAULT_ITEMS`).
    public static let demo: [HzTrackItem] = [
        HzTrackItem("kotlin-service", label: "kotlin-service", description: "~/work/kotlin-service"),
        HzTrackItem("web-console", label: "web-console", description: "~/work/web-console"),
        HzTrackItem("billing-api", label: "billing-api", description: "~/work/billing-api"),
        HzTrackItem("data-pipeline", label: "data-pipeline", description: "~/work/data/pipeline"),
        HzTrackItem("design-system", label: "design-system", description: "~/dev/design-system"),
        HzTrackItem("infra", label: "infra", description: "~/work/infra"),
    ]
}

/// Selectable list whose hover and focus highlight is one raised keycap gliding between rows (web `TrackList`).
/// Rows are `sizes.listRow` tall (`dense`: `sizes.row`), 10 sideways, the icon, label (md) and description (sm,
/// subtle) 10 apart, an optional trailing note (xs, subtle) on the right, the key radius; the selection is the
/// `selected` fill. Click selects, double-click activates. Keyboard (one Tab stop: the focused, else selected, else
/// first row): Up/Down, Home/End move (clamped, disabled rows skipped), Space selects, Return selects and activates.
public struct HzTrackList: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let items: [HzTrackItem]
    let externalValue: Binding<String?>?
    let dense: Bool
    let label: String
    let highlighted: String?
    let onActivate: (String) -> Void

    @State private var ownValue: String?
    @State private var hovered: String?
    /// The row keyboard focus is on (the roving tab stop once the user moved it).
    @State private var cursor: String?
    @State private var keyboardFocus = false
    @State private var clickFocus = false
    @Namespace private var glide
    @FocusState private var hasFocus: Bool
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes

    /// - Parameters:
    ///   - value: controlled selection; when nil the list keeps its own, starting at `defaultValue`.
    ///   - highlighted: pins the hover highlight on a row (static mocks and screenshots, as the playground's
    ///     `Hovered` wrapper does).
    public init(items: [HzTrackItem] = HzTrackItem.demo, value: Binding<String?>? = nil, defaultValue: String? = nil,
                dense: Bool = false, accessibilityLabel: String = "List", highlighted: String? = nil,
                onActivate: @escaping (String) -> Void = { _ in }) {
        self.items = items
        self.externalValue = value
        self.dense = dense
        self.label = accessibilityLabel
        self.highlighted = highlighted
        self.onActivate = onActivate
        _ownValue = State(initialValue: defaultValue)
    }

    private var selected: String? { externalValue?.wrappedValue ?? ownValue }
    private func select(_ id: String) {
        if let externalValue { externalValue.wrappedValue = id } else { ownValue = id }
    }

    private func isDisabled(_ id: String) -> Bool { items.first { $0.id == id }?.disabled ?? true }

    private var tabStop: String? {
        HzListNavigation.tabStop(focused: cursor, selected: selected, in: items.map(\.id), isDisabled: isDisabled)
    }

    /// The row under the glide: pinned, else hovered, else the keyboard-focused row.
    private var lit: String? {
        let id = highlighted ?? hovered ?? (hasFocus && keyboardFocus ? tabStop : nil)
        return id.flatMap { isDisabled($0) ? nil : $0 }
    }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { row($0) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .focusable(interactions: .edit)
        .focused($hasFocus)
        .hzFocusScopeItem($hasFocus)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { handleKey($0) }
        .onChange(of: hasFocus) { _, focused in
            keyboardFocus = focused && !clickFocus
            clickFocus = false
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func row(_ item: HzTrackItem) -> some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.key)
        let isSelected = selected == item.id
        return HStack(spacing: hz(T.Space.s10)) {
            Group {
                if let icon = item.icon { HzIconView(icon, size: 16) } else { HzIconView(.folder, size: 16) }
            }
            .foregroundStyle(theme.colors.fgSubtle)
            .hzAuditTag("tracklist.icon")
            Text(item.label)
                .hzFont(HzDesktopTextStyle(hz.type.md))
                .foregroundStyle(theme.colors.fg)
                .lineLimit(1)
                .layoutPriority(1)
                .hzAuditTag("tracklist.label")
            if let description = item.description {
                Text(description)
                    .hzFont(HzDesktopTextStyle(hz.type.sm))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }
            if let trailing = item.trailing {
                Text(trailing)
                    .hzFont(HzDesktopTextStyle(hz.type.xs))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .fixedSize()
                    .hzAuditTag("tracklist.trailing")
            }
        }
        .padding(.horizontal, hz(T.Space.s10))
        .frame(height: dense ? sizes.row : sizes.listRow)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { if isSelected { shape.fill(theme.colors.selected) } }
        .background {
            if lit == item.id {
                Color.clear.hzRaisedHighlight(in: shape).matchedGeometryEffect(id: "hz.glide", in: glide)
            }
        }
        .hzAuditTag("tracklist.row", radius: hz.radius.key)
        .hzFocusRing(hasFocus && keyboardFocus && tabStop == item.id, in: shape)
        .hzDisabledLook(item.disabled)
        .contentShape(Rectangle())
        .onHover { inside in
            guard !item.disabled else { return }
            // Leaving a row clears the highlight only if no other row took it in the same pass, so moving between
            // rows glides instead of hiding and reappearing.
            if inside {
                withAnimation(T.Motion.out.animation(duration: T.Motion.d2)) { hovered = item.id }
            } else {
                DispatchQueue.main.async { if hovered == item.id { hovered = nil } }
            }
        }
        .hzCursor(item.disabled ? .notAllowed : .arrow)
        .gesture(TapGesture(count: 2).onEnded { if !item.disabled { onActivate(item.id) } })
        .simultaneousGesture(TapGesture().onEnded {
            guard !item.disabled else { return }
            if !hasFocus { clickFocus = true }
            keyboardFocus = false
            hasFocus = true
            cursor = item.id
            select(item.id)
        })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([item.label, item.description, item.trailing].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
        .accessibilityAction { if !item.disabled { select(item.id) } }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        if press.modifiers.contains(.command) || press.modifiers.contains(.control) || press.modifiers.contains(.option) {
            return .ignored
        }
        let ids = items.map(\.id)
        if let key = HzListKey(press.key), key != .pageUp, key != .pageDown {
            guard let to = HzListNavigation.target(key, from: tabStop, in: ids, isDisabled: isDisabled) else {
                return .ignored
            }
            keyboardFocus = true
            withAnimation(T.Motion.out.animation(duration: T.Motion.d2)) { cursor = to }
            return .handled
        }
        guard press.key == .return || press.key == .space, let id = tabStop else { return .ignored }
        keyboardFocus = true
        select(id)
        if press.key == .return { onActivate(id) }
        return .handled
    }
}
#endif
