package com.horizonloop.desktop

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlinx.coroutines.delay

/**
 * One sidebar row (web `SidebarItem`): a 16px [icon], the label, a trailing [badge] (xs subtle text) or keycaps for
 * [shortcut], and nested [children] (a collapsible group, open at first when [defaultOpen]).
 */
data class HzSidebarItem(
    val id: String,
    val label: String,
    val icon: HzIcon? = null,
    val badge: String? = null,
    val shortcut: List<String>? = null,
    val children: List<HzSidebarItem> = emptyList(),
    val defaultOpen: Boolean = false,
)

/** A group of sidebar rows (web `SidebarSection`) under an optional caps [title] (a groove in the rail). */
data class HzSidebarSection(val id: String, val title: String? = null, val items: List<HzSidebarItem>)

/**
 * App navigation (web `overlays/Sidebar.tsx`): `panel` with a right hairline, 240 wide (48 as an icons-only rail,
 * width gliding over dur-3). A 48 high header row (the [header] slot and a small ghost `PanelLeft` button that toggles
 * the rail; the rail stacks them, button on top); the scrolling nav (8 sides and bottom, sections 4 apart, rows 2
 * apart): `list-row` (36) rows, key radius, 10 padding and gap (nested rows 32 from the left), the active one
 * `selected` + medium `fg`, others `fg-muted` (hover `fg`), parents with a 14px chevron turning 90° when open; one
 * raised highlight gliding to the hovered or focused row; the [footer] slot, 8 padding on a top hairline.
 *
 * The rail leaves out rows without an icon and nested rows and shows each label as a tooltip on the right. Value and
 * rail are controlled ([value], [collapsed]) or uncontrolled ([defaultValue], [defaultCollapsed]). Keys: one tab stop
 * (the focused or active row), Up/Down move (clamped), Home/End, Enter/Space activate (parents toggle open).
 */
@Composable
fun HzSidebar(
    sections: List<HzSidebarSection>,
    modifier: Modifier = Modifier,
    value: String? = null,
    defaultValue: String? = null,
    onValueChange: (String) -> Unit = {},
    header: @Composable (collapsed: Boolean) -> Unit = {},
    footer: @Composable (collapsed: Boolean) -> Unit = {},
    collapsed: Boolean? = null,
    defaultCollapsed: Boolean = false,
    onCollapsedChange: (Boolean) -> Unit = {},
) {
    var ownValue by remember { mutableStateOf(defaultValue) }
    var ownCollapsed by remember { mutableStateOf(defaultCollapsed) }
    var openIds by remember { mutableStateOf(sections.flatMap { s -> s.items.filter { it.defaultOpen }.map { it.id } }.toSet()) }
    val current = value ?: ownValue
    val rail = collapsed ?: ownCollapsed
    val setCurrent = { id: String -> if (value == null) ownValue = id; onValueChange(id) }
    val setRail = { v: Boolean -> if (collapsed == null) ownCollapsed = v; onCollapsedChange(v) }

    fun visible(items: List<HzSidebarItem>) = if (rail) items.filter { it.icon != null } else items
    val flat = buildList {
        fun walk(items: List<HzSidebarItem>) {
            for (it in visible(items)) {
                add(it)
                if (!rail && it.children.isNotEmpty() && it.id in openIds) walk(it.children)
            }
        }
        sections.forEach { walk(it.items) }
    }
    val ids = flat.map { it.id }
    val roving = remember { HzRoving() }
    val glide = remember { HzGlide() }
    val tabId = listOf(roving.focusId, current).firstOrNull { it != null && it in ids } ?: ids.firstOrNull()
    HzRovingEffect(roving)

    val activate = { it: HzSidebarItem ->
        roving.focusId = it.id
        if (it.children.isNotEmpty() && !rail) openIds = if (it.id in openIds) openIds - it.id else openIds + it.id else setCurrent(it.id)
    }
    val keys = Modifier.onPreviewKeyEvent { e ->
        if (!e.plainDown()) return@onPreviewKeyEvent false
        val at = roving.focusId?.takeIf { it in ids } ?: return@onPreviewKeyEvent false
        val i = ids.indexOf(at)
        when (e.key) {
            Key.DirectionDown -> roving.focus(ids[minOf(ids.lastIndex, i + 1)])
            Key.DirectionUp -> roving.focus(ids[maxOf(0, i - 1)])
            Key.MoveHome -> roving.focus(ids.first())
            Key.MoveEnd -> roving.focus(ids.last())
            Key.Enter, Key.NumPadEnter, Key.Spacebar -> activate(flat[i])
            else -> return@onPreviewKeyEvent false
        }
        true
    }

    val c = HzTheme.colors
    val reduced = HzTheme.reducedMotion
    val width by animateDpAsState(
        if (rail) 48.dp else 240.dp,
        tween(if (reduced) 0 else HzDesktopTokens.Motion.d3Ms, easing = HzDesktopTokens.Motion.out),
        label = "sidebar",
    )
    val line = c.line
    val ctx = SidebarContext(current, rail, openIds, tabId, roving, glide, activate)
    Column(
        modifier
            .width(width)
            .fillMaxHeight()
            .clipToBounds()
            .background(c.panel)
            .drawBehind { drawRect(line, Offset(size.width - 1.dp.toPx(), 0f), Size(1.dp.toPx(), size.height)) },
    ) {
        val toggle: @Composable () -> Unit = {
            HzIconButton(
                HzIcons.PanelLeft, if (rail) "Expand sidebar" else "Collapse sidebar", { setRail(!rail) }, size = HzSize.Sm,
            )
        }
        if (rail) {
            // flex-col-reverse in the 48 high row: button over header, 4 apart. The header keeps its height; the button
            // takes what is left (web: it flex-shrinks, down to its icon), so a 24 header leaves it 20 high.
            Column(
                Modifier.fillMaxWidth().height(48.dp).padding(horizontal = 8.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(Modifier.weight(1f, fill = false).heightIn(min = 16.dp), contentAlignment = Alignment.Center) { toggle() }
                Box { header(true) }
            }
        } else {
            Row(
                Modifier.fillMaxWidth().height(48.dp).padding(horizontal = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.weight(1f)) { header(false) }
                toggle()
            }
        }
        Box(
            Modifier
                .weight(1f)
                .fillMaxWidth()
                .semantics { contentDescription = "Sidebar" }
                .then(keys)
                .verticalScroll(rememberScrollState())
                .padding(start = 8.dp, end = 8.dp, bottom = 8.dp)
                .hzGlideContainer(glide),
        ) {
            HzGlideHighlight(glide, RoundedCornerShape(HzTheme.radius.key))
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                for (s in sections) {
                    val items = visible(s.items)
                    if (items.isEmpty()) continue
                    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        if (s.title != null) {
                            if (rail) {
                                Box(
                                    Modifier
                                        .padding(horizontal = 8.dp, vertical = 8.5.dp) // web: mx-2 my-[8.5px]
                                        .fillMaxWidth()
                                        .height(1.dp)
                                        .background(HzTheme.gradients.groove.brush()),
                                )
                            } else {
                                HzCaps(s.title, Modifier.padding(start = 10.dp, end = 10.dp, top = 12.dp, bottom = 4.dp))
                            }
                        }
                        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            for (it in items) SidebarRow(ctx, it, 0)
                        }
                    }
                }
            }
        }
        Box(
            Modifier
                .fillMaxWidth()
                .drawBehind { drawRect(line, Offset.Zero, Size(size.width, 1.dp.toPx())) }
                .padding(8.dp),
        ) { footer(rail) }
    }
}

private class SidebarContext(
    val current: String?,
    val rail: Boolean,
    val openIds: Set<String>,
    val tabId: String?,
    val roving: HzRoving,
    val glide: HzGlide,
    val activate: (HzSidebarItem) -> Unit,
)

@Composable
private fun SidebarRow(ctx: SidebarContext, item: HzSidebarItem, depth: Int) {
    val c = HzTheme.colors
    val hasKids = item.children.isNotEmpty()
    val open = hasKids && item.id in ctx.openIds
    val active = ctx.current == item.id
    val source = remember { MutableInteractionSource() }
    val hovered by source.collectIsHoveredAsState()
    val focused by source.collectIsFocusedAsState()
    val reduced = HzTheme.reducedMotion
    val fg by animateColorAsState(
        if (active || hovered) c.fg else c.fgMuted,
        tween(if (reduced) 0 else HzDesktopTokens.Motion.d1Ms, easing = HzDesktopTokens.Motion.out),
        label = "row",
    )
    val shape = RoundedCornerShape(HzTheme.radius.key)
    HzGlideRowLifecycle(ctx.glide, item.id)
    Column(Modifier.fillMaxWidth()) {
        Box {
            Row(
                Modifier
                    .testTag(HzTags.Key)
                    .fillMaxWidth()
                    .height(HzTheme.sizes.listRow)
                    .hzFocusRing(focused, shape, c.focusRing)
                    .then(if (active) Modifier.background(c.selected, shape) else Modifier)
                    .hzGlideRow(ctx.glide, item.id, true)
                    .focusRequester(ctx.roving.requester(item.id))
                    .focusProperties { canFocus = item.id == ctx.tabId }
                    .onFocusChanged { if (it.isFocused) ctx.roving.focusId = item.id }
                    .clickable(source, indication = null, role = Role.Button) { ctx.activate(item) }
                    .semantics {
                        if (ctx.rail) contentDescription = item.label
                        if (active) selected = true
                        if (hasKids && !ctx.rail) stateDescription = if (open) "expanded" else "collapsed"
                    }
                    .then(
                        when {
                            ctx.rail -> Modifier
                            depth > 0 -> Modifier.padding(start = 32.dp, end = 10.dp)
                            else -> Modifier.padding(horizontal = 10.dp)
                        },
                    ),
                horizontalArrangement = if (ctx.rail) Arrangement.Center else Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                CompositionLocalProvider(LocalHzContentColor provides fg, LocalHzIconSize provides 16.dp) {
                    if (item.icon != null) HzIcon(item.icon, Modifier.testTag(HzTags.Item))
                    if (!ctx.rail) {
                        HzText(
                            item.label, Modifier.weight(1f).testTag(HzTags.Item), color = fg,
                            weight = if (active) HzType.medium else HzType.regular, maxLines = 1,
                        )
                        if (item.badge != null) {
                            HzText(item.badge, Modifier.testTag(HzTags.Item), HzType.xs, c.fgSubtle, maxLines = 1)
                        } else if (item.shortcut != null) {
                            HzKbd(item.shortcut, Modifier.testTag(HzTags.Item))
                        }
                        if (hasKids) {
                            val turn by animateFloatAsState(
                                if (open) 90f else 0f,
                                tween(if (reduced) 0 else HzDesktopTokens.Motion.d1Ms, easing = HzDesktopTokens.Motion.out),
                                label = "chevron",
                            )
                            HzIcon(HzIcons.ChevronRight, Modifier.rotate(turn).testTag(HzTags.Item), 14.dp, c.fgSubtle)
                        }
                    }
                }
            }
            if (ctx.rail) HzRailTooltip(item.label, hovered || focused)
        }
        if (open && !ctx.rail) {
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                for (child in item.children) SidebarRow(ctx, child, depth + 1)
            }
        }
    }
}

/**
 * The rail's label tooltip (web `Tooltip side="right"`): after the provider's 400 ms delay, 6 to the right, control
 * radius, `tooltip` fill, sm `tooltip-fg` text, `shadow-hz-3`.
 */
@Composable
private fun HzRailTooltip(text: String, show: Boolean) {
    var open by remember { mutableStateOf(false) }
    LaunchedEffect(show) {
        if (show) {
            delay(400)
            open = true
        } else {
            open = false
        }
    }
    if (!open) return
    val c = HzTheme.colors
    HzAnchoredPopup(onDismiss = { open = false }, side = HzSide.Right, align = HzAlign.Center, sideOffset = 6.dp, focusable = false) {
        Box(
            Modifier
                .hzDepth(HzTheme.shadows.elevation3, RoundedCornerShape(HzTheme.radius.control), c.tooltip)
                .padding(horizontal = 10.dp, vertical = 6.dp),
        ) {
            HzText(text, step = HzType.sm, color = c.tooltipFg, maxLines = 1)
        }
    }
}

/** The workspace mark (web sidebar header): a 24px chip-radius ink tile with an xs semibold `on-ink` letter. */
@Composable
fun HzSidebarMark(letter: String, modifier: Modifier = Modifier) {
    val c = HzTheme.colors
    Box(
        modifier
            .size(24.dp)
            .background(c.ink, RoundedCornerShape(HzTheme.radius.chip))
            .background(HzTheme.gradients.ink.brush(), RoundedCornerShape(HzTheme.radius.chip)),
        contentAlignment = Alignment.Center,
    ) {
        HzText(letter, step = HzType.xs, color = c.onInk, weight = HzType.semibold, maxLines = 1)
    }
}

/**
 * The web sidebar's default header (a workspace switcher): the [mark], the workspace [name] (base medium, truncating)
 * and a 14px `ChevronsUpDown`; the rail shows the mark alone, centred.
 */
@Composable
fun HzSidebarHeader(name: String, collapsed: Boolean, modifier: Modifier = Modifier, mark: String = name.take(1)) {
    Row(
        modifier,
        horizontalArrangement = if (collapsed) Arrangement.Center else Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzSidebarMark(mark)
        if (!collapsed) {
            HzText(name, Modifier.weight(1f), weight = HzType.medium, maxLines = 1)
            HzIcon(HzIcons.ChevronsUpDown, size = 14.dp, color = HzTheme.colors.fgSubtle)
        }
    }
}

/**
 * The web sidebar's default footer (the signed-in user): a 24px [HzAvatar] with an online dot, then the [name] (base)
 * over the [email] (xs subtle); the rail shows the avatar alone, centred.
 */
@Composable
fun HzSidebarFooter(name: String, email: String?, collapsed: Boolean, modifier: Modifier = Modifier) {
    Row(
        modifier,
        horizontalArrangement = if (collapsed) Arrangement.Center else Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzAvatar(name, size = HzAvatarSize.S24, status = HzAvatarStatus.Online)
        if (!collapsed) {
            Column(Modifier.weight(1f)) {
                HzText(name, maxLines = 1)
                if (email != null) HzText(email, step = HzType.xs, color = HzTheme.colors.fgSubtle, maxLines = 1)
            }
        }
    }
}
