package com.horizonloop.desktop

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** Web `ToolRunData.status`. */
enum class HzToolStatus(val text: String) { Pending("Queued"), Running("Running"), Success("Done"), Error("Failed"), Denied("Denied") }

/** Web `ToolRunData.resultKind`. */
enum class HzToolResultKind { Text, Code, Diff, Json }

/**
 * One tool invocation an agent made (web `ToolRunData`): the [tool] picks the icon (`read_file`, `edit_file`, `bash`,
 * `search`, `web`; anything else a wrench), [title] is its human label; [args] and [result] show when it is opened.
 */
data class HzToolRunData(
    val id: String,
    val tool: String,
    val title: String? = null,
    val status: HzToolStatus,
    val durationMs: Long? = null,
    val args: List<Pair<String, String>> = emptyList(),
    val result: String? = null,
    val resultKind: HzToolResultKind = HzToolResultKind.Text,
    val error: String? = null,
)

/** Web `TOOL_ICON`. */
fun hzToolIcon(tool: String): HzIcon = when (tool) {
    "read_file" -> HzIcons.FileText
    "edit_file" -> HzIcons.Edit
    "bash" -> HzIcons.Terminal
    "search" -> HzIcons.Search
    "web" -> HzIcons.Globe
    else -> HzIcons.Tool
}

/** Test tags of tool runs. */
object HzToolRunTags {
    const val Trigger = "hz-tool-trigger"
    const val Group = "hz-tool-group"
}

/**
 * The `hz-key` look on [shape] for a toggle: the key gradient and shadow, the hover tint, the sunk key-down face while
 * pressed, the focus ring while focused from the keyboard.
 */
@Composable
internal fun Modifier.hzKeyLook(look: HzLook, shape: Shape): Modifier {
    val c = HzTheme.colors
    val d = HzTheme.shadows
    return this
        .hzFocusRing(look.focused, shape, c.focusRing)
        .then(
            if (look.pressed) {
                Modifier.hzDepth(d.keyDown, shape, c.keyDown)
            } else {
                Modifier.hzDepth(d.key, shape, HzTheme.gradients.key, if (look.hovered) c.hover else null)
            },
        )
}

/** Web `StatusMark`: a 12 AI spinner, a 14 check / error / ban in the tone's colour, or a 6 subtle dot (queued). */
@Composable
fun HzToolStatusMark(status: HzToolStatus, modifier: Modifier = Modifier) {
    val c = HzTheme.colors
    when (status) {
        HzToolStatus.Running -> HzSpinner(modifier, 12.dp, HzSpinnerTone.Ai)
        HzToolStatus.Success -> HzIcon(HzIcons.Check, modifier, 14.dp, c.successFg)
        HzToolStatus.Error -> HzIcon(HzIcons.Error, modifier, 14.dp, c.dangerFg)
        HzToolStatus.Denied -> HzIcon(HzIcons.Ban, modifier, 14.dp, c.fgMuted)
        HzToolStatus.Pending -> Box(modifier.size(6.dp).background(c.fgSubtle, CircleShape))
    }
}

/** The collapsible body's motion (web `hz-collapsible-motion`): height and fade over d2, none under reduced motion. */
@Composable
internal fun HzCollapsible(open: Boolean, content: @Composable () -> Unit) {
    val reduced = HzTheme.reducedMotion
    AnimatedVisibility(
        visible = open,
        enter = if (reduced) fadeIn(tween(0)) else expandVertically(tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)) + fadeIn(tween(HzDesktopTokens.Motion.d2Ms)),
        exit = if (reduced) fadeOut(tween(0)) else shrinkVertically(tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)) + fadeOut(tween(HzDesktopTokens.Motion.d1Ms)),
    ) { content() }
}

@Composable
private fun chevronTurn(open: Boolean, degrees: Float = 90f): Float {
    val turn by animateFloatAsState(
        if (open) degrees else 0f,
        tween(if (HzTheme.reducedMotion) 0 else HzDesktopTokens.Motion.d1Ms, easing = HzDesktopTokens.Motion.out),
        label = "chevron",
    )
    return turn
}

/**
 * One tool call as a raised keycap row (web `ai/ToolRun.tsx`): 36 high, key radius, 10 padding, 8 gap, `text-base`:
 * the tool icon (16, muted), the title (shimmering while running), the [HzToolStatusMark], the duration (`sm` subtle,
 * tabular) and a chevron that turns down while open. Opening it (click, Enter or Space) shows, 6 below and 4 in, the
 * arguments (caps "Args", then `sm` mono name / value pairs 12 apart), the error (danger tint) and the result (caps
 * "Result" over an [HzCodeBlock], diff-tinted for a diff, at most 240 high). [open] controls it, else [defaultOpen].
 */
@Composable
fun HzToolRun(
    call: HzToolRunData,
    modifier: Modifier = Modifier,
    open: Boolean? = null,
    defaultOpen: Boolean = false,
    onOpenChange: (Boolean) -> Unit = {},
) {
    var own by remember { mutableStateOf(defaultOpen) }
    val isOpen = open ?: own
    val set = { v: Boolean -> if (open == null) own = v; onOpenChange(v) }
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val shape = RoundedCornerShape(HzTheme.radius.key)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            Modifier
                .testTag(HzToolRunTags.Trigger)
                .fillMaxWidth()
                .height(36.dp)
                .hzKeyLook(look, shape)
                .clickable(source, indication = null, role = Role.Button) { set(!isOpen) }
                .semantics {
                    contentDescription = call.title ?: call.tool
                    stateDescription = "${call.status.text}, ${if (isOpen) "expanded" else "collapsed"}"
                }
                .padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzIcon(hzToolIcon(call.tool), Modifier.testTag(HzTags.Item), 16.dp, c.fgMuted)
            val title = call.title ?: call.tool
            if (call.status == HzToolStatus.Running) {
                HzAiShimmerText(title, Modifier.weight(1f).testTag(HzTags.Item))
            } else {
                HzText(title, Modifier.weight(1f).testTag(HzTags.Item), HzType.base, c.fg, maxLines = 1)
            }
            HzToolStatusMark(call.status, Modifier.testTag(HzTags.Item))
            if (call.durationMs != null) {
                HzText(hzFormatDuration(call.durationMs), Modifier.testTag(HzTags.Item), HzType.sm, c.fgSubtle, tabular = true, maxLines = 1)
            }
            HzIcon(HzIcons.ChevronRight, Modifier.testTag(HzTags.Item).rotate(chevronTurn(isOpen)), 14.dp, c.fgSubtle)
        }
        HzCollapsible(isOpen) {
            Column(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (call.args.isNotEmpty()) {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        HzCaps("Args")
                        HzArgs(call.args)
                    }
                }
                if (call.error != null) {
                    Box(Modifier.fillMaxWidth().background(c.dangerTint, RoundedCornerShape(HzTheme.radius.field)).padding(horizontal = 12.dp, vertical = 8.dp)) {
                        HzText(call.error, step = HzType.sm, color = c.dangerFg)
                    }
                }
                if (!call.result.isNullOrEmpty()) {
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        HzCaps("Result")
                        val lang = when (call.resultKind) {
                            HzToolResultKind.Text -> HzCodeLanguage.Plain
                            HzToolResultKind.Code -> HzCodeLanguage.Kotlin
                            HzToolResultKind.Diff -> HzCodeLanguage.Diff
                            HzToolResultKind.Json -> HzCodeLanguage.Json
                        }
                        HzCodeBlock(call.result, Modifier.fillMaxWidth(), language = lang, maxHeight = 240.dp, label = "Result")
                    }
                }
                if (call.args.isEmpty() && call.error == null && call.result.isNullOrEmpty()) {
                    HzText("No details.", step = HzType.sm, color = c.fgMuted)
                }
            }
        }
    }
}

/** The arguments as a two-column grid (`grid-cols-[auto_minmax(0,1fr)] gap-x-3 gap-y-0.5`, `sm` mono). */
@Composable
private fun HzArgs(args: List<Pair<String, String>>) {
    val c = HzTheme.colors
    Layout({
        for ((k, v) in args) {
            HzText(k, step = HzType.sm, color = c.fgMuted, mono = true, maxLines = 1)
            HzText(v, step = HzType.sm, color = c.fg, mono = true)
        }
    }) { measurables, constraints ->
        val gapX = 12.dp.roundToPx()
        val gapY = 2.dp.roundToPx()
        val keys = measurables.filterIndexed { i, _ -> i % 2 == 0 }.map { it.measure(androidx.compose.ui.unit.Constraints()) }
        val keyW = keys.maxOfOrNull { it.width } ?: 0
        val valueMax = (constraints.maxWidth - keyW - gapX).coerceAtLeast(0)
        val values = measurables.filterIndexed { i, _ -> i % 2 == 1 }.map { it.measure(androidx.compose.ui.unit.Constraints(maxWidth = valueMax)) }
        val rowsH = keys.indices.map { maxOf(keys[it].height, values[it].height) }
        val h = rowsH.sum() + gapY * (rowsH.size - 1).coerceAtLeast(0)
        layout(constraints.maxWidth, h) {
            var y = 0
            keys.indices.forEach {
                keys[it].place(0, y)
                values[it].place(keyW + gapX, y)
                y += rowsH[it] + gapY
            }
        }
    }
}

/**
 * "Used N tools" summary chip that opens to the list of [HzToolRun] rows (web `ToolRunGroup`): a 28 high key pill (10
 * left, 8 right, 6 gap, `sm` medium) with a wrench and a chevron, then `ai` "N in progress" and danger "N failed" badges.
 * Open by default while any call is queued or running; the rows sit 6 apart, 8 below.
 */
@Composable
fun HzToolRunGroup(
    calls: List<HzToolRunData>,
    modifier: Modifier = Modifier,
    open: Boolean? = null,
    defaultOpen: Boolean? = null,
    onOpenChange: (Boolean) -> Unit = {},
) {
    val active = calls.count { it.status == HzToolStatus.Running || it.status == HzToolStatus.Pending }
    val failed = calls.count { it.status == HzToolStatus.Error }
    var own by remember { mutableStateOf(defaultOpen ?: (active > 0)) }
    val isOpen = open ?: own
    val set = { v: Boolean -> if (open == null) own = v; onOpenChange(v) }
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(
                Modifier
                    .testTag(HzToolRunTags.Group)
                    .height(28.dp)
                    .hzKeyLook(look, CircleShape)
                    .clickable(source, indication = null, role = Role.Button) { set(!isOpen) }
                    .semantics { stateDescription = if (isOpen) "expanded" else "collapsed" }
                    .padding(start = 10.dp, end = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                HzIcon(HzIcons.Tool, Modifier.testTag(HzTags.Item), 14.dp, c.fgMuted)
                HzText("Used ${calls.size} ${if (calls.size == 1) "tool" else "tools"}", Modifier.testTag(HzTags.Item), HzType.sm, c.fg, HzType.medium, maxLines = 1)
                HzIcon(HzIcons.ChevronRight, Modifier.testTag(HzTags.Item).rotate(chevronTurn(isOpen)), 14.dp, c.fgSubtle)
            }
            if (active > 0) HzBadge("$active in progress", tone = HzTone.Ai, size = HzBadgeSize.Sm)
            if (failed > 0) HzBadge("$failed failed", tone = HzTone.Danger, size = HzBadgeSize.Sm)
        }
        HzCollapsible(isOpen) {
            Column(Modifier.fillMaxWidth().padding(top = 2.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                for (call in calls) androidx.compose.runtime.key(call.id) { HzToolRun(call, Modifier.fillMaxWidth()) }
            }
        }
    }
}
