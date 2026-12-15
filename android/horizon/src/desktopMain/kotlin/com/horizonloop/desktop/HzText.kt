package com.horizonloop.desktop

import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.Stable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.layout
import androidx.compose.ui.graphics.drawscope.ContentDrawScope
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.node.DrawModifierNode
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.invalidateDraw
import androidx.compose.ui.unit.sp
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.graphics.isSpecified
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.FontHinting
import androidx.compose.ui.text.FontRasterizationSettings
import androidx.compose.ui.text.FontSmoothing
import androidx.compose.ui.text.PlatformParagraphStyle
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.TextUnit
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzTextStep

/** Shorthands for the type tokens: the steps of the current theme's scale (web `text-hz-*`), and the weights. */
object HzType {
    val xs: HzTextStep @Composable @ReadOnlyComposable get() = LocalHzTheme.current.type.xs
    val sm: HzTextStep @Composable @ReadOnlyComposable get() = LocalHzTheme.current.type.sm
    val base: HzTextStep @Composable @ReadOnlyComposable get() = LocalHzTheme.current.type.base
    val md: HzTextStep @Composable @ReadOnlyComposable get() = LocalHzTheme.current.type.md
    val lg: HzTextStep @Composable @ReadOnlyComposable get() = LocalHzTheme.current.type.lg
    val xl: HzTextStep @Composable @ReadOnlyComposable get() = LocalHzTheme.current.type.xl
    val xxl: HzTextStep @Composable @ReadOnlyComposable get() = LocalHzTheme.current.type.xxl
    val regular: FontWeight get() = HzDesktopTokens.Type.Weight.regular
    val medium: FontWeight get() = HzDesktopTokens.Type.Weight.medium
    val semibold: FontWeight get() = HzDesktopTokens.Type.Weight.semibold
}

/**
 * The text style of a type step: Inter (or JetBrains Mono), the step's size and line height, the line box never
 * trimmed. No font features: the root asks for `cv11` and `ss01`, but the web's bundled Inter Variable subset does not
 * carry them, so the web renders Inter's default glyphs. The line's spare height is split so the baseline lands on a
 * whole pixel near Chromium's (see [hzWebBaseline]); draw the text with [hzWebBaseline] to finish the move ([HzText]
 * does). Change the size or line height through [step], not by copying the style. A [color] is carried as
 * [hzTextBrush] so the glyphs come out as heavy as Chrome's; `style.color` reads `Unspecified` then, and
 * `copy(color = …)` drops the correction (`copy(brush = hzTextBrush(…))` keeps it).
 */
@Stable
fun hzTextStyle(
    step: HzTextStep,
    weight: FontWeight = HzType.regular,
    color: Color = Color.Unspecified,
    mono: Boolean = false,
    tracking: TextUnit = TextUnit.Unspecified,
    align: TextAlign = TextAlign.Unspecified,
): TextStyle = TextStyle(
    brush = if (color.isSpecified) hzTextBrush(color) else null,
    fontSize = step.size,
    lineHeight = step.lineHeight,
    fontWeight = weight,
    fontFamily = if (mono) HzDesktopFonts.jetBrainsMono else HzDesktopFonts.inter,
    letterSpacing = tracking,
    textAlign = align,
    lineHeightStyle = LineHeightStyle(
        hzBaselinePlan(mono, step.size, step.lineHeight)?.let { LineHeightStyle.Alignment(it.topRatio) } ?: LineHeightStyle.Alignment.Center,
        LineHeightStyle.Trim.None,
    ),
    platformStyle = HzRasterization,
)

/**
 * Text in [color], with glyph edges blended as Chrome blends them. Use it for a coloured span
 * (`SpanStyle(brush = hzTextBrush(c))`) or to recolour a [hzTextStyle]; a plain `color` works, but its light text
 * comes out heavier than the web's and dark text lighter.
 *
 * Skiko's Skia is built with `SK_GAMMA_APPLY_TO_A8` (Skia's default contrast 0.5, sRGB gamma), so grayscale glyph
 * masks pass through a contrast and gamma table picked by the luminance of the text colour (one of 8 levels): white on
 * black gains 29% ink at 13 px, black on white loses 19%. Chrome builds Skia without it on macOS, so its unhinted
 * grayscale masks (`-webkit-font-smoothing: antialiased`) blend as rasterised. Skia takes the luminance of a gradient
 * as the mean of its stops, and the table for grey 112 is within 1.2% of no table at all. This brush paints [color]
 * from its origin to 400 000 px right (and all of the left, clamped), and its stops average to grey 112 in each
 * channel, so Skia picks that table for any colour. Against Chrome Beta 160 on macOS (Inter and JetBrains Mono,
 * 11–26 px, every text luminance, 1x and 2x) the ink is 0.988–0.998 of Chrome's and no pixel channel is off by more
 * than 2/255; with a plain colour it was 0.76–1.40 at 1x and 0.87–1.20 at 2x.
 */
@Stable
fun hzTextBrush(color: Color): Brush {
    val c = color.convert(ColorSpaces.Srgb)
    // The 3 hidden stops make the 5 stops' mean (and the band-weighted mean: 0.4 of the line is color) HzInkGrey.
    fun hidden(v: Float) = (5f * HzInkGrey - 2f * v) / 3f
    val k = Color(hidden(c.red), hidden(c.green), hidden(c.blue), c.alpha)
    return Brush.linearGradient(
        0f to c, 0.4f to c, 0.4f to k, 0.7f to k, 1f to k,
        start = Offset.Zero,
        end = Offset(1_000_000f, 0f),
    )
}

/** The grey (sRGB, per channel) whose mask table is nearest linear: luminance level 3 of 8 (96–127) at Skia's defaults. */
private const val HzInkGrey = 112f / 255f

/**
 * Chrome's text on macOS with the web root's `-webkit-font-smoothing: antialiased`: grayscale anti-aliasing, no
 * hinting, subpixel glyph positions. [hzTextBrush] matches how Chrome blends the edges.
 */
@OptIn(androidx.compose.ui.text.ExperimentalTextApi::class)
private val HzRasterization = PlatformTextStyle(
    null,
    PlatformParagraphStyle(FontRasterizationSettings(FontSmoothing.AntiAlias, FontHinting.None, true, false)),
)

/**
 * Text on a desktop type step, in the current content colour unless [color] is given. [tabular] sets tabular figures
 * (web `hz-tabular`).
 */
@Composable
fun HzText(
    text: String,
    modifier: Modifier = Modifier,
    step: HzTextStep = HzType.base,
    color: Color = LocalHzContentColor.current,
    weight: FontWeight = HzType.regular,
    mono: Boolean = false,
    tracking: TextUnit = TextUnit.Unspecified,
    align: TextAlign = TextAlign.Unspecified,
    maxLines: Int = Int.MAX_VALUE,
    overflow: TextOverflow = TextOverflow.Ellipsis,
    tabular: Boolean = false,
) {
    val line = remember { FloatArray(1) }
    val style = hzTextStyle(step, weight, color, mono, tracking, align).let { if (tabular) it.copy(fontFeatureSettings = "tnum") else it }
    BasicText(
        text,
        (if (maxLines == 1) modifier.hzNearestWidth(line) else modifier).hzWebBaseline(style),
        style = style,
        maxLines = maxLines,
        softWrap = maxLines != 1,
        overflow = overflow,
        onTextLayout = { if (it.lineCount == 1) line[0] = it.getLineRight(0) - it.getLineLeft(0) },
    )
}

/**
 * A one-line text box as wide as its line rounded to the nearest pixel, not up: Compose sizes text to the next whole
 * pixel, which pushes every following element right, where the browser lays text out at its fractional width. Only
 * applies while the box is free to size itself (no fixed width) and nothing is cut.
 */
private fun Modifier.hzNearestWidth(line: FloatArray): Modifier = layout { measurable, constraints ->
    val p = measurable.measure(constraints)
    val exact = line[0]
    val nearest = kotlin.math.round(exact).toInt()
    val w = if (exact > 0f && nearest < p.width && p.width - exact < 1f) nearest.coerceAtLeast(constraints.minWidth) else p.width
    layout(w, p.height) { p.place(0, 0) }
}

/** [HzText] for styled runs. */
@Composable
fun HzText(
    text: AnnotatedString,
    modifier: Modifier = Modifier,
    step: HzTextStep = HzType.base,
    color: Color = LocalHzContentColor.current,
    weight: FontWeight = HzType.regular,
    mono: Boolean = false,
    maxLines: Int = Int.MAX_VALUE,
) {
    val style = hzTextStyle(step, weight, color, mono)
    BasicText(
        text, modifier.hzWebBaseline(style),
        style = style,
        maxLines = maxLines,
        softWrap = maxLines != 1,
        overflow = TextOverflow.Ellipsis,
    )
}

/** `hz-caps`: xs JetBrains Mono, uppercase, 0.12em tracking, medium, subtle unless [color] is given. */
@Composable
fun HzCaps(text: String, modifier: Modifier = Modifier, color: Color = HzTheme.colors.fgSubtle) {
    HzText(
        text.uppercase(), modifier, HzType.xs, color,
        weight = HzDesktopTokens.Type.Weight.caps,
        mono = true,
        tracking = HzDesktopTokens.Type.Tracking.caps,
        maxLines = 1,
    )
}

/**
 * Draws the text it is set on (a `BasicText`, or the box around a text field's inner text) on Chromium's baseline for
 * [style] (from [hzTextStyle]); only the glyphs move, never the layout. Blink rounds the font's ascent and descent to
 * whole pixels and floors the half-leading, so its baseline sits on a whole CSS pixel (Inter 13/18: 14 below the line
 * top, 12/16: 12); Compose centres the exact metrics in the line box and snaps a fractional baseline to a device pixel
 * its own way, up to a device pixel off either way. [hzTextStyle] splits the spare height so Compose's baseline lands
 * on a whole pixel, which Compose keeps; this moves the glyphs the rest of the way, by whole device pixels. Every line
 * moves by the same amount. Set it last on the text's modifier; decorations drawn by modifiers after it move with the
 * glyphs. No move for other fonts, or for a line no taller than the font size (`leading-none`: Compose keeps the
 * font's own height there, and the web lands where it does).
 */
fun Modifier.hzWebBaseline(style: TextStyle): Modifier {
    val mono = when (style.fontFamily) {
        HzDesktopFonts.inter -> false
        HzDesktopFonts.jetBrainsMono -> true
        else -> return this
    }
    val plan = hzBaselinePlan(mono, style.fontSize, style.lineHeight) ?: return this
    if (plan.compose == plan.web) return this
    return this then HzWebBaselineElement(plan.compose, plan.web)
}

/**
 * A line's baseline below its top in CSS px (sp): Chromium's ([web]) and Compose's under [hzTextStyle] ([compose]),
 * which puts it at [topRatio] of the spare height.
 */
internal class HzBaselinePlan(val topRatio: Float, val compose: Float, val web: Float)

/** The [HzBaselinePlan] of a line of [size] on [lineHeight] in Inter or JetBrains Mono ([mono]); null for `leading-none`. */
internal fun hzBaselinePlan(mono: Boolean, size: TextUnit, lineHeight: TextUnit): HzBaselinePlan? {
    if (!size.isSp || !lineHeight.isSp || lineHeight.value <= size.value) return null
    // hhea (and OS/2 typo, USE_TYPO_METRICS) ascent and descent per em, the same for every bundled weight.
    val a = size.value * if (mono) 1020f / 1000f else 1984f / 2048f
    val d = size.value * if (mono) 300f / 1000f else 494f / 2048f
    val line = lineHeight.value
    val web = floor((line - roundHalfUp(a) - roundHalfUp(d)) / 2f) + roundHalfUp(a)
    val extra = line - a - d
    if (extra == 0f) return HzBaselinePlan(0.5f, a, web)
    // The whole (else half) pixel within reach of the split nearest the web's baseline: Compose keeps a baseline on a
    // whole device pixel, and snaps a fractional one its own way. A line with neither stays centred.
    val lo = min(a, line - d)
    val hi = max(a, line - d)
    val target = hzGridPoint(web, lo, hi, 1f) ?: hzGridPoint(web, lo, hi, 0.5f) ?: return HzBaselinePlan(0.5f, a + extra / 2f, web)
    val ratio = ((target - a) / extra).coerceIn(0f, 1f)
    return HzBaselinePlan(ratio, target, web)
}

/** The multiple of [grid] in [lo]..[hi] nearest [value], or null when there is none. */
private fun hzGridPoint(value: Float, lo: Float, hi: Float, grid: Float): Float? {
    val first = ceil(lo / grid) * grid
    val last = floor(hi / grid) * grid
    if (first > last) return null
    return (roundHalfUp(value / grid) * grid).coerceIn(first, last)
}

/** Skia's `SkScalarRoundToScalar`, which Blink rounds the metrics with. */
private fun roundHalfUp(x: Float): Float = floor(x + 0.5f)

private data class HzWebBaselineElement(val compose: Float, val web: Float) : ModifierNodeElement<HzWebBaselineNode>() {
    override fun create() = HzWebBaselineNode(compose, web)

    override fun update(node: HzWebBaselineNode) {
        node.compose = compose
        node.web = web
        node.invalidateDraw()
    }
}

private class HzWebBaselineNode(var compose: Float, var web: Float) : Modifier.Node(), DrawModifierNode {
    override fun ContentDrawScope.draw() {
        // Both baselines in device pixels, as Compose and Chromium snap them (a planned whole pixel stays put).
        val shift = web.sp.toPx().roundToInt() - compose.sp.toPx().roundToInt()
        if (shift == 0) drawContent() else translate(top = shift.toFloat()) { this@draw.drawContent() }
    }
}
