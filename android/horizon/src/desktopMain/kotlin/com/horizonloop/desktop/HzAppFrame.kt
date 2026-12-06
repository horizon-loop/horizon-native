package com.horizonloop.desktop

import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** Which default tool the bottom panel shows (web `BottomTool`): the left dock bar presses its button. */
enum class HzBottomTool(val id: String) { Console("console"), Issues("issues") }

/**
 * The [HzAppFrame]'s layout state (web `AppFrame` size and open props): panel sizes (left 280 in 200..480, right 380
 * in 280..640, bottom 220 in 120..480) and which panels are open. The dividers and the default dock bars change it;
 * so can the app.
 */
@Stable
class HzAppFrameState(
    leftWidth: Dp = 280.dp,
    rightWidth: Dp = 380.dp,
    bottomHeight: Dp = 220.dp,
    leftOpen: Boolean = true,
    rightOpen: Boolean = true,
    bottomOpen: Boolean = true,
    bottomTool: HzBottomTool = HzBottomTool.Console,
) {
    var leftWidth by mutableStateOf(leftWidth)
    var rightWidth by mutableStateOf(rightWidth)
    var bottomHeight by mutableStateOf(bottomHeight)
    var leftOpen by mutableStateOf(leftOpen)
    var rightOpen by mutableStateOf(rightOpen)
    var bottomOpen by mutableStateOf(bottomOpen)
    var bottomTool by mutableStateOf(bottomTool)
}

@Composable
fun rememberHzAppFrameState(
    leftWidth: Dp = 280.dp,
    rightWidth: Dp = 380.dp,
    bottomHeight: Dp = 220.dp,
    leftOpen: Boolean = true,
    rightOpen: Boolean = true,
    bottomOpen: Boolean = true,
    bottomTool: HzBottomTool = HzBottomTool.Console,
) = remember { HzAppFrameState(leftWidth, rightWidth, bottomHeight, leftOpen, rightOpen, bottomOpen, bottomTool) }

/** The frame's default tool-window vocabulary (web `DEMO_STRIPE_LEFT` / `DEMO_STRIPE_RIGHT`, without badges). */
object HzAppFrameDefaults {
    val leftTop = listOf(
        HzStripeItem("files", "Files", HzIcons.FolderTree),
        HzStripeItem("history", "History", HzIcons.GitCommit),
        HzStripeItem("outline", "Outline", HzIcons.Tree),
    )
    val leftBottom = listOf(
        HzStripeItem(HzBottomTool.Console.id, "Console", HzIcons.Terminal),
        HzStripeItem(HzBottomTool.Issues.id, "Issues", HzIcons.Warning),
    )
    val rightTop = listOf(
        HzStripeItem("apollo", "Apollo", HzIcons.Sparkles),
        HzStripeItem("database", "Database", HzIcons.Database),
        HzStripeItem("build", "Build", HzIcons.Build),
    )
    val rightBottom = listOf(HzStripeItem("notifications", "Notifications", HzIcons.Bell))
}

/** Test tags of the frame's regions. */
object HzAppFrameTags {
    const val Frame = "hz-appframe"
    const val Left = "hz-appframe-left"
    const val Right = "hz-appframe-right"
    const val Bottom = "hz-appframe-bottom"
    const val Editor = "hz-appframe-editor"
}

private enum class Region { TitleBar, LeftStripe, Left, Editor, Bottom, Right, RightStripe, Status }

/**
 * Whole-window IDE shell (web `shell/AppFrame.tsx`): `rounded-hz-window`, `canvas`, `shadow-hz-4`, at least 480 high.
 * The [titleBar], then a row 6 in from the sides with 6 gaps: the left dock bar, the panels, the right dock bar; then
 * the [statusBar]. Panels float on the canvas as `rounded-hz-card shadow-hz-1` slots (`panel`, the editor `surface`)
 * split by bare 6px [HzSplitPane] dividers: [left] (sized by [HzAppFrameState.leftWidth]), the [editor] over [bottom],
 * and [right]. Each panel shows while it is given and open; it slides open and shut (a closed slot unmounts its
 * content, so its scroll and expansion state reset on reopen), and its [HzDockPanel]'s Hide
 * button closes it.
 *
 * The default dock bars ([leftStripe] / [rightStripe] null) drive the panels: left Files is the left panel, Console and
 * Issues the bottom panel ([HzAppFrameState.bottomTool] says which is pressed; switch your [bottom] content on it),
 * right Apollo the right panel; a stripe button shows pressed while its panel is open. Every press is reported to
 * [onToolWindowPress] (wire History, Outline, Database, Build and Notifications there). F6 and Shift+F6 move focus
 * between the regions (title bar, stripes, panels, editor, status bar).
 */
@Composable
fun HzAppFrame(
    modifier: Modifier = Modifier,
    state: HzAppFrameState = rememberHzAppFrameState(),
    titleBar: @Composable () -> Unit = { HzTitleBar() },
    statusBar: @Composable () -> Unit = { HzStatusBar() },
    leftStripe: (@Composable () -> Unit)? = null,
    rightStripe: (@Composable () -> Unit)? = null,
    left: (@Composable () -> Unit)? = null,
    right: (@Composable () -> Unit)? = null,
    bottom: (@Composable () -> Unit)? = null,
    onToolWindowPress: (side: HzDockSide, id: String, pressed: Boolean) -> Unit = { _, _, _ -> },
    editor: @Composable ColumnScope.() -> Unit,
) {
    val c = HzTheme.colors
    val hasLeft = left != null && state.leftOpen
    val hasRight = right != null && state.rightOpen
    val hasBottom = bottom != null && state.bottomOpen
    val requesters = remember { Region.entries.associateWith { FocusRequester() } }
    val focused = remember { mutableStateOf<Region?>(null) }

    fun region(r: Region) = Modifier
        .focusRequester(requesters.getValue(r))
        .onFocusChanged { if (it.hasFocus) focused.value = r else if (focused.value == r) focused.value = null }
        .focusGroup()

    fun focusRegion(r: Region) {
        runCatching { requesters.getValue(r).requestFocus() }
    }

    fun cycle(back: Boolean): Boolean {
        val order = Region.entries
        val at = focused.value?.let { order.indexOf(it) } ?: if (back) 0 else -1
        for (k in 1..order.size) {
            val next = order[((at + if (back) -k else k) % order.size + order.size) % order.size]
            focusRegion(next)
            if (focused.value == next) return true
        }
        return false
    }

    val panelShape = RoundedCornerShape(HzTheme.radius.card)

    @Composable
    fun Slot(r: Region, tag: String, fill: Color, hide: (() -> Unit)?, content: @Composable () -> Unit) {
        Box(
            Modifier.testTag(tag).fillMaxSize()
                .hzDepth(HzTheme.shadows.elevation1, panelShape, fill)
                .clip(panelShape)
                .then(region(r)),
        ) {
            if (hide != null) {
                CompositionLocalProvider(LocalHzFramePanel provides HzFramePanel(hide)) { content() }
            } else {
                content()
            }
        }
    }

    val windowShape = RoundedCornerShape(HzTheme.radius.window)
    Column(
        modifier
            .testTag(HzAppFrameTags.Frame)
            .heightIn(min = 480.dp)
            .hzDepth(HzTheme.shadows.elevation4, windowShape, c.canvas)
            .clip(windowShape)
            .onPreviewKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown || e.key != Key.F6 || e.isAltPressed || e.isCtrlPressed || e.isMetaPressed) {
                    false
                } else {
                    cycle(e.isShiftPressed)
                }
            },
    ) {
        Box(region(Region.TitleBar)) { titleBar() }
        Row(
            Modifier.weight(1f).fillMaxWidth().padding(horizontal = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            Box(region(Region.LeftStripe)) {
                if (leftStripe != null) {
                    leftStripe()
                } else {
                    HzDockBar(
                        HzAppFrameDefaults.leftTop,
                        bottom = HzAppFrameDefaults.leftBottom,
                        side = HzDockSide.Left,
                        pressed = buildSet {
                            if (hasLeft) add("files")
                            if (hasBottom) add(state.bottomTool.id)
                        },
                        onPress = { id, next ->
                            when (id) {
                                "files" -> state.leftOpen = next
                                HzBottomTool.Console.id, HzBottomTool.Issues.id -> {
                                    val tool = HzBottomTool.entries.first { it.id == id }
                                    // Pressing the other bottom tool while the panel is open switches the tool and keeps the panel.
                                    if (next && tool != state.bottomTool) state.bottomTool = tool
                                    state.bottomOpen = next
                                }
                            }
                            onToolWindowPress(HzDockSide.Left, id, next)
                        },
                    )
                }
            }
            Box(Modifier.weight(1f)) {
                HzSplitPane(
                    first = {
                        if (left != null && hasLeft) {
                            Slot(Region.Left, HzAppFrameTags.Left, c.panel, {
                                state.leftOpen = false
                                focusRegion(Region.LeftStripe)
                            }) { left() }
                        }
                    },
                    second = {
                        HzSplitPane(
                            first = {
                                HzSplitPane(
                                    first = {
                                        Box(
                                            Modifier.testTag(HzAppFrameTags.Editor).fillMaxSize()
                                                .hzDepth(HzTheme.shadows.elevation1, panelShape, c.surface)
                                                .clip(panelShape)
                                                .then(region(Region.Editor)),
                                        ) { Column(Modifier.fillMaxSize(), content = editor) }
                                    },
                                    second = {
                                        if (bottom != null && hasBottom) {
                                            Slot(Region.Bottom, HzAppFrameTags.Bottom, c.panel, {
                                                state.bottomOpen = false
                                                focusRegion(Region.LeftStripe)
                                            }) { bottom() }
                                        }
                                    },
                                    orientation = HzOrientation.Vertical,
                                    size = state.bottomHeight, onSizeChange = { state.bottomHeight = it },
                                    min = 120.dp, max = 480.dp, fixed = HzSplitFixed.Second,
                                    bare = true, animated = true, collapsed = !hasBottom, label = "Resize bottom panel",
                                )
                            },
                            second = {
                                if (right != null && hasRight) {
                                    Slot(Region.Right, HzAppFrameTags.Right, c.panel, {
                                        state.rightOpen = false
                                        focusRegion(Region.RightStripe)
                                    }) { right() }
                                }
                            },
                            size = state.rightWidth, onSizeChange = { state.rightWidth = it },
                            min = 280.dp, max = 640.dp, fixed = HzSplitFixed.Second,
                            bare = true, animated = true, collapsed = !hasRight, label = "Resize right panel",
                        )
                    },
                    size = state.leftWidth, onSizeChange = { state.leftWidth = it },
                    min = 200.dp, max = 480.dp, fixed = HzSplitFixed.First,
                    bare = true, animated = true, collapsed = !hasLeft, label = "Resize left panel",
                )
            }
            Box(region(Region.RightStripe)) {
                if (rightStripe != null) {
                    rightStripe()
                } else {
                    HzDockBar(
                        HzAppFrameDefaults.rightTop,
                        bottom = HzAppFrameDefaults.rightBottom,
                        side = HzDockSide.Right,
                        pressed = if (hasRight) setOf("apollo") else emptySet(),
                        onPress = { id, next ->
                            if (id == "apollo") state.rightOpen = next
                            onToolWindowPress(HzDockSide.Right, id, next)
                        },
                    )
                }
            }
        }
        Box(region(Region.Status)) { statusBar() }
    }
}
