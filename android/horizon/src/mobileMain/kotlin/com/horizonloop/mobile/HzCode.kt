package com.horizonloop.mobile

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.mobile.tokens.HzTokens

enum class HzDiffKind { Context, Add, Remove }

/**
 * One diff line, mono 13/20: optional line number (28, right-aligned), the sign column (16), then the code on one
 * line. Added lines take the ok tint, removed lines the risk tint.
 */
@Composable
fun HzDiffLine(text: String, kind: HzDiffKind, modifier: Modifier = Modifier, number: String? = null) {
    val c = HzTheme.colors
    val (bg, signColor, sign) = when (kind) {
        HzDiffKind.Context -> Triple(Color.Transparent, c.muted, " ")
        HzDiffKind.Add -> Triple(c.okTint, c.okFg, "+")
        HzDiffKind.Remove -> Triple(c.riskTint, c.riskFg, "−")
    }
    Row(
        modifier
            .fillMaxWidth()
            .background(bg)
            .padding(horizontal = HzTheme.space.lg),
    ) {
        if (number != null) {
            HzText(
                number,
                Modifier.width(28.dp).padding(end = HzTheme.space.sm),
                style = HzType.code,
                color = c.muted,
                textAlign = TextAlign.End,
                maxLines = 1,
            )
        }
        HzText(sign, Modifier.width(HzTheme.space.lg), style = HzType.code, color = signColor, maxLines = 1)
        HzText(text, Modifier.weight(1f), style = HzType.code, color = c.fg, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

/** A hunk header (`@@ -38,7 +38,9 @@`): muted mono on the hover tint, hairline above. */
@Composable
fun HzDiffHunk(text: String, modifier: Modifier = Modifier) {
    val hair = HzTheme.colors.hair
    HzText(
        text,
        modifier
            .fillMaxWidth()
            .background(HzTheme.colors.hover)
            .drawBehind { drawRect(hair, Offset.Zero, Size(size.width, 1.dp.toPx())) }
            // 1 for the top rule, then 6 above and below the line.
            .padding(start = HzTheme.space.lg, top = 7.dp, end = HzTheme.space.lg, bottom = 6.dp),
        style = HzType.code,
        color = HzTheme.colors.muted,
        maxLines = 1,
    )
}

/**
 * A code card: a 44 header (file icon, path, trailing slot) over a hairline, then [lines] with 8 above and below.
 */
@Composable
fun HzCodeBlock(
    path: String,
    modifier: Modifier = Modifier,
    trailing: (@Composable RowScope.() -> Unit)? = null,
    lines: @Composable ColumnScope.() -> Unit,
) {
    val hair = HzTheme.colors.hair
    HzCard(modifier, contentPadding = PaddingValues(0.dp)) {
        Row(
            Modifier
                .fillMaxWidth()
                .height(44.dp)
                .drawBehind { drawRect(hair, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }
                .padding(start = HzTheme.space.lg, end = HzTheme.space.sm),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            CompositionLocalProvider(LocalHzContentColor provides HzTheme.colors.muted) {
                HzIcon(HzIcons.FileCode, size = HzTheme.size.iconXSmall)
                HzText(
                    path,
                    Modifier.weight(1f),
                    style = HzType.code.merge(fontWeight = FontWeight.Medium, fontSize = 13.sp, lineHeight = 16.sp),
                    maxLines = 1,
                )
            }
            trailing?.invoke(this)
        }
        Column(Modifier.padding(vertical = HzTheme.space.sm), content = lines)
    }
}
