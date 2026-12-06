package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** Test tags of the status bar. */
object HzStatusBarTags {
    const val Bar = "hz-statusbar"
    const val Item = "hz-statusbar-item"
    const val Progress = "hz-statusbar-progress"
}

/** A running task in the [HzStatusBar]: [value] (0..100) null is indeterminate. */
data class HzStatusProgress(val label: String, val value: Float? = null)

/**
 * Window status bar, flat on the canvas (web `shell/StatusBar.tsx`): 30 high, 12 side padding, items 2 apart; [left]
 * (a breadcrumb path), a spring, the [progress] (a 120px `xs` bar and its label, 8 apart, announced politely), then
 * [right] ([HzStatusBarItem]s).
 */
@Composable
fun HzStatusBar(
    modifier: Modifier = Modifier,
    progress: HzStatusProgress? = null,
    left: @Composable RowScope.() -> Unit = {},
    right: @Composable RowScope.() -> Unit = {},
) {
    val c = HzTheme.colors
    Row(
        modifier.testTag(HzStatusBarTags.Bar).fillMaxWidth().height(30.dp).padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        left()
        Spacer(Modifier.weight(1f))
        if (progress != null) {
            Row(
                Modifier.testTag(HzStatusBarTags.Progress).padding(start = 8.dp, end = 12.dp)
                    .semantics { liveRegion = LiveRegionMode.Polite },
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                HzProgressBar(progress.value, Modifier.width(120.dp), size = HzProgressSize.Xs, showValue = false, contentDescription = progress.label)
                HzText(progress.label, step = HzType.sm, color = c.fgMuted, maxLines = 1)
            }
        }
        right()
    }
}

/**
 * One cell of the status bar (web `StatusBarItem`): a 22 high pill, 8 side padding, [icon] (12px) and [text] 6 apart,
 * `sm` in `fg-muted` or the [tone]'s colour ([HzTone.Ai] keeps ink text and tints the icon); [mono] for figures. With
 * [onClick] it is a button (hover `hover` and `fg`); [tooltip] labels it (top) and makes static text focusable so the
 * tooltip has a keyboard path. [leading] replaces the icon (a status dot). [shimmer] draws the text with the AI shimmer
 * (an agent at work).
 */
@Composable
fun HzStatusBarItem(
    text: String,
    modifier: Modifier = Modifier,
    icon: HzIcon? = null,
    leading: (@Composable () -> Unit)? = null,
    onClick: (() -> Unit)? = null,
    tone: HzTone = HzTone.Neutral,
    tooltip: String? = null,
    mono: Boolean = false,
    shimmer: Boolean = false,
) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val rest = tone.fg(c)
    val fg = if (onClick != null && look.hovered) c.fg else rest
    val item = @Composable { m: Modifier ->
        Row(
            m.testTag(HzStatusBarTags.Item)
                .height(22.dp)
                .hzFocusRing(look.focused, CircleShape, c.focusRing)
                .background(if (onClick != null && look.hovered) c.hover else Color.Transparent, CircleShape)
                .then(
                    when {
                        onClick != null -> Modifier.clickable(source, indication = null, role = Role.Button, onClick = onClick)
                        tooltip != null -> Modifier.focusable(interactionSource = source)
                        else -> Modifier
                    },
                )
                .padding(horizontal = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (leading != null) {
                Box(Modifier.testTag(HzTags.Item)) { leading() }
            } else if (icon != null) {
                HzIcon(icon, Modifier.testTag(HzTags.Item), size = 12.dp, color = if (tone == HzTone.Ai) c.ai2 else fg)
            }
            if (shimmer) {
                HzAiShimmerText(text, Modifier.testTag(HzTags.Item), step = HzType.sm)
            } else {
                HzText(text, Modifier.testTag(HzTags.Item), step = HzType.sm, color = fg, mono = mono, maxLines = 1)
            }
        }
    }
    if (tooltip != null) HzTooltip(tooltip, side = HzSide.Top) { item(modifier) } else item(modifier)
}

/** One crumb of [HzBreadcrumbs] (web `BreadcrumbItem`); [onClick] makes it a link-styled button. */
data class HzBreadcrumb(val label: String, val icon: HzIcon? = null, val onClick: (() -> Unit)? = null)

/** Web `Breadcrumbs` `size`: `Sm` is the dense item text with every crumb, the current one included, muted. */
enum class HzBreadcrumbsSize { Sm, Md }

/**
 * The path to the current location (web `overlays/Breadcrumbs.tsx`): crumbs (24 high, 6 side padding, 14px icons,
 * at most 192 wide) between 14px `fg-subtle` chevrons, 2 apart. Clickable crumbs are `fg-muted` with a `hover-2`
 * hover; the last is the current page (`Md`: medium `fg`; `Sm`: muted). Above [maxItems] crumbs the middle folds into
 * a "…" menu, keeping the first crumb and the last `maxItems − 2`.
 */
@Composable
fun HzBreadcrumbs(
    items: List<HzBreadcrumb>,
    modifier: Modifier = Modifier,
    maxItems: Int = 4,
    size: HzBreadcrumbsSize = HzBreadcrumbsSize.Md,
) {
    val c = HzTheme.colors
    val tail = maxOf(1, maxItems - 2)
    val folded = items.size > maxItems && items.size > tail + 1
    Row(
        modifier.semantics { contentDescription = "Breadcrumb" },
        horizontalArrangement = Arrangement.spacedBy(2.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        @Composable
        fun Chevron() = HzIcon(HzIcons.ChevronRight, size = 14.dp, color = c.fgSubtle)
        val shown: List<Any> = if (folded) {
            listOf<Any>(items.first(), items.subList(1, items.size - tail)) + items.takeLast(tail)
        } else {
            items
        }
        shown.forEachIndexed { i, slot ->
            if (i > 0) Chevron()
            if (slot is HzBreadcrumb) {
                HzCrumb(slot, last = i == shown.lastIndex, size = size)
            } else {
                @Suppress("UNCHECKED_CAST")
                val hidden = slot as List<HzBreadcrumb>
                HzDropdownMenu(
                    hidden.mapIndexed { j, h -> HzMenuItem.Item("h$j", h.label, h.icon, onSelect = { h.onClick?.invoke() }) },
                    trigger = { toggle -> HzIconButton(HzIcons.MoreHorizontal, "More path segments", toggle, size = HzSize.Sm, tooltip = false) },
                )
            }
        }
    }
}

@Composable
private fun HzCrumb(item: HzBreadcrumb, last: Boolean, size: HzBreadcrumbsSize) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val link = !last && item.onClick != null
    val fg = when {
        last && size == HzBreadcrumbsSize.Md -> c.fg
        link && look.hovered -> c.fg
        else -> c.fgMuted
    }
    val shape = RoundedCornerShape(HzTheme.radius.chip)
    Row(
        Modifier
            .height(24.dp)
            .widthIn(max = 192.dp)
            .hzFocusRing(look.focused, shape, c.focusRing)
            .background(if (link && look.hovered) c.hover2 else Color.Transparent, shape)
            .then(if (link) Modifier.clickable(source, indication = null, role = Role.Button) { item.onClick?.invoke() } else Modifier)
            .padding(horizontal = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(LocalHzContentColor provides fg) {
            if (item.icon != null) HzIcon(item.icon, size = 14.dp)
            HzText(
                item.label,
                step = if (size == HzBreadcrumbsSize.Sm) HzType.sm else HzType.base,
                color = fg,
                weight = if (last && size == HzBreadcrumbsSize.Md) HzType.medium else HzType.regular,
                maxLines = 1,
            )
        }
    }
}
