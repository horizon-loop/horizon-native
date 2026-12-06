package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** Web `Problem.severity`. */
enum class HzSeverity(val one: String, val many: String) { Error("error", "errors"), Warning("warning", "warnings"), Info("info", "info"), Hint("hint", "hints") }

/** One diagnostic (web `Problem`). */
data class HzProblem(
    val id: String,
    val severity: HzSeverity,
    val message: String,
    val file: String,
    val line: Int,
    val column: Int = 1,
    val source: String? = null,
    val quickFix: String? = null,
)

/** Test tags of the problems list. */
object HzProblemsTags {
    const val Row = "hz-problem"
    const val File = "hz-problem-file"
}

/** Web `summarize`: "1 error, 2 warnings", or "No problems". */
fun hzSummarizeProblems(problems: List<HzProblem>): String {
    if (problems.isEmpty()) return "No problems"
    return HzSeverity.entries.mapNotNull { s ->
        val n = problems.count { it.severity == s }
        if (n == 0) null else "$n ${if (n == 1) s.one else s.many}"
    }.joinToString(", ")
}

/**
 * Diagnostics grouped by file (web `shell/ProblemsList.tsx`): a 26 high summary under a hairline, then per file a
 * row (chevron that folds it, 14 file icon, the name in medium, a counter) over its problems: the severity icon (14,
 * the tone's colour), the message, then the source and `line:column` (`sm` muted), and a lightbulb quick fix that shows
 * on hover or focus. Rows are 26 high with chip radius. Keys: Up/Down/Home/End move, Left folds the file or moves to
 * it, Right unfolds it, Enter opens the problem ([onOpen]) or toggles the file.
 */
@Composable
fun HzProblemsList(
    problems: List<HzProblem>,
    modifier: Modifier = Modifier,
    onOpen: (HzProblem) -> Unit = {},
    onQuickFix: (HzProblem) -> Unit = {},
) {
    val c = HzTheme.colors
    var closed by remember { mutableStateOf(emptySet<String>()) }
    val groups = problems.groupBy { it.file }
    val rows = buildList {
        for ((file, list) in groups) {
            add("file:$file")
            if (file !in closed) list.forEach { add("p:${it.id}") }
        }
    }
    val roving = remember { HzRoving() }
    val tabId = roving.focusId?.takeIf { it in rows } ?: rows.firstOrNull()
    HzRovingEffect(roving)
    val chip = RoundedCornerShape(HzTheme.radius.chip)
    Column(modifier.background(c.surface)) {
        Box(
            Modifier.fillMaxWidth().height(HzTheme.sizes.row)
                .drawBehind { drawRect(c.line, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }
                .padding(horizontal = 12.dp),
            contentAlignment = Alignment.CenterStart,
        ) { HzText(hzSummarizeProblems(problems), step = HzType.sm, color = c.fgMuted, maxLines = 1) }
        Column(
            Modifier.weight(1f, fill = false).fillMaxWidth().verticalScroll(rememberScrollState()).padding(4.dp)
                .semantics { contentDescription = "Problems" }
                .onPreviewKeyEvent { e ->
                    if (!e.plainDown()) return@onPreviewKeyEvent false
                    val cur = rows.indexOf(roving.focusId ?: tabId)
                    if (cur < 0) return@onPreviewKeyEvent false
                    val id = rows[cur]
                    when (e.key) {
                        Key.DirectionDown -> roving.focus(rows[minOf(rows.lastIndex, cur + 1)])
                        Key.DirectionUp -> roving.focus(rows[maxOf(0, cur - 1)])
                        Key.MoveHome -> roving.focus(rows.first())
                        Key.MoveEnd -> roving.focus(rows.last())
                        Key.DirectionLeft -> if (id.startsWith("file:")) closed = closed + id.removePrefix("file:") else {
                            problems.firstOrNull { "p:${it.id}" == id }?.let { roving.focus("file:${it.file}") }
                        }
                        Key.DirectionRight -> if (id.startsWith("file:")) closed = closed - id.removePrefix("file:") else return@onPreviewKeyEvent false
                        Key.Enter, Key.NumPadEnter -> if (id.startsWith("file:")) {
                            val f = id.removePrefix("file:")
                            closed = if (f in closed) closed - f else closed + f
                        } else {
                            problems.firstOrNull { "p:${it.id}" == id }?.let(onOpen)
                        }
                        else -> return@onPreviewKeyEvent false
                    }
                    true
                },
        ) {
            for ((file, list) in groups) androidx.compose.runtime.key(file) {
                val open = file !in closed
                val fileId = "file:$file"
                ProblemRow(fileId, roving, tabId, Modifier.testTag(HzProblemsTags.File).padding(start = 6.dp, end = 8.dp), chip, onClick = {
                    closed = if (open) closed + file else closed - file
                }, state = if (open) "expanded" else "collapsed") {
                    Box(Modifier.size(16.dp), contentAlignment = Alignment.Center) {
                        HzIcon(HzIcons.ChevronRight, Modifier.rotate(if (open) 90f else 0f), 12.dp, c.fgSubtle)
                    }
                    HzFileIcon(hzFileKindFromName(file), size = 14.dp)
                    HzText(file, Modifier.weight(1f), HzType.base, c.fg, HzType.medium, maxLines = 1)
                    HzCounter(list.size)
                }
                if (open) {
                    for (p in list) androidx.compose.runtime.key(p.id) {
                        val hover = remember { MutableInteractionSource() }
                        val hovered by hover.collectIsHoveredAsState()
                        var focusWithin by remember { mutableStateOf(false) }
                        ProblemRow(
                            "p:${p.id}", roving, tabId,
                            Modifier.testTag(HzProblemsTags.Row).hoverable(hover).onFocusChanged { focusWithin = it.hasFocus }.padding(start = 24.dp),
                            chip, onClick = { onOpen(p) }, state = p.severity.one,
                        ) {
                            val (icon, tone) = when (p.severity) {
                                HzSeverity.Error -> HzIcons.Error to c.dangerFg
                                HzSeverity.Warning -> HzIcons.Warning to c.warningFg
                                HzSeverity.Info -> HzIcons.Info to c.infoFg
                                HzSeverity.Hint -> HzIcons.Lightbulb to c.fgMuted
                            }
                            HzIcon(icon, size = 14.dp, color = tone)
                            HzText(p.message, Modifier.weight(1f, fill = false), HzType.base, c.fg, maxLines = 1)
                            Spacer(Modifier.weight(1f))
                            Row(Modifier.padding(start = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                                if (p.source != null) HzText(p.source, step = HzType.xs, color = c.fgMuted, maxLines = 1)
                                HzText("${p.line}:${p.column}", step = HzType.sm, color = c.fgMuted, tabular = true, maxLines = 1)
                            }
                            Box(Modifier.width(HzTheme.sizes.controlSm), contentAlignment = Alignment.Center) {
                                if (p.quickFix != null) {
                                    Box(Modifier.alpha(if (hovered || focusWithin) 1f else 0f)) {
                                        HzIconButton(HzIcons.Lightbulb, "Quick fix: ${p.quickFix}", { onQuickFix(p) }, size = HzSize.Sm)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ProblemRow(
    id: String,
    roving: HzRoving,
    tabId: String?,
    modifier: Modifier,
    shape: RoundedCornerShape,
    onClick: () -> Unit,
    state: String,
    content: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit,
) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val focused by source.collectIsFocusedAsState()
    val hovered by source.collectIsHoveredAsState()
    Row(
        Modifier
            .fillMaxWidth()
            .height(HzTheme.sizes.row)
            .hzFocusRing(focused, shape, c.focusRing)
            .background(if (hovered) c.hover else androidx.compose.ui.graphics.Color.Transparent, shape)
            .hoverable(source)
            .focusRequester(roving.requester(id))
            .focusProperties { canFocus = id == tabId }
            .onFocusChanged { if (it.isFocused) roving.focusId = id }
            .clickable(source, indication = null) { roving.focusId = id; onClick() }
            .semantics { stateDescription = state }
            .then(modifier),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}
