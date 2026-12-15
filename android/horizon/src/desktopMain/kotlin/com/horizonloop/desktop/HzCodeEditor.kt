package com.horizonloop.desktop

import androidx.compose.foundation.layout.offset
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzTextStep

/** Web `CodeEditor` `fontSize`: the code step and its line height. */
enum class HzCodeFontSize(internal val step: HzTextStep) {
    S12(HzTextStep(12.sp, 20.sp)),
    S13(HzTextStep(13.sp, 21.sp)),
    S14(HzTextStep(14.sp, 22.sp)),
}

/** Test tags of the code editor. */
object HzCodeEditorTags {
    const val Breakpoint = "hz-code-breakpoint"
    const val Text = "hz-code-text"
    const val Row = "hz-code-row"
}

/** Spaces per indent guide (web `INDENT`). */
private const val INDENT = 4

/** JetBrains Mono's descender (300 / 1000 units): CSS `text-bottom` sits this far under the baseline. */
private const val MONO_DESCENT = 0.3f

/** JetBrains Mono's ascender (1020 / 1000 units): the top of an inline box's content area above the baseline. */
private const val MONO_ASCENT = 1.02f

/**
 * A read-only code surface (web `shell/CodeEditor.tsx`): `surface`, JetBrains Mono at [fontSize] (13 on 21 by default),
 * 10 top and bottom padding. The gutter (16 breakpoint slot, 34 right-aligned `xs` `fg-subtle` line numbers with 12
 * after them, a 3px VCS [HzCodeLine.marker] bar) and the code (14 left, 16 right padding) share each row. Rows show
 * the [caretLine] (`caret-row` with a 2px caret after the text), [selection] (`selected`), diff tints and signs,
 * `line` indent guides every 4 leading spaces, ghost suggestions (italic `fg-subtle` with a "Tab to accept" chip 10
 * after the text) and [inlineHints] (24 after it). Unwrapped, long lines scroll sideways; [wrap] wraps them and puts
 * the chip and hints at the row's bottom right.
 *
 * Breakpoints are controlled ([breakpoints]) or start at [defaultBreakpoints]; a click on the slot (or Enter and
 * Space on the focused one) toggles its line and calls [onToggleBreakpoint]. The gutter is one tab stop (Up, Down,
 * Home, End move along it); the code is a focusable read-only text area named [label]. Line numbers start at
 * [firstLine]; every line argument uses displayed numbers.
 */
@Composable
fun HzCodeEditor(
    lines: List<HzCodeLine>,
    modifier: Modifier = Modifier,
    firstLine: Int = 1,
    caretLine: Int? = null,
    selection: IntRange? = null,
    showGutter: Boolean = true,
    wrap: Boolean = false,
    fontSize: HzCodeFontSize = HzCodeFontSize.S13,
    breakpoints: Set<Int>? = null,
    defaultBreakpoints: Set<Int> = emptySet(),
    onToggleBreakpoint: (Int) -> Unit = {},
    inlineHints: Map<Int, @Composable () -> Unit> = emptyMap(),
    label: String = "Code editor",
) {
    val c = HzTheme.colors
    var ownBps by remember { mutableStateOf(defaultBreakpoints) }
    val bps = breakpoints ?: ownBps
    val toggle = { n: Int ->
        if (breakpoints == null) ownBps = if (n in ownBps) ownBps - n else ownBps + n
        onToggleBreakpoint(n)
    }
    val numbers = lines.indices.map { firstLine + it }
    val roving = remember { HzRoving() }
    val stop = roving.focusId?.toIntOrNull()?.takeIf { it in numbers } ?: caretLine?.takeIf { it in numbers } ?: firstLine
    val step = fontSize.step
    val measurer = rememberTextMeasurer()
    val codeStyle = hzTextStyle(step, mono = true)
    val ch = remember(fontSize) { measurer.measure("0".repeat(16), codeStyle).size.width / 16f }
    val textSource = remember { MutableInteractionSource() }
    val textFocused by textSource.collectIsFocusedAsState()

    val gutterKeys = Modifier.onPreviewKeyEvent { e ->
        if (!e.plainDown()) return@onPreviewKeyEvent false
        val at = roving.focusId?.toIntOrNull()?.takeIf { it in numbers } ?: return@onPreviewKeyEvent false
        val i = numbers.indexOf(at)
        val to = when (e.key) {
            Key.DirectionDown -> numbers.getOrNull(i + 1) ?: at
            Key.DirectionUp -> numbers.getOrNull(i - 1) ?: at
            Key.MoveHome -> numbers.first()
            Key.MoveEnd -> numbers.last()
            else -> return@onPreviewKeyEvent false
        }
        roving.focus(to.toString())
        true
    }

    BoxWithConstraints(modifier.background(c.surface)) {
        // In the rows' (sub)composition, so a new tab stop is focusable before it is asked to take focus.
        HzRovingEffect(roving)
        val viewport = maxWidth
        val h = rememberScrollState()
        val v = rememberScrollState()
        Column(
            Modifier.fillMaxSize().verticalScroll(v)
                .then(if (wrap) Modifier else Modifier.horizontalScroll(h))
                .padding(vertical = 10.dp),
        ) {
            Column(
                (if (wrap) Modifier.width(viewport) else Modifier.widthIn(min = viewport).width(IntrinsicSize.Max))
                    .then(gutterKeys),
            ) {
                lines.forEachIndexed { i, line ->
                    val n = numbers[i]
                    val rowBg = when {
                        line.diff == HzDiff.Add -> c.successTint
                        line.diff == HzDiff.Remove -> c.dangerTint
                        n == caretLine -> c.caretRow
                        selection != null && n in selection -> c.selected
                        else -> null
                    }
                    val hint = inlineHints[n]
                    val after = line.ghost != null || hint != null
                    Row(
                        // Intrinsic height: the marker bar fills the row (a wrapped row is several lines tall).
                        Modifier.testTag(HzCodeEditorTags.Row).fillMaxWidth().height(IntrinsicSize.Min)
                            .heightIn(min = step.lineHeight.value.dp)
                            .then(if (rowBg != null) Modifier.background(rowBg) else Modifier)
                            .then(if (wrap && after) Modifier.padding(bottom = 20.dp) else Modifier),
                    ) {
                        if (showGutter) {
                            HzBreakpoint(
                                n, n in bps, n.toString() == stop.toString(), roving, step,
                            ) { toggle(n) }
                            Box(Modifier.width(34.dp).height(step.lineHeight.value.dp).padding(end = 12.dp), contentAlignment = Alignment.CenterEnd) {
                                val numberStyle = hzTextStyle(HzTextStep(HzType.xs.size, step.lineHeight), color = c.fgSubtle, mono = true)
                                BasicText(
                                    n.toString(),
                                    Modifier.hzWebBaseline(numberStyle),
                                    style = numberStyle,
                                    maxLines = 1,
                                    softWrap = false,
                                )
                            }
                            Box(Modifier.width(3.dp).fillMaxHeight()) {
                                val marker = line.marker
                                if (marker != null) {
                                    val color = when (marker) {
                                        HzVcsMarker.Added -> c.vcsAdded
                                        HzVcsMarker.Modified -> c.vcsModified
                                        HzVcsMarker.Deleted -> c.vcsDeleted
                                    }
                                    Box(Modifier.fillMaxSize().background(color, RoundedCornerShape(HzTheme.radius.chip)))
                                }
                            }
                        }
                        HzCodeText(
                            line, n == caretLine, wrap, ch, step, codeStyle.color,
                            hint,
                            Modifier.weight(1f, fill = wrap).then(if (wrap) Modifier else Modifier.fillMaxWidth()),
                        )
                    }
                }
            }
        }
        // The code column as one read-only, focusable text region (web `role="textbox"`), over the rows' code.
        Box(
            Modifier.fillMaxSize().padding(start = if (showGutter) 53.dp else 0.dp)
                .testTag(HzCodeEditorTags.Text)
                .semantics { contentDescription = label }
                .hzFocusRing(textFocused, RoundedCornerShape(HzTheme.radius.chip), c.focusRing)
                .focusable(interactionSource = textSource),
        )
    }
}

@Composable
private fun HzBreakpoint(n: Int, on: Boolean, tabStop: Boolean, roving: HzRoving, step: HzTextStep, onToggle: () -> Unit) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val danger = c.danger
    Box(
        Modifier
            .testTag(HzCodeEditorTags.Breakpoint)
            .width(16.dp).height(step.lineHeight.value.dp)
            .hzFocusRing(look.focused, RoundedCornerShape(HzTheme.radius.chip), c.focusRing)
            .focusRequester(roving.requester(n.toString()))
            .focusProperties { canFocus = tabStop }
            .onFocusChanged { if (it.isFocused) roving.focusId = n.toString() }
            .clickable(source, indication = null, role = Role.Switch, onClick = onToggle)
            .semantics {
                contentDescription = "Toggle breakpoint on line $n"
                selected = on
            },
        contentAlignment = Alignment.Center,
    ) {
        Box(
            Modifier.size(9.dp).drawBehind {
                val r = size.minDimension / 2f
                when {
                    on -> {
                        drawCircle(danger.copy(alpha = danger.alpha * 0.2f), r + 2.dp.toPx())
                        drawCircle(danger, r)
                    }
                    look.hovered -> drawCircle(danger.copy(alpha = danger.alpha * 0.3f), r)
                }
            },
        )
    }
}

@Composable
private fun HzCodeText(
    line: HzCodeLine,
    caret: Boolean,
    wrap: Boolean,
    ch: Float,
    step: HzTextStep,
    @Suppress("UNUSED_PARAMETER") base: Color,
    hint: (@Composable () -> Unit)?,
    modifier: Modifier,
) {
    val c = HzTheme.colors
    val first = line.tokens.firstOrNull()
    val lead = if (first != null && first.kind == null) first.text.takeWhile { it == ' ' }.length else 0
    val guides = lead / INDENT
    val text: AnnotatedString = buildAnnotatedString {
        for (t in line.tokens) {
            withStyle(SpanStyle(brush = hzTextBrush(t.kind?.color(c) ?: c.fg), fontStyle = if (t.kind == HzSyntax.Comment) FontStyle.Italic else null)) {
                append(t.text)
            }
        }
        if (line.ghost != null) withStyle(SpanStyle(brush = hzTextBrush(c.fgSubtle), fontStyle = FontStyle.Italic)) { append(line.ghost) }
    }
    val codeEnd = line.text.length
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    val fg = c.fg
    val guide = c.line
    val size = step.size.value
    val density = LocalDensity.current.density
    Box(modifier.padding(start = 14.dp, end = 16.dp)) {
        val diff = line.diff
        if (diff != null) {
            val signStyle = hzTextStyle(step, color = if (diff == HzDiff.Add) c.successFg else c.dangerFg, mono = true)
            BasicText(
                if (diff == HzDiff.Add) "+" else "−",
                Modifier.offset(x = (-12).dp).hzWebBaseline(signStyle),
                style = signStyle,
            )
        }
        val style = hzTextStyle(step, mono = true)
        BasicText(
            text,
            // The indent guides and the caret follow the glyphs.
            Modifier.hzWebBaseline(style).drawWithContent {
                val l = layout
                if (l != null && guides > 0) {
                    val base = l.getLineBaseline(0)
                    val top = base - MONO_ASCENT * size * density
                    val bottom = base + MONO_DESCENT * size * density
                    for (g in 0 until guides) {
                        drawRect(guide, Offset(g * INDENT * ch, top), Size(1.dp.toPx(), bottom - top))
                    }
                }
                drawContent()
                if (caret && l != null) {
                    val endLine = l.getLineForOffset(codeEnd)
                    val x = l.getHorizontalPosition(codeEnd, true) + 1.dp.toPx()
                    val bottom = l.getLineBaseline(endLine) + MONO_DESCENT * size * density
                    val height = 1.15f * size * density
                    drawRoundRect(
                        fg, Offset(x, bottom - height), Size(2.dp.toPx(), height),
                        androidx.compose.ui.geometry.CornerRadius(1.dp.toPx()),
                    )
                }
            },
            style = style,
            softWrap = wrap,
            onTextLayout = { layout = it },
        )
        if (line.ghost != null || hint != null) {
            val chars = text.text.length
            Row(
                if (wrap) {
                    Modifier.align(Alignment.BottomEnd).offset(y = 20.dp).height(step.lineHeight.value.dp)
                } else {
                    Modifier.padding(start = (chars * ch / density).dp).height(step.lineHeight.value.dp)
                },
                horizontalArrangement = Arrangement.spacedBy(0.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (line.ghost != null) {
                    Box(
                        Modifier.padding(start = if (wrap) 0.dp else 10.dp, end = if (wrap) 10.dp else 0.dp).height(20.dp)
                            .hzDepth(HzTheme.shadows.key, CircleShape, HzTheme.gradients.key)
                            .padding(horizontal = 8.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        BasicText(
                            "Tab to accept",
                            style = hzTextStyle(HzTextStep(11.sp, 11.sp), HzType.medium, c.fgMuted),
                            maxLines = 1,
                            softWrap = false,
                        )
                    }
                }
                if (hint != null) {
                    Box(Modifier.padding(start = if (wrap) 0.dp else 24.dp)) { hint() }
                }
            }
        }
    }
}
