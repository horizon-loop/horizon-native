#if os(macOS)
import HorizonCore
import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

/// The pill chip of the title bar and the run control (web `CHIP`): 28 tall, 12 sideways, 8 between its parts, text
/// base medium, 14pt icons; the hover tint when it has no tone of its own.
struct HzShellChip<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let label: String
    let tint: Color?
    let foreground: Color?
    let action: () -> Void
    let content: Content
    @Environment(\.hzDesktopTheme) private var theme

    init(label: String, tint: Color? = nil, foreground: Color? = nil, action: @escaping () -> Void,
         @ViewBuilder content: () -> Content) {
        self.label = label
        self.tint = tint
        self.foreground = foreground
        self.action = action
        self.content = content()
    }

    var body: some View {
        HzPressable(action: action) { interaction in
            HStack(spacing: hz(T.Space.s8)) { content }
                .hzAuditTag("chip.content")
                .padding(.horizontal, hz(T.Space.s12))
                .frame(height: hz(28)) // web: h-7
                .foregroundStyle(foreground ?? theme.colors.fg)
                .background(Capsule().fill(tint ?? (interaction.isHovered ? theme.colors.hover : .clear)))
                .hzFocusRing(interaction.isFocused, in: Capsule())
                .hzAuditTag("chip", radius: 14)
        }
        .accessibilityLabel(label)
    }

    static var textStyle: HzDesktopTextStyle {
        HzDesktopTextStyle(T.Typography.base, weight: T.Typography.Weight.medium)
    }
}

// MARK: Run control

/// What the run control shows: nothing running, or a run, a debug session or a build in progress.
public enum HzRunStatus: String, Sendable, CaseIterable {
    case idle, running, debugging, building

    var tone: HzTone? {
        switch self {
        case .idle: return nil
        case .running: return .success
        case .debugging: return .info
        case .building: return .warning
        }
    }
}

/// The run configuration chip with its configuration menu and the run, debug, rerun and stop buttons (web
/// `RunControl`). Idle: the chip in the foreground with Run and Debug. Running or debugging: the chip tinted in the
/// status tone with a pulsing dot, Rerun and a danger Stop. Building: the same with an indeterminate bar under the chip
/// and no Rerun. The chip opens a menu of `configurations` (a radio group).
public struct HzRunControl: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let configurations: [String]
    let external: Binding<String>?
    let status: HzRunStatus
    let onRun: () -> Void
    let onDebug: () -> Void
    let onStop: () -> Void

    @State private var own: String
    @State private var menuOpen = false
    @Environment(\.hzDesktopTheme) private var theme

    /// The web demo's configurations.
    public static let demoConfigurations = ["InvoiceServiceTest", "RateTableTest", "Application"]

    public init(configurations: [String] = HzRunControl.demoConfigurations, configuration: Binding<String>? = nil,
                status: HzRunStatus = .idle, onRun: @escaping () -> Void = {}, onDebug: @escaping () -> Void = {},
                onStop: @escaping () -> Void = {}) {
        self.configurations = configurations
        self.external = configuration
        self.status = status
        self.onRun = onRun
        self.onDebug = onDebug
        self.onStop = onStop
        _own = State(initialValue: configurations.first ?? "")
    }

    private var current: String { external?.wrappedValue ?? own }
    private var selection: Binding<String> {
        external ?? $own
    }

    public var body: some View {
        let all = current.isEmpty || configurations.contains(current) ? configurations : [current] + configurations
        let items: [HzMenuItem] = [.radio("configurations", selection: selection,
                                          options: all.map { HzMenuOption($0, $0) })]
        HStack(spacing: hz(T.Space.s4)) {
            HzDropdownMenu(items: items, isPresented: $menuOpen) { toggle in chip(toggle) }
                .overlay(alignment: .bottom) {
                    if status == .building {
                        HzProgressBar(value: nil, tone: .warning, size: .xs, label: "Building \(current)")
                            .padding(.horizontal, hz(T.Space.s16))
                            .allowsHitTesting(false)
                    }
                }
            if status == .idle {
                HzIconButton(.play, label: "Run", size: .sm, action: onRun)
                HzIconButton(.debug, label: "Debug", size: .sm, action: onDebug)
            } else {
                if status != .building { HzIconButton(.rerun, label: "Rerun", size: .sm, action: onRun) }
                HzIconButton(.stop, label: "Stop", size: .sm, tint: theme.colors.danger, action: onStop)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Run control")
    }

    private func chip(_ toggle: @escaping () -> Void) -> some View {
        let tone = status.tone
        return HzShellChip(label: "\(current), \(status == .idle ? "configuration" : status.rawValue)",
                           tint: tone?.tint(theme.colors), foreground: tone?.foreground(theme.colors),
                           action: toggle) {
            if let tone {
                Circle().fill(tone.fill(theme.colors)).frame(width: hz(6), height: hz(6))
                    .hzRingPulse(true, color: tone.glyph(theme.colors))
            }
            HzLabel(current, hz(HzShellChip<EmptyView>.textStyle))
            HzIconView(.chevronDown, size: 14).foregroundStyle(theme.colors.fgSubtle)
        }
    }
}

// MARK: Title bar

/// The window title bar on the canvas (web `TitleBar`): 44 tall, 12 from the window edges, its parts 6 apart. On the
/// mac the traffic lights come first (drawn, or room for the native ones), then the project and branch chips, the
/// run widget at the right, and the keys: ghost round keys straight on the bar, no tray (HorizonUI 1.1: chrome is
/// not a floating toolbar). Windows and Linux end with drawn minimise, maximise and close buttons that act on the
/// hosting window. The empty bar drags the window and a double click zooms it.
///
/// The default keys are Ask Apollo (glowing, pressed, with an AI live dot while `aiActive`), Search and Settings,
/// after a danger Stop key and a groove when `onStop` is set. `actions` replaces them.
public struct HzTitleBar<RunWidget: View, Actions: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let project: String?
    let branch: String?
    let platform: HzWindowPlatform
    let lights: HzTrafficLights
    let aiActive: Bool
    let onStop: (() -> Void)?
    let onSearch: () -> Void
    let onSettings: () -> Void
    let onAskApollo: () -> Void
    let onProjectClick: () -> Void
    let onBranchClick: () -> Void
    let runWidget: RunWidget
    let actions: Actions

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @State private var window = HzWindowBox()

    public init(project: String? = nil, branch: String? = nil, platform: HzWindowPlatform = .mac,
                lights: HzTrafficLights = .drawn, aiActive: Bool = false, onStop: (() -> Void)? = nil,
                onSearch: @escaping () -> Void = {}, onSettings: @escaping () -> Void = {},
                onAskApollo: @escaping () -> Void = {}, onProjectClick: @escaping () -> Void = {},
                onBranchClick: @escaping () -> Void = {}, @ViewBuilder runWidget: () -> RunWidget,
                @ViewBuilder actions: () -> Actions) {
        self.project = project
        self.branch = branch
        self.platform = platform
        self.lights = lights
        self.aiActive = aiActive
        self.onStop = onStop
        self.onSearch = onSearch
        self.onSettings = onSettings
        self.onAskApollo = onAskApollo
        self.onProjectClick = onProjectClick
        self.onBranchClick = onBranchClick
        self.runWidget = runWidget()
        self.actions = actions()
    }

    /// The title bar height (web `h-11`).
    public static var height: CGFloat { 44 }

    public var body: some View {
        HStack(spacing: hz(T.Space.s6)) {
            if platform == .mac {
                trafficLights.padding(.trailing, hz(T.Space.s12))
            }
            if let project {
                HzShellChip(label: "Project \(project)", action: onProjectClick) {
                    Text(HzAvatar.initials(project))
                        .hzFont(HzDesktopTextStyle(size: 9, lineHeight: 9, weight: T.Typography.Weight.semibold))
                        .foregroundStyle(theme.colors.onFill)
                        .frame(width: hz(18), height: hz(18)) // web: size-4.5
                        .background(RoundedRectangle(cornerRadius: hz.radius.chip).fill(theme.colors.cat2))
                    HzLabel(project, hz(HzShellChip<EmptyView>.textStyle))
                    HzIconView(.chevronsUpDown, size: 14).foregroundStyle(theme.colors.fgSubtle)
                }
                .hzAuditTag("titlebar.project")
            }
            if let branch {
                HzShellChip(label: "Branch \(branch)", foreground: theme.colors.fgMuted, action: onBranchClick) {
                    HzIconView(.gitBranch, size: 14)
                    HzLabel(branch, hz(HzShellChip<EmptyView>.textStyle))
                }
            }
            Spacer(minLength: 0)
            runWidget
            HStack(spacing: hz(T.Space.s4)) {
                if Actions.self == EmptyView.self { defaultKeys } else { actions }
            }
            .hzAuditTag("titlebar.keys")
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Window actions")
            if platform != .mac { windowButtons.padding(.leading, hz(T.Space.s4)) }
        }
        .hzAuditTag("titlebar.content")
        .padding(.horizontal, hz(T.Space.s12))
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .background {
            #if canImport(AppKit)
            if !isStatic { HzWindowDragArea() }
            #endif
        }
        .hzAuditTag("titlebar")
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var trafficLights: some View {
        switch lights {
        case .drawn:
            // Platform chrome mock: the web's fixed hues (no theme token represents them).
            HStack(spacing: HzTrafficLightLayout.pitch - HzTrafficLightLayout.dot) {
                Circle().fill(Color(oklch: 0.68, 0.2, 25))
                Circle().fill(Color(oklch: 0.80, 0.16, 80))
                Circle().fill(Color(oklch: 0.72, 0.17, 150))
            }
            .frame(width: HzTrafficLightLayout.width, height: HzTrafficLightLayout.dot)
            .accessibilityHidden(true)
        case .native:
            Color.clear.frame(width: HzTrafficLightLayout.width, height: HzTrafficLightLayout.dot)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var defaultKeys: some View {
        if let onStop {
            HzKey(.stop, label: "Stop all", size: .sm, shape: .round, look: .ghost, tone: .danger, action: onStop)
            HzGroove(.vertical, length: 16)
        }
        HzKey(.sparkles, label: aiActive ? "Ask Apollo, working" : "Ask Apollo", live: aiActive ? .ai : nil,
              size: .sm, shape: .round, look: .ghost, tone: .ai, state: aiActive ? .pressed : nil,
              action: onAskApollo)
            // The glow sits behind the key (web: a wrapper owns the box-shadow; the pulse overlay rests at nothing).
            .background {
                if aiActive { Color.clear.hzBoxShadow(theme.shadows.aiGlow, fill: .none, in: Circle()) }
            }
        HzKey(.search, label: "Search", size: .sm, shape: .round, look: .ghost, action: onSearch)
        HzKey(.settings, label: "Settings", size: .sm, shape: .round, look: .ghost, action: onSettings)
    }

    private var windowButtons: some View {
        HStack(spacing: 0) {
            HzIconButton(.windowMinimize, label: "Minimize window", size: .sm) { perform { $0.miniaturize(nil) } }
            HzIconButton(.windowMaximize, label: "Maximize window", size: .sm) { perform { $0.zoom(nil) } }
            HzIconButton(.windowClose, label: "Close window", size: .sm) { perform { $0.performClose(nil) } }
        }
        #if canImport(AppKit)
        .background { if !isStatic { HzWindowReader { window.window = $0 } } }
        #endif
    }

    #if canImport(AppKit)
    private func perform(_ action: (NSWindow) -> Void) {
        if let window = window.window { action(window) }
    }
    #else
    private func perform(_ action: (Never) -> Void) {}
    #endif
}

/// The window a view is in, held weakly and outside SwiftUI's dependency tracking.
final class HzWindowBox {
    #if canImport(AppKit)
    weak var window: NSWindow?
    #endif
}

extension HzTitleBar where Actions == EmptyView {
    /// A title bar with the default keys.
    public init(project: String? = nil, branch: String? = nil, platform: HzWindowPlatform = .mac,
                lights: HzTrafficLights = .drawn, aiActive: Bool = false, onStop: (() -> Void)? = nil,
                onSearch: @escaping () -> Void = {}, onSettings: @escaping () -> Void = {},
                onAskApollo: @escaping () -> Void = {}, onProjectClick: @escaping () -> Void = {},
                onBranchClick: @escaping () -> Void = {}, @ViewBuilder runWidget: () -> RunWidget) {
        self.init(project: project, branch: branch, platform: platform, lights: lights, aiActive: aiActive,
                  onStop: onStop, onSearch: onSearch, onSettings: onSettings, onAskApollo: onAskApollo,
                  onProjectClick: onProjectClick, onBranchClick: onBranchClick, runWidget: runWidget) { EmptyView() }
    }
}

extension HzTitleBar where RunWidget == EmptyView, Actions == EmptyView {
    /// A title bar with the default keys and no run widget.
    public init(project: String? = nil, branch: String? = nil, platform: HzWindowPlatform = .mac,
                lights: HzTrafficLights = .drawn, aiActive: Bool = false, onStop: (() -> Void)? = nil,
                onSearch: @escaping () -> Void = {}, onSettings: @escaping () -> Void = {},
                onAskApollo: @escaping () -> Void = {}, onProjectClick: @escaping () -> Void = {},
                onBranchClick: @escaping () -> Void = {}) {
        self.init(project: project, branch: branch, platform: platform, lights: lights, aiActive: aiActive,
                  onStop: onStop, onSearch: onSearch, onSettings: onSettings, onAskApollo: onAskApollo,
                  onProjectClick: onProjectClick, onBranchClick: onBranchClick, runWidget: { EmptyView() },
                  actions: { EmptyView() })
    }
}
#endif
