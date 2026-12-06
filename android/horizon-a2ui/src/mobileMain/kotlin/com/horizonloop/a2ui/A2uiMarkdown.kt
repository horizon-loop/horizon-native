package com.horizonloop.a2ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.withStyle
import com.horizonloop.mobile.GeistMono
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.tokens.HzColors
import com.horizonloop.mobile.tokens.HzTokens

/**
 * The Markdown the Basic Catalog `Text` takes (and HorizonUI `Markdown` builds on): block structure (`#` headings,
 * `-` / `*` bullets, `1.` numbered items, paragraphs split by blank lines) and inline styles (`**bold**`, `*italic*` /
 * `_italic_`, `` `code` ``, `[links](url)`), the same rules as the Swift renderer's `A2UIMarkdownBlock`.
 */
internal object A2uiMarkdown {
    sealed class Block {
        data class Heading(val level: Int, val text: String) : Block()
        data class Paragraph(val text: String) : Block()
        data class Bullet(val text: String) : Block()
        data class Numbered(val number: String, val text: String) : Block()
    }

    fun blocks(source: String): List<Block> {
        val blocks = mutableListOf<Block>()
        val paragraph = mutableListOf<String>()
        fun flush() {
            if (paragraph.isNotEmpty()) blocks += Block.Paragraph(paragraph.joinToString("\n"))
            paragraph.clear()
        }
        for (raw in source.split("\n")) {
            val line = raw.trim()
            if (line.isEmpty()) {
                flush()
                continue
            }
            val hashes = line.takeWhile { it == '#' }.length
            val dot = line.indexOf('.')
            when {
                hashes in 1..5 && line.getOrNull(hashes) == ' ' -> {
                    flush()
                    blocks += Block.Heading(hashes, line.substring(hashes + 1))
                }
                line.startsWith("- ") || line.startsWith("* ") -> {
                    flush()
                    blocks += Block.Bullet(line.substring(2))
                }
                dot > 0 && line.substring(0, dot).all(Char::isDigit) && line.getOrNull(dot + 1) == ' ' -> {
                    flush()
                    blocks += Block.Numbered(line.substring(0, dot), line.substring(dot + 2))
                }
                else -> paragraph += line
            }
        }
        flush()
        return blocks
    }

    /** Inline Markdown as styled text; unmatched markers stay literal. */
    fun inline(text: String, colors: HzColors): AnnotatedString = buildAnnotatedString {
        appendInline(text, colors)
    }

    private fun AnnotatedString.Builder.appendInline(text: String, colors: HzColors) {
        var i = 0
        val plain = StringBuilder()
        fun flushPlain() {
            if (plain.isNotEmpty()) append(plain.toString())
            plain.clear()
        }
        while (i < text.length) {
            val c = text[i]
            when {
                c == '\\' && i + 1 < text.length -> {
                    plain.append(text[i + 1])
                    i += 2
                }
                c == '`' -> {
                    val end = text.indexOf('`', i + 1)
                    if (end < 0) {
                        plain.append(c); i++
                    } else {
                        flushPlain()
                        withStyle(SpanStyle(fontFamily = GeistMono, fontSize = HzTokens.Type.code.size)) {
                            append(text.substring(i + 1, end))
                        }
                        i = end + 1
                    }
                }
                text.startsWith("**", i) || text.startsWith("__", i) -> {
                    val marker = text.substring(i, i + 2)
                    val end = text.indexOf(marker, i + 2)
                    if (end < 0) {
                        plain.append(marker); i += 2
                    } else {
                        flushPlain()
                        withStyle(SpanStyle(fontWeight = FontWeight.SemiBold)) {
                            appendInline(text.substring(i + 2, end), colors)
                        }
                        i = end + 2
                    }
                }
                (c == '*' || c == '_') && i + 1 < text.length && !text[i + 1].isWhitespace() -> {
                    val end = text.indexOf(c, i + 1)
                    if (end < 0) {
                        plain.append(c); i++
                    } else {
                        flushPlain()
                        withStyle(SpanStyle(fontStyle = FontStyle.Italic)) {
                            appendInline(text.substring(i + 1, end), colors)
                        }
                        i = end + 1
                    }
                }
                c == '[' -> {
                    val close = text.indexOf("](", i + 1)
                    val end = if (close >= 0) text.indexOf(')', close + 2) else -1
                    if (end < 0) {
                        plain.append(c); i++
                    } else {
                        flushPlain()
                        val url = text.substring(close + 2, end)
                        val styles = TextLinkStyles(
                            SpanStyle(color = colors.accentText, textDecoration = TextDecoration.Underline),
                        )
                        withLink(LinkAnnotation.Url(url, styles)) {
                            appendInline(text.substring(i + 1, close), colors)
                        }
                        i = end + 1
                    }
                }
                else -> {
                    plain.append(c); i++
                }
            }
        }
        flushPlain()
    }
}

/** Markdown blocks on the phone: headings in title / nav title / headline type, body paragraphs, list items. */
@Composable
internal fun MarkdownBlocks(text: String, modifier: Modifier = Modifier) {
    val colors = HzTheme.colors
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
        for (block in A2uiMarkdown.blocks(text)) {
            when (block) {
                is A2uiMarkdown.Block.Heading -> MarkdownHeading(block.level, block.text)
                is A2uiMarkdown.Block.Paragraph ->
                    HzText(A2uiMarkdown.inline(block.text, colors), style = HzType.body, color = colors.fg)
                is A2uiMarkdown.Block.Bullet -> MarkdownItem("•", block.text)
                is A2uiMarkdown.Block.Numbered -> MarkdownItem("${block.number}.", block.text)
            }
        }
    }
}

@Composable
internal fun MarkdownHeading(level: Int, text: String, modifier: Modifier = Modifier) {
    val style = when {
        level <= 1 -> HzType.title
        level == 2 -> HzType.navTitle
        else -> HzType.headline
    }
    HzText(
        A2uiMarkdown.inline(text, HzTheme.colors),
        modifier.semantics { heading() },
        style = style,
        color = HzTheme.colors.fg,
    )
}

@Composable
private fun MarkdownItem(marker: String, text: String) {
    val colors = HzTheme.colors
    Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
        HzText(marker, style = HzType.body, color = colors.muted)
        HzText(A2uiMarkdown.inline(text, colors), style = HzType.body, color = colors.fg)
    }
}
