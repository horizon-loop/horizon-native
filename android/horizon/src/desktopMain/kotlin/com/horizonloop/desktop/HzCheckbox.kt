package com.horizonloop.desktop

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.AnimationSpec
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.PressInteraction
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.triStateToggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Paint
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzShadowLayer
import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * A checkbox (web `inputs/Checkbox.tsx`): a 16px chip-radius box beside a label (md, `fg`) with an optional
 * description (sm, `fg-subtle`, 2 under the label), 8 apart, the box 1 below the row's top (`mt-px`).
 *
 * Off, the box is the well with a `line-strong` hairline; checked or [indeterminate] it is the ink fill with an
 * `on-ink` check (or minus) that draws in over 180ms. Hover (box or label, like the web `<label htmlFor>`) darkens
 * the off well 12% toward `fg` and brightens the ink fill 10%; press scales the box to 90%. Keyboard focus shows the
 * focus ring around the box; [state] renders hover, pressed or focused statically.
 *
 * Clicking the box or the label, or Space while focused, calls [onCheckedChange] with the next value (indeterminate
 * → checked, as Radix); Enter does nothing, as on the web. Disabled fades the row to 45% with the not-allowed cursor.
 */
@Composable
fun HzCheckbox(
    checked: Boolean,
    onCheckedChange: ((Boolean) -> Unit)?,
    modifier: Modifier = Modifier,
    label: String? = null,
    description: String? = null,
    indeterminate: Boolean = false,
    enabled: Boolean = true,
    state: HzControlState? = null,
) {
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source, state, enabled)
    val c = HzTheme.colors
    val on = checked || indeterminate
    val snap = HzTheme.reducedMotion || state != null
    val toggle = rememberUpdatedState { onCheckedChange?.invoke(if (indeterminate) true else !checked) }
    val interactive = enabled && onCheckedChange != null

    val shape = RoundedCornerShape(HzTheme.radius.chip)
    val offFill by animateColorAsState(
        if (look.hovered && !on) hzChoiceHoverWell() else c.well, hzChoiceSpec(snap), label = "hz-checkbox-fill",
    )
    val scale by animateFloatAsState(if (look.pressed) HzChoice.PRESSED else 1f, hzChoiceSpec(snap), label = "hz-checkbox-scale")
    val brightness by animateFloatAsState(if (look.hovered && on) HzChoice.BRIGHTER else 1f, hzChoiceSpec(snap), label = "hz-checkbox-lift")
    val check by animateFloatAsState(if (checked && !indeterminate) 1f else 0f, hzDrawSpec(snap), label = "hz-checkbox-check")
    val minus by animateFloatAsState(if (indeterminate) 1f else 0f, hzDrawSpec(snap), label = "hz-checkbox-minus")

    Row(
        modifier
            .hzOpacity(if (enabled) 1f else HzChoice.DISABLED)
            .then(if (enabled) Modifier else Modifier.hzCursor(HzCursor.NotAllowed)),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        val box = Modifier
            .padding(top = 1.dp) // web: mt-px
            .size(HzChoice.BOX)
            .hzScale(scale)
            .hzBrightness(brightness)
            .hzFocusRing(look.focused, shape, c.focusRing)
            .then(
                if (on) {
                    Modifier.hzDepth(HzTheme.shadows.fill, shape, HzTheme.gradients.ink)
                } else {
                    Modifier.hzDepth(hzChoiceOffShadow(), shape, offFill)
                },
            )
            .hzCheckGlyph(check, minus, c.onInk)
            .onPreviewKeyEvent { it.key == Key.Enter || it.key == Key.NumPadEnter } // Radix: Enter never toggles
            .triStateToggleable(
                state = when {
                    indeterminate -> ToggleableState.Indeterminate
                    checked -> ToggleableState.On
                    else -> ToggleableState.Off
                },
                interactionSource = source,
                indication = null,
                enabled = interactive,
                role = Role.Checkbox,
                onClick = { toggle.value() },
            )
            .semantics { if (label != null) contentDescription = label }
            .testTag(HzTags.Key)
        Box(box)
        if (label != null || description != null) {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                if (label != null) {
                    HzText(
                        label,
                        Modifier
                            .then(if (enabled) Modifier.hzCursor(HzCursor.Pointer) else Modifier)
                            .hzChoiceLabel(source, interactive) { toggle.value() }
                            .testTag(HzTags.Item),
                        HzType.md, c.fg,
                    )
                }
                if (description != null) {
                    HzText(description, Modifier.testTag(HzTags.Item), HzType.sm, c.fgSubtle)
                }
            }
        }
    }
}

/** Shared looks of the checkbox, radio and switch family (web `inputs/choice.ts`). */
internal object HzChoice {
    /** Web `size-4`: the checkbox box. */
    val BOX: Dp = 16.dp

    /** Web `active:scale-90`. */
    const val PRESSED = 0.9f

    /** Web `hover:brightness-110` on a checked control. */
    const val BRIGHTER = 1.1f

    /** Web `DISABLED` (`opacity-45`). */
    const val DISABLED = 0.45f
}

/** Web `CHOICE_LIVE_OFF` hover: `color-mix(in oklch, well 88%, fg)`. */
@Composable
internal fun hzChoiceHoverWell(): Color = hzMixOklch(HzTheme.colors.well, HzTheme.colors.fg, 0.12f)

/** Web `CHOICE_OFF` depth: `ring-1 ring-hz-line-strong` over the well's inset shadow (ring first, as Tailwind orders it). */
@Composable
internal fun hzChoiceOffShadow(): List<HzShadowLayer> =
    listOf(HzShadowLayer(0.dp, 0.dp, 0.dp, 1.dp, HzTheme.colors.lineStrong, inset = false)) + HzTheme.shadows.well

/** Web `hz-transition`: 120ms ease-out (snapped under reduced motion or a static state). */
internal fun <T> hzChoiceSpec(snap: Boolean): AnimationSpec<T> =
    if (snap) tween(0) else tween(HzDesktopTokens.Motion.d1Ms, easing = HzDesktopTokens.Motion.out)

/** The check's `stroke-dashoffset` transition: 180ms, Tailwind's default ease. */
private fun hzDrawSpec(snap: Boolean): AnimationSpec<Float> =
    if (snap) tween(0) else tween(HzDesktopTokens.Motion.d2Ms, easing = CubicBezierEasing(0.4f, 0f, 0.2f, 1f))

/**
 * A choice label (web `<label htmlFor>`): hovering and pressing it hover and press the control (same [source]),
 * clicking it calls [onClick]. Not a tab stop.
 */
internal fun Modifier.hzChoiceLabel(source: MutableInteractionSource, enabled: Boolean, onClick: () -> Unit): Modifier =
    if (!enabled) this else hoverable(source).pointerInput(source) {
        detectTapGestures(
            onPress = { at ->
                val press = PressInteraction.Press(at)
                source.emit(press)
                source.emit(if (tryAwaitRelease()) PressInteraction.Release(press) else PressInteraction.Cancel(press))
            },
            onTap = { onClick() },
        )
    }

/**
 * The web check glyph (`size-3` svg, viewBox 16, stroke 2, round): the check `M3.5 8.5 6.5 11.5 12.5 4.5` and the
 * minus `M4 8h8`, each drawn to its share ([check], [minus], 0..1) of its length like the web dash offset.
 */
private fun Modifier.hzCheckGlyph(check: Float, minus: Float, color: Color): Modifier = drawWithCache {
    // The 12px glyph box centred in the box: viewBox units are 12/16 px.
    val unit = 12.dp.toPx() / 16f
    val origin = (size.width - 12.dp.toPx()) / 2f
    fun p(x: Float, y: Float) = Offset(origin + x * unit, origin + y * unit)
    val checkPath = Path().apply {
        p(3.5f, 8.5f).let { moveTo(it.x, it.y) }
        p(6.5f, 11.5f).let { lineTo(it.x, it.y) }
        p(12.5f, 4.5f).let { lineTo(it.x, it.y) }
    }
    val minusPath = Path().apply {
        p(4f, 8f).let { moveTo(it.x, it.y) }
        p(12f, 8f).let { lineTo(it.x, it.y) }
    }
    val stroke = Stroke(2f * unit, cap = StrokeCap.Round, join = StrokeJoin.Round)
    fun partial(path: Path, share: Float): Path? {
        if (share <= 0f) return null
        if (share >= 1f) return path
        val m = PathMeasure().apply { setPath(path, false) }
        return Path().also { m.getSegment(0f, m.length * share, it, true) }
    }
    val c = partial(checkPath, check)
    val m = partial(minusPath, minus)
    onDrawWithContent {
        drawContent()
        c?.let { drawPath(it, color, style = stroke) }
        m?.let { drawPath(it, color, style = stroke) }
    }
}

/**
 * CSS `filter: brightness(f)` on the element as one layer (shadows and content included): every sRGB channel
 * multiplied by [factor], in a layer [outset] larger than the box.
 */
internal fun Modifier.hzBrightness(factor: Float, outset: Dp = 8.dp): Modifier =
    if (factor == 1f) this else drawWithContent {
        val o = outset.toPx()
        val matrix = ColorMatrix(
            floatArrayOf(
                factor, 0f, 0f, 0f, 0f,
                0f, factor, 0f, 0f, 0f,
                0f, 0f, factor, 0f, 0f,
                0f, 0f, 0f, 1f, 0f,
            ),
        )
        val paint = Paint().apply { colorFilter = ColorFilter.colorMatrix(matrix) }
        drawIntoCanvas { it.saveLayer(Rect(-o, -o, size.width + o, size.height + o), paint) }
        drawContent()
        drawIntoCanvas { it.restore() }
    }

/** CSS `color-mix(in oklch, a, b t)`: [a] and [b] mixed in OKLCH, [t] of [b], hue along the shorter arc. */
internal fun hzMixOklch(a: Color, b: Color, t: Float): Color {
    val x = a.convert(ColorSpaces.Oklab)
    val y = b.convert(ColorSpaces.Oklab)
    fun chroma(c: Color) = sqrt(c.green * c.green + c.blue * c.blue)
    fun hue(c: Color) = atan2(c.blue, c.green)
    val (cx, cy) = chroma(x) to chroma(y)
    // An achromatic side has no hue (CSS "powerless"): it takes the other's.
    var hx = hue(x)
    var hy = hue(y)
    if (cx < 1e-4f) hx = hy
    if (cy < 1e-4f) hy = hx
    var dh = hy - hx
    if (dh > PI) dh -= (2 * PI).toFloat()
    if (dh < -PI) dh += (2 * PI).toFloat()
    val l = x.red + (y.red - x.red) * t
    val ch = cx + (cy - cx) * t
    val h = hx + dh * t
    val alpha = a.alpha + (b.alpha - a.alpha) * t
    return Color(l.coerceIn(0f, 1f), ch * cos(h), ch * sin(h), alpha, ColorSpaces.Oklab).convert(ColorSpaces.Srgb)
}
