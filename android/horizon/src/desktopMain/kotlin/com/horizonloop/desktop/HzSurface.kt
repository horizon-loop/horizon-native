package com.horizonloop.desktop

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopColors
import com.horizonloop.desktop.tokens.HzDesktopShadows
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzShadowLayer

/** A depth level's fill (web levels: 0 flat and 1 card on surface, 2 raised, 3 popover overlay, 4 dialog). */
fun HzDesktopColors.level(level: Int): Color = when (level) {
    0, 1 -> surface
    2 -> raised
    3 -> overlay
    else -> dialog
}

/** A depth level's shadow (`shadow-hz-1` … `shadow-hz-4`; level 0 has none). */
fun HzDesktopShadows.level(level: Int): List<HzShadowLayer> = when (level) {
    0 -> emptyList()
    1 -> elevation1
    2 -> elevation2
    3 -> elevation3
    else -> elevation4
}

/**
 * A surface at a depth level 0–4 (web foundations "Levels 0 to 4": `bg-hz-surface` … `bg-hz-dialog` with
 * `shadow-hz-1` … `shadow-hz-4`) on [shape] (card radius by default).
 */
@Composable
fun HzSurface(
    level: Int,
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(HzTheme.radius.card),
    content: @Composable BoxScope.() -> Unit = {},
) {
    Box(modifier.hzDepth(HzTheme.shadows.level(level), shape, HzTheme.colors.level(level)), content = content)
}

/** Web `Card` padding: none 0, sm 12, md 16, lg 24. */
enum class HzCardPadding(val value: Dp) { None(0.dp), Sm(12.dp), Md(16.dp), Lg(24.dp) }

/**
 * A surface that groups related content (web `Card`): level [elevation] (0 is a hairline ring only), card radius, a
 * column of title row, body and footer, 12 apart. The title row holds the title (md semibold) and description (sm,
 * muted), both truncated, with [actions] at its end.
 *
 * [onClick] makes it interactive: focusable, pointer cursor, hover lifts one level and 1px, press settles at 90%
 * opacity; [enabled] false dims it and drops it from the Tab order. [state] renders hover, pressed or focused
 * statically.
 */
@Composable
fun HzCard(
    modifier: Modifier = Modifier,
    elevation: Int = 1,
    padding: HzCardPadding = HzCardPadding.Md,
    title: String? = null,
    description: String? = null,
    actions: (@Composable () -> Unit)? = null,
    footer: (@Composable () -> Unit)? = null,
    onClick: (() -> Unit)? = null,
    enabled: Boolean = true,
    state: HzControlState? = null,
    header: (@Composable () -> Unit)? = null,
    interactionSource: MutableInteractionSource? = null,
    content: @Composable ColumnScope.() -> Unit = {},
) {
    val c = HzTheme.colors
    val interactive = onClick != null
    val source = interactionSource ?: remember { MutableInteractionSource() }
    val look = hzLook(source, if (interactive) state else null, interactive && enabled)
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val lifted = interactive && enabled && look.hovered && !look.pressed
    val level = if (lifted) (elevation + 1).coerceAtMost(4) else elevation
    val shadow = if (level == 0) listOf(HzShadowLayer(0.dp, 0.dp, 0.dp, 1.dp, c.line, false)) else HzTheme.shadows.level(level)
    val alpha = when {
        interactive && !enabled -> 0.45f
        interactive && look.pressed -> 0.9f
        else -> 1f
    }
    Column(
        modifier
            .hzOpacity(alpha, 96.dp)
            .hzTranslate(if (lifted) (-1).dp else 0.dp)
            .hzFocusRing(interactive && look.focused, shape, c.focusRing)
            .hzDepth(shadow, shape, c.level(elevation))
            .then(
                if (interactive) {
                    Modifier
                        .hzCursor(if (enabled) HzCursor.Pointer else HzCursor.NotAllowed)
                        .clickable(source, indication = null, enabled = enabled, role = Role.Button) { onClick?.invoke() }
                } else {
                    Modifier
                },
            )
            .padding(padding.value),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        CompositionLocalProvider(LocalHzContentColor provides c.fg) {
            header?.invoke()
            if (title != null || description != null || actions != null) {
                Row(
                    Modifier.fillMaxWidth().testTag(HzTags.Item),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.Top,
                ) {
                    Column(Modifier.weight(1f)) {
                        if (title != null) HzText(title, step = HzType.md, weight = HzType.semibold, maxLines = 1)
                        if (description != null) HzText(description, step = HzType.sm, color = c.fgMuted, maxLines = 1)
                    }
                    if (actions != null) {
                        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) { actions() }
                    }
                }
            }
            content()
            if (footer != null) CardFooter(padding, footer)
        }
    }
}

/**
 * The footer band: a top hairline across the whole card (web `hz-hairline-t` with `-mx-<pad> px-<pad>`), sm muted
 * text. It spans the card's padding, so the band reaches both edges while its text stays on the content edge.
 */
@Composable
private fun CardFooter(padding: HzCardPadding, footer: @Composable () -> Unit) {
    val c = HzTheme.colors
    val bleed = if (padding == HzCardPadding.None) 0.dp else padding.value
    val inset = if (padding == HzCardPadding.None) 16.dp else padding.value
    val top = if (padding == HzCardPadding.Lg) 16.dp else 12.dp
    Box(
        Modifier
            .padding(top = 4.dp) // web: mt-1 on top of the 12 gap
            .layout { measurable, constraints ->
                val extra = (bleed * 2).roundToPx()
                val p = measurable.measure(constraints.copy(maxWidth = constraints.maxWidth + extra, minWidth = constraints.minWidth + extra))
                layout(p.width - extra, p.height) { p.place(-bleed.roundToPx(), 0) }
            }
            .fillMaxWidth()
            .drawBehind { drawLine(c.line, Offset(0f, 0.5f), Offset(size.width, 0.5f), 1.dp.toPx()) }
            .padding(start = inset, end = inset, top = top, bottom = if (padding == HzCardPadding.None) 16.dp else 0.dp),
    ) {
        CompositionLocalProvider(LocalHzContentColor provides c.fgMuted) {
            footer()
        }
    }
}
