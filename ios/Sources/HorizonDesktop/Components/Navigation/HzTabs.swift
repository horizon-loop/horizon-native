#if os(macOS)
import HorizonCore
import SwiftUI

/// One tab (web `TabItem`): label, optional 14pt icon, count bubble, disabled, closable (a close button after it;
/// Delete or Backspace on the focused tab close it too).
public struct HzTabItem: Identifiable, Hashable, Sendable {
    public let value: String
    public let label: String
    public let icon: HzIcon?
    public let count: Int?
    public let isDisabled: Bool
    public let isClosable: Bool
    public var id: String { value }

    public init(_ value: String, _ label: String, icon: HzIcon? = nil, count: Int? = nil, isDisabled: Bool = false,
                isClosable: Bool = false) {
        self.value = value
        self.label = label
        self.icon = icon
        self.count = count
        self.isDisabled = isDisabled
        self.isClosable = isClosable
    }

    /// The web demo tabs: Overview, Changes (12), Checks, Files.
    public static let demo: [HzTabItem] = [
        HzTabItem("overview", "Overview"), HzTabItem("changes", "Changes", count: 12),
        HzTabItem("checks", "Checks"), HzTabItem("files", "Files"),
    ]
}

/// `pill`: a well holding a sliding raised keycap (page content). `underline`: dense chrome, a sliding ink bar on a
/// hairline.
public enum HzTabsVariant: String, Sendable, CaseIterable { case pill, underline }

/// Tab sizes: `sm` (pill 24 / underline 32 tall, 10 sideways, text sm) and `md` (28 / 36, 12, text base).
public enum HzTabsSize: String, Sendable, CaseIterable { case sm, md }

private struct HzTabsSelectionKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// The selected tab of the enclosing `HzTabs` (its `HzTabPanel`s show only for it).
    var hzTabsSelection: String? {
        get { self[HzTabsSelectionKey.self] }
        set { self[HzTabsSelectionKey.self] = newValue }
    }
}

/// Tabbed navigation (web `Tabs`): the tab list, then the panels 12 below it. Inactive labels are muted (full
/// foreground on hover). One indicator slides to the selected tab. Keyboard: the list takes focus as one stop (Tab);
/// Left/Right move to the previous/next enabled tab and select it, Home/End the first/last (Radix automatic
/// activation), with the focus ring on the selected tab; Delete or Backspace close a closable tab.
public struct HzTabs<Panels: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let items: [HzTabItem]
    @Binding var selection: String
    let variant: HzTabsVariant
    let size: HzTabsSize
    let label: String?
    let onClose: ((String) -> Void)?
    let panels: Panels
    /// Sideways padding inside the underline list: the hairline still runs edge to edge (a dock panel's tabs).
    var listInset: CGFloat = 0

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @Namespace private var slide

    /// `panels`: an `HzTabPanel` per tab value.
    public init(items: [HzTabItem], selection: Binding<String>, variant: HzTabsVariant = .pill,
                size: HzTabsSize = .md, label: String? = nil, onClose: ((String) -> Void)? = nil,
                @ViewBuilder panels: () -> Panels) {
        self.items = items
        self._selection = selection
        self.variant = variant
        self.size = size
        self.label = label
        self.onClose = onClose
        self.panels = panels()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            list
            panels
        }
        .environment(\.hzTabsSelection, selection)
    }

    @ViewBuilder private var list: some View {
        let tabs = HStack(alignment: variant == .pill ? .center : .bottom,
                          spacing: variant == .pill ? hz(T.Space.s2) : hz(T.Space.s4)) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                tab(item, index: index)
            }
        }
        .animation(isStatic || reduceMotion ? nil : T.Motion.out.animation(duration: T.Motion.d3), value: selection)
        Group {
            if variant == .pill {
                tabs
                    .padding(hz(3)) // web: p-[3px], the well around the keycaps
                    .hzWell(in: Capsule())
                    .hzAuditTag("tabs.list", radius: .infinity)
            } else {
                tabs
                    .padding(.horizontal, listInset)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hzBoxShadow([theme.hairline(dy: -1)], fill: .none, in: Rectangle())
                    .hzAuditTag("tabs.list")
            }
        }
        .focusable(interactions: .activate)
        .focused($focused)
        .hzFocusScopeItem($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { press in key(press) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label ?? "Tabs")
    }

    /// Pads the underline list `inset` from its edges while its hairline keeps the full width (web
    /// `[&>[role=tablist]]:px-2.5` in a dock panel).
    public func listInset(_ inset: CGFloat) -> Self {
        var copy = self
        copy.listInset = inset
        return copy
    }

    // MARK: Tab

    private var height: CGFloat {
        switch (variant, size) {
        case (.pill, .sm): return hz(24)
        case (.pill, .md): return hz(28)
        case (.underline, .sm): return hz(32)
        case (.underline, .md): return hz(36)
        }
    }

    private var radius: CGFloat { variant == .pill ? height / 2 : hz.radius.chip }

    @ViewBuilder private func tab(_ item: HzTabItem, index: Int) -> some View {
        let active = item.value == selection
        let shape = RoundedRectangle(cornerRadius: radius)
        let inset = size == .sm ? hz(T.Space.s10) : hz(T.Space.s12)
        HStack(spacing: 0) {
            HzPressable(focusable: false, action: { select(item) }) { interaction in
                HStack(spacing: hz(T.Space.s6)) {
                    if let icon = item.icon { HzIconView(icon, size: 14) }
                    Text(item.label)
                        .hzFont(HzDesktopTextStyle(size == .sm ? hz.type.sm : hz.type.base,
                                                   weight: T.Typography.Weight.medium))
                        .lineLimit(1)
                    if let count = item.count { HzTabCounter(count: count) }
                }
                .hzAuditTag("tabs.tab.\(index).content")
                .padding(.leading, inset)
                .padding(.trailing, item.isClosable ? hz(T.Space.s6) : inset)
                .frame(height: height)
                .foregroundStyle(active || interaction.isHovered ? theme.colors.fg : theme.colors.fgMuted)
                .background(alignment: .bottom) { if active { indicator } }
                .hzAuditTag("tabs.tab.\(index)", radius: radius)
                .hzFocusRing(active && focused && !isStatic, in: shape)
            }
            .disabled(item.isDisabled)
            .hzDisabledLook(item.isDisabled)
            .accessibilityLabel(item.count.map { "\(item.label), \($0)" } ?? item.label)
            .accessibilityAddTraits(active ? [.isSelected, .isButton] : .isButton)
            if item.isClosable {
                closeButton(item)
            }
        }
    }

    @ViewBuilder private var indicator: some View {
        if variant == .pill {
            Color.clear.hzRaisedHighlight(in: Capsule())
                .matchedGeometryEffect(id: "indicator", in: slide)
        } else {
            Capsule().fill(theme.colors.fg).frame(height: hz(2))
                .matchedGeometryEffect(id: "indicator", in: slide)
        }
    }

    private func closeButton(_ item: HzTabItem) -> some View {
        HzPressable(focusable: false, action: { onClose?(item.value) }) { interaction in
            HzIconView(.close, size: 12)
                .foregroundStyle(interaction.isHovered ? theme.colors.fg : theme.colors.fgSubtle)
                .frame(width: hz(16), height: hz(16))
                .background(Circle().fill(interaction.isHovered ? theme.colors.hover2 : .clear))
        }
        .padding(.leading, -hz(T.Space.s4)) // web: -ml-1, tucked into the tab's 6 trailing padding
        .padding(.trailing, hz(T.Space.s4))
        .accessibilityLabel("Close \(item.label)")
    }

    // MARK: Behaviour

    private func select(_ item: HzTabItem) {
        guard !item.isDisabled else { return }
        selection = item.value
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        let enabled = items.filter { !$0.isDisabled }
        guard !enabled.isEmpty else { return .ignored }
        let current = enabled.firstIndex { $0.value == selection }
        switch press.key {
        case .rightArrow:
            // Radix tabs loop.
            selection = enabled[current.map { ($0 + 1) % enabled.count } ?? 0].value
        case .leftArrow:
            selection = enabled[current.map { ($0 - 1 + enabled.count) % enabled.count } ?? 0].value
        case .home:
            selection = enabled[0].value
        case .end:
            selection = enabled[enabled.count - 1].value
        case .delete, .deleteForward:
            guard let item = items.first(where: { $0.value == selection }), item.isClosable else { return .ignored }
            onClose?(item.value)
        default:
            return .ignored
        }
        return .handled
    }
}

extension HzTabs where Panels == EmptyView {
    /// Tabs without panels (a filter strip).
    public init(items: [HzTabItem], selection: Binding<String>, variant: HzTabsVariant = .pill,
                size: HzTabsSize = .md, label: String? = nil, onClose: ((String) -> Void)? = nil) {
        self.init(items: items, selection: selection, variant: variant, size: size, label: label, onClose: onClose) {
            EmptyView()
        }
    }
}

/// The content of one tab (web `TabPanel`), shown while its tab is selected; text md muted by default.
public struct HzTabPanel<Content: View>: View {
    let value: String
    let content: Content
    @Environment(\.hzTabsSelection) private var selection
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ value: String, @ViewBuilder content: () -> Content) {
        self.value = value
        self.content = content()
    }

    public var body: some View {
        if selection == nil || selection == value {
            content
                .foregroundStyle(theme.colors.fgMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            // web: an inactive Radix panel stays in the column (hidden, empty), so it keeps its 12 gap.
            Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
        }
    }
}

extension HzTabPanel where Content == HzTabPanelText {
    /// A panel of text md.
    public init(_ value: String, text: String) {
        self.init(value) { HzTabPanelText(text: text) }
    }
}

/// A tab panel's text: md, wrapping.
public struct HzTabPanelText: View {
    let text: String
    @Environment(\.hzDesktopMetrics) private var hz

    public var body: some View { HzWrappedText(text, style: HzDesktopTextStyle(hz.type.md)) }
}

/// The tab count bubble (web `Counter`, neutral): 16 tall, at least 16 wide, 4 sideways, 10pt semibold, muted on
/// the hover-2 tint, a pill.
struct HzTabCounter: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let count: Int
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let _ = HzDesktopFonts.register()
        let style = HzDesktopTextStyle(size: 10, lineHeight: 10, weight: T.Typography.Weight.semibold) // web: text-[10px] leading-none
        Text(count > 99 ? "99+" : "\(count)")
            // hz-tabular: tabular figures (the Text's own font wins over the style's).
            .font(HzFontRegistry.font(postScriptName: style.postScriptName, size: style.size, features: ["tnum"]))
            .hzFont(style)
            .foregroundStyle(theme.colors.fgMuted)
            .padding(.horizontal, hz(T.Space.s4))
            .frame(minWidth: hz(16), minHeight: hz(16), maxHeight: hz(16))
            .background(Capsule().fill(theme.colors.hover2))
    }
}
#endif
