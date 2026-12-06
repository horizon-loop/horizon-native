package com.horizonloop.desktop

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

/** One tab (web `TabItem`): an optional 14px [icon] before the label, a [HzCounter] after it, a close button. */
data class HzTabItem(
    val value: String,
    val label: String,
    val icon: HzIcon? = null,
    val count: Int? = null,
    val disabled: Boolean = false,
    val closable: Boolean = false,
)

/** Web Tabs `variant`: `Pill` is a well with a sliding keycap; `Underline` dense chrome with a sliding ink bar. */
enum class HzTabsVariant { Pill, Underline }

/** Web Tabs `size`. */
enum class HzTabsSize { Sm, Md }

/** The value of the enclosing [HzTabs] (null outside tabs): its [HzTabPanel]s show only for it. */
private val LocalHzTabsValue = compositionLocalOf<String?> { null }

private class HzTabsMetrics(val height: Dp, val pad: Dp, val text: com.horizonloop.desktop.tokens.HzTextStep)

@Composable @ReadOnlyComposable
private fun metrics(variant: HzTabsVariant, size: HzTabsSize) = when (variant) {
    HzTabsVariant.Pill -> if (size == HzTabsSize.Sm) HzTabsMetrics(24.dp, 10.dp, HzType.sm) else HzTabsMetrics(28.dp, 12.dp, HzType.base)
    HzTabsVariant.Underline -> if (size == HzTabsSize.Sm) HzTabsMetrics(32.dp, 10.dp, HzType.sm) else HzTabsMetrics(36.dp, 12.dp, HzType.base)
}

/**
 * Tabbed navigation (web `overlays/Tabs.tsx`). `Pill` (default): a `hz-well` pill padded 3 with triggers 2 apart and a
 * raised keycap gliding under the active one; `Underline`: triggers 4 apart on a bottom hairline with a 2px `fg` bar
 * gliding under the active one. Triggers are medium weight, `fg` when active, `fg-muted` (hover `fg`) otherwise, with
 * 14px icons; closable tabs get a 16px round close button. [content] holds the [HzTabPanel]s, 12 below the list.
 *
 * Value: controlled ([value]) or uncontrolled ([defaultValue], else the first item). Keys (Radix tabs, automatic
 * activation): one tab stop; Left/Right move to the previous/next enabled tab (wrapping) and select it, Home/End the
 * first/last; Enter/Space select; Delete or Backspace on a closable tab call [onClose]. Disabled tabs are skipped and
 * faded to 45%. [listInset] pads the underline list's triggers in from its ends while its hairline spans the width
 * (a dock panel's `px-2.5` tab list).
 */
@Composable
fun HzTabs(
    items: List<HzTabItem>,
    modifier: Modifier = Modifier,
    value: String? = null,
    defaultValue: String? = null,
    onValueChange: (String) -> Unit = {},
    onClose: (String) -> Unit = {},
    variant: HzTabsVariant = HzTabsVariant.Pill,
    size: HzTabsSize = HzTabsSize.Md,
    label: String? = null,
    listInset: androidx.compose.ui.unit.Dp = 0.dp,
    content: @Composable ColumnScope.() -> Unit = {},
) {
    var own by remember { mutableStateOf(defaultValue ?: items.firstOrNull()?.value.orEmpty()) }
    val current = value ?: own
    val select = { v: String ->
        if (v != current) {
            if (value == null) own = v
            onValueChange(v)
        }
    }
    val enabled = items.filter { !it.disabled }.map { it.value }
    val roving = remember { HzRoving() }
    val tabStop = listOf(roving.focusId, current).firstOrNull { it != null && it in enabled } ?: enabled.firstOrNull()
    HzRovingEffect(roving)
    val boxes = remember { mutableStateMapOf<String, Rect>() }
    var origin by remember { mutableStateOf(Offset.Zero) }

    fun move(to: String) {
        select(to)
        roving.focus(to)
    }

    val keys = Modifier.onPreviewKeyEvent { e ->
        if (!e.plainDown()) return@onPreviewKeyEvent false
        val at = roving.focusId?.takeIf { it in enabled } ?: return@onPreviewKeyEvent false
        val i = enabled.indexOf(at)
        when (e.key) {
            Key.DirectionRight -> move(enabled[(i + 1) % enabled.size])
            Key.DirectionLeft -> move(enabled[(i - 1 + enabled.size) % enabled.size])
            Key.MoveHome -> move(enabled.first())
            Key.MoveEnd -> move(enabled.last())
            Key.Enter, Key.NumPadEnter, Key.Spacebar -> select(at)
            Key.Delete, Key.Backspace -> if (items.first { it.value == at }.closable) onClose(at) else return@onPreviewKeyEvent false
            else -> return@onPreviewKeyEvent false
        }
        true
    }

    val m = metrics(variant, size)
    val c = HzTheme.colors
    val row: @Composable () -> Unit = {
        for (it in items) {
            HzTabTrigger(it, it.value == current, it.value == tabStop, variant, m, roving, select, onClose) { r -> boxes[it.value] = r }
        }
    }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        val listSemantics = Modifier.semantics { if (label != null) contentDescription = label }
        if (variant == HzTabsVariant.Pill) {
            Box(
                listSemantics
                    .then(keys)
                    .testTag(HzTags.Tray)
                    .hzWell(CircleShape)
                    .padding(3.dp) // web: p-[3px]
                    .onGloballyPositioned { origin = it.positionInRoot() },
            ) {
                HzTabsIndicator(boxes[current]?.translate(-origin), variant)
                Row(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically) { row() }
            }
        } else {
            val line = c.line
            Box(
                listSemantics
                    .then(keys)
                    .fillMaxWidth()
                    .drawBehind { drawRect(line, Offset(0f, this.size.height - 1.dp.toPx()), Size(this.size.width, 1.dp.toPx())) }
                    .onGloballyPositioned { origin = it.positionInRoot() },
            ) {
                HzTabsIndicator(boxes[current]?.translate(-origin), variant)
                Row(
                    Modifier.padding(horizontal = listInset),
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    verticalAlignment = Alignment.Bottom,
                ) { row() }
            }
        }
        CompositionLocalProvider(LocalHzTabsValue provides current) { content() }
    }
}

/** The sliding indicator: jumps on first placement and under reduced motion, glides `left`/`width` over dur-3. */
@Composable
private fun HzTabsIndicator(box: Rect?, variant: HzTabsVariant) {
    val left = remember { Animatable(0f) }
    val width = remember { Animatable(0f) }
    var placed by remember { mutableStateOf(false) }
    val reduced = HzTheme.reducedMotion
    LaunchedEffect(box) {
        if (box == null) return@LaunchedEffect
        if (placed && !reduced) {
            val spec = tween<Float>(HzDesktopTokens.Motion.d3Ms, easing = HzDesktopTokens.Motion.out)
            launch { left.animateTo(box.left, spec) }
            launch { width.animateTo(box.width, spec) }
        } else {
            left.snapTo(box.left)
            width.snapTo(box.width)
        }
        placed = true
    }
    if (!placed || box == null) return
    val d = LocalDensity.current
    val w = with(d) { width.value.toDp() }
    if (variant == HzTabsVariant.Pill) {
        Box(
            Modifier
                .offset { IntOffset(left.value.roundToInt(), box.top.roundToInt()) }
                .size(w, with(d) { box.height.toDp() })
                .hzDepth(HzTheme.shadows.key, CircleShape, HzTheme.gradients.key),
        )
    } else {
        val fg = HzTheme.colors.fg
        Box(
            Modifier
                .offset { IntOffset(left.value.roundToInt(), (box.bottom - 2.dp.toPx()).roundToInt()) }
                .size(w, 2.dp)
                .background(fg, CircleShape),
        )
    }
}

@Composable
private fun HzTabTrigger(
    item: HzTabItem,
    active: Boolean,
    tabStop: Boolean,
    variant: HzTabsVariant,
    m: HzTabsMetrics,
    roving: HzRoving,
    select: (String) -> Unit,
    onClose: (String) -> Unit,
    onBox: (Rect) -> Unit,
) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val hovered by source.collectIsHoveredAsState()
    val focused by source.collectIsFocusedAsState()
    val enabled = !item.disabled
    val shape = if (variant == HzTabsVariant.Pill) CircleShape else RoundedCornerShape(HzTheme.radius.chip)
    val fg by animateColorAsState(
        if (active || (hovered && enabled)) c.fg else c.fgMuted,
        tween(if (HzTheme.reducedMotion) 0 else HzDesktopTokens.Motion.d1Ms, easing = HzDesktopTokens.Motion.out),
        label = "tab",
    )
    Row(Modifier.hzOpacity(if (enabled) 1f else 0.45f), verticalAlignment = Alignment.CenterVertically) {
        Row(
            Modifier
                .testTag(HzTags.Key)
                .height(m.height)
                .hzFocusRing(focused && enabled, shape, c.focusRing)
                .onGloballyPositioned { onBox(Rect(it.positionInRoot(), it.size.toSize())) }
                .focusRequester(roving.requester(item.value))
                .focusProperties { canFocus = enabled && tabStop }
                .onFocusChanged {
                    if (it.isFocused) {
                        roving.focusId = item.value
                        select(item.value)
                    }
                }
                .hzCursor(if (enabled) HzCursor.Default else HzCursor.NotAllowed)
                .clickable(source, indication = null, enabled = enabled, role = Role.Tab) {
                    roving.focusId = item.value
                    select(item.value)
                }
                .semantics { selected = active }
                .padding(start = m.pad, end = if (item.closable) 6.dp else m.pad),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            CompositionLocalProvider(LocalHzContentColor provides fg, LocalHzIconSize provides 14.dp) {
                if (item.icon != null) HzIcon(item.icon, Modifier.testTag(HzTags.Item))
                HzText(item.label, Modifier.testTag(HzTags.Item), step = m.text, color = fg, weight = HzType.medium, maxLines = 1)
                if (item.count != null) HzCounter(item.count, Modifier.testTag(HzTags.Item))
            }
        }
        if (item.closable) HzTabClose(item, onClose)
    }
}

/** The close button of a closable tab: `-ml-1 mr-1 size-4 rounded-full`, `fg-subtle`, hover `hover-2` / `fg`. */
@Composable
private fun HzTabClose(item: HzTabItem, onClose: (String) -> Unit) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val hovered by source.collectIsHoveredAsState()
    Box(
        Modifier
            .offset(x = (-4).dp) // web: -ml-1 mr-1 (shifted left, the next item keeps its place)
            .size(16.dp)
            .background(if (hovered) c.hover2 else androidx.compose.ui.graphics.Color.Transparent, CircleShape)
            .focusProperties { canFocus = false }
            .clickable(source, indication = null, enabled = !item.disabled) { onClose(item.value) }
            .semantics { contentDescription = "Close ${item.label}" },
        contentAlignment = Alignment.Center,
    ) {
        HzIcon(HzIcons.Close, size = 12.dp, color = if (hovered) c.fg else c.fgSubtle)
    }
}

/**
 * Content for one tab (web `TabPanel`): `text-hz-md fg-muted` (text in it should use [HzType.md]), control radius,
 * focusable with the focus ring. Inside [HzTabs] it shows only while its tab is selected, fading in (dur-2); the
 * others stay mounted and empty, as Radix keeps them. Outside tabs it is a plain panel.
 */
@Composable
fun HzTabPanel(value: String, modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val current = LocalHzTabsValue.current
    if (current != null && current != value) {
        Box(modifier)
        return
    }
    val c = HzTheme.colors
    val source = remember(value) { MutableInteractionSource() }
    val focused by source.collectIsFocusedAsState()
    val still = HzTheme.reducedMotion || current == null
    val fade = remember(value) { Animatable(if (still) 1f else 0f) }
    LaunchedEffect(value) { fade.animateTo(1f, tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)) }
    Box(
        modifier
            .alpha(fade.value)
            .hzFocusRing(focused, RoundedCornerShape(HzTheme.radius.control), c.focusRing)
            .focusable(interactionSource = source),
    ) {
        CompositionLocalProvider(LocalHzContentColor provides c.fgMuted) { content() }
    }
}

/** [HzTabPanel] holding one line of panel text (`text-hz-md fg-muted`). */
@Composable
fun HzTabPanel(value: String, text: String, modifier: Modifier = Modifier) =
    HzTabPanel(value, modifier) { HzText(text, step = HzType.md, color = LocalHzContentColor.current) }
