#if os(macOS)
import HorizonCore
import SwiftUI

/// One open file in an `HzEditorTabs` strip (web `EditorTab`).
public struct HzEditorTab: Identifiable, Sendable, Equatable {
    public let id: String
    public let label: String
    /// The file icon; from the label's extension when nil.
    public let kind: HzFileKind?
    /// Unsaved changes: a 6pt dot that turns into the close button on hover.
    public let isDirty: Bool
    /// Pinned tabs show a pin and cannot be closed.
    public let isPinned: Bool
    /// A preview tab (opened by a single click): italic.
    public let isPreview: Bool

    public init(_ id: String, label: String, kind: HzFileKind? = nil, isDirty: Bool = false, isPinned: Bool = false,
                isPreview: Bool = false) {
        self.id = id
        self.label = label
        self.kind = kind
        self.isDirty = isDirty
        self.isPinned = isPinned
        self.isPreview = isPreview
    }

    var fileKind: HzFileKind { kind ?? .from(name: label) }
    var isClosable: Bool { !isPinned }

    /// The web demo: a dirty file, a plain one, a preview tab and a pinned one.
    public static let demo: [HzEditorTab] = [
        HzEditorTab("invoice", label: "InvoiceService.kt", kind: .kotlin, isDirty: true),
        HzEditorTab("rates", label: "RateTable.kt", kind: .kotlin),
        HzEditorTab("json", label: "rates.json", kind: .json, isPreview: true),
        HzEditorTab("readme", label: "README.md", kind: .md, isPinned: true),
    ]
}

/// The tab-strip rules of `HzEditorTabs`, apart from the view: which tab a close leaves active and where keyboard
/// focus goes.
public enum HzEditorTabsLogic {
    /// The tab that takes over when `id` closes: the next one, else the previous one (nil when it was the last).
    public static func neighbour(closing id: String, in tabs: [HzEditorTab]) -> String? {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return nil }
        if index + 1 < tabs.count { return tabs[index + 1].id }
        return index > 0 ? tabs[index - 1].id : nil
    }

    /// The tab ⌘W closes: the active one, when it can be closed.
    public static func closeTarget(active: String?, in tabs: [HzEditorTab]) -> String? {
        guard let active, let tab = tabs.first(where: { $0.id == active }), tab.isClosable else { return nil }
        return active
    }

    /// Whether the close button shows at rest: on the selected tab unless it is dirty (its dot shows there).
    public static func showsCloseAtRest(_ tab: HzEditorTab, selected: Bool) -> Bool {
        tab.isClosable && selected && !tab.isDirty
    }
}

/// The open-files strip above the editor (web `EditorTabs`): 40 tall, 6 from its ends, tabs 2 apart. A tab is 30 tall
/// with the control radius, 12 before its file icon, 7 between icon and label, 28 after the label for its trailing
/// slot: the close button (shown on hover, on focus, and at rest on the selected tab), the dirty dot (which the close
/// button replaces on hover) or the pin. The selected tab is the raised highlight; the others are muted and tint on
/// hover. Preview tabs are italic.
///
/// Too many tabs scroll sideways with 20pt fades at the clipped ends, and the selected tab scrolls into view.
/// Keyboard: one Tab stop; Left and Right move focus between tabs, Return or Space opens the focused one, Delete or
/// Backspace closes it (focus moves to its neighbour), and ⌘W closes the active tab anywhere in the window.
public struct HzEditorTabs<Actions: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let tabs: [HzEditorTab]
    let externalActive: Binding<String>?
    let onClose: ((String) -> Void)?
    let actions: Actions

    @State private var ownActive: String
    @State private var roving = HzRovingFocus(axis: .horizontal, loops: false)
    @State private var scroll = HzScrollMetrics()
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic

    /// `onClose` nil: tabs cannot be closed (no close buttons, no shortcuts).
    public init(tabs: [HzEditorTab], active: Binding<String>? = nil, defaultActive: String? = nil,
                onClose: ((String) -> Void)? = nil, @ViewBuilder actions: () -> Actions) {
        self.tabs = tabs
        self.externalActive = active
        self.onClose = onClose
        self.actions = actions()
        _ownActive = State(initialValue: defaultActive ?? tabs.first?.id ?? "")
    }

    private var active: String { externalActive?.wrappedValue ?? ownActive }

    private func activate(_ id: String) {
        if let externalActive { externalActive.wrappedValue = id } else { ownActive = id }
    }

    /// The strip height (web `h-10`).
    public static var height: CGFloat { 40 }

    public var body: some View {
        HStack(spacing: hz(T.Space.s4)) {
            strip
            if Actions.self != EmptyView.self {
                HStack(spacing: hz(T.Space.s2)) { actions }.hzAuditTag("tabs.actions")
            }
        }
        .padding(.horizontal, hz(T.Space.s6))
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .background { closeShortcut }
        .hzAuditTag("editor.tabs")
    }

    private var strip: some View {
        GeometryReader { outer in
            ScrollViewReader { proxy in
                Group {
                    if isStatic {
                        row.fixedSize().frame(width: outer.size.width, height: outer.size.height, alignment: .leading)
                            .clipped()
                    } else {
                        ScrollView(.horizontal) { row.frame(height: outer.size.height) }
                            .scrollIndicators(.never)
                    }
                }
                .coordinateSpace(name: "hz.editor.tabs")
                .mask(fade(width: outer.size.width))
                .onChange(of: active) { _, id in
                    withAnimation(isStatic ? nil : T.Motion.out.animation(duration: T.Motion.d2)) {
                        proxy.scrollTo(id)
                    }
                }
            }
            .onAppear { scroll.viewport = outer.size.width }
            .onChange(of: outer.size.width) { _, width in scroll.viewport = width }
        }
        // web: the scroller is as tall as its tabs (30) and clips what lies outside them, the selected tab's key
        // ring and shadow included.
        .frame(maxWidth: .infinity)
        .frame(height: hz(30))
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Open files")
    }

    private var row: some View {
        HStack(spacing: hz(T.Space.s2)) {
            ForEach(tabs) { tab in
                tabView(tab).id(tab.id)
            }
        }
        .background(GeometryReader { proxy in
            let frame = proxy.frame(in: .named("hz.editor.tabs"))
            Color.clear
                .onAppear { scroll.content = (frame.minX, frame.width) }
                .onChange(of: frame) { _, new in scroll.content = (new.minX, new.width) }
        })
        .hzRovingFocus(roving)
    }

    /// web: a 20pt fade at an end only while content is clipped there.
    private func fade(width: CGFloat) -> some View {
        let left = scroll.clipsLeading ? min(20 / max(width, 1), 0.5) : 0
        let right = scroll.clipsTrailing ? min(20 / max(width, 1), 0.5) : 0
        return LinearGradient(stops: [
            .init(color: left > 0 ? .clear : .black, location: 0),
            .init(color: .black, location: left),
            .init(color: .black, location: 1 - right),
            .init(color: right > 0 ? .clear : .black, location: 1),
        ], startPoint: .leading, endPoint: .trailing)
    }

    // MARK: Tab

    private func tabView(_ tab: HzEditorTab) -> some View {
        let selected = tab.id == active
        let shape = RoundedRectangle(cornerRadius: hz.radius.control)
        let style = HzDesktopTextStyle(hz.type.base)
        return HzPressable(rovingID: tab.id, action: { activate(tab.id) }) { interaction in
            let lit = interaction.isHovered || interaction.isFocused
            HStack(spacing: hz(7)) { // web: gap-[7px]
                HzFileIcon(tab.fileKind, size: hz(14))
                HzLabel(tab.label, style, oblique: tab.isPreview)
                    .hzAuditTag("editor.tab.\(tab.id).label")
            }
            .hzAuditTag("editor.tab.\(tab.id).content")
            .padding(.leading, hz(T.Space.s12))
            .padding(.trailing, hz(28)) // web: pr-7, the trailing slot's room
            .frame(height: hz(30))
            .foregroundStyle(selected || interaction.isHovered ? theme.colors.fg : theme.colors.fgMuted)
            .background {
                if selected {
                    Color.clear.hzRaisedHighlight(in: shape)
                } else if interaction.isHovered {
                    shape.fill(theme.colors.hover2)
                }
            }
            .overlay(alignment: .trailing) { slot(tab, selected: selected, lit: lit).padding(.trailing, hz(T.Space.s6)) }
            .hzFocusRing(interaction.isFocused, in: shape)
            .hzAuditTag("editor.tab.\(tab.id)", radius: hz.radius.control)
        }
        .onKeyPress(keys: [.delete, .deleteForward]) { _ in
            guard tab.isClosable, onClose != nil else { return .ignored }
            closeFromKeyboard(tab.id)
            return .handled
        }
        .accessibilityLabel(tab.isDirty ? "\(tab.label), unsaved changes" : tab.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// The trailing 16pt slot: pin, close button, or dirty dot.
    @ViewBuilder private func slot(_ tab: HzEditorTab, selected: Bool, lit: Bool) -> some View {
        if tab.isPinned {
            HzIconView(.pin, size: 12) // web: size-4 with p-0.5
                .foregroundStyle(theme.colors.fgSubtle)
                .frame(width: hz(16), height: hz(16))
                .accessibilityHidden(true)
        } else if onClose != nil && (lit || HzEditorTabsLogic.showsCloseAtRest(tab, selected: selected)) {
            HzEditorTabClose(label: tab.label) { onClose?(tab.id) }
        } else if tab.isDirty {
            Circle().fill(theme.colors.fgSubtle).frame(width: hz(6), height: hz(6))
                .frame(width: hz(16), height: hz(16))
                .accessibilityHidden(true)
        }
    }

    // MARK: Closing

    /// Closes a tab and keeps keyboard focus in the strip: on the next tab, or the previous one after the last.
    private func closeFromKeyboard(_ id: String) {
        guard let onClose else { return }
        let next = HzEditorTabsLogic.neighbour(closing: id, in: tabs)
        onClose(id)
        if let next {
            roving.tabStop = next
            roving.request = next
        }
    }

    /// ⌘W closes the active tab while the strip's window is key (a disabled shortcut leaves ⌘W to the window).
    @ViewBuilder private var closeShortcut: some View {
        if !isStatic, let onClose {
            let target = HzEditorTabsLogic.closeTarget(active: active, in: tabs)
            Button("Close Tab") { if let target { onClose(target) } }
                .keyboardShortcut("w", modifiers: .command)
                .disabled(target == nil)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }
}

extension HzEditorTabs where Actions == EmptyView {
    /// A strip without trailing actions.
    public init(tabs: [HzEditorTab], active: Binding<String>? = nil, defaultActive: String? = nil,
                onClose: ((String) -> Void)? = nil) {
        self.init(tabs: tabs, active: active, defaultActive: defaultActive, onClose: onClose) { EmptyView() }
    }
}

/// The 16pt close button in a tab's slot: chip radius, a 12pt X, subtle; hover tints it.
private struct HzEditorTabClose: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let label: String
    let action: () -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HzPressable(focusable: false, action: action) { interaction in
            HzIconView(.close, size: 12)
                .foregroundStyle(interaction.isHovered ? theme.colors.fg : theme.colors.fgSubtle)
                .frame(width: hz(16), height: hz(16))
                .background(RoundedRectangle(cornerRadius: hz.radius.chip)
                    .fill(interaction.isHovered ? theme.colors.hover2 : .clear))
        }
        .accessibilityLabel("Close \(label)")
    }
}

/// Where a horizontal scroller's content sits against its viewport.
struct HzScrollMetrics: Equatable {
    var viewport: CGFloat = 0
    var content: (minX: CGFloat, width: CGFloat) = (0, 0)

    var clipsLeading: Bool { content.minX < -1 }
    var clipsTrailing: Bool { content.minX + content.width > viewport + 1 }

    static func == (a: HzScrollMetrics, b: HzScrollMetrics) -> Bool {
        a.viewport == b.viewport && a.content == b.content
    }
}

// MARK: Path bar

/// One segment of an `HzPathBar` (web `PathBarSegment`): a label with an optional file icon.
public struct HzPathBarSegment: Sendable, Equatable {
    public let label: String
    public let kind: HzFileKind?
    public let icon: HzIcon?

    public init(_ label: String, kind: HzFileKind? = nil, icon: HzIcon? = nil) {
        self.label = label
        self.kind = kind
        self.icon = icon
    }

    /// The web demo: billing › service › InvoiceService › post().
    public static let demo: [HzPathBarSegment] = [
        HzPathBarSegment("billing", kind: .module), HzPathBarSegment("service", kind: .folder),
        HzPathBarSegment("InvoiceService", kind: .kotlin), HzPathBarSegment("post()"),
    ]
}

/// The code location above the editor (web `PathBar`): 28 tall between soft hairlines, 16 from its ends, text sm
/// muted with the last segment (the current location) in the foreground, segments 6 apart after 12pt chevrons. Not
/// interactive.
public struct HzPathBar: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let segments: [HzPathBarSegment]
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ segments: [HzPathBarSegment]) { self.segments = segments }

    public var body: some View {
        HStack(spacing: hz(T.Space.s6)) {
            ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                if index > 0 {
                    HzIconView(.chevronRight, size: 12).foregroundStyle(theme.colors.fgSubtle)
                }
                HStack(spacing: hz(T.Space.s6)) {
                    if let icon = segment.icon {
                        HzIconView(icon, size: 14)
                    } else if let kind = segment.kind {
                        HzFileIcon(kind, size: hz(14))
                    }
                    HzLabel(segment.label, HzDesktopTextStyle(hz.type.sm))
                }
                .foregroundStyle(index == segments.count - 1 ? theme.colors.fg : theme.colors.fgMuted)
            }
        }
        .hzAuditTag("pathbar.content")
        .padding(.horizontal, hz(T.Space.s16))
        .frame(height: hz(28), alignment: .center) // web: h-7, the border-y inside it
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { theme.colors.lineSoft.frame(height: 1) }
        .overlay(alignment: .bottom) { theme.colors.lineSoft.frame(height: 1) }
        .hzAuditTag("pathbar")
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Code path: " + segments.map(\.label).joined(separator: ", "))
    }
}
#endif
