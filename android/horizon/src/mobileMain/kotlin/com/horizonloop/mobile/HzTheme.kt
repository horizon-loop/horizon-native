package com.horizonloop.mobile

import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.remember
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineBreak
import androidx.compose.ui.text.style.TextMotion
import androidx.compose.ui.text.style.LineHeightStyle
import com.horizonloop.core.HzScale
import com.horizonloop.core.HzScaledDensity
import com.horizonloop.mobile.tokens.HzColors
import com.horizonloop.mobile.tokens.HzDepth
import com.horizonloop.mobile.tokens.HzDepths
import com.horizonloop.mobile.tokens.HzFontFamily
import com.horizonloop.mobile.tokens.HzRadiusSet
import com.horizonloop.mobile.tokens.HzScaleTokens
import com.horizonloop.mobile.tokens.HzShadow
import com.horizonloop.mobile.tokens.HzSizeSet
import com.horizonloop.mobile.tokens.HzSpaceSet
import com.horizonloop.mobile.tokens.HzTokens
import com.horizonloop.mobile.tokens.HzTypeSet
import com.horizonloop.mobile.tokens.HzTypeStyle

/**
 * Geist, bundled from `ios/Sources/HorizonMobile/Fonts` as Compose resources (see the `geistFonts` task and
 * [geistFont]). No system fallback: a missing file fails loudly.
 */
val GeistSans = FontFamily(
    geistFont("Geist-Regular.ttf", FontWeight.Normal),
    geistFont("Geist-Medium.ttf", FontWeight.Medium),
    geistFont("Geist-SemiBold.ttf", FontWeight.SemiBold),
    geistFont("Geist-Bold.ttf", FontWeight.Bold),
)

val GeistMono = FontFamily(
    geistFont("GeistMono-Regular.ttf", FontWeight.Normal),
    geistFont("GeistMono-Medium.ttf", FontWeight.Medium),
)

/**
 * A type token as a Compose [TextStyle]. Line height is distributed evenly above and below the glyphs (CSS half
 * leading), font padding is off, sizes are `sp` so they follow the user's font scale. Uppercase tokens are applied
 * by [HzText].
 */
fun HzTypeStyle.toTextStyle(): TextStyle = TextStyle(
    fontFamily = if (family == HzFontFamily.Mono) GeistMono else GeistSans,
    fontWeight = weight,
    fontSize = size,
    lineHeight = lineHeight,
    letterSpacing = tracking,
    lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None),
    platformStyle = hzPlatformTextStyle,
    // Linear, sub-pixel positioned glyphs: fractional advances like the design's browser rendering, so lines wrap
    // where the references wrap.
    textMotion = TextMotion.Animated,
    // Greedy breaking at normal strictness, as browsers do (Compose's default balances paragraphs and will not
    // break after the hyphen of "30-day").
    lineBreak = LineBreak.Simple,
)

/** The Horizon type scale of one UI scale as Compose text styles (one per type token). */
@Immutable
class HzTextStyles internal constructor(t: HzTypeSet) {
    val largeTitle = t.largeTitle.toTextStyle()
    val title = t.title.toTextStyle()
    val navTitle = t.navTitle.toTextStyle()
    val navTitleStacked = t.navTitleStacked.toTextStyle()
    val navSubtitle = t.navSubtitle.toTextStyle()
    val headline = t.headline.toTextStyle()
    val body = t.body.toTextStyle()
    val bodyStrong = t.bodyStrong.toTextStyle()
    val subhead = t.subhead.toTextStyle()
    val subheadStrong = t.subheadStrong.toTextStyle()
    val footnote = t.footnote.toTextStyle()
    val chip = t.chip.toTextStyle()
    val buttonSmall = t.buttonSmall.toTextStyle()
    val caption = t.caption.toTextStyle()
    val tab = t.tab.toTextStyle()
    val badge = t.badge.toTextStyle()
    val sectionLabel = t.sectionLabel.toTextStyle()
    val code = t.code.toTextStyle()
    val codeLarge = t.codeLarge.toTextStyle()
}

/** The Horizon type scale as Compose text styles, at the current UI scale ([HzTheme] `scale`). */
object HzType {
    val largeTitle: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.largeTitle
    val title: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.title
    val navTitle: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.navTitle
    val navTitleStacked: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.navTitleStacked
    val navSubtitle: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.navSubtitle
    val headline: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.headline
    val body: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.body
    val bodyStrong: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.bodyStrong
    val subhead: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.subhead
    val subheadStrong: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.subheadStrong
    val footnote: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.footnote
    val chip: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.chip
    val buttonSmall: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.buttonSmall
    val caption: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.caption
    val tab: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.tab
    val badge: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.badge
    val sectionLabel: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.sectionLabel
    val code: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.code
    val codeLarge: TextStyle @Composable @ReadOnlyComposable get() = LocalHzScale.current.text.codeLarge
}

/**
 * One resolved UI scale. Inside a scaled [HzTheme] one dp is the scale's unit ([HzScaleTokens.unit] window dp, see
 * [HzScaledDensity]), so literal paddings and gaps scale by themselves; [space], [size] and [radius] are the scale's
 * window values in that dp (touch targets stay at least `minTarget` on screen) and [text] its type styles.
 */
@Immutable
class HzScaleValues internal constructor(val scale: HzScale) {
    val tokens: HzScaleTokens = when (scale) {
        HzScale.Small -> HzTokens.Scale.small
        HzScale.Regular -> HzTokens.Scale.regular
        HzScale.Large -> HzTokens.Scale.large
    }
    val space: HzSpaceSet = tokens.space / tokens.unit
    val size: HzSizeSet = tokens.size / tokens.unit
    val radius: HzRadiusSet = tokens.radius / tokens.unit
    val text = HzTextStyles(tokens.type)

    internal companion object {
        val all = HzScale.entries.associateWith { HzScaleValues(it) }
    }
}

val LocalHzColors = staticCompositionLocalOf { HzTokens.darkColors }
val LocalHzDepths = staticCompositionLocalOf { HzTokens.darkDepths }
val LocalHzDark = staticCompositionLocalOf { true }
val LocalHzScale = staticCompositionLocalOf { HzScaleValues.all.getValue(HzScale.Regular) }

/** Colour for text and icons that do not set one: components set it for their content (muted, on-ink, …). */
val LocalHzContentColor = compositionLocalOf { Color.Unspecified }

/** Text style for [HzText] calls that do not set one. */
val LocalHzTextStyle = compositionLocalOf { HzScaleValues.all.getValue(HzScale.Regular).text.body }

/** Read the current Horizon theme. */
object HzTheme {
    val colors: HzColors
        @Composable @ReadOnlyComposable get() = LocalHzColors.current
    val depths: HzDepths
        @Composable @ReadOnlyComposable get() = LocalHzDepths.current
    val isDark: Boolean
        @Composable @ReadOnlyComposable get() = LocalHzDark.current
    val type: HzType get() = HzType
    val scale: HzScale
        @Composable @ReadOnlyComposable get() = LocalHzScale.current.scale
    /** Spacing of the scale (`HzTokens.Space` at regular). */
    val space: HzSpaceSet
        @Composable @ReadOnlyComposable get() = LocalHzScale.current.space
    /** Sizes of the scale (`HzTokens.Size` at regular). */
    val size: HzSizeSet
        @Composable @ReadOnlyComposable get() = LocalHzScale.current.size
    /** Corner radii of the scale (`HzTokens.Radius` at regular). */
    val radius: HzRadiusSet
        @Composable @ReadOnlyComposable get() = LocalHzScale.current.radius
}

/**
 * Horizon theme: dark or light palette and depth recipes, Geist body text in `fg`, and Horizon press feedback
 * (scale 0.97, no ripple) as the default [LocalIndication]. [scale] (web `HorizonProvider scale`) is inherited from the
 * enclosing theme unless given (regular at the root); it changes geometry and the small type steps only.
 */
@Composable
fun HzTheme(
    dark: Boolean = isSystemInDarkTheme(),
    scale: HzScale = LocalHzScale.current.scale,
    content: @Composable () -> Unit,
) {
    val colors = if (dark) HzTokens.darkColors else HzTokens.lightColors
    val values = HzScaleValues.all.getValue(scale)
    val unit = values.tokens.unit
    val depths = remember(dark, unit) { (if (dark) HzTokens.darkDepths else HzTokens.lightDepths).inUnit(unit) }
    HzScaledDensity(unit) {
        CompositionLocalProvider(
            LocalHzDark provides dark,
            LocalHzColors provides colors,
            LocalHzDepths provides depths,
            LocalHzScale provides values,
            LocalHzContentColor provides colors.fg,
            LocalHzTextStyle provides values.text.body,
            LocalIndication provides HzPress(),
            content = content,
        )
    }
}

/** These recipes' shadows drawn on a layout of [unit] at their window size (shadows are the same at every scale). */
private fun HzDepths.inUnit(unit: Float): HzDepths {
    if (unit == 1f) return this
    fun HzShadow.u() = copy(x = x / unit, y = y / unit, blur = blur / unit, spread = spread / unit)
    fun HzDepth.u() = copy(inner = inner.map { it.u() }, drops = drops.map { it.u() })
    return HzDepths(tray.u(), raised.u(), sunken.u(), ink.u(), accent.u(), danger.u(), ai.u(), card.u(), sheet.u())
}
