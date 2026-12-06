#if os(macOS)
import HorizonCore
import SwiftUI

/// One cell of the status bar (web `StatusBarItem`): 22 tall, a pill, 8 sideways, 12pt icon 6 before text sm, in the
/// tone's text colour (neutral: muted; the AI tone keeps its text ink and puts its hue on the icon). With an action it
/// is a button that tints on hover; with a `tooltip` it explains itself on hover and on keyboard focus (a static item
/// with a tooltip takes focus so keyboard users reach it too).
public struct HzStatusBarItem<Icon: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let text: String
    let tone: HzTone
    let tooltip: String?
    let mono: Bool
    let shimmers: Bool
    let action: (() -> Void)?
    let icon: Icon

    @Environment(\.hzDesktopTheme) private var theme

    /// `shimmers`: the text is the AI shimmer (web `hz-ai-shimmer`), for an agent at work.
    public init(_ text: String, tone: HzTone = .neutral, tooltip: String? = nil, mono: Bool = false,
                shimmers: Bool = false, action: (() -> Void)? = nil, @ViewBuilder icon: () -> Icon) {
        self.text = text
        self.tone = tone
        self.tooltip = tooltip
        self.mono = mono
        self.shimmers = shimmers
        self.action = action
        self.icon = icon()
    }

    public var body: some View {
        Group {
            if let action {
                HzPressable(action: action) { interaction in
                    cell(foreground: interaction.isHovered ? theme.colors.fg : tone.foreground(theme.colors),
                         hovered: interaction.isHovered, focused: interaction.isFocused)
                }
                .accessibilityLabel(text)
            } else if tooltip != nil {
                HzPressable(action: {}) { interaction in
                    cell(foreground: tone.foreground(theme.colors), hovered: false, focused: interaction.isFocused)
                }
                .accessibilityRemoveTraits(.isButton)
                .accessibilityLabel(text)
            } else {
                cell(foreground: tone.foreground(theme.colors), hovered: false, focused: false)
                    .accessibilityElement(children: .combine)
            }
        }
        .modifier(HzOptionalTooltip(text: tooltip))
    }

    private func cell(foreground: Color, hovered: Bool, focused: Bool) -> some View {
        HStack(spacing: hz(T.Space.s6)) {
            if Icon.self != EmptyView.self {
                icon
                    .foregroundStyle(tone == .ai ? tone.glyph(theme.colors) : foreground)
                    .hzAuditTag("status.item.icon")
            }
            Group {
                let label = HzLabel(text, HzDesktopTextStyle(hz.type.sm, family: mono ? .mono : .sans))
                if shimmers { label.hzAIShimmer() } else { label }
            }
            .hzAuditTag("status.item.text")
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, hz(T.Space.s8))
        .frame(height: hz(22)) // web: h-[22px]
        .background(Capsule().fill(hovered ? theme.colors.hover : .clear))
        .hzFocusRing(focused, in: Capsule())
        .hzAuditTag("status.item", radius: 11)
    }
}

extension HzStatusBarItem where Icon == EmptyView {
    /// A text-only cell.
    public init(_ text: String, tone: HzTone = .neutral, tooltip: String? = nil, mono: Bool = false,
                action: (() -> Void)? = nil) {
        self.init(text, tone: tone, tooltip: tooltip, mono: mono, action: action) { EmptyView() }
    }
}

extension HzStatusBarItem where Icon == HzIconView {
    /// A cell with a 12pt icon.
    public init(_ text: String, icon: HzIcon, tone: HzTone = .neutral, tooltip: String? = nil, mono: Bool = false,
                action: (() -> Void)? = nil) {
        self.init(text, tone: tone, tooltip: tooltip, mono: mono, action: action) { HzIconView(icon, size: 12) }
    }
}

private struct HzOptionalTooltip: ViewModifier {
    let text: String?

    func body(content: Content) -> some View {
        if let text { content.hzTooltip(text, side: .top) } else { content }
    }
}

/// A running task in the status bar: a 120pt progress bar and its label; `value` nil is indeterminate.
public struct HzStatusProgress: Sendable, Equatable {
    public let label: String
    public let value: Double?

    public init(_ label: String, value: Double? = nil) {
        self.label = label
        self.value = value
    }
}

/// The window status bar, flat on the canvas (web `StatusBar`): 30 tall, 12 from its ends, `leading` content (a
/// breadcrumb path), then at the right a running task's progress and the `trailing` items, 2 apart.
public struct HzStatusBar<Leading: View, Trailing: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let progress: HzStatusProgress?
    let leading: Leading
    let trailing: Trailing
    @Environment(\.hzDesktopTheme) private var theme

    public init(progress: HzStatusProgress? = nil, @ViewBuilder leading: () -> Leading,
                @ViewBuilder trailing: () -> Trailing) {
        self.progress = progress
        self.leading = leading()
        self.trailing = trailing()
    }

    /// The status bar height (web `h-[30px]`).
    public static var height: CGFloat { 30 }

    public var body: some View {
        HStack(spacing: hz(T.Space.s2)) {
            leading
            Spacer(minLength: 0)
            if let progress {
                HStack(spacing: hz(T.Space.s8)) {
                    HzProgressBar(value: progress.value, size: .xs, label: progress.label).frame(width: hz(120))
                    HzLabel(progress.label, HzDesktopTextStyle(hz.type.sm))
                }
                .foregroundStyle(theme.colors.fgMuted)
                .padding(.horizontal, hz(T.Space.s8))
                .padding(.trailing, hz(T.Space.s4))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
            }
            trailing
        }
        .hzAuditTag("statusbar.content")
        .padding(.horizontal, hz(T.Space.s12))
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .hzAuditTag("statusbar")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Status bar")
    }
}

/// The web demo's status values.
public enum HzStatusBarDemo {
    public static let path = ["kotlin-service", "billing", "InvoiceService.kt"]
    public static let position = "42:18"
    public static let lineEnding = "LF"
    public static let encoding = "UTF-8"
    public static let indent = "4 spaces"
    public static let branch = "feature/rate-table"
    public static let agent = "Apollo · idle"
}

extension HzStatusBar where Leading == HzBreadcrumbs, Trailing == HzStatusBarDefaultItems {
    /// The web demo bar: the breadcrumb path, then position, line ending, encoding, indent, branch and Apollo idle.
    public init(progress: HzStatusProgress? = nil) {
        self.init(progress: progress) {
            HzBreadcrumbs(HzStatusBarDemo.path.map { HzBreadcrumbItem($0) }, maxItems: 5, size: .sm)
        } trailing: {
            HzStatusBarDefaultItems()
        }
    }
}

/// The demo bar's trailing cells.
public struct HzStatusBarDefaultItems: View {
    public init() {}

    public var body: some View {
        HzStatusBarItem(HzStatusBarDemo.position, mono: true)
        HzStatusBarItem(HzStatusBarDemo.lineEnding)
        HzStatusBarItem(HzStatusBarDemo.encoding)
        HzStatusBarItem(HzStatusBarDemo.indent)
        HzStatusBarItem(HzStatusBarDemo.branch, icon: .gitBranch)
        HzStatusBarItem(HzStatusBarDemo.agent) { HzStatusDot(.idle, pulse: false) }
    }
}
#endif
