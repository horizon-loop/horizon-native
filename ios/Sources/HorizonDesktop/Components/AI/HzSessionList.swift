#if os(macOS)
import HorizonCore
import SwiftUI

/// One agent session in an `HzSessionList` (web `SessionItem`).
public struct HzSessionItem: Identifiable, Sendable, Equatable {
    public struct Changes: Sendable, Equatable {
        public var added: Int
        public var removed: Int

        public init(added: Int, removed: Int) {
            self.added = added
            self.removed = removed
        }
    }

    public var id: String
    public var title: String
    public var status: HzAgentState
    /// When it last changed, already formatted ("now", "2m").
    public var updated: String
    public var branch: String?
    public var changes: Changes?
    public var unread: Bool

    public init(_ id: String, title: String, status: HzAgentState, updated: String, branch: String? = nil,
                changes: Changes? = nil, unread: Bool = false) {
        self.id = id
        self.title = title
        self.status = status
        self.updated = updated
        self.branch = branch
        self.changes = changes
        self.unread = unread
    }
}

/// Keyboard and selection of a session list (web `SessionList` with `useRoving`): one focused row moved by Up/Down
/// (no wrap), Home/End; Return or Space selects the focused row. The focus starts on the selection, else the first row.
public struct HzSessionListNavigation: Sendable, Equatable {
    public enum Key: Sendable { case up, down, home, end, select }

    public let ids: [String]
    public private(set) var focused: String?
    public private(set) var selected: String?

    public init(ids: [String], selected: String?) {
        self.ids = ids
        self.selected = selected
        self.focused = selected.flatMap { ids.contains($0) ? $0 : nil } ?? ids.first
    }

    /// The row that takes Tab focus.
    public var tabStop: String? { focused }

    /// A row took focus (a click or Tab).
    public mutating func focus(_ id: String) {
        if ids.contains(id) { focused = id }
    }

    /// A click: focus and select.
    public mutating func click(_ id: String) -> String? {
        guard ids.contains(id) else { return nil }
        focused = id
        selected = id
        return id
    }

    /// Applies a key; returns the newly selected id when the key selected one.
    @discardableResult
    public mutating func handle(_ key: Key) -> String? {
        guard !ids.isEmpty else { return nil }
        let index = focused.flatMap { ids.firstIndex(of: $0) }
        switch key {
        case .up: focused = ids[max(0, (index ?? 0) - 1)]
        case .down: focused = ids[min(ids.count - 1, index.map { $0 + 1 } ?? 0)]
        case .home: focused = ids.first
        case .end: focused = ids.last
        case .select:
            guard let focused else { return nil }
            selected = focused
            return focused
        }
        return nil
    }

    /// The controlled selection changed from outside.
    public mutating func sync(selected: String?) { self.selected = selected }
}

extension HzAgentState {
    /// The status dot of a session in this state (web `SessionList` `DOT`).
    public var sessionDot: HzStatusDotStatus {
        switch self {
        case .idle: return .idle
        case .thinking, .acting: return .ai
        case .waiting: return .warning
        case .error: return .error
        case .done: return .success
        }
    }
}

/// Sessions of an agent (web `SessionList`): a 36 tall header ("Sessions", base medium, 10 in; a small secondary
/// New session button 4 from the end), then the rows 4 below: each 8 × 10 padded, rounded `key`, the selected one on
/// `selected`. A row's first line (10 apart): status dot, title (base; semibold when unread), a warning dot while it
/// waits for you, the update time (xs subtle tabular); its second line, 4 below and 18 in: the branch chip (18 tall,
/// mono xs muted on hover-2, git-branch glyph) and the line counts at the end (mono xs, +added success, −removed
/// danger). A raised highlight glides under the hovered row. Keyboard: Up/Down, Home/End move focus; Return or Space
/// selects; a click selects.
public struct HzSessionList: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let sessions: [HzSessionItem]
    let externalSelection: Binding<String?>?
    let onNew: (() -> Void)?

    @State private var ownSelection: String?
    @State private var focusId: String?
    @State private var hovered: String?
    @State private var keyboardFocus = false
    @FocusState private var hasFocus: Bool
    @Namespace private var glide
    @Environment(\.hzDesktopTheme) private var theme

    /// `selection` is controlled when set; otherwise the list keeps its own, starting at `defaultSelection`.
    public init(sessions: [HzSessionItem], selection: Binding<String?>? = nil, defaultSelection: String? = nil,
                onNew: (() -> Void)? = nil) {
        self.sessions = sessions
        self.externalSelection = selection
        self.onNew = onNew
        _ownSelection = State(initialValue: defaultSelection)
    }

    private var selection: String? { externalSelection?.wrappedValue ?? ownSelection }
    private func select(_ id: String) {
        if let externalSelection { externalSelection.wrappedValue = id } else { ownSelection = id }
    }

    private var navigation: HzSessionListNavigation {
        var nav = HzSessionListNavigation(ids: sessions.map(\.id), selected: selection)
        if let focusId { nav.focus(focusId) }
        return nav
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
            HStack {
                Text("Sessions")
                    .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                    .foregroundStyle(theme.colors.fg)
                    .accessibilityAddTraits(.isHeader)
                    .hzAuditTag("sessions.header.title")
                Spacer(minLength: 0)
                HzIconButton(.plus, label: "New session", variant: .secondary, size: .sm) { onNew?() }
                    .hzAuditTag("sessions.header.new")
            }
            .padding(.leading, hz(T.Space.s10))
            .padding(.trailing, hz(T.Space.s4))
            .frame(height: hz(36)) // web: h-9
            .hzAuditTag("sessions.header")
            VStack(spacing: 0) {
                ForEach(sessions) { row($0) }
            }
            .focusable(interactions: .edit)
            .focused($hasFocus)
            .hzFocusScopeItem($hasFocus)
            .focusEffectDisabled()
            .onKeyPress(phases: .down, action: handleKey)
            .onChange(of: hasFocus) { _, f in if !f { keyboardFocus = false } }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Sessions")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ s: HzSessionItem) -> some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.key)
        let selected = selection == s.id
        let xs = HzDesktopTextStyle(hz.type.xs)
        let mono = HzDesktopTextStyle(hz.type.xs, family: .mono)
        return VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
            HStack(spacing: hz(T.Space.s10)) {
                HzStatusDot(s.status.sessionDot)
                Text(s.title).lineLimit(1).truncationMode(.tail)
                    .hzFont(HzDesktopTextStyle(hz.type.base, weight: s.unread ? T.Typography.Weight.semibold
                                                   : T.Typography.Weight.regular))
                    .foregroundStyle(theme.colors.fg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if s.status == .waiting {
                    Circle().fill(theme.colors.warning).frame(width: hz(8), height: hz(8))
                        .background(Circle().fill(theme.colors.surface).padding(hz(-2))) // web: ring-2 ring-hz-surface
                }
                Text(s.updated).font(xs.tabularFont).hzFont(xs).foregroundStyle(theme.colors.fgSubtle).fixedSize()
            }
            .hzAuditTag("session.row.title")
            if s.branch != nil || s.changes != nil {
                HStack(spacing: hz(T.Space.s8)) {
                    if let branch = s.branch {
                        HStack(spacing: hz(T.Space.s4)) {
                            HzIconView(.gitBranch, size: 12)
                            Text(branch).lineLimit(1).truncationMode(.tail).hzFont(mono)
                        }
                        .foregroundStyle(theme.colors.fgMuted)
                        .padding(.horizontal, hz(T.Space.s6))
                        .frame(height: hz(18)) // web: h-4.5
                        .background(theme.colors.hover2, in: RoundedRectangle(cornerRadius: hz.radius.chip))
                    }
                    Spacer(minLength: 0)
                    if let changes = s.changes {
                        HStack(spacing: hz(T.Space.s6)) {
                            Text("+\(changes.added)").foregroundStyle(theme.colors.successFg)
                            Text("−\(changes.removed)").foregroundStyle(theme.colors.dangerFg)
                        }
                        .font(mono.tabularFont).hzFont(mono)
                        .fixedSize()
                    }
                }
                .padding(.leading, hz(18)) // web: pl-[18px] (under the title: dot 8 + gap 10)
                .hzAuditTag("session.row.meta")
            }
        }
        .padding(.horizontal, hz(T.Space.s10))
        .padding(.vertical, hz(T.Space.s8))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { if selected { shape.fill(theme.colors.selected) } }
        .background {
            if hovered == s.id {
                Color.clear.hzRaisedHighlight(in: shape).matchedGeometryEffect(id: "hz.glide", in: glide)
            }
        }
        .hzAuditTag("session.row", radius: hz.radius.key)
        .hzFocusRing(hasFocus && keyboardFocus && navigation.focused == s.id, in: shape)
        .contentShape(Rectangle())
        .onHover { inside in
            if inside {
                withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d2)) { hovered = s.id }
            } else {
                DispatchQueue.main.async { if hovered == s.id { hovered = nil } }
            }
        }
        .onTapGesture {
            keyboardFocus = false
            var nav = navigation
            if let id = nav.click(s.id) {
                focusId = id
                select(id)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([s.title, s.status.label, s.unread ? "Unread" : nil, s.branch, s.updated]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { select(s.id) }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        let key: HzSessionListNavigation.Key
        switch press.key {
        case .upArrow: key = .up
        case .downArrow: key = .down
        case .home: key = .home
        case .end: key = .end
        case .return, .space: key = .select
        default: return .ignored
        }
        keyboardFocus = true
        var nav = navigation
        let selected = nav.handle(key)
        focusId = nav.focused
        if let selected { select(selected) }
        return .handled
    }
}
#endif
