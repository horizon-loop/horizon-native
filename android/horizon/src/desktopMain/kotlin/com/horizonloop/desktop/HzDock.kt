package com.horizonloop.desktop

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** One tool-window button of an [HzDockBar] (web `StripeItem`); [badge] adds a small count at its top right. */
data class HzStripeItem(
    val id: String,
    val label: String,
    val icon: HzIcon,
    val badge: Int? = null,
    val enabled: Boolean = true,
)

/** Which window edge a dock bar runs along; its tooltips open towards the content. */
enum class HzDockSide { Left, Right }

/** Test tags of the dock parts. */
object HzDockTags {
    const val Bar = "hz-dockbar"
    const val Button = "hz-dockbar-button"
    const val Panel = "hz-dockpanel"
    const val Header = "hz-dockpanel-header"
}

/**
 * Set inside an [HzAppFrame] panel slot: the slot owns the floating-panel chrome (radius, shadow, background), so an
 * [HzDockPanel] renders flush and fills it, and [hide] collapses the slot (the panel's Hide button calls it).
 */
class HzFramePanel(val hide: () -> Unit)

val LocalHzFramePanel = staticCompositionLocalOf<HzFramePanel?> { null }

/**
 * Slim tool-window launcher on the canvas (web `shell/DockBar.tsx`): 44 wide, 4 vertical padding, 32px buttons 4
 * apart (16px icons, `rounded-hz-field`, `fg-muted`, hover `hover` and `fg`), [top] items from the top and [bottom]
 * items from the bottom. The open tool window is the highlighted (raised keycap) button; each button's label is its
 * tooltip, opening towards the content.
 *
 * Single: one open window at a time, uncontrolled from [defaultActive]; clicking the open one closes it
 * ([onActiveChange] reports the new id or null). Several: [pressed] (controlled) names the pressed ids and clicks report
 * through [onPress] with whether the item should now be pressed. One tab stop; Up and Down (or Left and Right) move
 * between the buttons, Home and End jump to the ends.
 */
@Composable
fun HzDockBar(
    top: List<HzStripeItem>,
    modifier: Modifier = Modifier,
    bottom: List<HzStripeItem> = emptyList(),
    side: HzDockSide = HzDockSide.Left,
    defaultActive: String? = null,
    onActiveChange: (String?) -> Unit = {},
    pressed: Set<String>? = null,
    onPress: (id: String, next: Boolean) -> Unit = { _, _ -> },
) {
    var own by remember { mutableStateOf(defaultActive) }
    val roving = remember { HzRovingFocus(loop = false) }
    val isOn = { id: String -> pressed?.contains(id) ?: (id == own) }
    val click = { item: HzStripeItem ->
        val on = isOn(item.id)
        if (pressed != null) {
            onPress(item.id, !on)
        } else {
            own = if (on) null else item.id
            onActiveChange(own)
        }
    }
    Column(
        modifier.testTag(HzDockTags.Bar).width(44.dp).fillMaxHeight().padding(vertical = 4.dp)
            .semantics { contentDescription = if (side == HzDockSide.Left) "Left tool windows" else "Right tool windows" },
        verticalArrangement = Arrangement.spacedBy(4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        for (item in top) HzDockButton(item, isOn(item.id), side, roving) { click(item) }
        Spacer(Modifier.weight(1f))
        for (item in bottom) HzDockButton(item, isOn(item.id), side, roving) { click(item) }
    }
}

@Composable
private fun HzDockButton(item: HzStripeItem, on: Boolean, side: HzDockSide, roving: HzRovingFocus, onClick: () -> Unit) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source, enabled = item.enabled)
    val shape = RoundedCornerShape(HzTheme.radius.field)
    val fg = if (on || look.hovered) c.fg else c.fgMuted
    val paint = Modifier.hzDepth(
        if (on) HzTheme.shadows.key else emptyList(),
        shape,
        when {
            on -> HzTheme.gradients.key.brush()
            look.hovered -> SolidColor(c.hover)
            else -> null
        },
        if (on && look.hovered) c.hover else null,
    )
    HzTooltip(item.label, side = if (side == HzDockSide.Left) HzSide.Right else HzSide.Left) {
        Box(
            Modifier
                .testTag(HzDockTags.Button)
                .size(32.dp)
                .hzOpacity(if (item.enabled) 1f else 0.45f)
                .hzFocusRing(look.focused, shape, c.focusRing)
                .then(paint)
                .hzCursor(if (item.enabled) HzCursor.Default else HzCursor.NotAllowed)
                .hzRovingItem(roving, item.enabled)
                .clickable(source, indication = null, enabled = item.enabled, role = Role.Button, onClick = onClick)
                .semantics {
                    contentDescription = if (item.badge != null) "${item.label}, ${item.badge}" else item.label
                    selected = on
                },
            contentAlignment = Alignment.Center,
        ) {
            HzIcon(item.icon, Modifier.testTag(HzTags.Item), size = 16.dp, color = fg)
            if (item.badge != null) {
                HzCounterBubble(
                    item.badge, Modifier.align(Alignment.TopEnd).offset(2.dp, (-2).dp), 99, HzCounterTone.Neutral, 14.dp, 2.dp,
                )
            }
        }
    }
}

/** One view tab of an [HzDockPanel] (web `DockPanelTab`). */
data class HzDockPanelTab(val id: String, val label: String, val count: Int? = null)

/**
 * Floating tool-window panel (web `shell/DockPanel.tsx`): `rounded-hz-card bg-hz-panel shadow-hz-1` on its own, flush
 * inside an [HzAppFrame] slot. A 40 header (14 left, 8 right padding, items 4 apart): the [title] in `sm` semibold,
 * then [tools] (small icon buttons) and the Hide button ([hideable]), which calls [onHide] and collapses the frame
 * slot. Optional underline [tabs] (small, 10 in from the ends, counts as counters; [activeTab] controlled or from
 * [defaultActiveTab]) above the body. The body scrolls vertically ([scroll]; off for content that fills it and
 * scrolls itself, a terminal); switching tabs keeps it mounted.
 */
@Composable
fun HzDockPanel(
    title: String,
    modifier: Modifier = Modifier,
    tabs: List<HzDockPanelTab> = emptyList(),
    activeTab: String? = null,
    defaultActiveTab: String? = null,
    onActiveTabChange: (String) -> Unit = {},
    tools: @Composable RowScope.() -> Unit = {},
    hideable: Boolean = true,
    scroll: Boolean = true,
    onHide: () -> Unit = {},
    content: @Composable ColumnScope.() -> Unit,
) {
    val frame = LocalHzFramePanel.current
    val c = HzTheme.colors
    val shape = RoundedCornerShape(HzTheme.radius.card)
    var ownTab by remember { mutableStateOf(defaultActiveTab ?: tabs.firstOrNull()?.id.orEmpty()) }
    val tab = activeTab ?: ownTab
    Column(
        modifier
            .testTag(HzDockTags.Panel)
            .then(
                if (frame != null) {
                    Modifier.fillMaxSize()
                } else {
                    Modifier.fillMaxHeight().hzDepth(HzTheme.shadows.elevation1, shape, c.panel).clip(shape)
                },
            )
            .semantics { contentDescription = title },
    ) {
        Row(
            Modifier.testTag(HzDockTags.Header).fillMaxWidth().height(40.dp).padding(start = 14.dp, end = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzText(title, Modifier.testTag(HzTags.Item).semantics { heading() }, step = HzType.sm, color = c.fg, weight = HzType.semibold, maxLines = 1)
            Spacer(Modifier.weight(1f))
            tools()
            if (hideable) {
                HzIconButton(HzIcons.Minus, "Hide", {
                    onHide()
                    frame?.hide?.invoke()
                }, size = HzSize.Sm)
            }
        }
        if (tabs.isNotEmpty()) {
            HzTabs(
                tabs.map { HzTabItem(it.id, it.label, count = it.count) },
                value = tab,
                onValueChange = {
                    if (activeTab == null) ownTab = it
                    onActiveTabChange(it)
                },
                variant = HzTabsVariant.Underline,
                size = HzTabsSize.Sm,
                label = "$title views",
                listInset = 10.dp,
            )
        }
        CompositionLocalProvider(LocalHzContentColor provides c.fg) {
            Column(
                Modifier.fillMaxWidth().weight(1f).then(if (scroll) Modifier.verticalScroll(rememberScrollState()) else Modifier),
                content = content,
            )
        }
    }
}
