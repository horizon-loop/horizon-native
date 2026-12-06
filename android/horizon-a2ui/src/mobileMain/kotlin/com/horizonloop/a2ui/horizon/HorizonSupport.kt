package com.horizonloop.a2ui.horizon

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.a2ui.A2uiMarkdown
import com.horizonloop.a2ui.LocalCardInset
import com.horizonloop.a2ui.NamedIcon
import com.horizonloop.a2ui.Spinner
import com.horizonloop.mobile.HzCard
import com.horizonloop.mobile.HzIcon
import com.horizonloop.mobile.HzIcons
import com.horizonloop.mobile.HzSheet
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.LocalHzContentColor
import com.horizonloop.mobile.hzDepth
import com.horizonloop.mobile.tokens.HzTokens
import com.horizonloop.a2ui.core.jsonNumberText
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.round
import kotlin.math.roundToInt

// What the HorizonUI component views share on the phone (ported from the iOS MobileHorizonSupport.swift): tones,
// list props as JSON maps, row groups and the nested-card rule, small marks (status marks, pills, lead tiles with
// HorizonUI icon names), sparklines, progress tracks and number formats.

// region Tones

/** A phone tone: the kit's status tones plus `ai`. */
internal enum class MobileTone {
    Neutral, Ok, Risk, Warn, Accent, Ai;

    /** Background tint and foreground. */
    @Composable
    fun colors(): Pair<Color, Color> = with(HzTheme.colors) {
        when (this@MobileTone) {
            Neutral -> hover to fg
            Ok -> okTint to okFg
            Risk -> riskTint to riskFg
            Warn -> warnTint to warnFg
            Accent -> accentTint to accentText
            Ai -> aiTint to ai2
        }
    }

    @Composable
    fun tint(): Color = colors().first

    @Composable
    fun fg(): Color = colors().second

    /** The solid colour of the tone (bars, lines, dots). */
    @Composable
    fun solid(): Color = with(HzTheme.colors) {
        when (this@MobileTone) {
            Neutral -> muted
            Ok -> ok
            Risk -> risk
            Warn -> warn
            Accent -> accent
            Ai -> ai2
        }
    }

    companion object {
        /** A HorizonUI tone (`accent`, `danger`, `ai`, `warning`, `success`, `neutral`, `info`, `ink`). */
        fun of(name: String?, default: MobileTone = Neutral): MobileTone = when (name) {
            "accent", "info" -> Accent
            "danger", "error", "failed" -> Risk
            "ai" -> Ai
            "warning" -> Warn
            "success", "ok" -> Ok
            "neutral", "ink" -> Neutral
            else -> default
        }

        /** Status words used across the agent components. */
        fun status(status: String?): MobileTone = when (status) {
            "done", "success", "ok", "accepted", "online" -> Ok
            "active", "running", "syncing", "acting", "thinking" -> Accent
            "error", "failed", "rejected", "busy", "conflict", "deleted" -> Risk
            "warning", "waiting", "away", "modified" -> Warn
            "ai" -> Ai
            else -> Neutral
        }
    }
}

/** `cat-1` … `cat-8`: the phone has no categorical palette, so the tone colours stand in. */
@Composable
internal fun categoryColor(name: String?): Color {
    val c = HzTheme.colors
    val palette = listOf(c.accent, c.ai2, c.ok, c.warn, c.risk, c.ai1, c.ai3, c.muted)
    val index = name?.removePrefix("cat-")?.toIntOrNull()?.takeIf { it in 1..8 } ?: return palette[0]
    return palette[index - 1]
}

// endregion

// region JSON items

internal typealias Json = Map<String, Any?>

@Suppress("UNCHECKED_CAST")
internal fun Any?.asJson(): Json? = this as? Map<String, Any?>

internal fun List<Any?>.jsons(): List<Json> = mapNotNull { it.asJson() }

internal fun scalarString(value: Any?): String? = when (value) {
    null -> null
    is String -> value
    is Number -> number(value.toDouble())
    is Boolean -> value.toString()
    else -> null
}

internal fun Json.str(key: String): String? = scalarString(this[key])

internal fun Json.num(key: String): Double? = when (val v = this[key]) {
    is Number -> v.toDouble()
    is String -> v.toDoubleOrNull()
    else -> null
}

internal fun Json.flag(key: String): Boolean = this[key] == true

@Suppress("UNCHECKED_CAST")
internal fun Json.items(key: String): List<Any?> = this[key] as? List<Any?> ?: emptyList()

internal fun Json.jsons(key: String): List<Json> = items(key).jsons()

internal fun Json.strings(key: String): List<String> = items(key).mapNotNull { it as? String }

internal fun List<Any?>.doubles(): List<Double> = mapNotNull { (it as? Number)?.toDouble() }

// endregion

// region Formats

/** A change in percent, signed with one decimal like the web: 12.4 → "+12.4%", −3 → "−3.0%". */
internal fun delta(percent: Double): String =
    (if (percent > 0) "+" else if (percent < 0) "\u2212" else "") + fixed(abs(percent), 1) + "%"

/** Milliseconds as "820ms", "4.1s", "3m 40s". */
internal fun duration(ms: Double): String {
    if (ms < 1000) return "${ms.toInt()}ms"
    val seconds = ms / 1000
    if (seconds < 60) return fixed(seconds, if (seconds < 10) 1 else 0) + "s"
    val whole = seconds.roundToInt()
    if (whole < 3600) return "${whole / 60}m ${whole % 60}s"
    return "${whole / 3600}h ${(whole % 3600) / 60}m"
}

/** Token counts: 1234 → "1.2k", 2_400_000 → "2.4M". */
internal fun compact(value: Double): String = when {
    abs(value) >= 1_000_000 -> fixed(value / 1_000_000, 1) + "M"
    abs(value) >= 10_000 -> fixed(value / 1000, 0) + "k"
    abs(value) >= 1000 -> fixed(value / 1000, 1) + "k"
    else -> value.toLong().toString()
}

/** The catalog's `formatCurrency` form ("$0.63"), so amounts on one surface read alike. */
internal fun currency(value: Double, code: String?): String {
    val iso = (code ?: "USD").uppercase()
    val symbol = currencySymbols[iso] ?: "$iso\u00a0"
    val digits = fixed(abs(value), 2)
    val whole = digits.substringBefore('.').reversed().chunked(3).joinToString(",").reversed()
    return (if (value < 0 && digits.any { it in '1'..'9' }) "-" else "") + symbol + whole + "." + digits.substringAfter('.')
}

private val currencySymbols = mapOf(
    "USD" to "$", "EUR" to "€", "GBP" to "£", "JPY" to "¥", "CNY" to "CN¥", "INR" to "₹", "CAD" to "CA$", "AUD" to "A$",
    "KRW" to "₩", "BRL" to "R$", "MXN" to "MX$", "ILS" to "₪", "VND" to "₫", "NZD" to "NZ$", "HKD" to "HK$",
)

/** [value] with exactly [decimals] digits after the point (half away from zero, like `%.Nf`; no locale). */
internal fun fixed(value: Double, decimals: Int): String {
    val scale = 10.0.pow(decimals)
    val scaled = round(abs(value) * scale).toLong()
    val unit = scale.toLong()
    val sign = if (value < 0 && scaled != 0L) "-" else ""
    if (decimals == 0) return sign + scaled
    return sign + (scaled / unit) + "." + (scaled % unit).toString().padStart(decimals, '0')
}

internal fun number(value: Double): String = jsonNumberText(value)

// endregion

// region Type

@androidx.compose.runtime.Composable @androidx.compose.runtime.ReadOnlyComposable
internal fun mono(size: Int, line: Int, weight: Int = 400): TextStyle =
    HzType.code.copy(fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(weight))

@androidx.compose.runtime.Composable @androidx.compose.runtime.ReadOnlyComposable
internal fun sans(size: Int, line: Int, weight: Int = 400): TextStyle =
    HzType.body.copy(fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(weight))

/**
 * [text] on one line, its middle cut to `…` when it does not fit, so a path keeps its file name. Elided by hand
 * because Compose on iOS (Skia) has no `TextOverflow.MiddleEllipsis` and ends the line instead; the split is
 * Android's `TextUtils.ellipsize(MIDDLE)`: the tail gets half the room left beside the ellipsis, the head the rest.
 */
@Composable
internal fun MiddleEllipsisText(text: String, style: TextStyle, color: Color, modifier: Modifier = Modifier) {
    val measurer = rememberTextMeasurer()
    BoxWithConstraints(modifier) {
        val max = constraints.maxWidth
        val shown = remember(text, style, max) {
            val line = measurer.measure(text, style, maxLines = 1, softWrap = false)
            if (max == Constraints.Infinity || line.size.width <= max) return@remember text
            val x = { offset: Int -> line.getHorizontalPosition(offset, usePrimaryDirection = true) }
            val total = x(text.length)
            val room = max - measurer.measure(ELLIPSIS, style, maxLines = 1, softWrap = false).size.width
            fun inPair(i: Int) = i in 1 until text.length && text[i].isLowSurrogate()
            var start = text.length
            while (start > 0 && total - x(start - 1) <= room / 2f) start--
            if (inPair(start)) start++
            var end = 0
            while (end < start && x(end + 1) <= room - (total - x(start))) end++
            if (inPair(end)) end--
            text.substring(0, end) + ELLIPSIS + text.substring(start)
        }
        HzText(shown, style = style, color = color, maxLines = 1, overflow = TextOverflow.Clip)
    }
}

private const val ELLIPSIS = "\u2026"

// endregion

// region Marks

/** [Spinner] in [tint]. */
@Composable
internal fun MobileSpinner(size: Dp, tint: Color = LocalHzContentColor.current) {
    CompositionLocalProvider(LocalHzContentColor provides tint) { Spinner(size) }
}

/** `HzRowLead` with a HorizonUI icon name and any tone: the 32 tinted tile (r10, 18 icon), or the 44 tile (r14). */
@Composable
internal fun MobileLead(icon: String, modifier: Modifier = Modifier, tone: MobileTone = MobileTone.Neutral, large: Boolean = false) {
    val (tint, fg) = tone.colors()
    val side = if (large) HzTheme.size.leadLarge else HzTheme.size.rowLead
    val radius = if (large) HzTheme.radius.leadLarge else HzTheme.radius.rowLead
    Box(modifier.size(side).background(tint, RoundedCornerShape(radius)), contentAlignment = Alignment.Center) {
        NamedIcon(icon, size = if (large) HzTheme.size.icon else HzTheme.size.iconSmall, tint = fg)
    }
}

/** A step / item status as a mark: done check circle, active spinner, error cross, skipped ban, pending ring. */
@Composable
internal fun MobileStatusMark(status: String?, size: Dp = HzTheme.size.iconSmall) {
    val c = HzTheme.colors
    when (status) {
        "done", "success", "ok", "accepted" -> HzIcon(HzIcons.CircleCheck, size = size, tint = c.okFg)
        "active", "running", "syncing" -> MobileSpinner(size, c.accentText)
        "error", "failed", "rejected" -> HzIcon(HzIcons.CircleX, size = size, tint = c.riskFg)
        "skipped", "denied" -> NamedIcon("Ban", size = size, tint = c.muted)
        "warning" -> HzIcon(HzIcons.TriangleAlert, size = size, tint = c.warnFg)
        else -> Box(Modifier.size(size), contentAlignment = Alignment.Center) {
            Box(Modifier.size(size - 3.dp).border(1.5.dp, c.muted, CircleShape))
        }
    }
}

/**
 * A tinted status pill (`HzTag` metrics: 24 tall, caption type) with an optional HorizonUI icon, dot or spinner;
 * `solid` and `outline` variants for `Badge`.
 */
@Composable
internal fun MobilePill(
    text: String,
    modifier: Modifier = Modifier,
    tone: MobileTone = MobileTone.Neutral,
    variant: String = "soft",
    icon: String? = null,
    dot: Color? = null,
    spinner: Boolean = false,
    mono: Boolean = false,
) {
    val c = HzTheme.colors
    val (tint, fg) = tone.colors()
    val solid = variant == "solid"
    val content = if (solid) (if (tone == MobileTone.Neutral) c.onInk else c.accentFg) else fg
    val shape = CircleShape
    val background = when {
        solid -> Modifier.background(if (tone == MobileTone.Neutral) c.fg else tone.solid(), shape)
        variant == "outline" -> Modifier.border(1.dp, fg.copy(alpha = fg.alpha * 0.5f), shape)
        else -> Modifier.background(tint, shape)
    }
    Row(
        modifier.height(HzTheme.size.tag).then(background).padding(horizontal = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (spinner) MobileSpinner(12.dp, content)
        if (dot != null) Box(Modifier.size(HzTheme.size.dot).background(dot, CircleShape))
        if (icon != null) NamedIcon(icon, size = 12.dp, tint = content)
        HzText(text, style = if (mono) monoCaption else HzType.caption, color = content, maxLines = 1)
    }
}

private val monoCaption: TextStyle
    @androidx.compose.runtime.Composable @androidx.compose.runtime.ReadOnlyComposable get() = mono(12, 16, 500)

/** Muted inline-Markdown text (footnote by default). */
@Composable
internal fun MobileCaption(text: String, modifier: Modifier = Modifier, style: TextStyle = HzType.footnote) {
    HzText(A2uiMarkdown.inline(text, HzTheme.colors), modifier, style = style, color = HzTheme.colors.muted)
}

/** Body text with inline Markdown. */
@Composable
internal fun inline(text: String): AnnotatedString = A2uiMarkdown.inline(text, HzTheme.colors)

/** A sunken rounded well (the `HzField` recipe: r14 × 52, or the 44 pill) with 16 side padding. */
@Composable
internal fun Modifier.mobileFieldWell(pill: Boolean = false): Modifier {
    val shape = if (pill) CircleShape else RoundedCornerShape(HzTheme.radius.field)
    return this
        .heightIn(min = if (pill) HzTheme.size.fieldPill else HzTheme.size.field)
        .hzDepth(HzTheme.depths.sunken, shape)
        .padding(horizontal = HzTheme.space.lg)
}

/** A sunken r14 well around free content (code, stack traces). */
@Composable
internal fun Modifier.mobileCodeWell(): Modifier =
    hzDepth(HzTheme.depths.sunken, RoundedCornerShape(HzTheme.radius.code))

/** Mono (or footnote) text in a sunken r14 well. */
@Composable
internal fun MobileCodeWell(text: String, mono: Boolean = true) {
    HzText(
        text,
        Modifier.fillMaxWidth().mobileCodeWell().padding(HzTheme.space.md),
        style = if (mono) HzType.code else HzType.footnote,
        color = HzTheme.colors.fg,
        maxLines = 14,
    )
}

/** A trend line (and optional fading area) over [values]. */
@Composable
internal fun MobileSparkline(values: List<Double>, color: Color, modifier: Modifier = Modifier, area: Boolean = false, height: Dp = 32.dp) {
    Canvas(modifier.fillMaxWidth().height(height)) {
        if (values.isEmpty()) return@Canvas
        val inset = 1.5.dp.toPx()
        val points = if (values.size < 2) {
            listOf(Offset(0f, size.height / 2), Offset(size.width, size.height / 2))
        } else {
            val low = values.min()
            val span = values.max() - low
            values.mapIndexed { i, v ->
                val fraction = if (span > 0) (v - low) / span else 0.5
                Offset(size.width * i / (values.size - 1), (inset + (size.height - inset * 2) * (1 - fraction)).toFloat())
            }
        }
        if (area && points.size > 1) {
            val fill = Path().apply {
                moveTo(points.first().x, size.height)
                points.forEach { lineTo(it.x, it.y) }
                lineTo(points.last().x, size.height)
                close()
            }
            drawPath(fill, Brush.verticalGradient(listOf(color.copy(alpha = 0.28f), color.copy(alpha = 0f))))
        }
        val line = Path().apply {
            moveTo(points.first().x, points.first().y)
            points.drop(1).forEach { lineTo(it.x, it.y) }
        }
        drawPath(line, color, style = Stroke(1.75.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
    }
}

/** A sunken capsule track with a tone fill (`fraction` null: an indeterminate segment sweeping across). */
@Composable
internal fun MobileProgressTrack(fraction: Double?, color: Color, modifier: Modifier = Modifier, height: Dp = 6.dp) {
    val sunken = HzTheme.depths.sunken.fill.first()
    val sweep = if (fraction == null) {
        val transition = rememberInfiniteTransition(label = "sweep")
        transition.animateFloat(0f, 0.7f, infiniteRepeatable(tween(1100, easing = LinearEasing), RepeatMode.Reverse), label = "x").value
    } else {
        0f
    }
    Canvas(modifier.fillMaxWidth().height(height).clip(CircleShape)) {
        val r = androidx.compose.ui.geometry.CornerRadius(size.height / 2)
        drawRoundRect(sunken, cornerRadius = r)
        if (fraction == null) {
            drawRoundRect(color, Offset(size.width * sweep, 0f), Size(size.width * 0.3f, size.height), r)
        } else if (fraction > 0) {
            val w = maxOf(size.height, size.width * fraction.coerceIn(0.0, 1.0).toFloat())
            drawRoundRect(color, Offset.Zero, Size(w, size.height), r)
        }
    }
}

// endregion

// region Row groups

/**
 * Stacks [content]'s children with a hairline before every child after the first ([inset] from the leading edge,
 * [trailing] from the other).
 */
@Composable
internal fun MobileSeparated(inset: Dp, modifier: Modifier = Modifier, trailing: Dp = 0.dp, content: @Composable () -> Unit) {
    val hair = HzTheme.colors.hair
    val lines = remember { FloatArrayHolder() }
    Layout(
        content = content,
        modifier = modifier.drawWithContent {
            drawContent()
            val h = 1.dp.toPx()
            val x = inset.toPx()
            val end = size.width - trailing.toPx()
            for (y in lines.values) drawRect(hair, Offset(x, y), Size(end - x, h))
        },
    ) { measurables, constraints ->
        val loose = constraints.copy(minHeight = 0)
        val gap = 1.dp.roundToPx()
        val placeables = measurables.map { it.measure(loose) }
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else placeables.maxOfOrNull { it.width } ?: 0
        val height = placeables.sumOf { it.height } + gap * (placeables.size - 1).coerceAtLeast(0)
        layout(width, height.coerceIn(constraints.minHeight, constraints.maxHeight)) {
            var y = 0
            val ys = ArrayList<Float>()
            placeables.forEachIndexed { i, p ->
                if (i > 0) {
                    ys += y.toFloat()
                    y += gap
                }
                p.place(0, y)
                y += p.height
            }
            lines.values = ys
        }
    }
}

private class FloatArrayHolder {
    var values: List<Float> = emptyList()
}

/**
 * Rows in a flat card group (r16, card ring and lit edge) with hairlines between them (inset 16, or 60 after a
 * lead tile). Inside a `Card` the rows bleed to the card's edges between hairlines instead of drawing a second card.
 */
@Composable
internal fun MobileRowGroup(
    modifier: Modifier = Modifier,
    separatorInset: Dp = HzTheme.space.lg,
    edges: Boolean = true,
    content: @Composable () -> Unit,
) {
    val cardInset = LocalCardInset.current
    val shape = RoundedCornerShape(HzTheme.radius.card)
    if (cardInset != null) {
        val hair = HzTheme.colors.hair
        val lead = if (separatorInset == 0.dp) 0.dp else cardInset
        Column(
            modifier
                .bleed(cardInset)
                .drawWithContent {
                    drawContent()
                    if (edges) {
                        val h = 1.dp.toPx()
                        val x = lead.toPx()
                        drawRect(hair, Offset(x, 0f), Size(size.width - 2 * x, h))
                        drawRect(hair, Offset(x, size.height - h), Size(size.width - 2 * x, h))
                    }
                }
                .padding(vertical = if (edges) 1.dp else 0.dp),
        ) {
            MobileSeparated(separatorInset, Modifier.fillMaxWidth(), trailing = lead, content = content)
        }
    } else {
        MobileSeparated(separatorInset, modifier.fillMaxWidth().hzDepth(HzTheme.depths.card, shape).clip(shape), content = content)
    }
}

/** Widens the content by [inset] on both sides (negative padding: rows bleed to the card's edges). */
internal fun Modifier.bleed(inset: Dp): Modifier = layout { measurable, constraints ->
    val extra = inset.roundToPx() * 2
    val maxWidth = if (constraints.hasBoundedWidth) constraints.maxWidth + extra else constraints.maxWidth
    val placeable = measurable.measure(constraints.copy(minWidth = constraints.minWidth + extra, maxWidth = maxWidth))
    layout((placeable.width - extra).coerceAtLeast(0), placeable.height) { placeable.place(-extra / 2, 0) }
}

/** [content] in a flat `HzCard`, or as is inside a `Card` (no card in a card). */
@Composable
internal fun MobileCardIfNeeded(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    if (LocalCardInset.current != null) {
        Column(modifier.fillMaxWidth(), content = content)
    } else {
        HzCard(modifier.fillMaxWidth()) {
            CompositionLocalProvider(LocalCardInset provides HzTheme.space.lg) { content() }
        }
    }
}

// endregion

// region Sheet

/**
 * A Horizon bottom sheet ([HzSheet]) over the whole window: a full-screen platform window without the platform dim
 * (the sheet draws its own scrim). Card insets reset inside.
 */
@Composable
internal fun MobileSheet(visible: Boolean, onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) {
    if (!visible) return
    MobileSheetWindow(onDismiss) {
        CompositionLocalProvider(LocalCardInset provides null) {
            HzSheet(visible = true, onDismiss = onDismiss, modifier = Modifier.fillMaxSize(), content = content)
        }
    }
}

/** A full-screen window over the app without the platform's dim, dismissed by back / outside per platform. */
@Composable
internal expect fun MobileSheetWindow(onDismiss: () -> Unit, content: @Composable () -> Unit)

// endregion
