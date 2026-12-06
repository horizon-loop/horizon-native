package com.horizonloop.a2ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.horizon.MobileSheet
import com.horizonloop.mobile.HzCard
import com.horizonloop.mobile.HzSegmented
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.hzClickable
import com.horizonloop.mobile.tokens.HzTokens

// Basic Catalog layout views: Row, Column, List, Card, Tabs, Modal, Divider.

/** The HorizonUI `gap` step (0 1 2 3 4 6 8, 4dp each) on the phone's spacing scale; [defaultStep] when unset. */
internal fun HzProps.gap(defaultStep: Double): Dp = ((number("gap") ?: defaultStep).coerceIn(0.0, 8.0) * 4).dp

/** A child's `weight` (its share of a Row's width or a Column's height), when it sets a positive one. */
private fun A2uiComponentScope.weightOf(child: A2uiChild): Float? =
    peek(child)?.number("weight")?.toFloat()?.takeIf { it > 0f }

/**
 * `Row` on the phone, `gap` on the 4dp step scale (default 2): a row made only of buttons is the shared button bar;
 * `wrap` flows onto new lines; weighted children share the width; any other row that does not fit on one line stacks.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun A2uiComponentScope.MobileRow(props: HzProps, modifier: Modifier) {
    val children = props.children()
    val justify = props.string("justify") ?: "start"
    val align = props.string("align") ?: "stretch"
    val gap = props.gap(2.0)
    val vertical = when (align) {
        "center" -> Alignment.CenterVertically
        "end" -> Alignment.Bottom
        else -> Alignment.Top
    }
    val weights = children.map { weightOf(it) }
    when {
        children.size > 1 && children.all { peek(it)?.component == "Button" } -> ButtonBar(children, modifier)
        props.flag("wrap") -> FlowRow(
            modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(gap),
            verticalArrangement = Arrangement.spacedBy(gap),
            itemVerticalAlignment = vertical,
        ) { children.forEach { HzChild(it) } }
        // Weights share a bounded width; in a horizontally scrolling parent the row lays out as unweighted.
        weights.any { it != null } -> BoxWithConstraints(modifier.fillMaxWidth()) {
            if (!constraints.hasBoundedWidth) {
                FitsOrStacks(gap, justify, align, Modifier) { children.forEach { HzChild(it) } }
                return@BoxWithConstraints
            }
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = rowArrangement(justify, gap),
                verticalAlignment = vertical,
            ) {
                children.forEachIndexed { i, child ->
                    val weight = weights[i]
                    HzChild(child, if (weight != null) Modifier.weight(weight) else Modifier)
                }
            }
        }
        else -> FitsOrStacks(gap, justify, align, modifier) { children.forEach { HzChild(it) } }
    }
}

private fun rowArrangement(justify: String, gap: Dp): Arrangement.Horizontal = when (justify) {
    "center" -> Arrangement.spacedBy(gap, Alignment.CenterHorizontally)
    "end" -> Arrangement.spacedBy(gap, Alignment.End)
    "spaceBetween" -> Arrangement.SpaceBetween
    "spaceAround" -> Arrangement.SpaceAround
    "spaceEvenly" -> Arrangement.SpaceEvenly
    else -> Arrangement.spacedBy(gap)
}

/**
 * The children side by side (placed by [justify], aligned by [align]) when their widths fit the row, else stacked
 * full width, at least 8dp apart (the iOS renderer's `ViewThatFits`).
 */
@Composable
private fun FitsOrStacks(gap: Dp, justify: String, align: String, modifier: Modifier, content: @Composable () -> Unit) {
    Layout(content, modifier) { measurables, constraints ->
        val loose = constraints.copy(minWidth = 0, minHeight = 0)
        val placeables = measurables.map { it.measure(loose) }
        val spacing = gap.roundToPx()
        val n = placeables.size
        val total = placeables.sumOf { it.width } + spacing * (n - 1).coerceAtLeast(0)
        if (!constraints.hasBoundedWidth || total <= constraints.maxWidth) {
            val width = if (constraints.hasBoundedWidth && justify != "start" && justify != "stretch") {
                constraints.maxWidth
            } else {
                total.coerceAtLeast(constraints.minWidth)
            }
            val height = (placeables.maxOfOrNull { it.height } ?: 0).coerceAtLeast(constraints.minHeight)
            val free = (width - total).coerceAtLeast(0)
            val (start, between) = when (justify) {
                "center" -> free / 2 to spacing
                "end" -> free to spacing
                "spaceBetween" -> 0 to if (n > 1) spacing + free / (n - 1) else spacing
                "spaceAround" -> if (n > 0) (free / n / 2) to spacing + free / n else 0 to spacing
                "spaceEvenly" -> (free / (n + 1)) to spacing + free / (n + 1)
                else -> 0 to spacing
            }
            layout(width, height) {
                var x = start
                for (p in placeables) {
                    val y = when (align) {
                        "center" -> (height - p.height) / 2
                        "end" -> height - p.height
                        else -> 0
                    }
                    p.place(x, y)
                    x += p.width + between
                }
            }
        } else {
            val stackGap = maxOf(spacing, 8.dp.roundToPx())
            val width = constraints.maxWidth
            val height = placeables.sumOf { it.height } + stackGap * (n - 1).coerceAtLeast(0)
            layout(width, height) {
                var y = 0
                for (p in placeables) {
                    p.place(0, y)
                    y += p.height + stackGap
                }
            }
        }
    }
}

/**
 * `Column`: the children top to bottom on the gap scale (default 2), stretched full width unless aligned; weighted
 * children share the height the column is given.
 */
@Composable
internal fun A2uiComponentScope.MobileColumn(props: HzProps, modifier: Modifier) {
    val gap = props.gap(2.0)
    val arrangement = when (props.string("justify")) {
        "center" -> Arrangement.spacedBy(gap, Alignment.CenterVertically)
        "end" -> Arrangement.spacedBy(gap, Alignment.Bottom)
        "spaceBetween" -> Arrangement.SpaceBetween
        "spaceAround" -> Arrangement.SpaceAround
        "spaceEvenly" -> Arrangement.SpaceEvenly
        else -> Arrangement.spacedBy(gap)
    }
    // A2UI lays a column's children out stretched unless `align` says otherwise.
    StackColumn(props.children(), arrangement, props.string("align") ?: "stretch", modifier, weighted = true)
}

@Composable
private fun A2uiComponentScope.StackColumn(
    children: List<A2uiChild>,
    arrangement: Arrangement.Vertical,
    align: String,
    modifier: Modifier,
    weighted: Boolean,
) {
    val horizontal = when (align) {
        "center" -> Alignment.CenterHorizontally
        "end" -> Alignment.End
        else -> Alignment.Start
    }
    val weights = children.map { if (weighted) weightOf(it) else null }
    val column: @Composable (Modifier, Boolean) -> Unit = { m, useWeights ->
        Column(m.fillMaxWidth(), verticalArrangement = arrangement, horizontalAlignment = horizontal) {
            children.forEachIndexed { i, child ->
                val weight = weights[i]?.takeIf { useWeights }
                HzChild(
                    child,
                    Modifier
                        .then(if (align == "stretch") Modifier.fillMaxWidth() else Modifier)
                        .then(if (weight != null) Modifier.weight(weight) else Modifier),
                )
            }
        }
    }
    if (weights.all { it == null }) {
        column(modifier, false)
        return
    }
    // Weights share a bounded height (a fixed-height parent); in a scrolling surface the column lays out unweighted.
    BoxWithConstraints(modifier.fillMaxWidth()) {
        val bounded = constraints.hasBoundedHeight
        column(if (bounded) Modifier.fillMaxHeight() else Modifier, bounded)
    }
}

/** `List`: the children 8dp apart, top to bottom, or side by side scrolling horizontally. */
@Composable
internal fun A2uiComponentScope.MobileList(props: HzProps, modifier: Modifier) {
    val align = props.string("align") ?: "stretch"
    val children = props.children()
    if (props.string("direction") != "horizontal") {
        StackColumn(children, Arrangement.spacedBy(HzTheme.space.sm), align, modifier, weighted = false)
        return
    }
    Row(
        modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
        verticalAlignment = when (align) {
            "center" -> Alignment.CenterVertically
            "end" -> Alignment.Bottom
            else -> Alignment.Top
        },
    ) { children.forEach { HzChild(it) } }
}

/**
 * `Card`: a flat `HzCard` with the HorizonUI header (title, description, trailing actions), the child and a footer.
 * Interactive cards press like rows. Inside another card it draws no second card, only its content.
 */
@Composable
internal fun A2uiComponentScope.MobileCard(props: HzProps, modifier: Modifier) {
    // Text stays at least 16 from the card edge, so `sm` pads like `md`.
    val padding = when (props.string("padding")) {
        "none" -> 0.dp
        "lg" -> HzTheme.space.xl
        else -> HzTheme.space.lg
    }
    val interactive = props.flag("interactive") && props.hasAction("onClick")
    val disabled = props.flag("disabled")
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val m = modifier
        .then(if (interactive) Modifier.hzClickable(shape, enabled = !disabled) { props.perform("onClick") } else Modifier)
        .then(if (disabled) Modifier.alpha(0.5f) else Modifier)
    val body: @Composable () -> Unit = {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.lg)) {
            CardHeader(props)
            props.child("child")?.let { HzChild(it, Modifier.fillMaxWidth()) }
            props.child("footer")?.let { HzChild(it) }
        }
    }
    if (LocalCardInset.current != null) {
        Box(m) { body() }
    } else {
        HzCard(m.fillMaxWidth(), contentPadding = PaddingValues(padding)) {
            CompositionLocalProvider(LocalCardInset provides padding) { body() }
        }
    }
}

@Composable
private fun A2uiComponentScope.CardHeader(props: HzProps) {
    val title = props.string("title")
    val description = props.string("description")
    val actions = props.child("actions")
    if (title == null && description == null && actions == null) return
    Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            if (title != null) {
                HzText(title, Modifier.semantics { heading() }, style = HzType.navTitle, color = HzTheme.colors.fg)
            }
            if (description != null) Caption(description)
        }
        if (actions != null) HzChild(actions)
    }
}

/** `Tabs`: `HzSegmented` (pill) or text tabs over a hairline with an ink underline (underline). */
@Composable
internal fun A2uiComponentScope.MobileTabs(props: HzProps, modifier: Modifier) {
    val tabs = props.list("tabs").map { tab ->
        val entry = tab as? Map<*, *>
        (entry?.get("title") as? String).orEmpty() to (entry?.get("child") as? String)
    }
    var selection by remember { mutableIntStateOf(0) }
    val style = if (props.string("size") == "sm") HzType.chip else HzType.subheadStrong
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.lg)) {
        if (props.string("variant") == "underline") {
            val hair = HzTheme.colors.hair
            Row(
                Modifier.fillMaxWidth().drawBehind {
                    drawRect(hair, Offset(0f, size.height - 1.dp.toPx()), size.copy(height = 1.dp.toPx()))
                },
                horizontalArrangement = Arrangement.spacedBy(HzTheme.space.xl),
            ) {
                tabs.forEachIndexed { index, (title, _) ->
                    val on = index == selection
                    val ink = HzTheme.colors.fg
                    Box(
                        Modifier
                            .heightIn(min = HzTheme.size.minTarget)
                            .semantics { role = Role.Tab; selected = on }
                            .hzClickable(null, role = Role.Tab) { selection = index }
                            .drawBehind {
                                if (on) {
                                    val h = 2.dp.toPx()
                                    drawRoundRect(ink, Offset(0f, size.height - h), size.copy(height = h), CornerRadius(h / 2))
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        HzText(title, style = style, color = if (on) HzTheme.colors.fg else HzTheme.colors.muted, maxLines = 1)
                    }
                }
            }
        } else {
            HzSegmented(tabs.map { it.first }, selection, { selection = it }, textStyle = style)
        }
        tabs.getOrNull(selection)?.second?.let { HzChild(it, Modifier.fillMaxWidth()) }
    }
}

/**
 * `Modal`: the trigger in place; an action from it (a Button in the trigger) also opens the content in a Horizon
 * bottom sheet.
 */
@Composable
internal fun A2uiComponentScope.MobileModal(props: HzProps, modifier: Modifier) {
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        ProvideA2uiActionInterceptor(onIntercept = { _, _ -> open = true; false }) {
            props.child("trigger")?.let { HzChild(it) }
        }
    }
    MobileSheet(visible = open, onDismiss = { open = false }) {
        CompositionLocalProvider(LocalCardInset provides null, LocalFillButtons provides false) {
            props.child("content")?.let { HzChild(it, Modifier.fillMaxWidth()) }
        }
    }
}

/**
 * `Divider`: the hairline (dashed when asked); a label turns it into the mono caps section label with the line
 * running on after it.
 */
@Composable
internal fun A2uiComponentScope.MobileDivider(props: HzProps, modifier: Modifier) {
    val hair = HzTheme.colors.hair
    val dashed = props.string("variant") == "dashed"
    val label = props.string("label")
    when {
        props.string("axis") == "vertical" ->
            Box(modifier.width(1.dp).fillMaxHeight().heightIn(min = 16.dp).background(hair))
        !label.isNullOrEmpty() -> Row(
            modifier.fillMaxWidth().padding(start = 4.dp, top = HzTheme.space.sm),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzText(
                label.uppercase(),
                Modifier.semantics { heading() },
                style = HzType.sectionLabel,
                color = HzTheme.colors.muted,
                maxLines = 1,
            )
            DividerLine(Modifier.weight(1f), dashed)
        }
        else -> DividerLine(modifier.fillMaxWidth(), dashed)
    }
}

@Composable
private fun DividerLine(modifier: Modifier, dashed: Boolean) {
    val hair = HzTheme.colors.hair
    if (dashed) {
        Canvas(modifier.height(1.dp)) {
            val dash = 4.dp.toPx()
            drawLine(
                hair, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), 1.dp.toPx(),
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash, dash)),
            )
        }
    } else {
        Box(modifier.height(1.dp).background(hair, CircleShape))
    }
}
