package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/**
 * One model tier (web `ModelOption`): its [name], an optional [badge], a [description], the [context] size and
 * [speed] / [intelligence] meters from 1 to 3.
 */
data class HzModelOption(
    val id: String,
    val name: String,
    val description: String? = null,
    val context: String? = null,
    val badge: String? = null,
    val speed: Int? = null,
    val intelligence: Int? = null,
)

/** The three Apollo tiers (web `DEFAULT_MODELS`). */
val HzDefaultModels: List<HzModelOption> = listOf(
    HzModelOption("apollo-deep", "Apollo Deep", "Hardest refactors and long investigations", "200K", "Most capable", 1, 3),
    HzModelOption("apollo-balanced", "Apollo Balanced", "Everyday edits, reviews and tests", "200K", null, 2, 2),
    HzModelOption("apollo-fast", "Apollo Fast", "Quick questions and small fixes", "128K", "Fastest", 3, 1),
)

/** Test tags of the model picker. */
object HzModelPickerTags {
    const val List = "hz-model-list"
    const val Option = "hz-model-option"
}

/** Three 6px dots after a label, [n] filled in `fg-muted`, the rest `groove` (web `Meter`). */
@Composable
private fun Meter(label: String, n: Int) {
    val c = HzTheme.colors
    Row(
        Modifier.semantics { contentDescription = "$label $n of 3" },
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzText(label, step = HzType.xs, color = c.fgSubtle, maxLines = 1)
        Row(horizontalArrangement = Arrangement.spacedBy(2.dp)) {
            for (i in 1..3) {
                Box(
                    Modifier.size(6.dp).then(
                        if (i <= n) Modifier.background(c.fgMuted, CircleShape) else Modifier.background(HzTheme.gradients.groove.brush(), CircleShape),
                    ),
                )
            }
        }
    }
}

/**
 * The tier list (web `ModelList`): rows 2 apart, each a tray option (key radius, 10 / 8 padding) of the name (medium)
 * with its badge and a check on the current tier, the description (`sm` muted) and a meta row (context, Speed, Depth,
 * 12 apart). The active row is raised like a keycap; the pointer activates the row under it. Keys: Up/Down (no wrap),
 * Home/End, Enter or Space chooses. It starts on the current tier.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun HzModelList(models: List<HzModelOption>, current: String, onChoose: (String) -> Unit, modifier: Modifier = Modifier) {
    val c = HzTheme.colors
    var active by remember(models, current) { mutableStateOf(maxOf(0, models.indexOfFirst { it.id == current })) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
    val shape = RoundedCornerShape(HzTheme.radius.key)
    Column(
        modifier
            .testTag(HzModelPickerTags.List)
            .focusRequester(focus)
            .focusable()
            .onKeyEvent { e ->
                if (!e.plainDown()) return@onKeyEvent false
                when (e.key) {
                    Key.DirectionDown -> active = minOf(models.lastIndex, active + 1)
                    Key.DirectionUp -> active = maxOf(0, active - 1)
                    Key.MoveHome -> active = 0
                    Key.MoveEnd -> active = models.lastIndex
                    Key.Enter, Key.NumPadEnter, Key.Spacebar -> models.getOrNull(active)?.let { onChoose(it.id) }
                    else -> return@onKeyEvent false
                }
                true
            }
            .semantics { contentDescription = "Model" },
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        models.forEachIndexed { i, m ->
            val source = remember { MutableInteractionSource() }
            val hovered by source.collectIsHoveredAsState()
            LaunchedEffect(hovered) { if (hovered) active = i }
            Column(
                Modifier
                    .testTag(HzModelPickerTags.Option)
                    .fillMaxWidth()
                    .then(if (i == active) Modifier.hzDepth(HzTheme.shadows.key, shape, HzTheme.gradients.key) else Modifier)
                    .hoverable(source)
                    .clickable(source, indication = null) { onChoose(m.id) }
                    .semantics { selected = m.id == current }
                    .padding(horizontal = 10.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    HzText(m.name, step = HzType.md, color = c.fg, weight = HzType.medium, maxLines = 1)
                    if (m.badge != null) HzBadge(m.badge, tone = HzTone.Neutral, size = HzBadgeSize.Sm)
                    Spacer(Modifier.weight(1f))
                    if (m.id == current) HzIcon(HzIcons.Check, size = 14.dp, color = c.fg)
                }
                if (m.description != null) HzText(m.description, step = HzType.sm, color = c.fgMuted)
                if (m.context != null || m.speed != null || m.intelligence != null) {
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp), itemVerticalAlignment = Alignment.CenterVertically) {
                        if (m.context != null) HzText("${m.context} context", step = HzType.xs, color = c.fgSubtle, tabular = true, maxLines = 1)
                        if (m.speed != null) Meter("Speed", m.speed)
                        if (m.intelligence != null) Meter("Depth", m.intelligence)
                    }
                }
            }
        }
    }
}

/**
 * Chooses the model tier (web `ai/ModelPicker.tsx`): a keycap button (a small ghost one when [compact], for toolbars)
 * with the chosen tier's name and a chevron, opening a 300 wide popover (6 padding) below it (above when compact) with
 * the [HzModelList]. Choosing closes it. [value] / [open] control it, else [defaultValue] / [defaultOpen].
 */
@Composable
fun HzModelPicker(
    modifier: Modifier = Modifier,
    models: List<HzModelOption> = HzDefaultModels,
    value: String? = null,
    defaultValue: String = "apollo-deep",
    onValueChange: (String) -> Unit = {},
    open: Boolean? = null,
    defaultOpen: Boolean = false,
    onOpenChange: (Boolean) -> Unit = {},
    compact: Boolean = false,
    enabled: Boolean = true,
) {
    var ownValue by remember { mutableStateOf(defaultValue) }
    var ownOpen by remember { mutableStateOf(defaultOpen) }
    val current = value ?: ownValue
    val isOpen = open ?: ownOpen
    val setOpen = { v: Boolean -> if (open == null) ownOpen = v; onOpenChange(v) }
    val selected = models.firstOrNull { it.id == current } ?: models.firstOrNull()
    HzPopover(
        open = isOpen,
        onOpenChange = setOpen,
        trigger = { toggle ->
            HzButton(
                selected?.name ?: "Model",
                toggle,
                modifier,
                variant = if (compact) HzButtonVariant.Ghost else HzButtonVariant.Secondary,
                size = if (compact) HzSize.Sm else HzSize.Md,
                enabled = enabled,
                trailing = { HzIcon(HzIcons.ChevronDown) },
            )
        },
        side = if (compact) HzSide.Top else HzSide.Bottom,
        align = HzAlign.Start,
        width = 300.dp,
        contentDescription = "Model",
        padding = 6.dp,
    ) {
        HzModelList(models, selected?.id.orEmpty(), { id ->
            if (value == null) ownValue = id
            onValueChange(id)
            setOpen(false)
        })
    }
}
