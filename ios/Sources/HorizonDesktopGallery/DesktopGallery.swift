#if os(macOS)
import HorizonDesktop
import SwiftUI

/// Every page of the desktop gallery. The raw value is the page id; for token pages, the web playground's section id
/// where the page mirrors one (`foundations-*`) and the screenshot file stem (`<id>-<theme>.png`). Component pages
/// (`components-*`) show the reference stories of their playground sections at the crop size, live and interactive.
public enum DesktopGalleryPage: String, CaseIterable, Identifiable, Sendable {
    case colors = "foundations-colors"
    case type = "foundations-type"
    case elevation = "foundations-elevation"
    case depth = "tokens-depth"
    case surfaces = "components-surfaces"
    case tactile = "components-tactile"
    case buttons = "components-buttons"
    case split = "components-split"
    case segmented = "components-segmented"
    case toolbar = "components-toolbar"
    case textField = "components-text-field"
    case select = "components-select"
    case choice = "components-choice"
    case slider = "components-slider"
    case menus = "components-menus"
    case popover = "components-popover"
    case tooltip = "components-tooltip"
    case dialog = "components-dialog"
    case tabs = "components-tabs"
    case sidebar = "components-sidebar"
    case tree = "components-tree"
    case dataGrid = "components-data-grid"
    case statusPill = "components-status-pill"
    case chat = "components-chat"
    case code = "components-code"
    case composer = "components-composer"
    case agent = "components-agent"
    case shell = "shell"
    case screenIDE = "screens-ade"
    case screenDashboard = "screens-agent-dashboard"
    case screenSettings = "screens-settings"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .colors: return "Colours"
        case .type: return "Type"
        case .elevation: return "Elevation"
        case .depth: return "Depth"
        case .surfaces: return "Surface and Card"
        case .tactile: return "Tray, Groove, Well"
        case .buttons: return "Button, IconButton"
        case .split: return "SplitButton, ButtonGroup, ToggleButton"
        case .segmented: return "SegmentedControl"
        case .toolbar: return "Toolbar and Key"
        case .textField: return "TextField"
        case .select: return "Select"
        case .choice: return "Checkbox, RadioGroup, Switch"
        case .slider: return "Slider"
        case .menus: return "DropdownMenu, ContextMenu"
        case .popover: return "Popover"
        case .tooltip: return "Tooltip"
        case .dialog: return "Dialog"
        case .tabs: return "Tabs"
        case .sidebar: return "Sidebar"
        case .tree: return "Tree"
        case .dataGrid: return "DataGrid, List"
        case .statusPill: return "StatusPill"
        case .chat: return "ChatThread, ToolRun, PlanChecklist"
        case .code: return "CodeBlock, DiffReview"
        case .composer: return "PromptComposer, ModelPicker, PermissionPrompt"
        case .agent: return "Blueprint, Question, ReviewFinding, DecisionCard"
        case .shell: return "Shell: AppFrame, TitleBar, DockPanel, EditorTabs, StatusBar, SplitPane"
        case .screenIDE: return "IDE"
        case .screenDashboard: return "Agent dashboard"
        case .screenSettings: return "Settings"
        }
    }

    /// The playground sections whose stories a component page shows (empty for token pages). The Shell page shows
    /// the shell stories of these sections (SplitPane's specimen sits in the layout foundations).
    public var storySections: [String] {
        switch self {
        case .colors, .type, .elevation, .depth: return []
        case .surfaces: return ["foundations-elevation", "data-cards"]
        case .tactile: return ["foundations-layout"]
        case .buttons: return ["actions-button"]
        case .split: return ["actions-split"]
        case .segmented: return ["actions-segmented"]
        case .toolbar: return ["actions-toolbar"]
        case .textField: return ["inputs-text"]
        case .select: return ["inputs-select"]
        case .choice: return ["inputs-choice"]
        case .slider: return ["inputs-advanced"]
        case .menus: return ["overlays-menus"]
        case .popover: return ["overlays-popover"]
        case .tooltip: return ["data-tooltip"]
        case .dialog: return ["overlays-dialog"]
        case .tabs: return ["nav-tabs"]
        case .sidebar: return ["nav-sidebar"]
        case .tree: return ["data-tree"]
        case .dataGrid: return ["data-grid", "data-glide-list"]
        case .statusPill: return ["data-badges"]
        case .chat: return ["ai-chat", "ai-tools", "ai-plan"]
        case .code: return ["ai-code", "ai-diff"]
        case .composer: return ["ai-composer", "ai-approval"]
        case .agent: return ["ai-blueprint", "ai-question", "ai-review-finding", "ai-insights"]
        case .screenIDE, .screenDashboard, .screenSettings: return [rawValue]
        case .shell:
            return ["shell-app-frame", "shell-titlebar", "shell-toolwindow", "shell-editor", "shell-statusbar",
                    "shell-settings-icons", "foundations-layout"]
        }
    }

    /// The sidebar group.
    public var section: String {
        switch self {
        case .shell: return "Shell"
        case .screenIDE, .screenDashboard, .screenSettings: return "Screens"
        default: return storySections.isEmpty ? "Tokens" : "Components"
        }
    }

    /// The reference stories a component page shows.
    @MainActor var stories: [DesktopStory] {
        switch section {
        case "Shell": return DesktopStories.shell
        case "Screens": return DesktopStories.screens.filter { storySections.contains($0.section) }
        default: return storySections.flatMap { DesktopStories.section($0) }
        }
    }

    /// The page's content at its natural height (no scrolling): the app scrolls it, the screenshot tests render
    /// it whole.
    @MainActor @ViewBuilder public var view: some View {
        switch self {
        case .colors: ColorsPage()
        case .type: TypePage()
        case .elevation: ElevationPage()
        case .depth: DepthPage()
        default: StoryPage(title: title, stories: stories)
        }
    }

    /// The width pages are rendered at: the web playground's section viewport (1280).
    public static let shotWidth: CGFloat = 1280
}

/// A component page: each story under its id, at the reference crop size, in the page's theme.
struct StoryPage: View {
    let title: String
    let stories: [DesktopStory]
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: T.Space.s24) {
            Text(title)
                .hzFont(HzDesktopTextStyle(T.Typography.xl, weight: T.Typography.Weight.semibold))
                .foregroundStyle(theme.colors.fg)
            ForEach(stories) { story in
                VStack(alignment: .leading, spacing: T.Space.s8) {
                    Text(story.id).hzFont(HzDesktopTextStyle(T.Typography.xs, family: .mono))
                        .foregroundStyle(theme.colors.fgSubtle)
                    story.view(theme, clipped: false)
                }
            }
        }
        .padding(T.Space.s32)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(theme.colors.canvas)
    }
}

/// The appearance the gallery shows: the system's, or pinned light or dark.
public enum DesktopGalleryAppearance: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// The gallery window, in the shell it shows: a title bar (the real traffic lights at its start under
/// `hzWindowChrome()`, the appearance switch at its end), a resizable tree of pages grouped by section, the selected
/// page scrolling beside it, and a status bar with the page's path.
public struct DesktopGalleryRoot: View {
    @State private var selection: String? = DesktopGalleryPage.colors.rawValue
    @State private var expanded: Set<String> = Set(DesktopGalleryRoot.groups.map(\.name))
    @AppStorage("hz.gallery.appearance") private var appearance: DesktopGalleryAppearance = .system
    @Environment(\.colorScheme) private var scheme

    public init() {}

    static let groups: [(name: String, pages: [DesktopGalleryPage])] = ["Tokens", "Components", "Shell", "Screens"]
        .map { group in (group, DesktopGalleryPage.allCases.filter { $0.section == group }) }

    private var nodes: [HzTreeNode] {
        Self.groups.map { group in
            HzTreeNode(group.name, label: group.name, kind: .folder, children: group.pages.map { page in
                HzTreeNode(page.rawValue, label: page.title, kind: .file,
                           icon: page.section == "Tokens" ? .palette : page == .shell ? .layout
                               : page.section == "Screens" ? .monitor : .layers)
            })
        }
    }

    private var page: DesktopGalleryPage {
        selection.flatMap(DesktopGalleryPage.init(rawValue:)) ?? .colors
    }

    public var body: some View {
        let theme = HzDesktopTheme.of(appearance.colorScheme ?? scheme)
        VStack(spacing: 0) {
            HzTitleBar(project: "Horizon Desktop Gallery", lights: .native) {
                EmptyView()
            } actions: {
                HzSegmentedControl(DesktopGalleryAppearance.allCases.map { HzSegmentedOption($0, label: $0.title) },
                                   selection: $appearance, size: .sm, label: "Appearance")
            }
            HzSplitPane(defaultSize: 260, min: 200, max: 420, bare: true, label: "Resize pages") {
                ScrollView {
                    HzTree(nodes: nodes, expanded: $expanded, selected: $selection.onlyPages)
                        .padding(.horizontal, T.Space.s6)
                }
            } second: {
                DesktopGalleryDetail(page: page)
                    .clipShape(RoundedRectangle(cornerRadius: T.Radius.card))
                    .hzSurface(.card)
                    .padding(.trailing, T.Space.s6)
            }
            HzStatusBar {
                HzBreadcrumbs([HzBreadcrumbItem(page.section), HzBreadcrumbItem(page.title)], size: .sm)
            } trailing: {
                HzStatusBarItem(page.rawValue, tooltip: "Page id and screenshot stem", mono: true)
                HzStatusBarItem(appearance == .system ? "System (\(theme.name))" : appearance.title,
                                icon: theme.isDark ? .moon : .sun)
            }
        }
        .background(theme.colors.canvas)
        .hzOverlayHost()
        .hzDesktopTheme(theme)
        .hzWindowChrome()
        .preferredColorScheme(appearance.colorScheme)
    }
}

extension Binding where Value == String? {
    /// Selecting a group row keeps the current page (groups only open and close).
    fileprivate var onlyPages: Binding<String?> {
        Binding(get: { wrappedValue }, set: { new in
            if let new, DesktopGalleryPage(rawValue: new) != nil { wrappedValue = new }
        })
    }
}

private struct DesktopGalleryDetail: View {
    let page: DesktopGalleryPage
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        ScrollView {
            page.view
        }
        .hzOverlayHost()
        .background(theme.colors.canvas)
    }
}
#endif
