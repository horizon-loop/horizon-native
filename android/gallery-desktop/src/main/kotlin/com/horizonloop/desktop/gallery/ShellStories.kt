package com.horizonloop.desktop.gallery

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.HzAppFrame
import com.horizonloop.desktop.HzBadge
import com.horizonloop.desktop.HzBadgeSize
import com.horizonloop.desktop.HzFormField
import com.horizonloop.desktop.HzSegmentedControl
import com.horizonloop.desktop.HzSegmentedOption
import com.horizonloop.desktop.HzSettingsLayout
import com.horizonloop.desktop.HzSettingsNode
import com.horizonloop.desktop.HzSwitch
import com.horizonloop.desktop.HzSwitchSize
import com.horizonloop.desktop.HzChatMessage
import com.horizonloop.desktop.HzChatMessageData
import com.horizonloop.desktop.HzChatRole
import com.horizonloop.desktop.HzBreadcrumb
import com.horizonloop.desktop.HzBreadcrumbs
import com.horizonloop.desktop.HzBreadcrumbsSize
import com.horizonloop.desktop.HzCodeEditor
import com.horizonloop.desktop.HzCodeLanguage
import com.horizonloop.desktop.HzCodeLine
import com.horizonloop.desktop.HzDockBar
import com.horizonloop.desktop.HzDockPanel
import com.horizonloop.desktop.HzDockPanelTab
import com.horizonloop.desktop.HzDockSide
import com.horizonloop.desktop.HzEditorTab
import com.horizonloop.desktop.HzEditorTabs
import com.horizonloop.desktop.HzFileKind
import com.horizonloop.desktop.HzIconButton
import com.horizonloop.desktop.HzIcons
import com.horizonloop.desktop.HzPathBar
import com.horizonloop.desktop.HzPathSegment
import com.horizonloop.desktop.HzRunControl
import com.horizonloop.desktop.HzRunStatus
import com.horizonloop.desktop.HzSize
import com.horizonloop.desktop.HzSplitPane
import com.horizonloop.desktop.HzStatus
import com.horizonloop.desktop.HzStatusBar
import com.horizonloop.desktop.HzStatusBarItem
import com.horizonloop.desktop.HzStatusDot
import com.horizonloop.desktop.HzStatusProgress
import com.horizonloop.desktop.HzStripeItem
import com.horizonloop.desktop.HzTerminal
import com.horizonloop.desktop.HzTerminalLine
import com.horizonloop.desktop.HzTerminalTone
import com.horizonloop.desktop.HzText
import com.horizonloop.desktop.HzTheme
import com.horizonloop.desktop.HzTitleBar
import com.horizonloop.desktop.HzTitleBarPlatform
import com.horizonloop.desktop.HzTone
import com.horizonloop.desktop.HzTree
import com.horizonloop.desktop.HzType
import com.horizonloop.desktop.HzVcsMarker
import com.horizonloop.desktop.hzDepth
import com.horizonloop.desktop.hzHighlight
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** Web `RunControl` `DEFAULT_CONFIGURATIONS`. */
internal val CONFIGURATIONS = listOf("InvoiceServiceTest", "RateTableTest", "Application")

/** Web shell `DEMO_STRIPE_LEFT` (with its badge). */
private val STRIPE_LEFT_TOP = listOf(
    HzStripeItem("files", "Files", HzIcons.FolderTree),
    HzStripeItem("history", "History", HzIcons.GitCommit),
    HzStripeItem("outline", "Outline", HzIcons.Tree),
)
private val STRIPE_LEFT_BOTTOM = listOf(
    HzStripeItem("console", "Console", HzIcons.Terminal),
    HzStripeItem("issues", "Issues", HzIcons.Warning, badge = 3),
)

/** Web `DEMO_TABS`. */
internal val DEMO_TABS = listOf(
    HzEditorTab("invoice", "InvoiceService.kt", HzFileKind.Kotlin, dirty = true),
    HzEditorTab("rates", "RateTable.kt", HzFileKind.Kotlin),
    HzEditorTab("json", "rates.json", HzFileKind.Json, preview = true),
    HzEditorTab("readme", "README.md", HzFileKind.Md, pinned = true),
)

/** Web `DEMO_CODE`. */
private val DEMO_CODE = """
    |@Service
    |class InvoiceService(
    |    private val rates: RateTable,
    |    private val ledger: Ledger,
    |) {
    |
    |    /** Converts and posts a single line item. */
    |    fun post(item: LineItem, currency: String): Receipt {
    |        val rate = rates.lookup(currency)
    |            ?: error("no rate for ${'$'}currency")
    |        val amount = item.minor * rate.factor
    |        return ledger.record(amount, currency)
    |    }
    |
    |    companion object {
    |        // hard ceiling, see billing RFC-114
    |        const val MAX_MINOR = 50_000_00
    |    }
    |}
""".trimMargin()

/** Web `DEMO_CODE_LINES`: VCS markers on lines 8–10 and a ghost suggestion on its own line 12. */
internal val DEMO_CODE_LINES: List<HzCodeLine> = hzHighlight(DEMO_CODE, HzCodeLanguage.Kotlin)
    .mapIndexed { i, line ->
        when (i) {
            7, 8 -> line.copy(marker = HzVcsMarker.Modified)
            9 -> line.copy(marker = HzVcsMarker.Added)
            else -> line
        }
    }
    .toMutableList()
    .apply { add(11, HzCodeLine(emptyList(), ghost = "        require(amount <= MAX_MINOR)")) }

/** Web `DEMO_TERMINAL`. */
private val DEMO_TERMINAL = listOf(
    HzTerminalLine("./build test", prompt = true),
    HzTerminalLine("Compiling 14 sources", HzTerminalTone.Muted),
    HzTerminalLine("✓ InvoiceServiceTest › posts a converted line item  (42 ms)", HzTerminalTone.Success),
    HzTerminalLine("✓ InvoiceServiceTest › rounds half up  (18 ms)", HzTerminalTone.Success),
    HzTerminalLine("✗ InvoiceServiceTest › missing rate throws MissingRateException", HzTerminalTone.Danger),
    HzTerminalLine("    expected MissingRateException, but nothing was thrown", HzTerminalTone.Danger),
    HzTerminalLine("    at InvoiceService.post (InvoiceService.kt:10)", HzTerminalTone.Muted),
    HzTerminalLine("! 1 test skipped: LegacyAdapterTest", HzTerminalTone.Warning),
    HzTerminalLine("6 checks · 5 ok · 1 failed", HzTerminalTone.Info),
    HzTerminalLine("Apollo can suggest a fix for the failing test", HzTerminalTone.Accent),
    HzTerminalLine(""),
)

/** Web `PathBar` `DEFAULT_SEGMENTS`. */
internal val PATH = listOf(
    HzPathSegment("billing", HzFileKind.Module),
    HzPathSegment("service", HzFileKind.Folder),
    HzPathSegment("InvoiceService", HzFileKind.Kotlin),
    HzPathSegment("post()"),
)

/**
 * Web `TitleBar` with its demo content: the project and branch chips, an idle run control; [aiActive] with [onStop]
 * while Apollo works, [onSettings] for the Settings key.
 */
@Composable
internal fun DemoTitleBar(
    modifier: Modifier = Modifier,
    aiActive: Boolean = false,
    onStop: (() -> Unit)? = null,
    onSettings: () -> Unit = {},
) {
    HzTitleBar(
        modifier, project = "kotlin-service", branch = "feature/rate-table",
        runWidget = { HzRunControl(configurations = CONFIGURATIONS) },
        aiActive = aiActive, onStop = onStop, onSettings = onSettings,
    )
}

/** Web `StatusBar` demo: the breadcrumb path and the editor's status items. */
@Composable
internal fun DemoStatusBar(progress: HzStatusProgress? = null) {
    HzStatusBar(
        progress = progress,
        left = {
            HzBreadcrumbs(
                listOf(HzBreadcrumb("kotlin-service"), HzBreadcrumb("billing"), HzBreadcrumb("InvoiceService.kt")),
                maxItems = 5, size = HzBreadcrumbsSize.Sm,
            )
        },
        right = {
            HzStatusBarItem("42:18", mono = true)
            HzStatusBarItem("LF")
            HzStatusBarItem("UTF-8")
            HzStatusBarItem("4 spaces")
            HzStatusBarItem("feature/rate-table", icon = HzIcons.GitBranch)
            HzStatusBarItem("Apollo · idle", leading = { HzStatusDot(HzStatus.Idle, pulse = false) })
        },
    )
}

/** The Files tool window: Reveal (opens the path to the selected file) and Collapse (closes every folder) before Hide. */
@Composable
internal fun FilesPanel(modifier: Modifier = Modifier, onHide: () -> Unit = {}) {
    var expanded by remember { mutableStateOf(DEFAULT_EXPANDED) }
    HzDockPanel(
        "Files", modifier,
        tools = {
            HzIconButton(HzIcons.Locate, "Reveal", { expanded = expanded + DEFAULT_EXPANDED }, size = HzSize.Sm)
            HzIconButton(HzIcons.Collapse, "Collapse", { expanded = emptySet() }, size = HzSize.Sm)
        },
        onHide = onHide,
    ) {
        HzTree(
            DEFAULT_NODES, Modifier.fillMaxWidth(), expanded = expanded, onExpandedChange = { expanded = it },
            defaultSelected = DEFAULT_SELECTED, label = "Files",
        )
    }
}

/** The playground `PANEL`: `rounded-hz-tray bg-hz-surface shadow-hz-2`, [height] high, its top at the story's top. */
@Composable
private fun TrayPanel(height: Int, content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(HzDesktopTokens.Radius.tray)
    Box(Modifier.fillMaxSize().background(HzTheme.colors.canvas)) {
        Box(
            Modifier.fillMaxWidth().wrapContentHeight(Alignment.Top, unbounded = true).height(height.dp)
                .hzDepth(HzTheme.shadows.elevation2, shape, HzTheme.colors.surface).clip(shape),
        ) { content() }
    }
}

/** Stories: title bars, dock panel, editor tabs, status bar, app frame, settings with icons (`playground/src/sections/shell.tsx`), split pane. */
val shellStories: List<Story>
    get() = listOf(
        Story("app-frame", 1176, 672) {
            ThemeBlockFrame {
                HzAppFrame(
                    Modifier.fillMaxWidth().height(640.dp),
                    titleBar = { DemoTitleBar() },
                    statusBar = { DemoStatusBar() },
                    left = { FilesPanel() },
                    right = {
                        HzDockPanel("Apollo") {
                            Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
                                HzChatMessage(HzChatMessageData("u", HzChatRole.User, "Refactor post() to use RateTable.lookup and fail fast on a missing rate."))
                                HzChatMessage(HzChatMessageData("a", HzChatRole.Assistant, "Moved the lookup into RateTable; waiting on the test run before I touch the ledger."))
                            }
                        }
                    },
                    bottom = {
                        HzDockPanel("Console", scroll = false) {
                            HzTerminal(DEMO_TERMINAL, Modifier.fillMaxSize(), cwd = "~/kotlin-service")
                        }
                    },
                ) {
                    HzEditorTabs(DEMO_TABS)
                    HzPathBar(PATH)
                    HzCodeEditor(DEMO_CODE_LINES, Modifier.weight(1f).fillMaxWidth(), caretLine = 11, defaultBreakpoints = setOf(8))
                }
            }
        },
        Story("title-bar-mac", 1160, 60) {
            Box(Modifier.fillMaxSize().background(HzTheme.colors.canvas).padding(8.dp)) {
                DemoTitleBar(Modifier.width(1144.dp))
            }
        },
        Story("title-bar-mac-ai", 1160, 60) {
            Box(Modifier.fillMaxSize().background(HzTheme.colors.canvas).padding(8.dp)) {
                HzTitleBar(
                    Modifier.width(1144.dp), project = "kotlin-service", branch = "feature/rate-table", aiActive = true, onStop = {},
                    runWidget = { HzRunControl(status = HzRunStatus.Running, configurations = CONFIGURATIONS) },
                )
            }
        },
        Story("title-bar-windows", 1160, 60) {
            Box(Modifier.fillMaxSize().background(HzTheme.colors.canvas).padding(8.dp)) {
                var config by remember { mutableStateOf("InvoiceServiceTest") }
                HzTitleBar(
                    Modifier.width(1144.dp), project = "kotlin-service", branch = "feature/rate-table",
                    platform = HzTitleBarPlatform.Windows,
                    runWidget = {
                        HzRunControl(
                            status = HzRunStatus.Building, configuration = config, configurations = CONFIGURATIONS,
                            onConfigurationChange = { config = it },
                        )
                    },
                )
            }
        },
        Story("dock-panel", 1176, 416) {
            ThemeBlockFrame {
                var active by remember { mutableStateOf<String?>("files") }
                Row(Modifier.height(384.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    HzDockBar(
                        STRIPE_LEFT_TOP, bottom = STRIPE_LEFT_BOTTOM,
                        pressed = setOfNotNull(active), onPress = { id, next -> active = if (next) id else null },
                    )
                    if (active != null) {
                        FilesPanel(Modifier.width(256.dp), onHide = { active = null })
                    } else {
                        Box(Modifier.width(256.dp).fillMaxHeight(), contentAlignment = Alignment.Center) {
                            HzText("Tool window closed", step = HzType.sm, color = HzTheme.colors.fgSubtle)
                        }
                    }
                    HzDockPanel(
                        "Issues", Modifier.width(288.dp),
                        tabs = listOf(HzDockPanelTab("file", "This file", count = 3), HzDockPanelTab("project", "All files")),
                        defaultActiveTab = "file",
                    ) {
                        HzText("3 warnings in InvoiceService.kt", Modifier.padding(16.dp), step = HzType.sm, color = HzTheme.colors.fgMuted)
                    }
                    HzDockBar(
                        listOf(HzStripeItem("apollo", "Apollo", HzIcons.Sparkles), HzStripeItem("database", "Database", HzIcons.Database)),
                        side = HzDockSide.Right, defaultActive = "apollo",
                    )
                }
            }
        },
        Story("editor-tabs", 1144, 40) {
            TrayPanel(480) {
                var tabs by remember { mutableStateOf(DEMO_TABS) }
                var active by remember { mutableStateOf("invoice") }
                HzEditorTabs(
                    tabs, active = active, onActiveChange = { active = it },
                    onClose = { id ->
                        val i = tabs.indexOfFirst { it.id == id }
                        if (id == active) (tabs.getOrNull(i + 1) ?: tabs.getOrNull(i - 1))?.let { active = it.id }
                        tabs = tabs.filter { it.id != id }
                    },
                    actions = { HzIconButton(HzIcons.MoreHorizontal, "Tab actions", {}, size = HzSize.Sm) },
                )
            }
        },
        Story("status-bar", 1176, 188) {
            ThemeBlockFrame {
                val shape = RoundedCornerShape(HzDesktopTokens.Radius.card)
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Box(Modifier.clip(shape)) { DemoStatusBar() }
                    Box(Modifier.clip(shape)) { DemoStatusBar(HzStatusProgress("Running tests")) }
                    Box(Modifier.clip(shape)) { DemoStatusBar(HzStatusProgress("Indexing 62%", 62f)) }
                    Box(Modifier.clip(shape)) {
                        HzStatusBar(
                            left = { HzStatusBarItem("2 warnings", icon = HzIcons.Warning, tone = HzTone.Warning, tooltip = "Open problems") },
                            right = {
                                for (tone in listOf(HzTone.Accent, HzTone.Success, HzTone.Danger, HzTone.Info, HzTone.Ai)) {
                                    HzStatusBarItem(tone.name.lowercase(), tone = tone, onClick = {})
                                }
                            },
                        )
                    }
                }
            }
        },
        Story("split-pane", 392, 198) {
            SpecimenFrame("SplitPane") {
                val c = HzTheme.colors
                val shape = RoundedCornerShape(HzDesktopTokens.Radius.field)
                Box(
                    Modifier.fillMaxWidth().height(128.dp).clip(shape).background(c.panel)
                        .drawBehind {
                            // `box-shadow: inset 0 0 0 1px line`: over the background, under the panes' content.
                            val w = 1.dp.toPx()
                            val r = HzDesktopTokens.Radius.field.toPx()
                            drawRoundRect(c.line, Offset(w / 2f, w / 2f), Size(size.width - w, size.height - w), CornerRadius(r - w / 2f), style = Stroke(w))
                        },
                ) {
                    HzSplitPane(
                        first = { HzText("Explorer", Modifier.padding(12.dp), step = HzType.sm, color = c.fgMuted) },
                        second = { HzText("Editor", Modifier.padding(12.dp), step = HzType.sm, color = c.fg) },
                        defaultSize = 130.dp, min = 80.dp, max = 240.dp,
                    )
                }
            }
        },
        Story("settings-icons", 1176, 552) {
            ThemeBlockFrame { SettingsWithIcons() }
        },
    )

/** The settings tree of `shell-settings-icons`: every page with an icon, drawn like tree rows. */
private val ICON_TREE = listOf(
    HzSettingsNode(
        "general", "General", icon = HzIcons.Settings,
        children = listOf(HzSettingsNode("general-appearance", "Appearance", icon = HzIcons.Palette), HzSettingsNode("general-shortcuts", "Shortcuts", icon = HzIcons.Keyboard)),
    ),
    HzSettingsNode("calendar", "Calendar", icon = HzIcons.Calendar),
    HzSettingsNode("notifications", "Notifications", icon = HzIcons.Bell, badge = { HzBadge("3", tone = HzTone.Neutral, size = HzBadgeSize.Sm) }),
    HzSettingsNode("people", "People", listOf(HzSettingsNode("people-access", "Access", icon = HzIcons.Shield)), icon = HzIcons.Users),
    HzSettingsNode("extensions", "Extensions", icon = HzIcons.Puzzle),
)

private val THEMES = listOf(HzSegmentedOption("system", "System"), HzSegmentedOption("light", "Light"), HzSegmentedOption("dark", "Dark"))

/** `SettingsIconsDemo`: General › Appearance with a theme choice and two switches. */
@Composable
private fun SettingsWithIcons() {
    var theme by remember { mutableStateOf("system") }
    var compact by remember { mutableStateOf(true) }
    var weeks by remember { mutableStateOf(false) }
    HzSettingsLayout(ICON_TREE, Modifier.fillMaxWidth().height(520.dp), defaultSelected = "general-appearance") {
        Column(Modifier.widthIn(max = 576.dp), verticalArrangement = Arrangement.spacedBy(24.dp)) {
            HzFormField(label = "Theme", hint = "Follows the system by default") {
                HzSegmentedControl(THEMES, theme, { theme = it }, Modifier.fillMaxWidth())
            }
            Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                HzSwitch(compact, { compact = it }, label = "Compact rows", size = HzSwitchSize.Sm)
                HzSwitch(weeks, { weeks = it }, label = "Show week numbers", size = HzSwitchSize.Sm)
            }
        }
    }
}
