package com.horizonloop.mobile

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.isSpecified
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.isSpecified
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import kotlin.math.roundToInt
import com.horizonloop.mobile.tokens.HzTokens

/** Text in a Horizon type style; colour defaults to the current content colour. */
@Composable
fun HzText(
    text: String,
    modifier: Modifier = Modifier,
    style: TextStyle = LocalHzTextStyle.current,
    color: Color = Color.Unspecified,
    textAlign: TextAlign = TextAlign.Unspecified,
    maxLines: Int = Int.MAX_VALUE,
    overflow: TextOverflow = TextOverflow.Ellipsis,
) {
    HzText(AnnotatedString(text), modifier, style, color, textAlign, maxLines, overflow)
}

@Composable
fun HzText(
    text: AnnotatedString,
    modifier: Modifier = Modifier,
    style: TextStyle = LocalHzTextStyle.current,
    color: Color = Color.Unspecified,
    textAlign: TextAlign = TextAlign.Unspecified,
    maxLines: Int = Int.MAX_VALUE,
    overflow: TextOverflow = TextOverflow.Ellipsis,
) {
    val resolved = when {
        color.isSpecified -> color
        style.color.isSpecified -> style.color
        else -> LocalHzContentColor.current
    }
    // Android keeps the first line's ascent and the last line's descent at the font's own height (Geist: 1.3 em)
    // when the line height is smaller (32/38, 14/16, 11/13, 17/22 …). CSS lets the glyphs overflow the line box
    // instead, so trim the excess evenly from top and bottom: the box is n × line height, glyphs centred in it.
    // iOS (Skia) lays the box out that way already.
    val excess = with(LocalDensity.current) {
        val sized = style.fontSize.isSp && style.lineHeight.isSp
        if (hzTextKeepsFontHeight && sized) style.fontSize.toPx() * GeistLineHeightEm - style.lineHeight.toPx() else 0f
    }
    val trim = if (excess > 0.5f) {
        Modifier.layout { measurable, constraints ->
            val placeable = measurable.measure(constraints)
            val cut = excess.roundToInt()
            layout(placeable.width, (placeable.height - cut).coerceAtLeast(0)) { placeable.place(0, -(cut / 2)) }
        }
    } else {
        Modifier
    }
    val mixed = text.spanStyles.any { it.item.fontSize.isSpecified && it.item.fontSize != style.fontSize }
    val (lineStyle, glyphs) = style.hzMixedSizes(mixed)
    BasicText(
        text = text,
        modifier = modifier.then(trim).then(glyphs),
        style = lineStyle.merge(color = resolved, textAlign = textAlign),
        overflow = overflow,
        softWrap = maxLines != 1,
        maxLines = maxLines,
    )
}

/**
 * This style for text whose spans change the font size ([mixed]: inline `code` in body text), and a modifier that
 * draws its glyphs where Android does. Skia (iOS) gives each run its own line-height box, centred on that run's glyphs,
 * and makes each line as tall as their union; Android forces every line to the line height. A smaller run's glyphs
 * sit lower than the body's, so its box hangs below the body's and every line holding one grew by about 1pt. Geist
 * and Geist Mono share their ascent : descent ratio, so splitting the leading in that ratio (Proportional) gives every
 * run the same box and the line keeps the line height. The glyphs then sit lower than centred in it; the modifier
 * draws them back up by the difference. Android, unmixed text and non-sp sizes get this style and no modifier.
 */
internal fun TextStyle.hzMixedSizes(mixed: Boolean): Pair<TextStyle, Modifier> {
    if (!hzLineBoxPerRun || !mixed || !fontSize.isSp || !lineHeight.isSp) return this to Modifier
    val size = fontSize
    val line = lineHeight
    val trim = lineHeightStyle?.trim ?: LineHeightStyle.Trim.None
    val proportional = copy(lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Proportional, trim))
    val glyphs = Modifier.drawWithContent {
        val lower = (line.toPx() - size.toPx() * GeistLineHeightEm) * (GeistAscentShare - 0.5f)
        translate(top = -lower) { this@drawWithContent.drawContent() }
    }
    return proportional to glyphs
}

/** Geist and Geist Mono content height (hhea / typo ascent 1005 + descent 295 per 1000 units). */
private const val GeistLineHeightEm = 1.3f

/** Geist's ascent as a share of its content height (1005 / 1300), Geist Mono's too. */
private const val GeistAscentShare = 1005f / 1300f

/** Mono caps label above a group: 24 above, 8 below, 4 in from the group's edge. */
@Composable
fun HzSectionLabel(text: String, modifier: Modifier = Modifier, top: Dp = HzTheme.space.labelTop) {
    HzText(
        text = text.uppercase(),
        modifier = modifier
            .padding(start = HzTheme.space.xs, end = HzTheme.space.xs, top = top, bottom = HzTheme.space.labelBottom)
            .semantics { heading() },
        style = HzType.sectionLabel,
        color = HzTheme.colors.muted,
        maxLines = 1,
    )
}

/** The large title header of a tab screen, with an optional muted summary line. */
@Composable
fun HzLargeTitle(title: String, modifier: Modifier = Modifier, subtitle: String? = null, top: Dp = HzTheme.space.xs) {
    Column(modifier) {
        HzText(
            text = title,
            modifier = Modifier.padding(top = top, bottom = 4.dp).semantics { heading() },
            style = HzType.largeTitle,
            maxLines = 1,
        )
        if (subtitle != null) {
            HzText(
                text = subtitle,
                modifier = Modifier.padding(bottom = HzTheme.space.lg),
                style = HzType.subhead,
                color = HzTheme.colors.muted,
            )
        }
    }
}
