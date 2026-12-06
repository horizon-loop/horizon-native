package com.horizonloop.mobile

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.ParentDataModifierNode
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.mobile.tokens.HzTokens
import androidx.compose.ui.Modifier.Node as ModifierNode

/** Flat card: ring and lit edge only, radius 16, 16 inside. */
@Composable
fun HzCard(
    modifier: Modifier = Modifier,
    contentPadding: PaddingValues = PaddingValues(HzTheme.space.lg),
    content: @Composable ColumnScope.() -> Unit,
) {
    val shape = RoundedCornerShape(HzTheme.radius.card)
    Column(modifier.hzDepth(HzTheme.depths.card, shape).clip(shape).padding(contentPadding), content = content)
}

/**
 * A card of rows. Rows after the first get a hairline on their top edge, starting at their text (60 with a lead
 * tile, 16 without, see [hzSeparatorInset]); content is clipped to the card.
 */
@Composable
fun HzListGroup(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val hair = HzTheme.colors.hair
    val defaultInset = HzTheme.space.lg
    val tops = remember { SeparatorLines() }
    Layout(
        content = content,
        modifier = modifier
            .hzDepth(HzTheme.depths.card, shape)
            .clip(shape)
            .drawWithContent {
                drawContent()
                val h = 1.dp.toPx()
                for ((y, inset) in tops.lines) {
                    if (inset == Dp.Unspecified) continue
                    val x = inset.toPx()
                    drawRect(hair, Offset(x, y), Size(size.width - x, h))
                }
            },
    ) { measurables, constraints ->
        val loose = constraints.copy(minHeight = 0)
        val placeables = measurables.map { it.measure(loose) }
        val width = if (constraints.hasBoundedWidth) constraints.maxWidth else placeables.maxOfOrNull { it.width } ?: 0
        val height = placeables.sumOf { it.height }.coerceIn(constraints.minHeight, constraints.maxHeight)
        layout(width, height) {
            var y = 0
            val lines = ArrayList<Pair<Float, Dp>>()
            placeables.forEachIndexed { i, p ->
                if (i > 0) lines += y.toFloat() to ((measurables[i].parentData as? SeparatorInset)?.inset ?: defaultInset)
                p.place(0, y)
                y += p.height
            }
            tops.lines = lines
        }
    }
}

private class SeparatorLines {
    var lines: List<Pair<Float, Dp>> = emptyList()
}

private class SeparatorInset(val inset: Dp)

/**
 * Where the hairline above this item of an [HzListGroup] starts ([HzRow] sets it itself); [Dp.Unspecified] for
 * none (an item that draws its own rule, like [HzDiffHunk]).
 */
fun Modifier.hzSeparatorInset(inset: Dp): Modifier = this then SeparatorInsetElement(inset)

private data class SeparatorInsetElement(val inset: Dp) : ModifierNodeElement<SeparatorInsetNode>() {
    override fun create() = SeparatorInsetNode(inset)
    override fun update(node: SeparatorInsetNode) {
        node.inset = inset
    }
}

private class SeparatorInsetNode(var inset: Dp) : ModifierNode(), ParentDataModifierNode {
    override fun Density.modifyParentData(parentData: Any?): Any = SeparatorInset(inset)
}

enum class HzLeadTint { Neutral, Ok, Risk, Accent, Ai }

/** The 32 (radius 10) icon tile that leads a row; 44 (radius 14) when [large]. */
@Composable
fun HzRowLead(icon: ImageVector, modifier: Modifier = Modifier, tint: HzLeadTint = HzLeadTint.Neutral, large: Boolean = false) {
    val c = HzTheme.colors
    val (bg, fg) = when (tint) {
        HzLeadTint.Neutral -> c.hover to c.fg
        HzLeadTint.Ok -> c.okTint to c.okFg
        HzLeadTint.Risk -> c.riskTint to c.riskFg
        HzLeadTint.Accent -> c.accentTint to c.accentText
        HzLeadTint.Ai -> c.aiTint to c.ai2
    }
    val side = if (large) HzTheme.size.leadLarge else HzTheme.size.rowLead
    val radius = if (large) HzTheme.radius.leadLarge else HzTheme.radius.rowLead
    Box(
        modifier.size(side).background(bg, RoundedCornerShape(radius)),
        contentAlignment = Alignment.Center,
    ) {
        HzIcon(icon, size = if (large) HzTheme.size.icon else HzTheme.size.iconSmall, tint = fg)
    }
}

/**
 * A list row: at least 56 tall, 8/16 padding, 12 between lead, text and trailing; one-line content is centred by
 * height. [below] adds content under the subtitle (a progress bar, …).
 */
@Composable
fun HzRow(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    lead: (@Composable () -> Unit)? = null,
    trailing: (@Composable RowScope.() -> Unit)? = null,
    chevron: Boolean = false,
    chevronIcon: ImageVector = HzIcons.ChevronRight,
    onClick: (() -> Unit)? = null,
    titleStyle: TextStyle = HzType.bodyStrong,
    subtitleStyle: TextStyle = HzType.footnote,
    titleColor: Color = Color.Unspecified,
    below: (@Composable ColumnScope.() -> Unit)? = null,
) {
    HzRowLayout(
        modifier = modifier
            .hzSeparatorInset(if (lead != null) HzTheme.space.lg + HzTheme.size.rowLead + HzTheme.space.md else HzTheme.space.lg)
            .then(if (onClick != null) Modifier.hzClickable(null, onClick = onClick) else Modifier),
        lead = lead,
        chevron = chevron,
        chevronIcon = chevronIcon,
        trailing = trailing,
    ) {
        HzText(title, style = titleStyle, color = titleColor, maxLines = 1)
        if (subtitle != null) HzText(subtitle, style = subtitleStyle, color = HzTheme.colors.muted, maxLines = 1)
        below?.invoke(this)
    }
}

/** A row whose whole 56pt height toggles its [HzSwitch]. */
@Composable
fun HzSwitchRow(
    title: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    lead: (@Composable () -> Unit)? = null,
    titleStyle: TextStyle = HzType.bodyStrong,
) {
    HzRowLayout(
        modifier = modifier
            .hzSeparatorInset(if (lead != null) HzTheme.space.lg + HzTheme.size.rowLead + HzTheme.space.md else HzTheme.space.lg)
            .hzToggleable(checked, null) { hzSelectionHaptic(); onCheckedChange(it) },
        lead = lead,
        chevron = false,
        trailing = { HzSwitch(checked, null) },
    ) {
        HzText(title, style = titleStyle, maxLines = 1)
    }
}

/** The shared row frame: lead, a flexible text column, trailing, chevron. */
@Composable
fun HzRowLayout(
    modifier: Modifier = Modifier,
    lead: (@Composable () -> Unit)? = null,
    chevron: Boolean = false,
    chevronIcon: ImageVector = HzIcons.ChevronRight,
    trailing: (@Composable RowScope.() -> Unit)? = null,
    text: @Composable ColumnScope.() -> Unit,
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .testTag(HzTags.Tray)
            .heightIn(min = HzTheme.size.row)
            .padding(horizontal = HzTheme.space.lg, vertical = HzTheme.space.sm),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (lead != null) Box(Modifier.testTag(HzTags.Key)) { lead() }
        Column(Modifier.weight(1f).testTag(HzTags.Key), content = text)
        if (trailing != null) Row(
            Modifier.testTag(HzTags.Key),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
            verticalAlignment = Alignment.CenterVertically,
        ) { trailing() }
        if (chevron) HzIcon(chevronIcon, Modifier.testTag(HzTags.Key), size = HzTheme.size.iconSmall, tint = HzTheme.colors.muted)
    }
}
