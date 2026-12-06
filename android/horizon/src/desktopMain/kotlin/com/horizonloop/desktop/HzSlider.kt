package com.horizonloop.desktop

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.IntOffset
import com.horizonloop.desktop.tokens.HzDesktopTokens
import java.math.BigDecimal
import java.math.RoundingMode
import java.util.Locale
import kotlin.math.abs
import kotlin.math.roundToInt

/** Range fill of a [HzSlider] (web `tone`): `accent`, or the AI gradient (`bg-hz-ai`). */
enum class HzSliderTone { Accent, Ai }

/** The web Slider's default readout: one decimal (`v.toFixed(1)`). */
fun hzSliderFormat(value: Float): String = String.format(Locale.ROOT, "%.1f", value)

/** Thumb edge (web `size-3.5`), root height (`h-4`), track height (`h-1`), mark edge (`size-1`). */
private val THUMB = 14.dp
private val ROOT = 16.dp
private val TRACK = 4.dp
private val MARK = 4.dp

/** Web `hover:scale-110 active:scale-110`. */
private const val GROW = 1.1f

/**
 * A slider (web `inputs/Slider.tsx`, Radix Slider): a 4px well track with the range in `accent` (or the AI gradient,
 * [tone]) and keycap thumbs (14, `bg-hz-thumb`, `shadow-hz-thumb`), one per entry of [value] (two make a range), in a
 * 16 high root that fills the row; the readout ([format] of each value joined by " – ", sm mono `fg-muted`, right
 * aligned, at least 32 wide or [valueWidth]) sits 12 to its right unless [showValue] is false. [marks] put 4px
 * `line-strong` dots on the track.
 *
 * Thumb centres travel from 7 to width − 7 (Radix keeps thumbs in bounds); the range spans the raw percentages.
 * Hover and press grow a thumb 10% (160ms spring); while dragging or keyboard focused a value bubble (ink fill, xs
 * `on-ink`, `shadow-hz-2`, chip radius) floats 6 above the thumb. [state] renders hover, pressed (grown, bubble) or
 * focused (ring, bubble) statically.
 *
 * Pressing the track moves the nearest thumb there and drags it (values snap to [step] and stay in [min]..[max];
 * a thumb dragged past its neighbour swaps with it and keeps focus, as Radix). Keys on a focused thumb: arrows step
 * (Right/Up up), Shift+arrows and PageUp/PageDown step by ten, Home/End jump to [min]/[max]. [onValueChange] gets
 * every change, [onValueCommit] the end of a drag or a key step. Disabled fades the row to 45% with the not-allowed
 * cursor. [contentDescription] names the thumbs (range thumbs add "start" / "end").
 */
@Composable
fun HzSlider(
    value: List<Float>,
    onValueChange: ((List<Float>) -> Unit)?,
    modifier: Modifier = Modifier,
    min: Float = 0f,
    max: Float = 2f,
    step: Float = 0.1f,
    showValue: Boolean = true,
    valueWidth: Dp? = null,
    format: (Float) -> String = ::hzSliderFormat,
    marks: List<Float> = emptyList(),
    enabled: Boolean = true,
    tone: HzSliderTone = HzSliderTone.Accent,
    state: HzControlState? = null,
    contentDescription: String? = null,
    onValueCommit: ((List<Float>) -> Unit)? = null,
) {
    val c = HzTheme.colors
    val density = LocalDensity.current
    val latest by rememberUpdatedState(value)
    val change by rememberUpdatedState(onValueChange)
    val commit by rememberUpdatedState(onValueCommit)
    val interactive = enabled && onValueChange != null
    val requesters = remember(value.size) { List(value.size) { FocusRequester() } }
    var width by remember { mutableIntStateOf(0) }
    var dragging by remember { mutableStateOf(false) }
    var activeThumb by remember { mutableIntStateOf(-1) }
    var pressedThumb by remember { mutableIntStateOf(-1) }
    var focusVisible by remember { mutableIntStateOf(-1) }
    var pointerFocus by remember { mutableStateOf(false) }

    fun pct(v: Float) = if (max > min) ((v - min) / (max - min)).coerceIn(0f, 1f) else 0f
    fun thumbCentre(v: Float): Float {
        val t = with(density) { THUMB.toPx() }
        return t / 2f + pct(v) * (width - t)
    }

    /** Radix `updateValues`: snap, clamp, sort; returns where the changed value ended up. */
    fun update(index: Int, raw: Float): Int {
        val next = hzSnap(raw, min, max, step)
        val values = latest.toMutableList()
        if (index !in values.indices) return index
        values[index] = next
        val sorted = values.sorted()
        val at = if (values == sorted) index else sorted.indexOfFirst { it == next }.takeIf { it >= 0 } ?: index
        if (sorted != latest) change?.invoke(sorted)
        return at
    }

    val root = Modifier
        .height(ROOT)
        .onSizeChanged { width = it.width }
        .testTag(HzTags.Tray)
        .then(
            if (!interactive) Modifier else Modifier.pointerInput(min, max, step, value.size) {
                fun valueAt(x: Float) = if (size.width == 0) min else min + (x / size.width) * (max - min)
                awaitEachGesture {
                    val down = awaitFirstDown()
                    val v = valueAt(down.position.x)
                    val values = latest
                    val nearest = values.indices.minByOrNull { abs(values[it] - v) } ?: return@awaitEachGesture
                    val half = THUMB.toPx() / 2f
                    pressedThumb = values.indices.firstOrNull { abs(down.position.x - thumbCentre(values[it])) <= half } ?: -1
                    dragging = true
                    pointerFocus = true
                    var at = update(nearest, v)
                    activeThumb = at
                    requesters[at].requestFocus()
                    down.consume()
                    drag(down.id) { move ->
                        val moved = update(at, valueAt(move.position.x))
                        if (moved != at) {
                            at = moved
                            activeThumb = at
                            pointerFocus = true
                            requesters[at].requestFocus()
                        }
                        move.consume()
                    }
                    dragging = false
                    pressedThumb = -1
                    activeThumb = -1
                    commit?.invoke(latest)
                }
            },
        )

    Row(
        modifier
            .fillMaxWidth()
            .widthIn(min = 160.dp)
            .hzOpacity(if (enabled) 1f else HzChoice.DISABLED)
            .then(if (enabled) Modifier else Modifier.hzCursor(HzCursor.NotAllowed)),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.weight(1f).then(root), contentAlignment = Alignment.CenterStart) {
            val ai = hzAiGradient()
            val rangeBrush = if (tone == HzSliderTone.Ai) null else SolidColor(c.accent)
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(TRACK)
                    .hzDepth(HzTheme.shadows.well, CircleShape, c.well)
                    .drawWithContent {
                        drawContent()
                        val h = size.height
                        val r = CornerRadius(h / 2f)
                        val from = if (value.size > 1) pct(value.min()) else 0f
                        val to = pct(value.max())
                        val left = from * size.width
                        val w = (to - from) * size.width
                        if (w > 0f) {
                            translate(left, 0f) {
                                drawRoundRect(rangeBrush ?: ai.brush(Size(w, h)), Offset.Zero, Size(w, h), r)
                            }
                        }
                        val m = MARK.toPx()
                        for (mark in marks) {
                            drawCircle(c.lineStrong, m / 2f, Offset(pct(mark) * size.width, h / 2f))
                        }
                    },
            )
            value.forEachIndexed { i, v ->
                val source = remember { MutableInteractionSource() }
                val hovered by source.collectIsHoveredAsState()
                val grow = when {
                    state == HzControlState.Hover || state == HzControlState.Pressed -> true
                    !enabled -> false
                    else -> hovered || pressedThumb == i
                }
                val scale by animateFloatAsState(
                    if (grow) GROW else 1f,
                    if (HzTheme.reducedMotion || state != null) tween(0) else tween(160, easing = HzDesktopTokens.Motion.spring),
                    label = "hz-slider-thumb",
                )
                val bubble = state == HzControlState.Focused || state == HzControlState.Pressed ||
                    (dragging && activeThumb == i) || focusVisible == i
                val ring = state == HzControlState.Focused || focusVisible == i
                val name = contentDescription?.let { if (value.size > 1) "$it ${if (i == 0) "start" else "end"}" else it }
                Box(
                    Modifier
                        .offset { IntOffset((thumbCentre(v) - THUMB.toPx() / 2f).roundToInt(), 0) }
                        .size(THUMB)
                        .hzScale(scale)
                        .hzFocusRing(ring, CircleShape, c.focusRing)
                        .hzDepth(HzTheme.shadows.thumb, CircleShape, HzTheme.gradients.thumb)
                        .hoverable(source, enabled)
                        .focusRequester(requesters[i])
                        .onFocusChanged {
                            if (it.isFocused) {
                                if (!pointerFocus) focusVisible = i
                                pointerFocus = false
                            } else if (focusVisible == i) {
                                focusVisible = -1
                            }
                        }
                        .onKeyEvent { e ->
                            if (!interactive || e.type != KeyEventType.KeyDown) return@onKeyEvent false
                            val big = step * 10f
                            val target = when (e.key) {
                                Key.MoveHome -> min
                                Key.MoveEnd -> max
                                Key.PageUp -> v + big
                                Key.PageDown -> v - big
                                Key.DirectionRight, Key.DirectionUp -> v + if (e.isShiftPressed) big else step
                                Key.DirectionLeft, Key.DirectionDown -> v - if (e.isShiftPressed) big else step
                                else -> return@onKeyEvent false
                            }
                            val at = update(i, target)
                            if (at != i) requesters[at].requestFocus()
                            commit?.invoke(latest)
                            true
                        }
                        .focusable(interactive, source)
                        .semantics {
                            if (name != null) this.contentDescription = name
                            stateDescription = format(v)
                            progressBarRangeInfo = ProgressBarRangeInfo(v, min..max)
                            if (!enabled) disabled()
                            if (interactive) {
                                setProgress { target ->
                                    update(i, target)
                                    commit?.invoke(latest)
                                    true
                                }
                            }
                        }
                        .testTag(HzTags.Key),
                ) {
                    if (bubble) HzSliderBubble(format(v))
                }
            }
        }
        if (showValue) {
            HzText(
                value.joinToString(" – ") { format(it) },
                Modifier.widthIn(min = valueWidth ?: 32.dp),
                HzType.sm, c.fgMuted, mono = true, align = TextAlign.End, maxLines = 1,
            )
        }
    }
}

/**
 * The value bubble above a thumb: ink fill, chip radius, xs `on-ink` padded 6 x 2 (web `px-1.5 py-0.5`),
 * `shadow-hz-2`, centred 6 above the thumb, fading in over 180ms. It overflows the thumb without taking space, and as
 * the web's child of the thumb it grows with it.
 */
@Composable
private fun HzSliderBubble(text: String) {
    val reduced = HzTheme.reducedMotion
    val alpha = remember { Animatable(if (reduced) 1f else 0f) }
    LaunchedEffect(Unit) { alpha.animateTo(1f, tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)) }
    val shape = RoundedCornerShape(HzTheme.radius.chip)
    Box(
        Modifier
            .layout { measurable, _ ->
                val p = measurable.measure(Constraints())
                layout(0, 0) {
                    p.place((THUMB.roundToPx() - p.width) / 2, -(p.height + 6.dp.roundToPx())) // web: mb-1.5
                }
            }
            .hzOpacity(alpha.value)
            .hzDepth(HzTheme.shadows.elevation2, shape, HzTheme.gradients.ink)
            .padding(horizontal = 6.dp, vertical = 2.dp),
    ) {
        HzText(text, step = HzType.xs, color = HzTheme.colors.onInk, maxLines = 1)
    }
}

/** Radix `roundValue` + clamp: [raw] snapped to the [step] grid from [min], rounded to the step's decimals. */
internal fun hzSnap(raw: Float, min: Float, max: Float, step: Float): Float {
    val snapped = if (step > 0f) ((raw - min) / step).roundToInt() * step + min else raw
    val decimals = BigDecimal(step.toString()).stripTrailingZeros().scale().coerceAtLeast(0)
    val rounded = BigDecimal(snapped.toDouble()).setScale(decimals, RoundingMode.HALF_UP).toFloat()
    return rounded.coerceIn(min, max)
}
