package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzTextStep

/** Web `PlanItem` `status`. */
enum class HzPlanStatus(val text: String) {
    Pending("Pending"), Active("In progress"), Done("Done"), Skipped("Skipped"), Failed("Failed"),
}

/** One step of an [HzPlanChecklist] (web `PlanItem`); [children] are sub-steps (list variant only). */
data class HzPlanItem(
    val id: String,
    val label: String,
    val status: HzPlanStatus = HzPlanStatus.Pending,
    val detail: String? = null,
    val children: List<HzPlanItem> = emptyList(),
)

/** Web `PlanChecklist` `variant`. */
enum class HzPlanVariant { List, Capsules }

/** Test tags of plan checklists: every step (row or capsule) is tagged [Step]. */
object HzPlanChecklistTags {
    const val Step = "hz-plan-step"
}

/**
 * A plan as a checklist (web `ai/PlanChecklist.tsx`), 10 between header and steps. The header: a `ListChecks` (16,
 * muted) and the [title] (`base` medium), 6 apart, with "N of M" (`sm` muted, tabular) on the heading's baseline (the
 * icon's bottom edge, as CSS synthesises it), over an xs [HzProgressBar] of the done and skipped steps 6 below (AI
 * while a step is active, else ink). [HzPlanVariant.List]: rows 4 above and below, a 20 status mark 1 down and 10
 * before the label (`base`; pending muted, active shimmering, skipped subtle and struck through) over its detail
 * (`sm` muted); sub-steps hang 4 in from a 1px `line-strong` rail 10 in, 12 after it. [HzPlanVariant.Capsules]: 28
 * high pills (at most 256 wide, 8 / 12 padding, 6 gap, `sm`) tinted by status, wrapping 6 apart. With [onToggle] every
 * step is a button reporting its id (rows tint `hover-2` under the pointer); the host decides what a toggle means.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun HzPlanChecklist(
    items: List<HzPlanItem>,
    modifier: Modifier = Modifier,
    title: String? = null,
    variant: HzPlanVariant = HzPlanVariant.List,
    onToggle: ((String) -> Unit)? = null,
) {
    val c = HzTheme.colors
    val resolved = items.count { it.status == HzPlanStatus.Done || it.status == HzPlanStatus.Skipped }
    val live = items.any { it.status == HzPlanStatus.Active }
    val icon = with(LocalDensity.current) { 16.dp.roundToPx() }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                // `items-baseline`: the heading's first item is the icon, which has no baseline, so CSS uses its
                // bottom edge (the icon is centred in the heading's line).
                Row(
                    Modifier.weight(1f).alignBy { (it.measuredHeight + icon) / 2 }.semantics { heading() },
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    HzIcon(HzIcons.ListChecks, size = 16.dp, color = c.fgMuted)
                    if (title != null) HzText(title, step = HzType.base, color = c.fg, weight = HzType.medium)
                }
                HzText(
                    "$resolved of ${items.size}", Modifier.alignByBaseline(), HzType.sm, c.fgMuted, tabular = true, maxLines = 1,
                )
            }
            HzProgressBar(
                resolved.toFloat(), max = maxOf(1, items.size).toFloat(), tone = if (live) HzProgressTone.Ai else HzProgressTone.Ink,
                size = HzProgressSize.Xs, showValue = false, contentDescription = "${title.orEmpty()} progress".trim(),
            )
        }
        when (variant) {
            HzPlanVariant.List -> Column(Modifier.fillMaxWidth()) {
                for (item in items) key(item.id) { PlanRow(item, 0, onToggle) }
            }
            HzPlanVariant.Capsules -> FlowRow(
                horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                for (item in items) key(item.id) { PlanCapsule(item, onToggle) }
            }
        }
    }
}

/** A step as a button when [onToggle] is set (hover [tint], focus ring), else one merged node; both read "Status: label". */
@Composable
private fun Modifier.planStep(item: HzPlanItem, shape: Shape, tint: Color?, onToggle: ((String) -> Unit)?): Modifier {
    val name = "${item.status.text}: ${item.label}"
    if (onToggle == null) return testTag(HzPlanChecklistTags.Step).semantics(mergeDescendants = true) { contentDescription = name }
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    return testTag(HzPlanChecklistTags.Step)
        .hzFocusRing(look.focused, shape, c.focusRing)
        .clip(shape)
        .then(if (look.hovered && tint != null) Modifier.background(tint) else Modifier)
        .clickable(source, indication = null, role = Role.Button) { onToggle(item.id) }
        .semantics(mergeDescendants = true) { contentDescription = name }
}

@Composable
private fun PlanLabel(item: HzPlanItem, step: HzTextStep, color: Color, maxLines: Int) {
    val c = HzTheme.colors
    when (item.status) {
        HzPlanStatus.Active -> HzAiShimmerText(item.label, step = step, maxLines = maxLines)
        HzPlanStatus.Skipped -> HzText(
            buildAnnotatedString { withStyle(SpanStyle(textDecoration = TextDecoration.LineThrough)) { append(item.label) } },
            step = step, color = c.fgSubtle, maxLines = maxLines,
        )
        else -> HzText(item.label, step = step, color = color, maxLines = maxLines)
    }
}

@Composable
private fun PlanRow(item: HzPlanItem, depth: Int, onToggle: ((String) -> Unit)?) {
    val c = HzTheme.colors
    Column(Modifier.fillMaxWidth()) {
        Row(
            Modifier.fillMaxWidth()
                .planStep(item, RoundedCornerShape(HzTheme.radius.key), c.hover2, onToggle)
                .padding(start = if (depth > 0) 4.dp else 0.dp, top = 4.dp, bottom = 4.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            PlanMark(item.status, Modifier.padding(top = 1.dp))
            Column(Modifier.weight(1f)) {
                PlanLabel(item, HzType.base, if (item.status == HzPlanStatus.Pending) c.fgMuted else c.fg, Int.MAX_VALUE)
                if (item.detail != null) HzText(item.detail, step = HzType.sm, color = c.fgMuted)
            }
        }
        if (item.children.isNotEmpty()) {
            val rail = c.lineStrong
            Column(
                Modifier.padding(start = 10.dp)
                    .drawBehind { drawRect(rail, size = Size(1.dp.toPx(), size.height)) }
                    .padding(start = 13.dp),
            ) {
                for (child in item.children) key(child.id) { PlanRow(child, depth + 1, onToggle) }
            }
        }
    }
}

@Composable
private fun PlanCapsule(item: HzPlanItem, onToggle: ((String) -> Unit)?) {
    val c = HzTheme.colors
    val (fill, fg) = when (item.status) {
        HzPlanStatus.Active -> HzTone.Ai.tint(c) to c.fg
        HzPlanStatus.Done -> HzTone.Success.tint(c) to HzTone.Success.onTint(c)
        HzPlanStatus.Failed -> HzTone.Danger.tint(c) to HzTone.Danger.onTint(c)
        HzPlanStatus.Skipped -> c.hover2 to c.fgSubtle
        HzPlanStatus.Pending -> c.hover2 to c.fgMuted
    }
    Row(
        Modifier.height(28.dp).widthIn(max = 256.dp)
            .background(fill, CircleShape)
            .planStep(item, CircleShape, c.hover, onToggle)
            .padding(start = 8.dp, end = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        PlanMark(item.status, small = true)
        PlanLabel(item, HzType.sm, fg, 1)
    }
}

/** Web `DrawCheck`: the plan's own check (its stroke draws in on the web; at rest here). */
private val PlanCheck = HzIcon("PlanCheck", listOf("M5 12.5 9.5 17 19 7.5"))

/**
 * The round status mark of a plan step (web `Mark`), 20 (16 when [small]): done a `success` disc with a 12 (10)
 * `on-fill` check, active a 16 (14) AI [HzSpinner], failed the `Error` glyph in `danger-fg`, skipped a `line-strong`
 * ring around a `Minus`, pending an empty ring.
 */
@Composable
private fun PlanMark(status: HzPlanStatus, modifier: Modifier = Modifier, small: Boolean = false) {
    val c = HzTheme.colors
    val box = if (small) 16.dp else 20.dp
    val glyph = if (small) 10.dp else 12.dp
    Box(modifier.size(box), contentAlignment = Alignment.Center) {
        when (status) {
            HzPlanStatus.Done -> Box(Modifier.size(box).background(c.success, CircleShape), contentAlignment = Alignment.Center) {
                HzIcon(PlanCheck, size = glyph, color = c.onFill, strokeWidth = 3.5f)
            }
            HzPlanStatus.Active -> HzSpinner(size = if (small) 14.dp else 16.dp, tone = HzSpinnerTone.Ai)
            HzPlanStatus.Failed -> HzIcon(HzIcons.Error, size = box, color = c.dangerFg)
            HzPlanStatus.Skipped -> Box(Modifier.size(box).border(1.dp, c.lineStrong, CircleShape), contentAlignment = Alignment.Center) {
                HzIcon(HzIcons.Minus, size = glyph, color = c.fgSubtle)
            }
            HzPlanStatus.Pending -> Box(Modifier.size(box).border(1.dp, c.lineStrong, CircleShape))
        }
    }
}
