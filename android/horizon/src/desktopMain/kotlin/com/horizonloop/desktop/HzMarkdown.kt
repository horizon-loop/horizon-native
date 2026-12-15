package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzTextStep
import kotlinx.coroutines.delay

// ---------------------------------------------------------------------------------------------------------------
// Markdown-lite (web `ai/Markdown.tsx`): paragraphs, bold, italic, code, safe links, lists, quotes, headings, fenced
// code and tables. The source is never interpreted as markup beyond these.
// ---------------------------------------------------------------------------------------------------------------

/** Table column alignment. */
enum class HzMdAlign { Left, Center, Right }

/** One block of Markdown source. */
sealed class HzMdBlock {
    data class Paragraph(val text: String) : HzMdBlock()
    data class Heading(val level: Int, val text: String) : HzMdBlock()
    data class BulletList(val items: List<String>) : HzMdBlock()
    data class OrderedList(val items: List<String>) : HzMdBlock()
    data class Quote(val text: String) : HzMdBlock()
    data class Code(val lang: String, val code: String) : HzMdBlock()
    data class Table(val head: List<String>, val align: List<HzMdAlign>, val rows: List<List<String>>) : HzMdBlock()
}

private val FENCE = Regex("""^\s*```([\w+#.-]*)\s*$""")
private val FENCE_END = Regex("""^\s*```\s*$""")
private val HEADING = Regex("""^(#{1,6})\s+(.*)$""")
private val UL = Regex("""^\s*[-*+]\s+(.*)$""")
private val OL = Regex("""^\s*\d+[.)]\s+(.*)$""")
private val QUOTE = Regex("""^\s*>\s?(.*)$""")
private val TABLE_SEP = Regex("""^\s*\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)*\|?\s*$""")

/** Splits a table row on pipes outside code spans; `\|` is a literal pipe. */
private fun cells(line: String): List<String> {
    val t = line.trim()
    val out = ArrayList<String>()
    val cur = StringBuilder()
    var inCode = false
    var i = 0
    while (i < t.length) {
        val ch = t[i]
        if (ch == '\\' && t.getOrNull(i + 1) == '|') { cur.append('|'); i += 2; continue }
        if (ch == '`') inCode = !inCode
        if (ch == '|' && !inCode) { out += cur.toString().trim(); cur.clear(); i++; continue }
        cur.append(ch)
        i++
    }
    out += cur.toString().trim()
    if (t.startsWith("|")) out.removeAt(0)
    if (out.isNotEmpty() && Regex("""(^|[^\\])\|$""").containsMatchIn(t)) out.removeAt(out.lastIndex)
    return out
}

private fun isTableStart(lines: List<String>, n: Int) =
    lines[n].contains('|') && n + 1 < lines.size && lines[n + 1].contains('-') && TABLE_SEP.matches(lines[n + 1])

/** Web `parseBlocks`. */
fun hzParseMarkdown(source: String): List<HzMdBlock> {
    val lines = source.replace("\r\n", "\n").replace('\r', '\n').split("\n")
    val blocks = ArrayList<HzMdBlock>()
    var i = 0
    fun startsBlock(n: Int): Boolean {
        val l = lines[n]
        return FENCE.matches(l) || HEADING.matches(l) || UL.matches(l) || OL.matches(l) || QUOTE.matches(l) || isTableStart(lines, n)
    }
    while (i < lines.size) {
        val line = lines[i]
        if (line.isBlank()) { i++; continue }
        val fence = FENCE.matchEntire(line)
        if (fence != null) {
            val body = ArrayList<String>()
            i++
            while (i < lines.size && !FENCE_END.matches(lines[i])) body += lines[i++]
            i++ // the closing fence (an unterminated fence runs to the end while streaming)
            blocks += HzMdBlock.Code(fence.groupValues[1], body.joinToString("\n"))
            continue
        }
        val heading = HEADING.matchEntire(line)
        if (heading != null) {
            blocks += HzMdBlock.Heading(heading.groupValues[1].length, heading.groupValues[2])
            i++
            continue
        }
        if (isTableStart(lines, i)) {
            val head = cells(line)
            val align = cells(lines[i + 1]).map {
                when {
                    it.startsWith(":") && it.endsWith(":") -> HzMdAlign.Center
                    it.endsWith(":") -> HzMdAlign.Right
                    else -> HzMdAlign.Left
                }
            }
            val rows = ArrayList<List<String>>()
            i += 2
            while (i < lines.size && lines[i].isNotBlank() && lines[i].contains('|')) rows += cells(lines[i++])
            blocks += HzMdBlock.Table(head, align, rows)
            continue
        }
        if (QUOTE.matches(line)) {
            val body = ArrayList<String>()
            while (i < lines.size) {
                val m = QUOTE.matchEntire(lines[i]) ?: break
                body += m.groupValues[1]
                i++
            }
            blocks += HzMdBlock.Quote(body.joinToString(" "))
            continue
        }
        val listRe = if (UL.matches(line)) UL else if (OL.matches(line)) OL else null
        if (listRe != null) {
            val items = ArrayList<String>()
            while (i < lines.size) {
                val m = listRe.matchEntire(lines[i]) ?: break
                items += m.groupValues[1]
                i++
            }
            blocks += if (listRe == UL) HzMdBlock.BulletList(items) else HzMdBlock.OrderedList(items)
            continue
        }
        val para = arrayListOf(line.trim())
        i++
        while (i < lines.size && lines[i].isNotBlank() && !startsBlock(i)) para += lines[i++].trim()
        blocks += HzMdBlock.Paragraph(para.joinToString(" "))
    }
    return blocks
}

/** While text is still arriving, an opener on the last line that has not closed yet (`**`, `*`, a backtick) is hidden. */
internal fun hzHideDangling(source: String): String {
    val fences = Regex("""(?m)^\s*```""").findAll(source).count()
    if (fences % 2 == 1) return source
    val nl = source.lastIndexOf('\n') + 1
    val line = source.substring(nl)
    if (line.split("`").size % 2 == 0) {
        val k = line.lastIndexOf('`')
        return source.substring(0, nl) + line.removeRange(k, k + 1)
    }
    val bullet = Regex("""^\s*(?:[-*+]|\d+[.)])\s+""").find(line)?.value?.length ?: 0
    var out = line.substring(bullet)
    if (Regex("""\*\*""").findAll(out).count() % 2 == 1) {
        val k = out.lastIndexOf("**")
        out = out.removeRange(k, k + 2)
    }
    if (out.replace("**", "").count { it == '*' } % 2 == 1) {
        val k = out.lastIndexOf('*')
        out = out.removeRange(k, k + 1)
    }
    return source.substring(0, nl) + line.substring(0, bullet) + out
}

/** Web `isSafeUrl`: only http(s), mailto and relative URLs become links. */
fun hzIsSafeUrl(url: String?): Boolean {
    if (url == null) return false
    val u = url.trim { it <= ' ' }.replace(Regex("[\t\n\r]"), "").replace('\\', '/')
    if (u.isEmpty() || u.startsWith("//")) return false
    if (Regex("^(https?:|mailto:)", RegexOption.IGNORE_CASE).containsMatchIn(u)) return true
    return !Regex("^[a-z][a-z0-9+.-]*:", RegexOption.IGNORE_CASE).containsMatchIn(u)
}

private val INLINE = Regex(
    """(`[^`\n]+`)|(\*\*\*[^*\n]+\*\*\*)|(\*\*(?=\S)(?:[^*\n]|\*[^*\n]+\*)+?\*\*)|(\*[^*\s][^*\n]*\*)|(\[[^\[\]\n]+]\((?:[^()\s]|\([^()\s]*\))+\))""",
)
private val LINK = Regex("""^\[([^\[\]\n]+)]\(((?:[^()\s]|\([^()\s]*\))+)\)$""")

/** The inline code spans of one text block, by placeholder id. */
private class Inline(val text: AnnotatedString, val code: Map<String, String>)

/** Web `inline`: code spans become placeholders (drawn as chips), the rest styled runs; unsafe links keep their label. */
private fun inline(text: String, linkColor: Color): Inline {
    val code = LinkedHashMap<String, String>()
    fun AnnotatedString.Builder.walk(src: String) {
        var rest = src
        while (rest.isNotEmpty()) {
            val m = INLINE.find(rest)
            if (m == null) { append(rest); break }
            if (m.range.first > 0) append(rest.substring(0, m.range.first))
            val tok = m.value
            val g = m.groups
            when {
                g[1] != null -> {
                    val id = "code${code.size}"
                    code[id] = tok.substring(1, tok.length - 1)
                    appendInlineContent(id, code.getValue(id))
                }
                g[2] != null -> withStyle(SpanStyle(fontWeight = HzType.semibold, fontStyle = FontStyle.Italic)) { walk(tok.substring(3, tok.length - 3)) }
                g[3] != null -> withStyle(SpanStyle(fontWeight = HzType.semibold)) { walk(tok.substring(2, tok.length - 2)) }
                g[4] != null -> withStyle(SpanStyle(fontStyle = FontStyle.Italic)) { walk(tok.substring(1, tok.length - 1)) }
                else -> {
                    val l = LINK.matchEntire(tok)!!
                    val label = l.groupValues[1]
                    val url = l.groupValues[2]
                    if (hzIsSafeUrl(url)) {
                        val styles = TextLinkStyles(
                            SpanStyle(brush = hzTextBrush(linkColor)),
                            hoveredStyle = SpanStyle(brush = hzTextBrush(linkColor), textDecoration = TextDecoration.Underline),
                        )
                        withLink(LinkAnnotation.Url(url, styles)) { append(label) }
                    } else {
                        append(label)
                    }
                }
            }
            rest = rest.substring(m.range.last + 1)
        }
    }
    val built = buildAnnotatedString { walk(text) }
    return Inline(built, code)
}

private const val CARET_ID = "hz-caret"

/**
 * Text with Markdown inline runs: inline code as chips (`rounded-hz-chip bg-hz-inset px-1 py-px`, `sm` mono), bold
 * semibold, italic, links in `accent-fg` (underlined on hover). [tail] fades the last 3.5em of the last line to
 * transparent (web `hz-stream-tail`); [caret] puts the streaming caret after the text (web `Caret`: 2 wide, 16 high,
 * `ai-2`, 2 after the text, its foot 2 under the baseline), blinking while [caretIdle].
 */
@Composable
internal fun HzInlineText(
    source: String,
    modifier: Modifier = Modifier,
    step: HzTextStep = HzType.md,
    color: Color = HzTheme.colors.fg,
    weight: androidx.compose.ui.text.font.FontWeight = HzType.regular,
    tail: Boolean = false,
    caret: Boolean = false,
    caretIdle: Boolean = false,
) {
    val c = HzTheme.colors
    val parsed = remember(source, c.accentFg) { inline(source, c.accentFg) }
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val codeStyle = hzTextStyle(HzType.sm, color = c.fg, mono = true)
    val inlineContent = HashMap<String, InlineTextContent>()
    for ((id, code) in parsed.code) {
        val w = measurer.measure(code, codeStyle, softWrap = false, maxLines = 1).size.width
        val widthSp = with(density) { (w + 8.dp.roundToPx()).toSp() }
        inlineContent[id] = InlineTextContent(Placeholder(widthSp, 18.sp, PlaceholderVerticalAlign.TextCenter)) {
            Box(
                Modifier.fillMaxWidth().height(18.dp).background(c.inset, RoundedCornerShape(HzTheme.radius.chip)).padding(horizontal = 4.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                BasicText(code, style = codeStyle, maxLines = 1, softWrap = false)
            }
        }
    }
    val text = if (caret) {
        // The caret's room in the line (ml-0.5 + w-0.5); it is drawn over it below.
        inlineContent[CARET_ID] = InlineTextContent(Placeholder(4.sp, 16.sp, PlaceholderVerticalAlign.TextCenter)) {}
        buildAnnotatedString { append(parsed.text); appendInlineContent(CARET_ID, " ") }
    } else {
        parsed.text
    }
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    val blink = if (caret && caretIdle && !HzTheme.reducedMotion) {
        val t = rememberInfiniteTransition("hz-caret")
        t.animateFloat(1f, 0f, infiniteRepeatable(tween(1000, easing = LinearEasing), RepeatMode.Reverse), "a").value
    } else {
        1f
    }
    val textEnd = if (caret) text.length - 1 else text.length
    val style = hzTextStyle(step, weight, color)
    BasicText(
        text,
        // Inline code (placeholders) and the stream decorations move with the prose glyphs.
        modifier.hzWebBaseline(style).then(
            if (tail || caret) {
                Modifier.hzStreamDecor({ layout }, textEnd, step.size, tail, if (caret) c.ai2.copy(alpha = c.ai2.alpha * blink) else null)
            } else {
                Modifier
            },
        ),
        style = style,
        inlineContent = inlineContent,
        onTextLayout = { layout = it },
    )
}

/**
 * Web `hz-stream-tail` on the last line (the glyphs in the last 3.5em before [end] fade out towards it, when [tail])
 * and the streaming caret in [caret] at [end].
 */
private fun Modifier.hzStreamDecor(layout: () -> TextLayoutResult?, end: Int, size: TextUnit, tail: Boolean, caret: Color?): Modifier =
    graphicsLayer { if (tail) compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
        drawContent()
        val l = layout() ?: return@drawWithContent
        val line = l.getLineForOffset((end - 1).coerceAtLeast(0))
        val right = if (end > 0) l.getHorizontalPosition(end, usePrimaryDirection = true) else l.getLineLeft(line)
        if (tail && end > 0) {
            val fade = 3.5f * size.toPx()
            val top = l.getLineTop(line)
            val bottom = l.getLineBottom(line)
            val left = maxOf(l.getLineLeft(line), right - fade)
            drawRect(
                Brush.horizontalGradient(listOf(Color.Black, Color.Transparent), startX = right - fade, endX = right),
                Offset(left, top), Size(right - left, bottom - top), blendMode = BlendMode.DstIn,
            )
        }
        if (caret != null) {
            val at = l.getLineForOffset(end)
            val x = l.getHorizontalPosition(end, usePrimaryDirection = true) + 2.dp.toPx()
            val foot = l.getLineBaseline(at) + 2.dp.toPx()
            drawRect(caret, Offset(x, foot - 16.dp.toPx()), Size(2.dp.toPx(), 16.dp.toPx()))
        }
    }

/**
 * Markdown-lite renderer (web `ai/Markdown.tsx`): a column of blocks 12 apart in `text-md`: paragraphs, headings
 * (xl, lg, then md semibold), bullet lists (20 indent, subtle discs) and numbered lists (muted numbers) 4 apart,
 * quotes (2px `line-strong` rule, 12 indent, muted), fenced code as [HzCodeBlock] and tables on the inset colour.
 * While [streaming], openers that have not closed on the last line are hidden and the last block's text fades at its
 * tail; [caret] follows the last block's text (on its own line after a code block or table).
 */
@Composable
fun HzMarkdown(
    source: String,
    modifier: Modifier = Modifier,
    streaming: Boolean = false,
    onCopyCode: (String) -> Unit = {},
    caret: Boolean = false,
) {
    val blocks = remember(source, streaming) { hzParseMarkdown(if (streaming) hzHideDangling(source) else source) }
    val c = HzTheme.colors
    val idle = source.isEmpty()
    Column(modifier, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (blocks.isEmpty() && caret) HzCaret(idle = idle)
        blocks.forEachIndexed { i, b ->
            val last = i == blocks.lastIndex
            val tail = streaming && last
            val trail = caret && last
            when (b) {
                is HzMdBlock.Paragraph -> HzInlineText(b.text, tail = tail, caret = trail, caretIdle = idle)
                is HzMdBlock.Heading -> HzInlineText(
                    b.text, step = when (b.level) { 1 -> HzType.xl; 2 -> HzType.lg; 3, 4 -> HzType.md; else -> HzType.base },
                    weight = HzType.semibold, tail = tail, caret = trail, caretIdle = idle,
                )
                is HzMdBlock.BulletList, is HzMdBlock.OrderedList -> {
                    val items = if (b is HzMdBlock.BulletList) b.items else (b as HzMdBlock.OrderedList).items
                    val ordered = b is HzMdBlock.OrderedList
                    Column(Modifier.padding(start = 20.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        items.forEachIndexed { j, item ->
                            val end = j == items.lastIndex
                            Box {
                                HzListMarker(ordered, j + 1)
                                HzInlineText(item, tail = tail && end, caret = trail && end, caretIdle = idle)
                            }
                        }
                    }
                }
                is HzMdBlock.Quote -> Box(
                    Modifier.drawBehind { drawRect(c.lineStrong, Offset.Zero, Size(2.dp.toPx(), size.height)) }.padding(start = 14.dp),
                ) {
                    HzInlineText(b.text, color = c.fgMuted, tail = tail, caret = trail, caretIdle = idle)
                }
                is HzMdBlock.Code -> Column {
                    HzCodeBlock(b.code, language = hzLanguageOf(b.lang), onCopy = onCopyCode)
                    if (trail) HzCaret(idle = idle)
                }
                is HzMdBlock.Table -> Column {
                    HzMdTable(b)
                    if (trail) HzCaret(idle = idle)
                }
            }
        }
    }
}

/** The outside list marker: a 5px `fg-subtle` disc centred 14 before the text, or a muted "n." ending 6 before it. */
@Composable
private fun HzListMarker(ordered: Boolean, n: Int) {
    val c = HzTheme.colors
    if (ordered) {
        HzText("$n.", Modifier.offset(x = (-26).dp).width(20.dp), HzType.md, c.fgMuted, align = TextAlign.End, maxLines = 1)
    } else {
        Box(Modifier.offset(x = (-16.5).dp, y = 8.dp).size(5.dp).background(c.fgSubtle, CircleShape))
    }
}

@Composable
private fun HzMdTable(t: HzMdBlock.Table) {
    val c = HzTheme.colors
    val shape = RoundedCornerShape(HzTheme.radius.card)
    fun align(i: Int) = when (t.align.getOrNull(i) ?: HzMdAlign.Left) {
        HzMdAlign.Left -> TextAlign.Start
        HzMdAlign.Center -> TextAlign.Center
        HzMdAlign.Right -> TextAlign.End
    }
    Column(Modifier.fillMaxWidth().background(c.inset, shape)) {
        Row(Modifier.fillMaxWidth()) {
            t.head.forEachIndexed { j, h ->
                Box(Modifier.weight(1f).padding(horizontal = 12.dp, vertical = 6.dp)) {
                    HzInlineText(h, Modifier.fillMaxWidth(), HzType.base, c.fg, HzType.semibold)
                }
            }
        }
        for (r in t.rows) {
            Row(Modifier.fillMaxWidth().drawBehind { drawRect(c.line, Offset.Zero, Size(size.width, 1.dp.toPx())) }) {
                t.head.indices.forEach { j ->
                    Box(Modifier.weight(1f).padding(horizontal = 12.dp, vertical = 6.dp)) {
                        BasicTextAligned(r.getOrElse(j) { "" }, align(j))
                    }
                }
            }
        }
    }
}

@Composable
private fun BasicTextAligned(text: String, align: TextAlign) {
    val c = HzTheme.colors
    val style = hzTextStyle(HzType.base, color = c.fgMuted, align = align)
    BasicText(text, Modifier.fillMaxWidth().hzWebBaseline(style), style = style)
}

/** Markdown fence names to [HzCodeLanguage] (web `toLanguage`). */
fun hzLanguageOf(lang: String): HzCodeLanguage = when (lang.lowercase()) {
    "kotlin", "kt" -> HzCodeLanguage.Kotlin
    "typescript", "ts" -> HzCodeLanguage.TypeScript
    "tsx", "jsx" -> HzCodeLanguage.Tsx
    "javascript", "js" -> HzCodeLanguage.JavaScript
    "python", "py" -> HzCodeLanguage.Python
    "go" -> HzCodeLanguage.Go
    "rust", "rs" -> HzCodeLanguage.Rust
    "json" -> HzCodeLanguage.Json
    "bash", "sh", "shell", "zsh" -> HzCodeLanguage.Bash
    "diff" -> HzCodeLanguage.Diff
    else -> HzCodeLanguage.Plain
}

/** Code lines (code blocks, diffs): `sm` JetBrains Mono on 20 lines. */
@Composable @ReadOnlyComposable
internal fun hzCodeLineStyle(color: Color): TextStyle =
    hzTextStyle(HzTextStep(HzType.sm.size, 20.sp), color = color, mono = true)

/** Test tags of the code block. */
object HzCodeBlockTags {
    const val Header = "hz-code-header"
    const val Body = "hz-code-body"
}

/** Puts [text] on the system clipboard (no clipboard, as in headless runs: nothing happens). */
internal fun hzCopyToClipboard(text: String): Boolean = runCatching {
    java.awt.Toolkit.getDefaultToolkit().systemClipboard.setContents(java.awt.datatransfer.StringSelection(text), null)
}.isSuccess

/**
 * A fenced code surface (web `ai/CodeBlock.tsx`): card radius on `inset`, a 32 high `panel` header (12 left, 6 right,
 * 8 apart) with the file icon and [filename], the language in caps (`fg-subtle`, `fg-muted` without a file name), then
 * at the end the success Applied badge when [applied], a small ghost Copy button (it copies [code] and reads "Copied"
 * with a success check for 1.5 s, calling [onCopy]), Insert (ghost) when [onInsert] is set and the AI Apply when
 * [onApply] is set and not [applied]; then the body: `sm` JetBrains Mono on 20 lines, 10 above and below, 12 either
 * side, syntax-coloured, added and removed lines of a [diff] tinted success and danger across the whole width.
 * [showLineNumbers] puts a 36 gutter of 1-based numbers (`xs` subtle, tabular, right-aligned, 12 before the code) in
 * front of each line. The body scrolls past [maxHeight]; long lines scroll sideways, or wrap with [wrap].
 */
@Composable
fun HzCodeBlock(
    code: String,
    modifier: Modifier = Modifier,
    language: HzCodeLanguage = HzCodeLanguage.Plain,
    filename: String? = null,
    lines: List<HzCodeLine>? = null,
    diff: Boolean = language == HzCodeLanguage.Diff,
    maxHeight: Dp? = null,
    onCopy: (String) -> Unit = {},
    label: String? = null,
    showLineNumbers: Boolean = false,
    wrap: Boolean = false,
    applied: Boolean = false,
    onApply: (() -> Unit)? = null,
    onInsert: (() -> Unit)? = null,
) {
    val c = HzTheme.colors
    val rows = remember(code, language, lines) { lines ?: hzHighlight(code, language) }
    var copied by remember { mutableStateOf(0) }
    LaunchedEffect(copied) {
        if (copied > 0) {
            delay(1500)
            copied = 0
        }
    }
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val langName = if (language == HzCodeLanguage.Plain) "text" else language.name.lowercase()
    Column(
        modifier
            .semantics { contentDescription = filename ?: "$langName code" }
            .background(c.inset, shape)
            .clip(shape),
    ) {
        Row(
            Modifier.testTag(HzCodeBlockTags.Header).fillMaxWidth().height(32.dp).background(c.panel).padding(start = 12.dp, end = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (filename != null) {
                HzFileIcon(hzFileKindFromName(filename), Modifier.testTag(HzTags.Item))
                HzText(filename, Modifier.testTag(HzTags.Item), HzType.sm, c.fg, HzType.medium, maxLines = 1)
            }
            HzCaps(langName, Modifier.testTag(HzTags.Item), color = if (filename != null) c.fgSubtle else c.fgMuted)
            Spacer(Modifier.weight(1f))
            if (applied) HzBadge("Applied", Modifier.testTag(HzTags.Item), tone = HzTone.Success, size = HzBadgeSize.Sm, icon = HzIcons.Check)
            HzButton(
                if (copied > 0) "Copied" else "Copy",
                onClick = {
                    onCopy(code)
                    if (hzCopyToClipboard(code)) copied++
                },
                modifier = Modifier.testTag(HzTags.Item),
                variant = HzButtonVariant.Ghost,
                size = HzSize.Sm,
                leading = { if (copied > 0) HzIcon(HzIcons.Check, color = c.successFg) else HzIcon(HzIcons.Copy) },
                contentDescription = "Copy code",
            )
            if (onInsert != null) HzButton("Insert", onInsert, Modifier.testTag(HzTags.Item), variant = HzButtonVariant.Ghost, size = HzSize.Sm)
            if (onApply != null && !applied) HzButton("Apply", onApply, Modifier.testTag(HzTags.Item), variant = HzButtonVariant.Ai, size = HzSize.Sm)
        }
        BoxWithConstraints(
            Modifier.testTag(HzCodeBlockTags.Body).fillMaxWidth()
                .then(if (maxHeight != null) Modifier.heightIn(max = maxHeight) else Modifier)
                .semantics { contentDescription = label ?: (filename?.let { "$it source" } ?: "Code") },
        ) {
            val view = maxWidth
            // The body scrolls only past its max height (inside a scrolling thread it simply grows).
            Column((if (maxHeight != null) Modifier.verticalScroll(rememberScrollState()) else Modifier).padding(vertical = 10.dp)) {
                Column(
                    if (wrap) Modifier.fillMaxWidth()
                    else Modifier.horizontalScroll(rememberScrollState()).widthIn(min = view).width(IntrinsicSize.Max),
                ) {
                    val style = hzCodeLineStyle(c.fg)
                    rows.forEachIndexed { i, line ->
                        val tint = when (if (diff) line.diff else null) {
                            HzDiff.Add -> c.successTint
                            HzDiff.Remove -> c.dangerTint
                            null -> Color.Transparent
                        }
                        val text = buildAnnotatedString {
                            if (line.tokens.isEmpty()) append(" ")
                            for (t in line.tokens) {
                                withStyle(SpanStyle(brush = hzTextBrush(t.kind?.color(c) ?: c.fg), fontStyle = if (t.kind == HzSyntax.Comment) FontStyle.Italic else null)) {
                                    append(t.text)
                                }
                            }
                        }
                        Row(Modifier.fillMaxWidth().background(tint)) {
                            if (showLineNumbers) {
                                HzText(
                                    "${i + 1}", Modifier.width(36.dp).padding(end = 12.dp), HzType.xs, c.fgSubtle, mono = true,
                                    align = TextAlign.End, maxLines = 1, tabular = true,
                                )
                            }
                            BasicText(
                                text,
                                (if (wrap) Modifier.weight(1f) else Modifier).padding(start = if (showLineNumbers) 0.dp else 12.dp, end = 12.dp)
                                    .hzWebBaseline(style),
                                style = style, softWrap = wrap, maxLines = if (wrap) Int.MAX_VALUE else 1,
                            )
                        }
                    }
                }
            }
        }
    }
}

