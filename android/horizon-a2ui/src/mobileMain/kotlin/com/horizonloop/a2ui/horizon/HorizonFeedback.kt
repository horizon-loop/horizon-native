package com.horizonloop.a2ui.horizon

import com.horizonloop.a2ui.A2uiComponentScope
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.HzChild
import com.horizonloop.a2ui.HzProps
import com.horizonloop.a2ui.LocalCardInset
import com.horizonloop.a2ui.MarkdownBlocks
import com.horizonloop.a2ui.NamedIcon
import com.horizonloop.mobile.HzButton
import com.horizonloop.mobile.HzButtonSize
import com.horizonloop.mobile.HzButtonVariant
import com.horizonloop.mobile.HzCodeBlock
import com.horizonloop.mobile.HzDiffHunk
import com.horizonloop.mobile.HzDiffKind
import com.horizonloop.mobile.HzDiffLine
import com.horizonloop.mobile.HzIcon
import com.horizonloop.mobile.HzIcons
import com.horizonloop.mobile.HzRow
import com.horizonloop.mobile.HzTag
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzTone
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.hzClickable
import com.horizonloop.mobile.hzDepth
import com.horizonloop.mobile.tokens.HzTokens

// HorizonUI feedback, disclosure and content components on the phone: Banner, InlineAlert, ProgressBar,
// ProgressSteps, EmptyState, ErrorCard, Accordion, Stepper, Markdown, CodeBlock.

private fun toneIcon(tone: String?): String = when (tone) {
    "danger" -> "Error"
    "warning" -> "Warning"
    "success" -> "Success"
    "ai" -> "Sparkles"
    else -> "Info"
}

/** Title (subhead strong) over the inline-Markdown text (fg alone, muted under a title). */
@Composable
private fun AlertText(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val title = p.string("title")
    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        title?.let { HzText(it, style = HzType.subheadStrong, color = c.fg) }
        p.string("text")?.let { HzText(inline(it), style = HzType.footnote, color = if (title == null) c.fg else c.muted) }
    }
}

/** `Banner`: a full-width tinted strip (r16): tone icon, title and message, the action, and a 44 close key. */
@Composable
internal fun A2uiComponentScope.Banner(p: HzProps, modifier: Modifier) {
    val toneName = p.string("tone") ?: "info"
    val (tint, fg) = MobileTone.of(toneName, MobileTone.Accent).colors()
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = HzTheme.size.row)
            .background(tint, RoundedCornerShape(HzTheme.radius.card))
            .padding(start = HzTheme.space.lg, end = if (p.action("onDismiss") != null) 2.dp else HzTheme.space.md)
            .padding(vertical = HzTheme.space.sm),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        NamedIcon(toneIcon(toneName), size = HzTheme.size.iconSmall, tint = fg)
        AlertText(p, Modifier.weight(1f))
        p.child("action")?.let { HzChild(it) }
        if (p.action("onDismiss") != null) {
            Box(
                Modifier
                    .size(HzTheme.size.minTarget)
                    .semantics { contentDescription = "Dismiss" }
                    .hzClickable(CircleShape) { p.perform("onDismiss") },
                contentAlignment = Alignment.Center,
            ) {
                HzIcon(HzIcons.X, size = HzTheme.size.iconSmall, tint = HzTheme.colors.muted)
            }
        }
    }
}

/** `InlineAlert`: a tinted callout (r14, 16 padding) with the tone icon, title and text. */
@Composable
internal fun InlineAlert(p: HzProps, modifier: Modifier) {
    val toneName = p.string("tone") ?: "info"
    val (tint, fg) = MobileTone.of(toneName, MobileTone.Accent).colors()
    Row(
        modifier
            .fillMaxWidth()
            .background(tint, RoundedCornerShape(HzTheme.radius.field))
            .padding(HzTheme.space.lg),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
    ) {
        NamedIcon(p.string("icon") ?: toneIcon(toneName), Modifier.padding(top = 2.dp), size = HzTheme.size.iconSmall, tint = fg)
        AlertText(p, Modifier.weight(1f))
    }
}

/** `ProgressBar`: label and value over a sunken track filled in the tone (indeterminate: a sweeping segment). */
@Composable
internal fun ProgressBar(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val max = maxOf(p.number("max") ?: 100.0, 0.0001)
    val value = p.number("value") ?: 0.0
    val indeterminate = p.bool("indeterminate") == true || p.number("value") == null
    val toneName = p.string("tone") ?: "accent"
    val color = if (toneName == "ink") c.fg else MobileTone.of(toneName, MobileTone.Accent).solid()
    val height = when (p.string("size")) {
        "xs" -> 4.dp
        "md" -> 8.dp
        else -> 6.dp
    }
    val label = p.string("label")
    val showValue = p.bool("showValue") == true
    val percent = (value / max * 100).let { kotlin.math.round(it).toInt() }
    Column(
        modifier.fillMaxWidth().semantics { contentDescription = label ?: "Progress" },
        verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
    ) {
        if (label != null || showValue) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                HzText(label ?: "", Modifier.weight(1f), style = HzType.footnote, color = c.muted)
                if (showValue && !indeterminate) HzText("$percent%", style = HzType.code, color = c.fg)
            }
        }
        MobileProgressTrack(if (indeterminate) null else value / max, color, height = height)
    }
}

/**
 * `ProgressSteps`: vertical: status marks on a rail with label and description; horizontal: marks joined by
 * connectors with the labels under them.
 */
@Composable
internal fun ProgressSteps(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val steps = p.list("steps").jsons()
    fun done(i: Int) = steps.getOrNull(i)?.str("status") == "done"
    if (p.string("orientation") == "horizontal") {
        Row(modifier.fillMaxWidth()) {
            steps.forEachIndexed { index, step ->
                Column(
                    Modifier.weight(1f),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Connector(Modifier.weight(1f), visible = index > 0, done = done(index - 1))
                        MobileStatusMark(step.str("status"), 20.dp)
                        Connector(Modifier.weight(1f), visible = index < steps.lastIndex, done = done(index))
                    }
                    HzText(
                        step.str("label") ?: "",
                        Modifier.padding(horizontal = 2.dp),
                        style = HzType.caption,
                        color = if (step.str("status") == "pending") c.muted else c.fg,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
    } else {
        Column(modifier.fillMaxWidth()) {
            steps.forEachIndexed { index, step ->
                val last = index == steps.lastIndex
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
                    Column(
                        Modifier.fillMaxHeight(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        MobileStatusMark(step.str("status"), 20.dp)
                        if (!last) Box(Modifier.width(1.5.dp).weight(1f).background(if (done(index)) c.ok else c.hair))
                    }
                    Column(
                        Modifier.weight(1f).padding(bottom = if (last) 0.dp else HzTheme.space.lg),
                        verticalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        HzText(
                            step.str("label") ?: "",
                            style = HzType.bodyStrong,
                            color = if (step.str("status") == "pending") c.muted else c.fg,
                        )
                        step.str("description")?.let { MobileCaption(it) }
                    }
                }
            }
        }
    }
}

@Composable
private fun Connector(modifier: Modifier, visible: Boolean, done: Boolean) {
    val c = HzTheme.colors
    Box(modifier.height(1.5.dp).then(if (visible) Modifier.background(if (done) c.ok else c.hair) else Modifier))
}

/** `EmptyState`: centred large lead tile, title, description and the actions under them. */
@Composable
internal fun A2uiComponentScope.EmptyState(p: HzProps, modifier: Modifier) {
    val small = p.string("size") == "sm"
    Column(
        modifier
            .fillMaxWidth()
            .padding(
                horizontal = HzTheme.space.xxl,
                vertical = if (small) HzTheme.space.xxl else HzTheme.space.xxxl + HzTheme.space.sm,
            ),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(HzTheme.space.md),
    ) {
        MobileLead(p.string("icon") ?: "Inbox", large = true)
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(HzTheme.space.xs)) {
            HzText(
                p.string("title") ?: "",
                style = if (small) HzType.headline else HzType.title,
                color = HzTheme.colors.fg,
                textAlign = TextAlign.Center,
            )
            p.string("description")?.let {
                HzText(inline(it), style = HzType.footnote, color = HzTheme.colors.muted, textAlign = TextAlign.Center)
            }
        }
        p.child("actions")?.let { HzChild(it, Modifier.padding(top = HzTheme.space.sm)) }
    }
}

/** Copies [text] to the clipboard. */
@Composable
internal fun rememberCopy(): (String) -> Unit {
    // ClipEntry is built per platform; the plain-text clipboard manager is common.
    @Suppress("DEPRECATION")
    val clipboard = LocalClipboardManager.current
    return { text -> clipboard.setText(AnnotatedString(text)) }
}

/**
 * `ErrorCard`: a card with the risk tile, title and message, a disclosure row for the stack trace (mono, in a
 * sunken well), and Retry / Report / Copy.
 */
@Composable
internal fun ErrorCard(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val stack = p.string("stack")?.takeIf { it.isNotEmpty() }
    val message = p.string("message")
    var showsStack by remember { mutableStateOf(false) }
    val copy = rememberCopy()
    MobileCardIfNeeded(modifier) {
        Column(verticalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
            Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
                MobileLead("Error", tone = MobileTone.Risk)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    HzText(p.string("title") ?: "Something went wrong", style = HzType.headline, color = c.fg)
                    message?.let { MobileCaption(it) }
                }
            }
            if (stack != null) {
                Row(
                    Modifier.heightIn(min = HzTheme.size.minTarget).hzClickable(null) { showsStack = !showsStack },
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    HzIcon(if (showsStack) HzIcons.ChevronDown else HzIcons.ChevronRight, size = HzTheme.size.iconXSmall, tint = c.muted)
                    HzText(if (showsStack) "Hide details" else "Show details", style = HzType.subheadStrong, color = c.muted)
                }
                if (showsStack) {
                    HzText(
                        stack,
                        Modifier.fillMaxWidth().mobileCodeWell().padding(HzTheme.space.md),
                        style = HzType.code,
                        color = c.fg,
                        maxLines = 12,
                    )
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
                if (p.action("onRetry") != null) {
                    HzButton(
                        "Retry",
                        onClick = { p.perform("onRetry") },
                        variant = HzButtonVariant.Secondary,
                        size = HzButtonSize.Small,
                        leadingIcon = HzIcons.RotateCcw,
                    )
                }
                if (p.action("onReport") != null) {
                    HzButton("Report", onClick = { p.perform("onReport") }, variant = HzButtonVariant.Ghost, size = HzButtonSize.Small)
                }
                if (stack != null) {
                    HzButton(
                        "Copy",
                        onClick = { copy(listOfNotNull(message, stack).joinToString("\n")) },
                        variant = HzButtonVariant.Ghost,
                        size = HzButtonSize.Small,
                    )
                }
            }
        }
    }
}

/**
 * `Accordion`: rows with a chevron that open their content below (plain, the default: hairlines only; card: a row
 * group). As the web (`defaultValue={p.value}`), `value` names the sections open at first; opening and closing is view
 * state and is not written back. `type` multiple (default) or single (one open at a time).
 */
@Composable
internal fun A2uiComponentScope.Accordion(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val items = p.list("items").jsons()
    val plain = p.string("variant") != "card"
    val single = p.string("type") == "single"
    var current by remember { mutableStateOf(p.stringList("value").orEmpty()) }
    val sections: @Composable () -> Unit = {
        items.forEachIndexed { index, item ->
            val value = item.str("value") ?: "$index"
            val isOpen = value in current
            Column {
                HzRow(
                    title = item.str("title") ?: "",
                    modifier = if (plain) Modifier.bleed(HzTheme.space.lg) else Modifier,
                    lead = item.str("icon")?.let { { MobileLead(it) } },
                    trailing = item.str("meta")?.let { meta -> { HzText(meta, style = HzType.footnote, color = c.muted) } },
                    chevron = true,
                    chevronIcon = if (isOpen) HzIcons.ChevronDown else HzIcons.ChevronRight,
                    onClick = {
                        current = if (isOpen) current - value else if (single) listOf(value) else current + value
                    },
                )
                val content = item.str("content")
                if (isOpen && content != null) {
                    CompositionLocalProvider(LocalCardInset provides if (plain) null else HzTheme.space.lg) {
                        HzChild(content, Modifier.padding(start = if (plain) 0.dp else HzTheme.space.lg, end = if (plain) 0.dp else HzTheme.space.lg, bottom = HzTheme.space.lg))
                    }
                }
            }
        }
    }
    if (plain) MobileSeparated(0.dp, modifier.fillMaxWidth(), content = sections) else MobileRowGroup(modifier, content = sections)
}

/**
 * `Stepper`: numbered step dots joined by connectors, the current step's title and child, then Back and Next
 * (Finish on the last step: always shown, firing `onFinish` when given, as the web's). The current index writes back
 * to a bound `current`.
 */
@Composable
internal fun A2uiComponentScope.Stepper(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val steps = p.list("steps").jsons()
    val children = p.children()
    val set = p.writer("current")
    val current = (p.number("current") ?: 0.0).toInt().coerceIn(0, (steps.size - 1).coerceAtLeast(0))
    fun move(index: Int) {
        if (index in steps.indices) set(index.toDouble())
    }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.lg)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            steps.indices.forEach { index ->
                if (index > 0) Box(Modifier.weight(1f).height(1.5.dp).background(if (index <= current) c.fg else c.hair))
                StepDot(index, current)
            }
        }
        steps.getOrNull(current)?.let { step ->
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                HzText("Step ${current + 1} of ${steps.size}".uppercase(), style = HzType.sectionLabel, color = c.muted)
                HzText(step.str("label") ?: "", Modifier.semantics { heading() }, style = HzType.title, color = c.fg)
                step.str("description")?.let { MobileCaption(it) }
            }
        }
        children.getOrNull(current)?.let { HzChild(it) }
        Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
            HzButton(
                "Back",
                onClick = { move(current - 1) },
                modifier = Modifier.weight(1f).alpha(if (current == 0) 0.5f else 1f),
                variant = HzButtonVariant.Secondary,
                enabled = current > 0,
            )
            if (current < steps.size - 1) {
                HzButton("Next", onClick = { move(current + 1) }, modifier = Modifier.weight(1f))
            } else {
                HzButton("Finish", onClick = { p.perform("onFinish") }, modifier = Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun StepDot(index: Int, current: Int) {
    val c = HzTheme.colors
    val done = index < current
    val on = index == current
    Box(
        Modifier
            .size(28.dp)
            .semantics { contentDescription = "Step ${index + 1}" + if (done) ", done" else if (on) ", current" else "" }
            .hzDepth(if (done || on) HzTheme.depths.ink else HzTheme.depths.sunken, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        if (done) {
            HzIcon(HzIcons.Check, size = 14.dp, tint = c.onInk)
        } else {
            HzText("${index + 1}", style = mono(12, 16, 600), color = if (on) c.onInk else c.muted, maxLines = 1)
        }
    }
}

/** One block of `Markdown` source: prose (drawn like the basic `Text`), a code fence or a table. */
private sealed interface MdChunk {
    class Prose(val text: String) : MdChunk
    class Code(val language: String, val lines: List<String>) : MdChunk
    class Table(val header: List<String>, val rows: List<List<String>>) : MdChunk
}

private fun cells(line: String): List<String> = line.trim().trim('|').split('|').map { it.trim() }

private fun chunks(source: String): List<MdChunk> {
    val out = mutableListOf<MdChunk>()
    val prose = mutableListOf<String>()
    fun flush() {
        if (prose.any { it.isNotBlank() }) out += MdChunk.Prose(prose.joinToString("\n"))
        prose.clear()
    }
    val lines = source.split('\n')
    var i = 0
    while (i < lines.size) {
        val line = lines[i]
        val trimmed = line.trim()
        when {
            trimmed.startsWith("```") -> {
                flush()
                val code = mutableListOf<String>()
                i++
                while (i < lines.size && !lines[i].trim().startsWith("```")) code += lines[i++]
                out += MdChunk.Code(trimmed.drop(3), code)
            }
            trimmed.startsWith("|") && i + 1 < lines.size && lines[i + 1].trim().let { it.startsWith("|") && '-' in it } -> {
                flush()
                i++
                val rows = mutableListOf<List<String>>()
                while (i + 1 < lines.size && lines[i + 1].trim().startsWith("|")) rows += cells(lines[++i])
                out += MdChunk.Table(cells(trimmed), rows)
            }
            else -> prose += line
        }
        i++
    }
    flush()
    return out
}

/**
 * `Markdown`: headings, paragraphs and lists in the phone type, code fences as code cards, tables as key/value
 * rows. `streaming` fades the last block.
 */
@Composable
internal fun Markdown(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val blocks = chunks(p.string("source") ?: "")
    val streaming = p.bool("streaming") == true
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
        blocks.forEachIndexed { index, block ->
            val fade = Modifier.alpha(if (streaming && index == blocks.lastIndex) 0.55f else 1f)
            when (block) {
                is MdChunk.Prose -> MarkdownBlocks(block.text, fade)
                is MdChunk.Code -> HzCodeBlock(block.language.ifEmpty { "code" }, fade) {
                    block.lines.forEach { CodeLine(it) }
                }
                is MdChunk.Table -> MobileRowGroup(fade) {
                    for (row in block.rows) {
                        Column(
                            Modifier.fillMaxWidth().padding(horizontal = HzTheme.space.lg, vertical = HzTheme.space.md),
                            verticalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            HzText(inline(row.firstOrNull() ?: ""), style = HzType.bodyStrong, color = c.fg)
                            block.header.drop(1).zip(row.drop(1)).forEach { (key, value) ->
                                Row {
                                    HzText(key, Modifier.alignByBaseline(), style = HzType.footnote, color = c.muted)
                                    Spacer(Modifier.weight(1f).width(HzTheme.space.sm))
                                    HzText(inline(value), Modifier.alignByBaseline(), style = HzType.footnote, color = c.fg)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** One code line (mono 13/20, 16 side padding) with an optional line number, like `HzDiffLine` without the sign. */
@Composable
internal fun CodeLine(text: String, number: Int? = null, wraps: Boolean = false) {
    val c = HzTheme.colors
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
        if (number != null) {
            HzText("$number", Modifier.width(24.dp), style = HzType.code, color = c.muted, textAlign = TextAlign.End, maxLines = 1)
            Spacer(Modifier.width(12.dp))
        }
        HzText(text.ifEmpty { " " }, style = HzType.code, color = c.fg, maxLines = if (wraps) Int.MAX_VALUE else 1)
    }
}

/** A unified-diff line ("+x", "-y", " z", "@@ … @@") as `HzDiffLine` / `HzDiffHunk`. */
@Composable
internal fun UnifiedLine(line: String, number: Int? = null) {
    when {
        line.startsWith("+") -> HzDiffLine(line.drop(1), HzDiffKind.Add, number = number?.toString())
        line.startsWith("-") -> HzDiffLine(line.drop(1), HzDiffKind.Remove, number = number?.toString())
        line.startsWith(" ") -> HzDiffLine(line.drop(1), HzDiffKind.Context, number = number?.toString())
        line.startsWith("@@") -> HzDiffHunk(line)
        else -> HzDiffLine(line, HzDiffKind.Context, number = number?.toString())
    }
}

/**
 * `CodeBlock`: `HzCodeBlock` (file header with the language tag) over the lines (diff lines for `diff`), with Copy,
 * Insert and Apply (or the Applied tag) under it.
 */
@Composable
internal fun CodeBlock(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val code = p.string("code") ?: ""
    val language = p.string("language")
    val filename = p.string("filename")
    val isDiff = p.string("variant") == "diff" || language == "diff"
    val numbers = p.bool("showLineNumbers") == true
    val wraps = p.bool("wrap") == true
    val lines = code.split('\n')
    val maxLines = p.number("maxHeight")?.let { maxOf((it / 20).toInt(), 1) }
    val copy = rememberCopy()
    val label = p.string("label") ?: filename ?: "Code"
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
        HzCodeBlock(
            filename ?: language ?: "code",
            Modifier.semantics { contentDescription = label },
            trailing = if (filename != null && language != null) ({ MobilePill(language, mono = true) }) else null,
        ) {
            lines.take(maxLines ?: lines.size).forEachIndexed { index, line ->
                val number = if (numbers) index + 1 else null
                if (isDiff) UnifiedLine(line, number) else CodeLine(line, number, wraps)
            }
            if (maxLines != null && lines.size > maxLines) {
                HzText(
                    "${lines.size - maxLines} more lines",
                    Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp),
                    style = HzType.caption,
                    color = c.muted,
                )
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
            HzButton("Copy", onClick = { copy(code) }, variant = HzButtonVariant.Ghost, size = HzButtonSize.Small)
            Spacer(Modifier.weight(1f))
            if (p.action("onInsert") != null) {
                HzButton("Insert", onClick = { p.perform("onInsert") }, variant = HzButtonVariant.Secondary, size = HzButtonSize.Small)
            }
            if (p.bool("applied") == true) {
                HzTag("Applied", tone = HzTone.Ok, dot = true)
            } else if (p.action("onApply") != null) {
                HzButton("Apply", onClick = { p.perform("onApply") }, variant = HzButtonVariant.Accent, size = HzButtonSize.Small)
            }
        }
    }
}
