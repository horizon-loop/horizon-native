package com.horizonloop.desktop

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzShadowLayer
import com.horizonloop.desktop.tokens.HzTextStep

/** Web `ButtonVariant`. `Secondary` is the keycap (the default); `Ai` is reserved for actions that invoke an AI. */
enum class HzButtonVariant { Primary, Accent, Secondary, Soft, Ghost, Danger, Ai }

/** Per-size metrics (web `SIZE`): height from the density, horizontal padding, text step, icon size. */
internal class HzButtonMetrics(val height: Dp, val pad: Dp, val text: HzTextStep, val icon: Dp)

@Composable
internal fun hzButtonMetrics(size: HzSize): HzButtonMetrics {
    val h = HzTheme.sizes.control(size)
    return when (size) {
        HzSize.Sm -> HzButtonMetrics(h, 12.dp, HzType.sm, 14.dp)
        HzSize.Md -> HzButtonMetrics(h, 14.dp, HzType.base, 16.dp)
        HzSize.Lg -> HzButtonMetrics(h, 18.dp, HzType.md, 16.dp) // web: px-[18px]
    }
}

/** Every [HzButtonVariant] in one state: depth, fill, tint, text colour and the CSS opacity / transform it carries. */
internal class HzButtonPaint(
    val shadow: List<HzShadowLayer>,
    val fill: Brush?,
    val overlay: Color?,
    val fg: Color,
    val alpha: Float = 1f,
    val scale: Float = 1f,
    val sink: Dp = 0.dp,
    /** Selected AI icon buttons: `ring-2 ring-hz-ai-2 ring-offset-1 ring-offset-hz-surface`. */
    val ring: Color? = null,
)

/** The web AI gradient (`bg-hz-ai`): 110°, ai-1, ai-2 at 55%, ai-3. */
@Composable
fun hzAiGradient() = with(HzTheme.colors) { hzLinearGradient(110f, 0f to ai1, 0.55f to ai2, 1f to ai3) }

@Composable
internal fun hzButtonPaint(variant: HzButtonVariant, look: HzLook, selected: Boolean): HzButtonPaint {
    val c = HzTheme.colors
    val d = HzTheme.shadows
    val g = HzTheme.gradients
    val hover = look.hovered
    val pressed = look.pressed
    val press = if (pressed) 0.97f else 1f
    val black = Color.Black
    if (selected && variant in setOf(HzButtonVariant.Secondary, HzButtonVariant.Ghost, HzButtonVariant.Soft)) {
        // Keycaps sink (hz-key [aria-pressed]); ghosts and soft take the sunken ghost look (SELECTED_GHOST).
        val sink = if (variant == HzButtonVariant.Secondary) 1.dp else 0.dp
        return HzButtonPaint(d.keyDown, SolidColor(c.keyDown), null, c.fg, sink = sink)
    }
    return when (variant) {
        HzButtonVariant.Secondary -> if (pressed) {
            HzButtonPaint(d.keyDown, SolidColor(c.keyDown), null, c.fg, sink = 1.dp)
        } else {
            HzButtonPaint(d.key, g.key.brush(), if (hover) c.hover else null, c.fg)
        }
        HzButtonVariant.Primary -> HzButtonPaint(
            d.fill, g.ink.brush(), null, c.onInk,
            alpha = if (pressed) 0.8f else if (hover) 0.9f else 1f, scale = press,
        )
        HzButtonVariant.Accent, HzButtonVariant.Danger -> HzButtonPaint(
            d.fill,
            if (variant == HzButtonVariant.Accent) g.accent.brush() else SolidColor(c.dangerSolid),
            // brightness(0.95 / 0.9) is a 5 / 10% black wash.
            if (pressed) black.copy(alpha = 0.1f) else if (hover) black.copy(alpha = 0.05f) else null,
            c.fgOnAccent, scale = press,
        )
        HzButtonVariant.Ai -> HzButtonPaint(
            d.aiFill, hzAiGradient().brush(),
            // brightness(1.1) lifts like a 10% white wash; brightness(0.95) is a 5% black wash.
            if (pressed) black.copy(alpha = 0.05f) else if (hover) Color.White.copy(alpha = 0.1f) else null,
            c.fgOnAccent, scale = press, ring = if (selected) c.ai2 else null,
        )
        HzButtonVariant.Soft -> HzButtonPaint(emptyList(), SolidColor(if (hover || pressed) c.pressed else c.hover2), null, c.fg, scale = press)
        HzButtonVariant.Ghost -> HzButtonPaint(
            emptyList(),
            SolidColor(if (pressed) c.pressed else if (hover) c.hover else Color.Transparent),
            null,
            if (hover || pressed) c.fg else c.fgMuted,
            scale = press,
        )
    }
}

/**
 * The primary action control (web `Button`): a pill of the size's control height with an optional leading and
 * trailing slot (icons in them take the size's icon size: 14 small, 16 otherwise).
 *
 * Hover, press and keyboard focus are live; [state] renders one of them statically. [loading] swaps the leading slot
 * for a spinner and ignores clicks but stays focusable. Disabled fades the whole control to 45% (one layer, shadows
 * included) and shows the not-allowed cursor. Enter and Space click while focused.
 *
 * [selected] is the toggled-on look ([HzIconButton], [HzToggleButton]); [shape] overrides the pill (attached groups).
 */
@Composable
fun HzButton(
    text: String?,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    variant: HzButtonVariant = HzButtonVariant.Secondary,
    size: HzSize = HzSize.Md,
    enabled: Boolean = true,
    loading: Boolean = false,
    state: HzControlState? = null,
    selected: Boolean = false,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
    shape: Shape? = null,
    square: Boolean = false,
    padding: PaddingValues? = null,
    contentDescription: String? = null,
    interactionSource: MutableInteractionSource? = null,
) {
    val source = interactionSource ?: remember { MutableInteractionSource() }
    val m = hzButtonMetrics(size)
    val look = hzLook(source, state, enabled && !loading)
    val paint = hzButtonPaint(variant, look, selected)
    val c = HzTheme.colors
    val radius = if (square) HzTheme.radius.control else m.height / 2
    val outline = shape ?: if (square) RoundedCornerShape(radius) else CircleShape
    val motion = HzTheme.reducedMotion || state != null
    val alpha by animated(paint.alpha, motion)
    val scale by animated(paint.scale, motion)
    val overlay by animatedColor(paint.overlay ?: Color.Transparent, motion)
    val fg by animatedColor(paint.fg, motion)
    val cursor = when {
        !enabled -> HzCursor.NotAllowed
        loading -> HzCursor.Progress
        else -> HzCursor.Default
    }
    Row(
        modifier
            .hzOpacity(if (enabled) alpha else 0.45f * alpha)
            .hzTranslate(paint.sink)
            .hzScale(scale)
            .then(if (paint.ring != null) Modifier.hzFocusRing(true, outline, paint.ring, offset = 1.dp).hzFocusRing(true, outline, c.surface, width = 1.dp, offset = 0.dp) else Modifier)
            .hzFocusRing(look.focused, outline, c.focusRing)
            .hzDepth(paint.shadow, outline, paint.fill, overlay)
            .height(m.height)
            .then(if (square) Modifier.width(m.height) else Modifier)
            .hzCursor(cursor)
            .clickable(
                interactionSource = source,
                indication = null,
                enabled = enabled,
                role = Role.Button,
                onClick = { if (!loading) onClick() },
            )
            .semantics {
                if (contentDescription != null) this.contentDescription = contentDescription
                if (selected) this.selected = true
            }
            .then(
                when {
                    padding != null -> Modifier.padding(padding)
                    square -> Modifier
                    else -> Modifier.padding(horizontal = m.pad)
                },
            ),
        horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(LocalHzContentColor provides fg, LocalHzIconSize provides m.icon) {
            if (loading) {
                HzSpinner(Modifier.testTag(HzTags.Item))
            } else if (leading != null) {
                Box(Modifier.testTag(HzTags.Item)) { leading() }
            }
            if (text != null) {
                HzText(text, Modifier.testTag(HzTags.Item), m.text, fg, HzType.medium, maxLines = 1)
            }
            if (trailing != null) Box(Modifier.testTag(HzTags.Item)) { trailing() }
        }
    }
}

/**
 * Square icon-only button (web `IconButton`): ghost by default, `rounded-hz-control`, as wide as the control height,
 * no padding. [label] is its accessible name and, as on the web, its tooltip (below it, after the tooltip delay);
 * [tooltip] false skips it (when the button already is a [HzTooltip] trigger). [selected] is the toggled-on look: a
 * sunken ghost, a sunk keycap (secondary) or an AI ring.
 */
@Composable
fun HzIconButton(
    icon: HzIcon,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    variant: HzButtonVariant = HzButtonVariant.Ghost,
    size: HzSize = HzSize.Md,
    enabled: Boolean = true,
    loading: Boolean = false,
    selected: Boolean = false,
    state: HzControlState? = null,
    tooltip: Boolean = true,
    interactionSource: MutableInteractionSource? = null,
) {
    val button = @Composable { m: Modifier ->
        HzButton(
            text = null, onClick = onClick, modifier = m, variant = variant, size = size, enabled = enabled,
            loading = loading, state = state, selected = selected,
            leading = { HzIcon(icon) }, square = true, contentDescription = label, interactionSource = interactionSource,
        )
    }
    if (tooltip) HzTooltip(label, side = HzSide.Bottom) { button(modifier) } else button(modifier)
}

@Composable
private fun animated(target: Float, snap: Boolean) =
    animateFloatAsState(target, if (snap) tween(0) else tween(HzDesktopTokens.Motion.d1Ms, easing = HzDesktopTokens.Motion.out), label = "hz")

@Composable
private fun animatedColor(target: Color, snap: Boolean) =
    animateColorAsState(target, if (snap) tween(0) else tween(HzDesktopTokens.Motion.d1Ms, easing = HzDesktopTokens.Motion.out), label = "hz")
