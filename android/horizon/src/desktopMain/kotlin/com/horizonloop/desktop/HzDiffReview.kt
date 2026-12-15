package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.desktop.tokens.HzDesktopColors
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzTextStep

/** A reviewer's decision on a hunk. */
enum class HzDiffDecision { Accepted, Rejected }

/** A hunk's review state (web `DiffHunk.status`). */
enum class HzDiffHunkStatus { Pending, Accepted, Rejected }

/** Unified (one column) or split (before | after) diff layout. */
enum class HzDiffView { Unified, Split }

/**
 * One hunk of a changed file (web `DiffHunk`): its `@@ -a,b +c,d @@ context` [header] seeds the line numbers; its
 * lines carry their [HzCodeLine.diff] (none for context). [status] set controls the hunk; null lets the reviewer
 * decide in place.
 */
data class HzDiffHunk(val id: String, val header: String, val lines: List<HzCodeLine>, val status: HzDiffHunkStatus? = null)

/** One changed file (web `DiffFile`): [added] and [removed] default to the counts of its hunks' lines. */
data class HzDiffFile(
    val path: String,
    val hunks: List<HzDiffHunk>,
    val kind: HzFileKind? = null,
    val added: Int = hunks.sumOf { h -> h.lines.count { it.diff == HzDiff.Add } },
    val removed: Int = hunks.sumOf { h -> h.lines.count { it.diff == HzDiff.Remove } },
)

/** Test tags of the diff review. */
object HzDiffReviewTags {
    const val Summary = "hz-diff-summary"
    const val File = "hz-diff-file"
    const val Receipt = "hz-diff-receipt"
}

/** A numbered line: context counts on both sides, removals on the old, additions on the new. */
internal class HzDiffRow(val line: HzCodeLine, val oldNo: Int?, val newNo: Int?)

/** A split row: the before and after cells (null: the side has no line there). */
internal class HzDiffSplitRow(val before: HzDiffRow?, val after: HzDiffRow?)

private val HUNK_START = Regex("""@@ -(\d+)(?:,\d+)? \+(\d+)""")

/** Numbers [hunk]'s lines from its header's start lines (1 when the header has none). */
internal fun hzNumbered(hunk: HzDiffHunk): List<HzDiffRow> {
    val m = HUNK_START.find(hunk.header)
    var o = m?.groupValues?.get(1)?.toInt() ?: 1
    var n = m?.groupValues?.get(2)?.toInt() ?: 1
    return hunk.lines.map { line ->
        when (line.diff) {
            HzDiff.Remove -> HzDiffRow(line, o++, null)
            HzDiff.Add -> HzDiffRow(line, null, n++)
            null -> HzDiffRow(line, o++, n++)
        }
    }
}

/** Pairs each run of removals with the run of additions after it so the two columns line up. */
internal fun hzSplitRows(rows: List<HzDiffRow>): List<HzDiffSplitRow> {
    val out = ArrayList<HzDiffSplitRow>(rows.size)
    var i = 0
    while (i < rows.size) {
        if (rows[i].line.diff == null) { out += HzDiffSplitRow(rows[i], rows[i]); i++; continue }
        val removed = ArrayList<HzDiffRow>()
        val added = ArrayList<HzDiffRow>()
        while (i < rows.size && rows[i].line.diff == HzDiff.Remove) removed += rows[i++]
        while (i < rows.size && rows[i].line.diff == HzDiff.Add) added += rows[i++]
        for (k in 0 until maxOf(removed.size, added.size)) out += HzDiffSplitRow(removed.getOrNull(k), added.getOrNull(k))
    }
    return out
}

/**
 * A review surface for a multi-file change (web `ai/DiffReview.tsx`): a summary tray (card radius, 8 above and below,
 * 14 left, 8 right: "N files changed" with +added −removed in `base`, the Unified / Split [HzSegmentedControl], Reject
 * all and the AI Accept all, small, disabled when nothing is pending), then 12 apart a card per file (surface,
 * elevation 1): a 36 disclosure header (chevron 16, file icon, the path in `sm` mono medium, the counts `sm` subtle)
 * over its hunks, each under a hairline. A pending hunk is a 28 `hover-2` strip with its `@@` line (`xs` mono muted),
 * Reject / Accept at its top right (shown on hover and while focus is inside), then its rows: unified (old and new
 * numbers 40 wide, a 16 sign column, the tokens in `sm` mono on 20 lines; added on the success tint, removed on the
 * danger tint with the text struck) or split (before | after halves, an empty side on `panel`). A decided hunk is a
 * 32 receipt: Accepted on the success tint, or Rejected struck through, with the collapsed `@@` line; it takes focus
 * when the decision came from the keyboard.
 *
 * [view] controls the layout, else [defaultView]. A hunk's own `status` wins; otherwise decisions are kept here and
 * reported through [onHunkDecision] (file index, hunk id, decision). Without [onAcceptAll] / [onRejectAll] the bulk
 * buttons decide every pending hunk here, reporting each; with them the host owns bulk decisions (set `status`).
 */
@Composable
fun HzDiffReview(
    files: List<HzDiffFile>,
    modifier: Modifier = Modifier,
    view: HzDiffView? = null,
    defaultView: HzDiffView = HzDiffView.Unified,
    onViewChange: (HzDiffView) -> Unit = {},
    onHunkDecision: (fileIndex: Int, hunkId: String, decision: HzDiffDecision) -> Unit = { _, _, _ -> },
    onAcceptAll: (() -> Unit)? = null,
    onRejectAll: (() -> Unit)? = null,
) {
    var ownView by remember { mutableStateOf(defaultView) }
    val shown = view ?: ownView
    val local = remember { mutableStateMapOf<String, HzDiffDecision>() }
    var focused by remember { mutableStateOf(false) }
    var refocus by remember { mutableStateOf<String?>(null) }
    fun keyOf(fileIndex: Int, hunk: HzDiffHunk) = "$fileIndex:${hunk.id}"
    fun statusOf(fileIndex: Int, hunk: HzDiffHunk): HzDiffHunkStatus = hunk.status ?: when (local[keyOf(fileIndex, hunk)]) {
        HzDiffDecision.Accepted -> HzDiffHunkStatus.Accepted
        HzDiffDecision.Rejected -> HzDiffHunkStatus.Rejected
        null -> HzDiffHunkStatus.Pending
    }
    val pending = files.flatMapIndexed { fi, f -> f.hunks.filter { statusOf(fi, it) == HzDiffHunkStatus.Pending }.map { fi to it } }
    val decide = { fi: Int, hunk: HzDiffHunk, d: HzDiffDecision ->
        val k = keyOf(fi, hunk)
        local[k] = d
        refocus = if (focused) k else null
        onHunkDecision(fi, hunk.id, d)
    }
    val decideAll = { d: HzDiffDecision, host: (() -> Unit)? ->
        if (host != null) host() else {
            for ((fi, h) in pending) local[keyOf(fi, h)] = d
            refocus = if (focused) pending.firstOrNull()?.let { (fi, h) -> keyOf(fi, h) } else null
            for ((fi, h) in pending) onHunkDecision(fi, h.id, d)
        }
    }
    Column(
        modifier.fillMaxWidth().onFocusChanged { focused = it.hasFocus }.semantics { contentDescription = "Diff review" },
        verticalArrangement = Arrangement.spacedBy(HzDesktopTokens.Space.s12),
    ) {
        DiffSummary(files, shown, pending.isNotEmpty(), { v -> if (view == null) ownView = v; onViewChange(v) }, decideAll, onAcceptAll, onRejectAll)
        files.forEachIndexed { fi, file ->
            key(file.path) {
                DiffFileCard(file) {
                    for (hunk in file.hunks) key(hunk.id) {
                        val k = keyOf(fi, hunk)
                        Box(Modifier.fillMaxWidth().hzHairlineTop(HzTheme.colors.line)) {
                            when (val status = statusOf(fi, hunk)) {
                                HzDiffHunkStatus.Pending -> DiffHunkView(hunk, file.path, shown) { decide(fi, hunk, it) }
                                else -> DiffReceipt(status == HzDiffHunkStatus.Accepted, hunk.header, refocus == k) { refocus = null }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun DiffSummary(
    files: List<HzDiffFile>,
    view: HzDiffView,
    anyPending: Boolean,
    onView: (HzDiffView) -> Unit,
    decideAll: (HzDiffDecision, (() -> Unit)?) -> Unit,
    onAcceptAll: (() -> Unit)?,
    onRejectAll: (() -> Unit)?,
) {
    val c = HzTheme.colors
    Row(
        Modifier.testTag(HzDiffReviewTags.Summary).fillMaxWidth()
            .hzDepth(HzTheme.shadows.tray, RoundedCornerShape(HzTheme.radius.card), HzTheme.gradients.tray)
            .padding(start = 14.dp, end = HzDesktopTokens.Space.s8, top = HzDesktopTokens.Space.s8, bottom = HzDesktopTokens.Space.s8),
        horizontalArrangement = Arrangement.spacedBy(HzDesktopTokens.Space.s12),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(HzDesktopTokens.Space.s8)) {
            HzText("${files.size} ${if (files.size == 1) "file" else "files"} changed", Modifier.alignByBaseline(), HzType.base, c.fg, maxLines = 1)
            HzText("+${files.sumOf { it.added }}", Modifier.alignByBaseline(), HzType.base, c.successFg, tabular = true, maxLines = 1)
            HzText("\u2212${files.sumOf { it.removed }}", Modifier.alignByBaseline(), HzType.base, c.dangerFg, tabular = true, maxLines = 1)
        }
        HzSegmentedControl(
            listOf(HzSegmentedOption(HzDiffView.Unified.name, "Unified"), HzSegmentedOption(HzDiffView.Split.name, "Split")),
            view.name, { onView(HzDiffView.valueOf(it)) }, Modifier.semantics { contentDescription = "Diff view" }, size = HzSize.Sm,
        )
        HzButton("Reject all", { decideAll(HzDiffDecision.Rejected, onRejectAll) }, size = HzSize.Sm, enabled = anyPending)
        HzButton(
            "Accept all", { decideAll(HzDiffDecision.Accepted, onAcceptAll) }, variant = HzButtonVariant.Ai, size = HzSize.Sm,
            enabled = anyPending, leading = { HzIcon(HzIcons.Check) },
        )
    }
}

/** A file's card: surface, elevation 1, card radius; the 36 disclosure header (open by default) over [hunks]. */
@Composable
private fun DiffFileCard(file: HzDiffFile, hunks: @Composable () -> Unit) {
    val c = HzTheme.colors
    var open by remember { mutableStateOf(true) }
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val control = RoundedCornerShape(HzTheme.radius.control)
    Column(Modifier.testTag(HzDiffReviewTags.File).fillMaxWidth().hzDepth(HzTheme.shadows.elevation1, shape, c.surface).clip(shape)) {
        Row(
            Modifier.fillMaxWidth().height(36.dp)
                .background(if (look.hovered) c.hover2 else Color.Transparent, control)
                .hzFocusRing(look.focused, control, c.focusRing)
                .clickable(source, indication = null, role = Role.Button) { open = !open }
                .semantics {
                    contentDescription = "${file.path}, ${file.added} added, ${file.removed} removed"
                    stateDescription = if (open) "expanded" else "collapsed"
                }
                .padding(horizontal = HzDesktopTokens.Space.s8),
            horizontalArrangement = Arrangement.spacedBy(HzDesktopTokens.Space.s8),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzIcon(HzIcons.ChevronRight, Modifier.rotate(if (open) 90f else 0f), 16.dp, c.fgSubtle)
            HzFileIcon(file.kind ?: hzFileKindFromName(file.path))
            HzText(file.path, Modifier.weight(1f), HzType.sm, c.fg, HzType.medium, mono = true, maxLines = 1)
            HzText("+${file.added}", step = HzType.sm, color = c.successFg, tabular = true, maxLines = 1)
            HzText("\u2212${file.removed}", step = HzType.sm, color = c.dangerFg, tabular = true, maxLines = 1)
        }
        if (open) hunks()
    }
}

/** A pending hunk: the 28 `@@` strip, Reject / Accept at its top right (hover or focus within), then its rows. */
@Composable
private fun DiffHunkView(hunk: HzDiffHunk, path: String, view: HzDiffView, decide: (HzDiffDecision) -> Unit) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val hovered by source.collectIsHoveredAsState()
    var focusWithin by remember { mutableStateOf(false) }
    val rows = remember(hunk) { hzNumbered(hunk) }
    Box(Modifier.fillMaxWidth().hoverable(source).onFocusChanged { focusWithin = it.hasFocus }) {
        Column(Modifier.fillMaxWidth()) {
            Box(Modifier.fillMaxWidth().height(28.dp).background(c.hover2).padding(horizontal = HzDesktopTokens.Space.s12), contentAlignment = Alignment.CenterStart) {
                HzText(hunk.header, step = HzType.xs, color = c.fgMuted, mono = true, maxLines = 1)
            }
            val label = "Changes in $path, ${hunk.header}"
            if (view == HzDiffView.Split) DiffSplitRows(rows, label) else DiffUnifiedRows(rows, label)
        }
        Row(
            Modifier.align(Alignment.TopEnd).padding(top = HzDesktopTokens.Space.s2, end = HzDesktopTokens.Space.s8)
                .alpha(if (hovered || focusWithin) 1f else 0f),
            horizontalArrangement = Arrangement.spacedBy(HzDesktopTokens.Space.s4),
        ) {
            HzButton(
                "Reject", { decide(HzDiffDecision.Rejected) }, size = HzSize.Sm, contentDescription = "Reject hunk",
                leading = { HzIcon(HzIcons.Close, color = c.dangerFg) },
            )
            HzButton(
                "Accept", { decide(HzDiffDecision.Accepted) }, size = HzSize.Sm, contentDescription = "Accept hunk",
                leading = { HzIcon(HzIcons.Check, color = c.successFg) },
            )
        }
    }
}

/** A decided hunk's 32 receipt: Accepted on the success tint, or Rejected struck through, then its `@@` line. */
@Composable
private fun DiffReceipt(accepted: Boolean, header: String, takeFocus: Boolean, onFocused: () -> Unit) {
    val c = HzTheme.colors
    val fg = if (accepted) c.successFg else c.fgSubtle
    val decoration = if (accepted) null else TextDecoration.LineThrough
    val focus = remember { FocusRequester() }
    var focused by remember { mutableStateOf(false) }
    LaunchedEffect(takeFocus) {
        if (takeFocus) {
            runCatching { focus.requestFocus() }
            onFocused()
        }
    }
    Row(
        Modifier.testTag(HzDiffReviewTags.Receipt).fillMaxWidth().height(32.dp)
            .background(if (accepted) c.successTint else Color.Transparent)
            .hzFocusRing(focused, RectangleShape, c.focusRing, offset = (-2).dp)
            .focusRequester(focus)
            .onFocusChanged { focused = it.isFocused }
            .focusable()
            .semantics(mergeDescendants = true) {}
            .padding(horizontal = HzDesktopTokens.Space.s12),
        horizontalArrangement = Arrangement.spacedBy(HzDesktopTokens.Space.s8),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzIcon(if (accepted) HzIcons.Check else HzIcons.Close, size = 14.dp, color = fg)
        val labelStyle = hzTextStyle(HzType.sm, HzType.medium, fg).copy(textDecoration = decoration)
        BasicText(if (accepted) "Accepted" else "Rejected", Modifier.hzWebBaseline(labelStyle), style = labelStyle, maxLines = 1)
        val headerStyle = hzTextStyle(HzType.xs, color = fg, mono = true).copy(textDecoration = decoration)
        BasicText(
            header, Modifier.weight(1f).hzWebBaseline(headerStyle), style = headerStyle,
            maxLines = 1, overflow = TextOverflow.Ellipsis, softWrap = false,
        )
    }
}

/** Line numbers: `xs` mono on the code's 20 lines. */
private val DIFF_NUMBER = HzTextStep(HzDesktopTokens.Type.xs.size, 20.sp)

private fun HzDiff?.tint(c: HzDesktopColors): Color = when (this) {
    HzDiff.Add -> c.successTint
    HzDiff.Remove -> c.dangerTint
    null -> Color.Transparent
}

/** Unified rows: they scroll sideways when a line is wider than the card, and are at least as wide as it. */
@Composable
private fun DiffUnifiedRows(rows: List<HzDiffRow>, label: String) {
    val c = HzTheme.colors
    BoxWithConstraints(Modifier.fillMaxWidth().semantics { contentDescription = label }) {
        val viewWidth = maxWidth
        Column(
            Modifier.horizontalScroll(rememberScrollState()).widthIn(min = viewWidth).width(IntrinsicSize.Max)
                .padding(vertical = HzDesktopTokens.Space.s4),
        ) {
            for (row in rows) {
                Row(Modifier.fillMaxWidth().background(row.line.diff.tint(c))) {
                    DiffNumber(row.oldNo)
                    DiffNumber(row.newNo)
                    val signStyle = hzCodeLineStyle(if (row.line.diff == HzDiff.Add) c.successFg else c.dangerFg).copy(textAlign = TextAlign.Center)
                    BasicText(
                        when (row.line.diff) { HzDiff.Add -> "+"; HzDiff.Remove -> "\u2212"; null -> "" },
                        Modifier.width(16.dp).hzWebBaseline(signStyle),
                        signStyle,
                        maxLines = 1,
                    )
                    DiffLineText(row.line, Modifier.padding(end = HzDesktopTokens.Space.s12), wrap = false)
                }
            }
        }
    }
}

/** Split rows: before | after halves; the after half behind a hairline, a side without a line on `panel`. */
@Composable
private fun DiffSplitRows(rows: List<HzDiffRow>, label: String) {
    val c = HzTheme.colors
    val pairs = remember(rows) { hzSplitRows(rows) }
    Column(Modifier.fillMaxWidth().semantics { contentDescription = label }.padding(vertical = HzDesktopTokens.Space.s4)) {
        for (pair in pairs) {
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
                for (after in listOf(false, true)) {
                    val row = if (after) pair.after else pair.before
                    Row(
                        Modifier.weight(1f).fillMaxHeight().background(row?.line?.diff?.tint(c) ?: if (row == null) c.panel else Color.Transparent)
                            .then(if (after) Modifier.drawBehind { drawRect(c.line, Offset.Zero, Size(1.dp.toPx(), size.height)) } else Modifier),
                    ) {
                        DiffNumber(if (after) row?.newNo else row?.oldNo)
                        if (row != null) DiffLineText(row.line, Modifier.weight(1f).padding(end = HzDesktopTokens.Space.s12), wrap = true)
                    }
                }
            }
        }
    }
}

/** A line number: 40 wide, 8 in, right-aligned, `xs` mono subtle, tabular. */
@Composable
private fun DiffNumber(number: Int?) {
    HzText(
        number?.toString() ?: "", Modifier.width(40.dp).padding(horizontal = HzDesktopTokens.Space.s8), DIFF_NUMBER,
        HzTheme.colors.fgSubtle, mono = true, align = TextAlign.End, maxLines = 1, tabular = true,
    )
}

/**
 * A diff line's tokens, syntax-coloured. A removed line's text (not its leading indentation) is struck through with a
 * 1px line in `danger` at 60% (web `decoration-hz-danger/60`), drawn over the glyphs.
 */
@Composable
private fun DiffLineText(line: HzCodeLine, modifier: Modifier, wrap: Boolean) {
    val c = HzTheme.colors
    val text = remember(line, c) {
        buildAnnotatedString {
            if (line.tokens.isEmpty()) append(" ")
            for (t in line.tokens) {
                withStyle(SpanStyle(brush = hzTextBrush(t.kind?.color(c) ?: c.fg), fontStyle = if (t.kind == HzSyntax.Comment) FontStyle.Italic else null)) {
                    append(t.text)
                }
            }
        }
    }
    val struck = line.diff == HzDiff.Remove && line.tokens.isNotEmpty()
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    val smSize = HzType.sm.size
    val strike = if (!struck) Modifier else Modifier.drawWithContent {
        drawContent()
        val l = layout ?: return@drawWithContent
        val indent = text.text.indexOfFirst { it != ' ' && it != '\t' }.let { if (it < 0) text.length else it }
        val thickness = 1.dp.toPx()
        val raise = smSize.toPx() * 0.375f // Chrome's line-through for JetBrains Mono: 3/8 em above the baseline
        val color = c.danger.copy(alpha = c.danger.alpha * 0.6f)
        for (i in 0 until l.lineCount) {
            val start = maxOf(indent, l.getLineStart(i))
            val end = l.getLineEnd(i, visibleEnd = true)
            if (start >= end) continue
            val x0 = l.getHorizontalPosition(start, usePrimaryDirection = true)
            val x1 = l.getLineRight(i)
            val y = Math.round(l.getLineBaseline(i) - raise - thickness / 2f).toFloat()
            drawRect(color, Offset(x0, y), Size(x1 - x0, thickness))
        }
    }
    val style = hzCodeLineStyle(c.fg)
    BasicText(
        text, modifier.hzWebBaseline(style).then(strike), style = style,
        softWrap = wrap, maxLines = if (wrap) Int.MAX_VALUE else 1, onTextLayout = { layout = it },
    )
}

/** Builds a hunk from its lines (web `hunk()` in the IDE screen): the header counts follow from what is shown. */
fun hzDiffHunk(id: String, oldStart: Int, newStart: Int, scope: String, lines: List<Pair<HzDiff?, String>>, language: HzCodeLanguage = HzCodeLanguage.Kotlin): HzDiffHunk {
    val old = lines.count { it.first != HzDiff.Add }
    val now = lines.count { it.first != HzDiff.Remove }
    val highlighted = lines.map { (d, text) -> (hzHighlight(text, language).firstOrNull() ?: HzCodeLine(emptyList())).copy(diff = d) }
    return HzDiffHunk(id, "@@ -$oldStart,$old +$newStart,$now @@ $scope", highlighted)
}
