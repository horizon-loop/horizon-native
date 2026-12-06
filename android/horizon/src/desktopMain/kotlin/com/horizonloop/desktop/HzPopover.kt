package com.horizonloop.desktop

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/**
 * Web `hz-overlay-motion` entry (`hz-pop-in`): fades in from 96% scale, 2 up, over d2. At rest with reduced motion.
 */
@Composable
internal fun Modifier.hzOverlayPopIn(): Modifier {
    if (HzTheme.reducedMotion) return this
    val p = remember { Animatable(0f) }
    LaunchedEffect(Unit) { p.animateTo(1f, tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)) }
    return graphicsLayer {
        val t = p.value
        alpha = t
        scaleX = 0.96f + 0.04f * t
        scaleY = scaleX
        translationY = -2.dp.toPx() * (1f - t)
    }
}

/** Radix popover arrow: 14 wide, 7 deep. */
private val ARROW_W = 14.dp
private val ARROW_H = 7.dp

/**
 * Anchored panel opened from a trigger (web `Popover`): the overlay surface, card radius, `shadow-hz-3`, 12 padding,
 * `text-md`, [width] wide (280 by default), on [side] of the trigger aligned [align], 6 away; with [arrow] 8 plus the
 * 7 deep arrow (Radix adds the arrow height), which points at the trigger's centre in the overlay colour. It flips
 * and shifts to stay in the window.
 *
 * [trigger] gets the toggle to call from its click. Escape and a click outside close it ([onOpenChange] false). A
 * popover the user opens moves focus into its content; one open from its first composition (docs, mocks) leaves
 * focus where it is.
 */
@Composable
fun HzPopover(
    open: Boolean,
    onOpenChange: (Boolean) -> Unit,
    trigger: @Composable (toggle: () -> Unit) -> Unit,
    modifier: Modifier = Modifier,
    side: HzSide = HzSide.Bottom,
    align: HzAlign = HzAlign.Start,
    arrow: Boolean = false,
    width: Dp = 280.dp,
    contentDescription: String = "Options",
    padding: Dp = 12.dp,
    content: @Composable ColumnScope.() -> Unit,
) {
    val c = HzTheme.colors
    var anchor by remember { mutableStateOf(Rect.Zero) }
    val startedOpen = remember { open }
    Box(Modifier.onGloballyPositioned { anchor = it.boundsInWindow() }) {
        trigger { onOpenChange(!open) }
        if (open) {
            HzAnchoredPopup(
                onDismiss = { onOpenChange(false) },
                side = side,
                align = align,
                sideOffset = if (arrow) 8.dp + ARROW_H else 6.dp,
                collisionPadding = 8.dp,
            ) {
                val focus = remember { FocusRequester() }
                var panel by remember { mutableStateOf(Rect.Zero) }
                LaunchedEffect(Unit) {
                    if (startedOpen) return@LaunchedEffect
                    withFrameNanos { } // focus targets attach with the first frame's layout
                    focus.requestFocus()
                }
                val shape = RoundedCornerShape(HzTheme.radius.card)
                Column(
                    modifier
                        .testTag(HzTags.Tray)
                        .width(width)
                        .onGloballyPositioned { panel = it.boundsInWindow() }
                        .hzOverlayPopIn()
                        .then(if (arrow) Modifier.hzPopoverArrow(anchor, panel, c.overlay, HzTheme.radius.card) else Modifier)
                        .hzDepth(HzTheme.shadows.elevation3, shape, c.overlay)
                        .semantics {
                            paneTitle = contentDescription
                            this.contentDescription = contentDescription
                        }
                        .focusRequester(focus)
                        .focusGroup()
                        .padding(padding),
                ) {
                    CompositionLocalProvider(LocalHzContentColor provides c.fg) { content() }
                }
            }
        }
    }
}

/**
 * The Radix arrow: a 14 x 7 triangle outside the panel edge that faces the [anchor], centred on the anchor's centre
 * (kept clear of the card corners), drawn over the panel's ring shadow.
 */
private fun Modifier.hzPopoverArrow(anchor: Rect, panel: Rect, color: androidx.compose.ui.graphics.Color, radius: androidx.compose.ui.unit.Dp): Modifier =
    drawWithContent {
        drawContent()
        if (panel == Rect.Zero || anchor == Rect.Zero) return@drawWithContent
        val w = ARROW_W.toPx()
        val h = ARROW_H.toPx()
        val r = radius.toPx()
        // Window → local: the panel's window origin is this box's (0, 0).
        val a = anchor.translate(-panel.left, -panel.top)
        val edge = when {
            a.right <= 0.5f -> HzSide.Left
            a.left >= size.width - 0.5f -> HzSide.Right
            a.bottom <= 0.5f -> HzSide.Top
            else -> HzSide.Bottom
        }
        val vertical = edge == HzSide.Top || edge == HzSide.Bottom
        val len = if (vertical) size.width else size.height
        val centre = (if (vertical) a.center.x else a.center.y).coerceIn(r + w / 2f, (len - r - w / 2f).coerceAtLeast(r + w / 2f))
        val path = Path().apply {
            when (edge) {
                HzSide.Left -> { moveTo(0f, centre - w / 2f); lineTo(-h, centre); lineTo(0f, centre + w / 2f) }
                HzSide.Right -> { moveTo(size.width, centre - w / 2f); lineTo(size.width + h, centre); lineTo(size.width, centre + w / 2f) }
                HzSide.Top -> { moveTo(centre - w / 2f, 0f); lineTo(centre, -h); lineTo(centre + w / 2f, 0f) }
                HzSide.Bottom -> { moveTo(centre - w / 2f, size.height); lineTo(centre, size.height + h); lineTo(centre + w / 2f, size.height) }
            }
            close()
        }
        drawPath(path, color)
    }
