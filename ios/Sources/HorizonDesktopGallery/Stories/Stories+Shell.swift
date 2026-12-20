#if os(macOS)
import HorizonCore
import HorizonDesktop
import SwiftUI

// The IDE shell: AppFrame, TitleBar, DockBar + DockPanel, EditorTabs, StatusBar, SplitPane (sections shell-*,
// foundations-layout).

extension DesktopStories {
    @MainActor static var shellStories: [DesktopStory] {
        [
            DesktopStory("app-frame", section: "shell-app-frame", width: 1176, height: 672) {
                ThemeBlockFrame { AppFrameDemo().frame(height: 640) }
            },
            DesktopStory("title-bar-mac", section: "shell-titlebar", width: 1160, height: 60) {
                CropFrame(\.canvas, pad: 8) {
                    HzTitleBar(project: "kotlin-service", branch: "feature/rate-table") { HzRunControl() }
                }
            },
            DesktopStory("title-bar-mac-ai", section: "shell-titlebar", width: 1160, height: 60) {
                CropFrame(\.canvas, pad: 8) {
                    HzTitleBar(project: "kotlin-service", branch: "feature/rate-table", aiActive: true,
                               onStop: {}) { HzRunControl(status: .running) }
                }
            },
            DesktopStory("title-bar-windows", section: "shell-titlebar", width: 1160, height: 60) {
                CropFrame(\.canvas, pad: 8) {
                    HzTitleBar(project: "kotlin-service", branch: "feature/rate-table", platform: .windows) {
                        HzRunControl(status: .building)
                    }
                }
            },
            DesktopStory("dock-panel", section: "shell-toolwindow", width: 1176, height: 416) {
                ThemeBlockFrame { ToolWindowDemo() }
            },
            DesktopStory("editor-tabs", section: "shell-editor", width: 1144, height: 40) {
                CropFrame(\.canvas, pad: 0) { EditorTabsDemo() }
            },
            DesktopStory("status-bar", section: "shell-statusbar", width: 1176, height: 188) {
                ThemeBlockFrame { StatusBarDemo() }
            },
            DesktopStory("split-pane", section: "foundations-layout", width: 392, height: 198) {
                SpecimenFrame("SplitPane") { SplitPaneDemo() }
            },
            DesktopStory("settings-icons", section: "shell-settings-icons", width: 1176, height: 552) {
                ThemeBlockFrame { SettingsIconsDemo() }
            },
        ]
    }
}

// MARK: App frame

/// The playground's `AppFrameDemo`: the default title and status bars, Files on the left, an Apollo chat on the
/// right, the Console under the editor (tabs, path bar, code).
struct AppFrameDemo: View {
    var body: some View {
        HzAppFrame(style: .embedded) {
            HzTitleBar(project: "kotlin-service", branch: "feature/rate-table") { HzRunControl() }
        } left: {
            FilesPanel()
        } right: {
            HzDockPanel("Apollo") { ApolloChat() }
        } bottom: { _ in
            HzDockPanel("Console") { HzTerminal.demo }
        } editor: {
            VStack(spacing: 0) {
                HzEditorTabs(tabs: HzEditorTab.demo)
                HzPathBar(HzPathBarSegment.demo)
                HzCodeEditor.demo
            }
        } statusBar: {
            HzStatusBar()
        }
    }
}

/// The default dock panel: Files with Reveal and Collapse, the demo project tree.
private struct FilesPanel: View {
    var body: some View {
        HzDockPanel("Files") {
            HzIconButton(.locate, label: "Reveal", size: .sm)
            HzIconButton(.collapse, label: "Collapse", size: .sm)
        } content: {
            HzTree(nodes: HzTreeNode.demo, defaultExpanded: HzTreeNode.demoExpanded,
                   defaultSelected: HzTreeNode.demoSelected)
        }
    }
}

/// The playground's Apollo panel: two `HzChatMessage` turns (the user's prompt, Apollo's answer) in a 14-padded
/// column 16 apart (web `flex h-full flex-col gap-4 p-3.5` around two `ChatMessage`s).
private struct ApolloChat: View {
    var body: some View {
        VStack(alignment: .leading, spacing: T.Space.s16) {
            HzChatMessage(HzChatMessageData(
                id: "u", role: .user, content: "Refactor post() to use RateTable.lookup and fail fast on a missing rate."))
            HzChatMessage(HzChatMessageData(
                id: "a", role: .assistant,
                content: "Moved the lookup into RateTable; waiting on the test run before I touch the ledger."))
        }
        .padding(14) // web: p-3.5
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: Title bar, dock

/// The playground's `ToolWindowDemo`: the left dock bar (Files open), the Files panel, the Issues panel with tabs,
/// the right dock bar (Apollo open), 6 apart in a 384 tall row.
private struct ToolWindowDemo: View {
    @State private var active: String? = "files"
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HStack(spacing: T.Space.s6) {
            HzDockBar(top: HzDockBarItem.demoLeft.top, bottom: HzDockBarItem.demoLeft.bottom, active: $active)
            if active != nil {
                HzDockPanel("Files") {
                    HzIconButton(.locate, label: "Reveal", size: .sm)
                    HzIconButton(.collapse, label: "Collapse", size: .sm)
                } content: {
                    HzTree(nodes: HzTreeNode.demo, defaultExpanded: HzTreeNode.demoExpanded,
                           defaultSelected: HzTreeNode.demoSelected)
                } onHide: {
                    active = nil
                }
                .frame(width: 256)
            } else {
                Text("Tool window closed")
                    .hzFont(HzDesktopTextStyle(T.Typography.sm))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .frame(width: 256)
                    .frame(maxHeight: .infinity)
            }
            HzDockPanel("Issues", tabs: [HzDockPanelTab("file", label: "This file", count: 3),
                                         HzDockPanelTab("project", label: "All files")],
                        defaultActiveTab: "file") {
                HzWrappedText("3 warnings in InvoiceService.kt", style: HzDesktopTextStyle(T.Typography.sm))
                    .foregroundStyle(theme.colors.fgMuted)
                    .padding(T.Space.s16)
            }
            .frame(width: 288)
            HzDockBar(side: .right, top: [HzDockBarItem("apollo", label: "Apollo", icon: .sparkles),
                                          HzDockBarItem("db", label: "Database", icon: .database)],
                      defaultActive: "apollo")
        }
        .frame(height: 384) // web: h-96
    }
}

// MARK: Editor tabs

/// The playground's editor panel (a raised tray-radius surface) cropped to its tab strip: the demo tabs, closable,
/// with a "Tab actions" button.
private struct EditorTabsDemo: View {
    @State private var tabs = HzEditorTab.demo.map {
        HzEditorTab($0.id, label: $0.label, isDirty: $0.isDirty, isPinned: $0.isPinned, isPreview: $0.isPreview)
    }
    @State private var active = "invoice"
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            HzEditorTabs(tabs: tabs, active: $active, onClose: close) {
                HzIconButton(.moreHorizontal, label: "Tab actions", size: .sm)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 480, alignment: .top)
        .hzBoxShadow(theme.shadows.elevation2, fill: .color(theme.colors.surface),
                     in: RoundedRectangle(cornerRadius: T.Radius.tray))
    }

    private func close(_ id: String) {
        if id == active, let next = HzEditorTabsLogic.neighbour(closing: id, in: tabs) { active = next }
        tabs.removeAll { $0.id == id }
    }
}

// MARK: Status bar

/// The playground's `StatusBarDemo`: the default bar, then with an indeterminate and a determinate task, then a bar
/// of custom items in every tone.
private struct StatusBarDemo: View {
    var body: some View {
        VStack(spacing: T.Space.s12) {
            card { HzStatusBar() }
            card { HzStatusBar(progress: HzStatusProgress("Running tests")) }
            card { HzStatusBar(progress: HzStatusProgress("Indexing 62%", value: 62)) }
            card {
                HzStatusBar {
                    HzStatusBarItem("2 warnings", icon: .warning, tone: .warning, tooltip: "Open problems")
                } trailing: {
                    ForEach([HzTone.accent, .success, .danger, .info, .ai], id: \.self) { tone in
                        HzStatusBarItem(tone.rawValue, tone: tone, action: {})
                    }
                }
            }
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        content().clipShape(RoundedRectangle(cornerRadius: T.Radius.card))
    }
}

// MARK: Settings with icons

/// The playground's `SettingsIconsDemo` (`shell-settings-icons`): every page with an icon, drawn like tree rows;
/// General › Appearance with a theme choice and two switches.
private struct SettingsIconsDemo: View {
    static let tree: [HzSettingsNode] = [
        HzSettingsNode("general", label: "General", children: [
            HzSettingsNode("general-appearance", label: "Appearance", icon: .palette),
            HzSettingsNode("general-shortcuts", label: "Shortcuts", icon: .keyboard),
        ], icon: .settings),
        HzSettingsNode("calendar", label: "Calendar", icon: .calendar),
        HzSettingsNode("notifications", label: "Notifications", badge: "3", icon: .bell),
        HzSettingsNode("people", label: "People", children: [
            HzSettingsNode("people-access", label: "Access", icon: .shield),
        ], icon: .users),
        HzSettingsNode("extensions", label: "Extensions", icon: .puzzle),
    ]

    static let themes = [
        HzSegmentedOption("system", label: "System"),
        HzSegmentedOption("light", label: "Light"),
        HzSegmentedOption("dark", label: "Dark"),
    ]

    @State private var theme = "system"
    @State private var compact = true
    @State private var weeks = false

    var body: some View {
        HzSettingsLayout(tree: Self.tree, defaultSelected: "general-appearance") { _ in
            VStack(alignment: .leading, spacing: T.Space.s24) {
                HzFormField("Theme", hint: "Follows the system by default") {
                    HzSegmentedControl(Self.themes, selection: $theme, label: "Theme", fillsWidth: true)
                }
                VStack(alignment: .leading, spacing: T.Space.s12) {
                    HzSwitch("Compact rows", isOn: $compact, size: .sm)
                    HzSwitch("Show week numbers", isOn: $weeks, size: .sm)
                }
            }
            .frame(maxWidth: 576, alignment: .leading)
        }
        .frame(height: 520)
    }
}

// MARK: Split pane

/// The foundations SplitPane specimen: Explorer and Editor in a 128 tall panel well (inset hairline ring), the first
/// pane 130 wide (80–240).
private struct SplitPaneDemo: View {
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HzSplitPane(defaultSize: 130, min: 80, max: 240, label: "Resize Explorer") {
            Text("Explorer").hzFont(HzDesktopTextStyle(T.Typography.sm))
        } second: {
            Text("Editor").hzFont(HzDesktopTextStyle(T.Typography.sm)).foregroundStyle(theme.colors.fg)
        }
        .frame(height: 128) // web: h-32
        .background(theme.colors.panel)
        .overlay { RoundedRectangle(cornerRadius: T.Radius.field).inset(by: 0.5).stroke(theme.colors.line) }
        .clipShape(RoundedRectangle(cornerRadius: T.Radius.field))
    }
}
#endif
