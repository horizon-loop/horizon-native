package com.horizonloop.a2ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.isSpecified
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.mobile.HzIcon
import com.horizonloop.mobile.HzIcons
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.LocalHzContentColor
import com.horizonloop.mobile.hzDepth
import com.horizonloop.mobile.tokens.HzTokens

// Phone helpers shared by the Basic Catalog views and the HorizonUI views (package `horizon`): the Compose
// counterparts of the iOS renderer's MobileFieldFrame, MobileNamedIcon, MobileCaption, MobileSpinner,
// MobileCheckMark, MobileButtonBar and the `mobileCardInset` / `mobileFillButtons` environment values.

/** The content padding of the Card being drawn (null outside a card): a nested Card draws no second card. */
internal val LocalCardInset = compositionLocalOf<Dp?> { null }

/** Inside a button bar: buttons fill their column. */
internal val LocalFillButtons = compositionLocalOf { false }

/** Field label (footnote, muted) and the first failing check (caption, risk) around an input. */
@Composable
internal fun FieldFrame(
    label: String?,
    error: String?,
    modifier: Modifier = Modifier,
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
        if (!label.isNullOrEmpty()) HzText(label, style = HzType.footnote, color = HzTheme.colors.muted)
        content()
        if (error != null) HzText(error, style = HzType.caption, color = HzTheme.colors.risk)
    }
}

/** The kit glyphs that stand for HorizonUI icon names (the rest come from [A2uiIcons]). */
private val kitIcons = mapOf(
    "Activity" to { HzIcons.Activity }, "Warning" to { HzIcons.TriangleAlert }, "ArrowLeft" to { HzIcons.ChevronLeft },
    "ChevronLeft" to { HzIcons.ChevronLeft }, "Bell" to { HzIcons.Bell }, "Bot" to { HzIcons.Bot },
    "Agent" to { HzIcons.Bot }, "GitBranch" to { HzIcons.GitBranch }, "Check" to { HzIcons.Check },
    "Success" to { HzIcons.CircleCheck }, "ChevronDown" to { HzIcons.ChevronDown },
    "ChevronRight" to { HzIcons.ChevronRight }, "Paperclip" to { HzIcons.Paperclip }, "Clock" to { HzIcons.Clock },
    "Eye" to { HzIcons.Eye }, "File" to { HzIcons.FileCode }, "FileCode" to { HzIcons.FileCode },
    "FileText" to { HzIcons.FileText }, "Filter" to { HzIcons.Filter }, "Settings" to { HzIcons.Settings },
    "Inbox" to { HzIcons.Inbox }, "Info" to { HzIcons.Info }, "Moon" to { HzIcons.Moon },
    "MoreHorizontal" to { HzIcons.More }, "Pause" to { HzIcons.Pause }, "Plus" to { HzIcons.Plus },
    "Refresh" to { HzIcons.RotateCcw }, "Rerun" to { HzIcons.RotateCcw }, "Rocket" to { HzIcons.Rocket },
    "Loader" to { HzIcons.Loader }, "Search" to { HzIcons.Search }, "ShieldCheck" to { HzIcons.ShieldCheck },
    "ShieldAlert" to { HzIcons.ShieldAlert }, "Sparkles" to { HzIcons.Sparkle }, "Sparkle" to { HzIcons.Sparkle },
    "Terminal" to { HzIcons.Terminal }, "Close" to { HzIcons.X }, "X" to { HzIcons.X },
    "Error" to { HzIcons.CircleX },
)

/**
 * A HorizonUI icon name (`GitBranch` or `gitBranch`) or a Basic Catalog name: the kit's own glyph when it has one,
 * else the Lucide outline from [A2uiIcons] (the `help` mark for unknown names).
 */
internal fun namedVector(name: String): ImageVector {
    val kit = kitIcons[name] ?: kitIcons[name.replaceFirstChar { it.uppercase() }]
    return kit?.invoke() ?: A2uiIcons.namedOrHelp(name)
}

/** [namedVector] drawn in [tint] (unspecified = the content colour). */
@Composable
internal fun NamedIcon(
    name: String,
    modifier: Modifier = Modifier,
    size: Dp = HzTheme.size.icon,
    tint: Color = Color.Unspecified,
) {
    HzIcon(namedVector(name), modifier, size = size, tint = if (tint.isSpecified) tint else LocalHzContentColor.current)
}

/** Muted footnote text with inline Markdown. */
@Composable
internal fun Caption(text: String, modifier: Modifier = Modifier) {
    val colors = HzTheme.colors
    HzText(A2uiMarkdown.inline(text, colors), modifier, style = HzType.footnote, color = colors.muted)
}

/** The kit's busy mark: the `Loader` arc, turning. */
@Composable
internal fun Spinner(size: Dp, modifier: Modifier = Modifier) {
    val turn = rememberInfiniteTransition(label = "spinner")
    val angle = turn.animateFloat(
        initialValue = 0f,
        targetValue = 360f,
        animationSpec = infiniteRepeatable(tween(900, easing = LinearEasing), RepeatMode.Restart),
        label = "angle",
    )
    HzIcon(
        HzIcons.Loader,
        modifier.semantics { contentDescription = "Loading" }.rotate(angle.value),
        size = size,
    )
}

/** The 22pt check box: sunken when off, ink with a check when on. */
@Composable
internal fun CheckMark(on: Boolean, modifier: Modifier = Modifier) {
    val shape = RoundedCornerShape(7.dp)
    val colors = HzTheme.colors
    Box(
        modifier
            .size(22.dp)
            .then(if (on) Modifier.background(colors.fg, shape) else Modifier.hzDepth(HzTheme.depths.sunken, shape)),
        contentAlignment = Alignment.Center,
    ) {
        if (on) HzIcon(HzIcons.Check, size = HzTheme.size.iconXSmall, tint = colors.onInk)
    }
}

private val MainVariants = setOf("primary", "accent", "danger", "ai")

/**
 * Buttons sharing a bar: equal widths side by side when the widest label fits, else stacked full width with the
 * primary (or accent, danger, ai) first.
 */
@Composable
internal fun A2uiComponentScope.ButtonBar(children: List<A2uiChild>, modifier: Modifier = Modifier) {
    val order = children.map { if (peek(it)?.string("variant") in MainVariants) 0 else 1 }
    val gap = HzTheme.space.sm
    CompositionLocalProvider(LocalFillButtons provides true) {
        Layout(
            content = {
                for (child in children) {
                    Box { HzChild(child) }
                }
            },
            modifier = modifier.fillMaxWidth(),
        ) { measurables, constraints ->
            val width = constraints.maxWidth
            val spacing = gap.roundToPx()
            val n = measurables.size
            val widest = measurables.maxOfOrNull { it.maxIntrinsicWidth(Constraints.Infinity) } ?: 0
            val column = if (n > 0) (width - spacing * (n - 1)) / n else 0
            if (n > 0 && widest <= column) {
                val placeables = measurables.map { it.measure(Constraints.fixedWidth(column)) }
                val height = placeables.maxOf { it.height }
                layout(width, height) {
                    placeables.forEachIndexed { i, p -> p.place((column + spacing) * i, (height - p.height) / 2) }
                }
            } else {
                val placeables = measurables.map { it.measure(Constraints.fixedWidth(width)) }
                val sequence = placeables.indices.sortedWith(compareBy({ order[it] }, { it }))
                val height = placeables.sumOf { it.height } + spacing * (n - 1).coerceAtLeast(0)
                layout(width, height) {
                    var y = 0
                    for (i in sequence) {
                        placeables[i].place(0, y)
                        y += placeables[i].height + spacing
                    }
                }
            }
        }
    }
}
