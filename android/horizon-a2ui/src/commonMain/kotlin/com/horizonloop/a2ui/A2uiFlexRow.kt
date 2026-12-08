package com.horizonloop.a2ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.IntrinsicMeasurable
import androidx.compose.ui.layout.IntrinsicMeasureScope
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.LayoutModifier
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureResult
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp

/**
 * A `Row` none of whose children has a `weight`, laid out the way the web renderer's row is. There the Row is
 * HorizonUI's `Inline` (`display: flex`, `gap`, `align-items`, `justify-content`). Each child's host element is
 * `display: contents`, so each child is a flex item with CSS's defaults, `flex: 0 1 auto` and `min-width: auto`:
 * - its basis is its max-content width (here its max intrinsic width), so a child that fills its parent's width
 *   (`fillMaxWidth`) takes the width of its content, as on the web;
 * - no child grows; the free space goes to [justify] (CSS `justify-content`, with the gap);
 * - children whose bases and gaps overflow the row shrink in proportion to their bases, none below its min-content
 *   width (min intrinsic width).
 *
 * With [stackGap] set (the phone), a row whose children's bases overflow it stacks them full width that far apart
 * instead of shrinking them: the phone kit's rule, as the SwiftUI renderer's `ViewThatFits`, which stacks when the
 * children's ideal widths do not fit.
 *
 * A child that cannot report intrinsic sizes (a `SubcomposeLayout` inside it, such as `BoxWithConstraints` or a lazy
 * list) counts as a web `width: 100%` item: basis the row's width, no floor.
 */
@Composable
internal fun A2uiFlexRow(
    gap: Dp,
    justify: String,
    align: Alignment.Vertical,
    modifier: Modifier = Modifier,
    stackGap: Dp? = null,
    content: @Composable () -> Unit,
) {
    Layout(content, modifier, FlexRowPolicy(gap, justify, align, stackGap))
}

private class FlexRowPolicy(
    val gap: Dp,
    val justify: String,
    val align: Alignment.Vertical,
    val stackGap: Dp?,
) : MeasurePolicy {
    override fun MeasureScope.measure(measurables: List<Measurable>, constraints: Constraints): MeasureResult {
        val n = measurables.size
        val spacing = gap.roundToPx()
        val gaps = spacing * (n - 1).coerceAtLeast(0)
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val placeables = if (constraints.hasBoundedWidth) {
            val space = (constraints.maxWidth - gaps).coerceAtLeast(0)
            val basis = IntArray(n) { measurables[it].intrinsicOrNull { maxIntrinsicWidth(Constraints.Infinity) } ?: space }
            if (stackGap != null && basis.sumOf { it.toLong() } > space) return stack(measurables, constraints)
            val floor = IntArray(n) { measurables[it].intrinsicOrNull { minIntrinsicWidth(Constraints.Infinity) } ?: 0 }
            val widths = flexShrink(basis, floor, space)
            measurables.mapIndexed { i, m -> m.measure(loose.copy(minWidth = widths[i], maxWidth = widths[i])) }
        } else {
            measurables.map { it.measure(loose) }
        }
        val total = placeables.sumOf { it.width } + gaps
        val width = if (constraints.hasBoundedWidth && justify != "start" && justify != "stretch") {
            constraints.maxWidth
        } else {
            total.coerceIn(constraints.minWidth, constraints.maxWidth)
        }
        val height = (placeables.maxOfOrNull { it.height } ?: 0).coerceIn(constraints.minHeight, constraints.maxHeight)
        val free = (width - total).coerceAtLeast(0)
        val (start, between) = when (justify) {
            "center" -> free / 2 to spacing
            "end" -> free to spacing
            "spaceBetween" -> 0 to if (n > 1) spacing + free / (n - 1) else spacing
            "spaceAround" -> if (n > 0) (free / n / 2) to spacing + free / n else 0 to spacing
            "spaceEvenly" -> (free / (n + 1)) to spacing + free / (n + 1)
            else -> 0 to spacing
        }
        return layout(width, height) {
            var x = start
            for (p in placeables) {
                p.place(x, align.align(p.height, height))
                x += p.width + between
            }
        }
    }

    private fun MeasureScope.stack(measurables: List<Measurable>, constraints: Constraints): MeasureResult {
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val placeables = measurables.map { it.measure(loose) }
        val spacing = stackGap!!.roundToPx()
        val height = placeables.sumOf { it.height } + spacing * (placeables.size - 1).coerceAtLeast(0)
        return layout(constraints.maxWidth, height.coerceIn(constraints.minHeight, constraints.maxHeight)) {
            var y = 0
            for (p in placeables) {
                p.place(0, y)
                y += p.height + spacing
            }
        }
    }

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int): Int =
        measurables.sumOf { it.maxIntrinsicWidth(height) } + gap.roundToPx() * (measurables.size - 1).coerceAtLeast(0)

    override fun IntrinsicMeasureScope.minIntrinsicWidth(measurables: List<IntrinsicMeasurable>, height: Int): Int =
        if (stackGap != null) {
            measurables.maxOfOrNull { it.minIntrinsicWidth(height) } ?: 0
        } else {
            measurables.sumOf { it.minIntrinsicWidth(height) } + gap.roundToPx() * (measurables.size - 1).coerceAtLeast(0)
        }

    override fun IntrinsicMeasureScope.maxIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int): Int =
        measurables.maxOfOrNull { it.maxIntrinsicHeight(width) } ?: 0

    override fun IntrinsicMeasureScope.minIntrinsicHeight(measurables: List<IntrinsicMeasurable>, width: Int): Int =
        measurables.maxOfOrNull { it.minIntrinsicHeight(width) } ?: 0
}

/** An intrinsic size, or null where the child cannot report one (a `SubcomposeLayout` inside it throws). */
private inline fun Measurable.intrinsicOrNull(size: Measurable.() -> Int): Int? =
    try {
        size()
    } catch (_: IllegalStateException) {
        null
    }

/**
 * A single-line field's width as a flex item, as the web's: an `<input>` is as wide as 20 characters of its font
 * whatever it holds (HTML's default `size`), 166px of the field's `text-hz-md` in Chromium, so the web well is 190
 * wide with its 12 + 12 padding, 24 more with a [leading] icon (16 and the 8 gap) and 28 with the [clear] button (20
 * and the gap). Only the max intrinsic width changes: [A2uiFlexRow] takes it as the field's basis instead of its
 * text's width; the field still fills the width it is given.
 */
internal fun Modifier.a2uiInputBasis(leading: Boolean = false, clear: Boolean = false): Modifier =
    this then InputBasis(190.dp + (if (leading) 24.dp else 0.dp) + (if (clear) 28.dp else 0.dp))

private class InputBasis(private val width: Dp) : LayoutModifier {
    override fun MeasureScope.measure(measurable: Measurable, constraints: Constraints): MeasureResult {
        val placeable = measurable.measure(constraints)
        return layout(placeable.width, placeable.height) { placeable.place(0, 0) }
    }

    override fun IntrinsicMeasureScope.maxIntrinsicWidth(measurable: IntrinsicMeasurable, height: Int): Int =
        width.roundToPx()
}

/**
 * CSS flex shrinking for items with `flex-shrink: 1`: the widths of items with these [basis] widths and min-content
 * [floor]s in [space]. Items that fit keep their basis. Otherwise the overflow is taken from each item in proportion
 * to its basis, and an item that would go below its floor is frozen there and the rest share what is left, as in
 * CSS Flexbox §9.7 (Resolving Flexible Lengths).
 */
internal fun flexShrink(basis: IntArray, floor: IntArray, space: Int): IntArray {
    val widths = basis.copyOf()
    if (basis.sumOf { it.toLong() } <= space) return widths
    val frozen = BooleanArray(basis.size)
    while (true) {
        val free = space - basis.indices.sumOf { if (frozen[it]) widths[it].toLong() else basis[it].toLong() }
        val scaled = basis.indices.sumOf { if (frozen[it]) 0L else basis[it].toLong() }
        if (scaled == 0L || free >= 0) {
            for (i in basis.indices) if (!frozen[i]) widths[i] = basis[i]
            return widths
        }
        var violated = false
        for (i in basis.indices) {
            if (frozen[i]) continue
            val w = basis[i] + (free * basis[i] / scaled).toInt()
            if (w < floor[i]) {
                widths[i] = floor[i]
                frozen[i] = true
                violated = true
            } else {
                widths[i] = w
            }
        }
        if (!violated) return widths
    }
}
