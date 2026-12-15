package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.core.HzFinding
import com.horizonloop.core.HzFindingSeverity
import com.horizonloop.core.HzFindingStatus
import com.horizonloop.core.HzThreadReply
import com.horizonloop.core.baseName
import com.horizonloop.core.extension
import com.horizonloop.core.fixRows
import com.horizonloop.core.foundBy
import com.horizonloop.core.span
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzShadowLayer
import com.horizonloop.desktop.tokens.HzTextStep
import kotlinx.coroutines.delay

/** Test tags of ReviewFinding. */
object HzReviewFindingTags {
    const val Card = "hz-finding-card"
    const val Others = "hz-finding-others"
    const val OtherRow = "hz-finding-other"
    const val Excerpt = "hz-finding-excerpt"
    const val Fix = "hz-finding-fix"
}

private val EXT_LANGUAGE = mapOf(
    "ts" to HzCodeLanguage.TypeScript, "mts" to HzCodeLanguage.TypeScript, "cts" to HzCodeLanguage.TypeScript,
    "tsx" to HzCodeLanguage.Tsx, "js" to HzCodeLanguage.JavaScript, "mjs" to HzCodeLanguage.JavaScript, "jsx" to HzCodeLanguage.JavaScript,
    "kt" to HzCodeLanguage.Kotlin, "kts" to HzCodeLanguage.Kotlin, "go" to HzCodeLanguage.Go, "rs" to HzCodeLanguage.Rust,
    "py" to HzCodeLanguage.Python, "json" to HzCodeLanguage.Json, "sh" to HzCodeLanguage.Bash, "bash" to HzCodeLanguage.Bash,
    "zsh" to HzCodeLanguage.Bash,
)

private val HzFinding.language: HzCodeLanguage get() = EXT_LANGUAGE[extension] ?: HzCodeLanguage.Plain

/** The severity badge's colours and glyph: blocker solid danger, major warning, minor info, nit neutral. */
@Composable
private fun HzFindingSeverity.badge(): Triple<Color, Color, HzIcon> = with(HzTheme.colors) {
    when (this@badge) {
        HzFindingSeverity.Blocker -> Triple(danger, onFill, HzIcons.Error)
        HzFindingSeverity.Major -> Triple(warningTint, warningFg, HzIcons.Warning)
        HzFindingSeverity.Minor -> Triple(infoTint, infoFg, HzIcons.Info)
        HzFindingSeverity.Nit -> Triple(hover2, fgMuted, HzIcons.Minus)
    }
}

/** The flagged lines' fill. */
@Composable
private fun HzFindingSeverity.lineTint(): Color = with(HzTheme.colors) {
    when (this@lineTint) {
        HzFindingSeverity.Blocker -> danger.copy(alpha = 0.11f)
        HzFindingSeverity.Major -> warning.copy(alpha = 0.12f)
        HzFindingSeverity.Minor -> info.copy(alpha = 0.11f)
        HzFindingSeverity.Nit -> hover2
    }
}

/** The severity badge: 18 high, 7 padding, full radius, 11/500 with an 11 icon. */
@Composable
private fun SeverityBadge(severity: HzFindingSeverity, modifier: Modifier = Modifier, centred: Boolean = false) {
    val (bg, fg, icon) = severity.badge()
    Row(
        modifier.height(18.dp).background(bg, CircleShape).padding(horizontal = 7.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp, if (centred) Alignment.CenterHorizontally else Alignment.Start),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzIcon(icon, size = 11.dp, color = fg)
        HzText(severity.label, step = HzType.xs, color = fg, weight = HzType.medium, maxLines = 1)
    }
}

/** The location chip: 22 high, chip radius, `hover-2`, mono 12 `accent-fg` with a 12 file icon. */
@Composable
private fun Location(finding: HzFinding, modifier: Modifier = Modifier) {
    val c = HzTheme.colors
    Row(
        modifier.height(22.dp).background(c.hover2, RoundedCornerShape(HzTheme.radius.chip)).padding(horizontal = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzIcon(HzIcons.FileCode, size = 12.dp, color = c.accentFg)
        HzText("${finding.file}:${finding.span}", step = HzType.sm, color = c.accentFg, mono = true, maxLines = 1)
    }
}

/** A code block's frame: `inset` fill, 1px `line-soft` ring, card radius, clipped; [head] in a 32 `panel` bar. */
@Composable
private fun CodeFrame(tag: String, head: @Composable RowScope.() -> Unit, body: @Composable () -> Unit) {
    val c = HzTheme.colors
    val shape = RoundedCornerShape(HzTheme.radius.card)
    Column(
        Modifier
            .fillMaxWidth()
            .testTag(tag)
            .hzDepth(listOf(HzShadowLayer(0.dp, 0.dp, 0.dp, 1.dp, c.lineSoft, false)), shape, c.inset)
            .clip(shape),
    ) {
        val lineSoft = c.lineSoft
        Row(
            Modifier
                .fillMaxWidth()
                .height(32.dp)
                .background(c.panel)
                .drawBehind { drawRect(lineSoft, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }
                .padding(start = 12.dp, end = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
            content = head,
        )
        body()
    }
}

/**
 * A code body: rows of mono 12/20 (narrow 11/18 with a fade from 85% to the right edge), 6 above and below, scrolling
 * sideways; each row is at least as wide as the block.
 */
@Composable
private fun CodeBody(label: String, narrow: Boolean, rows: @Composable (HzTextStep) -> Unit) {
    val step = if (narrow) HzTextStep(11.sp, 18.sp) else HzTextStep(12.sp, 20.sp)
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val width = maxWidth
        Box(
            Modifier
                .fillMaxWidth()
                .semantics { contentDescription = label }
                .focusable()
                .then(
                    if (narrow) {
                        Modifier.graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
                            drawContent()
                            drawRect(
                                Brush.horizontalGradient(0.85f to Color.Black, 1f to Color.Transparent, startX = 0f, endX = size.width),
                                blendMode = BlendMode.DstIn,
                            )
                        }
                    } else {
                        Modifier
                    },
                )
                .horizontalScroll(rememberScrollState())
                .padding(vertical = 6.dp),
        ) {
            Column(Modifier.widthIn(min = width).width(IntrinsicSize.Max)) { rows(step) }
        }
    }
}

/** Code text: JetBrains Mono on [step] in [color]; draw it with [hzWebBaseline] as the other text. */
@Composable
private fun codeStyle(step: HzTextStep, color: Color = HzTheme.colors.fg, align: TextAlign = TextAlign.Unspecified) =
    hzTextStyle(step, color = color, mono = true, align = align)

/**
 * A line number cell: right-aligned `xs` mono `fg-subtle`, tabular, on xs's own 14 line box at the top of the code
 * row (web `NUM`: `text-hz-xs` sets the line height too), so it sits above the code's baseline as on the web.
 */
@Composable
private fun Num(n: Int?, width: androidx.compose.ui.unit.Dp, end: androidx.compose.ui.unit.Dp) {
    val style = codeStyle(HzType.xs, HzTheme.colors.fgSubtle, TextAlign.End).copy(fontFeatureSettings = "tnum")
    BasicText(
        n?.toString() ?: "", Modifier.width(width).padding(end = end).hzWebBaseline(style),
        style = style,
        maxLines = 1, softWrap = false,
    )
}

/** A highlighted line; [strike] strikes the text but not its indent (removed fix lines). */
@Composable
private fun tokens(line: HzCodeLine, strike: Boolean = false): AnnotatedString {
    val c = HzTheme.colors
    return buildAnnotatedString {
        var indent = if (strike) line.text.length - line.text.trimStart().length else 0
        for (t in line.tokens) {
            val lead = minOf(indent, t.text.length)
            indent -= lead
            withStyle(SpanStyle(brush = hzTextBrush(t.kind?.color(c) ?: c.fg))) {
                append(t.text.substring(0, lead))
                if (lead < t.text.length) {
                    if (strike) withStyle(SpanStyle(textDecoration = TextDecoration.LineThrough)) { append(t.text.substring(lead)) } else append(t.text.substring(lead))
                }
            }
        }
        if (line.tokens.isEmpty()) append(" ")
    }
}

@Composable
private fun CodeText(text: AnnotatedString, step: HzTextStep) {
    val style = codeStyle(step)
    BasicText(text, Modifier.padding(end = 12.dp).hzWebBaseline(style), style = style, maxLines = 1, softWrap = false)
}

@Composable
private fun Excerpt(finding: HzFinding, narrow: Boolean) {
    val c = HzTheme.colors
    val start = finding.codeStart ?: finding.line
    val lang = finding.language
    val lines = remember(finding.code, lang) { hzHighlight(finding.code ?: "", lang) }
    val end = finding.endLine ?: finding.line
    val last = start + lines.size - 1
    CodeFrame(HzReviewFindingTags.Excerpt, head = {
        HzIcon(HzIcons.FileCode, size = 14.dp, color = c.fgMuted)
        // The name (and its language) take what the range label leaves; a long name truncates, a short one leaves the
        // range at the right edge.
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            HzText(finding.baseName, Modifier.weight(1f, fill = false), HzType.sm, c.fg, HzType.medium, maxLines = 1)
            if (lang != HzCodeLanguage.Plain) HzCaps(finding.baseName.substringAfterLast('.'))
        }
        HzText("lines $start–$last", step = HzType.xs, color = c.fgSubtle, maxLines = 1)
    }) {
        CodeBody("${finding.baseName}, lines $start to $last", narrow) { step ->
            val tint = finding.severity.lineTint()
            lines.forEachIndexed { i, l ->
                val n = start + i
                val flagged = n in finding.line..end
                Row(Modifier.fillMaxWidth().then(if (flagged) Modifier.background(tint) else Modifier)) {
                    Num(n, if (narrow) 30.dp else 40.dp, if (narrow) 8.dp else 12.dp)
                    CodeText(tokens(l), step)
                }
            }
        }
    }
}

@Composable
private fun Fix(finding: HzFinding, narrow: Boolean) {
    val c = HzTheme.colors
    val lang = finding.language
    val rows = remember(finding.fix, finding.fixStart, finding.codeStart) { finding.fixRows() }
    val added = rows.count { it.sign == '+' }
    val removed = rows.count { it.sign == '-' }
    var copied by remember { mutableStateOf(false) }
    LaunchedEffect(copied) { if (copied) { delay(1500); copied = false } }
    CodeFrame(HzReviewFindingTags.Fix, head = {
        HzIcon(HzIcons.Wand, size = 14.dp, color = c.ai2)
        HzText("Suggested fix", step = HzType.sm, color = c.fg, weight = HzType.medium, maxLines = 1)
        Row {
            HzText("+$added", step = HzType.xs, color = c.successFg, weight = HzType.medium, mono = true, maxLines = 1)
            HzText(" ", step = HzType.xs, mono = true, maxLines = 1)
            HzText("−$removed", step = HzType.xs, color = c.dangerFg, weight = HzType.medium, mono = true, maxLines = 1)
        }
        Spacer(Modifier.weight(1f))
        HzButton(
            null,
            {
                val after = rows.filter { it.sign != '-' }.joinToString("\n") { it.text }
                if (hzCopyToClipboard(after)) copied = true
            },
            Modifier.width(HzTheme.sizes.controlSm),
            variant = HzButtonVariant.Ghost, size = HzSize.Sm, padding = PaddingValues(0.dp),
            contentDescription = if (copied) "Copied" else "Copy fix",
            leading = { if (copied) HzIcon(HzIcons.Check, color = c.successFg) else HzIcon(HzIcons.Copy) },
        )
    }) {
        CodeBody("Suggested fix", narrow) { step ->
            val numW = if (narrow) 30.dp else 34.dp
            for (r in rows) {
                val line = remember(r.text, lang) { hzHighlight(r.text, lang).firstOrNull() ?: HzCodeLine(emptyList()) }
                Row(
                    Modifier.fillMaxWidth().then(
                        when (r.sign) {
                            '+' -> Modifier.background(c.successTint)
                            '-' -> Modifier.background(c.dangerTint)
                            else -> Modifier
                        },
                    ),
                ) {
                    Num(r.oldNo, numW, 8.dp)
                    Num(r.newNo, numW, 8.dp)
                    HzText(
                        when (r.sign) { '+' -> "+"; '-' -> "−"; else -> "" }, Modifier.width(16.dp), step,
                        if (r.sign == '+') c.successFg else c.dangerFg, mono = true, align = TextAlign.Center, maxLines = 1,
                    )
                    CodeText(tokens(line, strike = r.sign == '-'), step)
                }
            }
        }
    }
}

/** A resolved or dismissed finding: its icon, its title struck through, how it ended, and Reopen. */
@Composable
private fun RowScope.Settled(finding: HzFinding, status: HzFindingStatus, narrow: Boolean, stacked: Boolean, enabled: Boolean, onReopen: () -> Unit) {
    val c = HzTheme.colors
    val note = finding.resolution ?: if (status == HzFindingStatus.Dismissed) "Dismissed" else "Resolved"
    HzIcon(
        if (status == HzFindingStatus.Dismissed) HzIcons.Ban else HzIcons.Success,
        Modifier.padding(horizontal = if (narrow) 0.dp else 28.dp), 16.dp,
        if (status == HzFindingStatus.Dismissed) c.fgSubtle else c.success,
    )
    val struck = @Composable { m: Modifier ->
        val style = hzTextStyle(HzType.sm, color = c.fgMuted).copy(textDecoration = TextDecoration.LineThrough)
        BasicText(
            finding.title, m.hzWebBaseline(style), style = style,
            maxLines = 1, softWrap = false, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
        )
    }
    if (stacked || narrow) {
        Column(Modifier.weight(1f)) {
            struck(Modifier)
            HzText(note, step = HzType.xs, color = c.fgSubtle, maxLines = 1)
        }
    } else {
        Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            struck(Modifier.weight(1f))
            HzText(note, step = HzType.xs, color = c.fgSubtle, maxLines = 1)
        }
    }
    HzButton("Reopen", onReopen, variant = HzButtonVariant.Ghost, size = HzSize.Sm, enabled = enabled, contentDescription = "Reopen: ${finding.title}")
}

/**
 * One code review finding, ready to act on (web `ai/ReviewFinding.tsx`, "Finding card"): the [active] finding opens as
 * a card (severity badge, title, "Found by" line and file:line chip; the excerpt with the flagged lines tinted; the
 * reasoning; the suggested fix as a diff with Copy; Apply fix / Reply / Dismiss and [applyHint]; the replies) and the
 * rest of [findings] collapse into a list under it, where choosing one opens it in the card. A resolved or dismissed
 * finding collapses, struck through, with Reopen.
 *
 * [active] is controlled when set (default: the first unresolved finding). Apply fix, Dismiss and Reopen show at once
 * and hold until the finding's own `status` changes; a reply shows at once and stays until its `replies` change. In
 * the reply field Enter sends and Escape closes it. Under 512 wide it takes the narrow layout (the location chip on its
 * own line, 11/18 code with a fade, actions sharing the row at 36 high).
 */
@Composable
fun HzReviewFinding(
    findings: List<HzFinding>,
    modifier: Modifier = Modifier,
    active: String? = null,
    defaultActive: String? = null,
    onActiveChange: (String) -> Unit = {},
    onApplyFix: (String) -> Unit = {},
    onReply: (String, String) -> Unit = { _, _ -> },
    onDismiss: (String) -> Unit = {},
    onReopen: (String) -> Unit = {},
    applyHint: String? = null,
    enabled: Boolean = true,
) {
    val c = HzTheme.colors
    // The user's Apply, Dismiss and Reopen: (the host's status when it was set, the shown status).
    val local = remember { mutableStateMapOf<String, Pair<HzFindingStatus, HzFindingStatus>>() }
    fun statusOf(f: HzFinding) = local[f.id]?.takeIf { it.first == f.status }?.second ?: f.status
    val first = findings.firstOrNull { !statusOf(it).settled } ?: findings.firstOrNull()
    var own by remember { mutableStateOf(defaultActive ?: first?.id ?: "") }
    val activeId = active ?: own
    var replying by remember { mutableStateOf(false) }
    val echo = remember { mutableStateMapOf<String, Pair<List<HzThreadReply>, List<HzThreadReply>>>() }
    val f = findings.firstOrNull { it.id == activeId } ?: first ?: return
    val status = statusOf(f)
    val others = findings.filter { it.id != f.id }
    val otherFiles = others.map { it.baseName }.toSet()
    val closed = others.count { statusOf(it).settled }
    val echoed = echo[f.id]?.takeIf { it.first === f.replies }?.second.orEmpty()
    val shownReplies = f.replies + echoed

    fun set(x: HzFinding, s: HzFindingStatus) { local[x.id] = x.status to s }
    fun open(id: String) { replying = false; own = id; onActiveChange(id) }
    val busy = !enabled || status == HzFindingStatus.Applying

    BoxWithConstraints(modifier.fillMaxWidth()) {
        val narrow = maxWidth < HzAgentNarrow
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (status.settled) {
                Row(
                    Modifier.fillMaxWidth().testTag(HzReviewFindingTags.Card).semantics { stateDescription = status.name }
                        .hzAgentCard().heightIn(min = 48.dp)
                        .padding(start = if (narrow) 14.dp else 16.dp, end = 12.dp, top = 8.dp, bottom = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    SeverityBadge(f.severity)
                    Settled(f, status, narrow, stacked = false, enabled = enabled) { set(f, HzFindingStatus.Open); onReopen(f.id) }
                }
            } else {
                Column(
                    Modifier.fillMaxWidth().testTag(HzReviewFindingTags.Card)
                        .semantics { contentDescription = f.title; stateDescription = status.name }
                        .hzAgentCard().padding(if (narrow) 14.dp else 16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        SeverityBadge(f.severity, Modifier.padding(top = 1.dp))
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            HzText(f.title, Modifier.semantics { heading() }, HzType.md, c.fg, HzType.semibold)
                            if (f.foundBy.isNotEmpty()) HzText(f.foundBy, step = HzType.xs, color = c.fgSubtle)
                        }
                        if (!narrow) Location(f, Modifier.widthIn(max = this@BoxWithConstraints.maxWidth * 0.45f))
                    }
                    if (narrow) Location(f)
                    if (f.code != null) Excerpt(f, narrow)
                    if (f.reasoning != null) HzAgentText(f.reasoning, step = HzType.base, lineHeight = 19.sp)
                    if (f.fix.isNotEmpty()) Fix(f, narrow)
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        val size = if (narrow) HzSize.Lg else HzSize.Sm
                        val grow = if (narrow) Modifier.weight(1f) else Modifier
                        if (f.fix.isNotEmpty()) {
                            HzButton(
                                "Apply fix", { set(f, HzFindingStatus.Resolved); onApplyFix(f.id) }, grow,
                                variant = HzButtonVariant.Primary, size = size, enabled = enabled, loading = status == HzFindingStatus.Applying,
                                leading = { HzIcon(HzIcons.Check) },
                            )
                        }
                        HzButton("Reply", { replying = true }, grow, variant = HzButtonVariant.Secondary, size = size, enabled = !busy, leading = { HzIcon(HzIcons.Reply) })
                        HzButton(
                            "Dismiss", { replying = false; set(f, HzFindingStatus.Dismissed); onDismiss(f.id) }, grow,
                            variant = HzButtonVariant.Ghost, size = size, enabled = !busy, leading = { HzIcon(HzIcons.Close) },
                        )
                        if (applyHint != null && !narrow) {
                            HzText(applyHint, Modifier.weight(1f), HzType.xs, c.fgSubtle, align = TextAlign.End, maxLines = 1)
                        }
                    }
                    if (shownReplies.isNotEmpty() || replying) {
                        Column(Modifier.fillMaxWidth().hzHairlineTop(c.line).padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                            if (shownReplies.isNotEmpty()) HzThreadMessages(shownReplies)
                            if (replying) {
                                HzReplyField(
                                    "Reply to the reviewer…", "Reply to: ${f.title}",
                                    onSend = { text ->
                                        echo[f.id] = f.replies to (echoed + HzThreadReply("You", text))
                                        onReply(f.id, text)
                                    },
                                    onCancel = { replying = false }, enabled = enabled, autoFocus = true,
                                )
                            }
                        }
                    }
                }
            }
            if (others.isNotEmpty()) {
                Column(Modifier.fillMaxWidth().testTag(HzReviewFindingTags.Others).hzAgentCard().padding(vertical = 4.dp)) {
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = if (narrow) 14.dp else 16.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        val heading = "${others.size} more ${if (others.size == 1) "finding" else "findings"}" +
                            if (otherFiles.size == 1) " in ${otherFiles.first()}" else ""
                        HzText(heading, Modifier.weight(1f), HzType.sm, c.fg, HzType.semibold, maxLines = 1)
                        if (closed > 0) HzText("$closed resolved", step = HzType.xs, color = c.fgSubtle, maxLines = 1)
                    }
                    for (x in others) {
                        val s = statusOf(x)
                        val source = remember(x.id) { MutableInteractionSource() }
                        val look = hzLook(source, null, !s.settled)
                        val lineSoft = c.lineSoft
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .testTag(HzReviewFindingTags.OtherRow)
                                .heightIn(min = 40.dp)
                                .drawBehind { drawRect(lineSoft, Offset.Zero, Size(size.width, 1.dp.toPx())) }
                                .then(
                                    if (s.settled) {
                                        Modifier
                                    } else {
                                        Modifier
                                            .background(if (look.hovered) c.hover else Color.Transparent, RoundedCornerShape(HzTheme.radius.control))
                                            .hzFocusRing(look.focused, RoundedCornerShape(HzTheme.radius.control), c.focusRing)
                                            .hzCursor(HzCursor.Pointer)
                                            .clickable(source, null, onClickLabel = "Open") { open(x.id) }
                                            .semantics(mergeDescendants = true) {
                                                contentDescription = "${x.severity.label}: ${x.title}, ${x.baseName}:${x.span}"
                                            }
                                    },
                                )
                                .padding(start = if (narrow) 14.dp else 16.dp, end = 12.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            if (s.settled) {
                                Settled(x, s, narrow, stacked = false, enabled = enabled) { set(x, HzFindingStatus.Open); onReopen(x.id) }
                            } else {
                                SeverityBadge(x.severity, if (narrow) Modifier else Modifier.width(72.dp), centred = !narrow)
                                HzText(x.title, Modifier.weight(1f), HzType.sm, c.fg, maxLines = 1)
                                if (!narrow) HzText("${x.baseName}:${x.line}", step = HzType.xs, color = c.fgSubtle, mono = true, maxLines = 1)
                                HzIcon(HzIcons.ChevronDown, size = 14.dp, color = c.fgSubtle)
                            }
                        }
                    }
                }
            }
        }
    }
}
