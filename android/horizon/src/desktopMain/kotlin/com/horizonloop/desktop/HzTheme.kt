package com.horizonloop.desktop

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.text.selection.LocalTextSelectionColors
import androidx.compose.foundation.text.selection.TextSelectionColors
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.Dp
import com.horizonloop.desktop.tokens.HzDesktopColors
import com.horizonloop.desktop.tokens.HzDesktopGradients
import com.horizonloop.desktop.tokens.HzDesktopShadows
import com.horizonloop.core.HzScale
import com.horizonloop.core.HzScaledDensity
import com.horizonloop.desktop.tokens.HzDesktopHeights
import com.horizonloop.desktop.tokens.HzDesktopRadii
import com.horizonloop.desktop.tokens.HzDesktopScaleTokens
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzDesktopTypeSteps
import com.horizonloop.desktop.tokens.HzShadowLayer

/**
 * Control and row heights for one density (web `--spacing-hz-*`; compact is `[data-hz-density="compact"]`), in the dp
 * of the theme they belong to (see [HzThemeValues]).
 */
@Immutable
data class HzSizes(
    val controlSm: Dp,
    val controlMd: Dp,
    val controlLg: Dp,
    val field: Dp,
    val fieldLg: Dp,
    val keySm: Dp,
    val key: Dp,
    val row: Dp,
    val listRow: Dp,
    val paletteRow: Dp,
) {
    /** The control height of [size] (web `h-hz-control-{sm,md,lg}`). */
    fun control(size: HzSize): Dp = when (size) {
        HzSize.Sm -> controlSm
        HzSize.Md -> controlMd
        HzSize.Lg -> controlLg
    }

    companion object {
        /** Regular scale, comfortable density. */
        val Comfortable = of(HzDesktopTokens.Scale.regular.size)
        /** Regular scale, compact density. */
        val Compact = of(HzDesktopTokens.Scale.regular.sizeCompact)

        internal fun of(heights: HzDesktopHeights) = with(heights) {
            HzSizes(controlSm, controlMd, controlLg, field, fieldLg, keySm, key, row, listRow, paletteRow)
        }
    }
}

/** Web `ControlSize`. */
enum class HzSize { Sm, Md, Lg }

/** Web `ControlState`: renders a hover, pressed or focused look statically (mocks, docs, screenshots). */
enum class HzControlState { Hover, Pressed, Focused }

/**
 * One resolved HorizonUI theme: the token set of [dark] at a density and a [scale]. Inside a scaled theme one dp is the
 * scale's spacing unit ([HzDesktopScaleTokens.unit] window dp, see [HzScaledDensity]), so every padding, gap and icon
 * box scales by itself; [sizes], [radius], [trayPad] and [shadows] are the scale's window values in that dp (the
 * shadows' window size never changes) and [type] its type steps.
 */
@Immutable
class HzThemeValues(
    val dark: Boolean,
    val compact: Boolean,
    val reducedMotion: Boolean,
    val scale: HzScale = HzScale.Regular,
) {
    /** The scale's tokens in window dp. */
    val scaleTokens: HzDesktopScaleTokens = when (scale) {
        HzScale.Small -> HzDesktopTokens.Scale.small
        HzScale.Regular -> HzDesktopTokens.Scale.regular
        HzScale.Large -> HzDesktopTokens.Scale.large
    }
    val colors: HzDesktopColors = if (dark) HzDesktopTokens.Color.dark else HzDesktopTokens.Color.light
    val shadows: HzDesktopShadows =
        (if (dark) HzDesktopTokens.Depth.dark else HzDesktopTokens.Depth.light).inUnit(scaleTokens.unit)
    val gradients: HzDesktopGradients = if (dark) HzDesktopTokens.Gradient.dark else HzDesktopTokens.Gradient.light
    val sizes: HzSizes = HzSizes.of((if (compact) scaleTokens.sizeCompact else scaleTokens.size) / scaleTokens.unit)
    val radius: HzDesktopRadii = scaleTokens.radius / scaleTokens.unit
    val type: HzDesktopTypeSteps = scaleTokens.type
    val trayPad: Dp = scaleTokens.trayPad / scaleTokens.unit
}

/** These shadows drawn on a layout of [unit] at their window size. */
private fun HzDesktopShadows.inUnit(unit: Float): HzDesktopShadows {
    if (unit == 1f) return this
    fun List<HzShadowLayer>.u() = map { it.copy(x = it.x / unit, y = it.y / unit, blur = it.blur / unit, spread = it.spread / unit) }
    return HzDesktopShadows(
        elevation1.u(), elevation2.u(), elevation3.u(), elevation4.u(), btn.u(), inset.u(), hi.u(), key.u(), keyDown.u(),
        tray.u(), well.u(), aiGlow.u(), aiFill.u(), focus.u(), fill.u(), thumb.u(),
    )
}

val LocalHzTheme = staticCompositionLocalOf { HzThemeValues(dark = false, compact = false, reducedMotion = false) }

/** The colour text and icons take by default (web `currentColor`). */
val LocalHzContentColor = compositionLocalOf { Color.Unspecified }

/**
 * Root of a HorizonUI desktop tree (web `HorizonProvider`): theme, density, [scale] and reduced motion for everything
 * inside. Nestable: a block can switch theme; [scale] is inherited from the enclosing theme unless given (regular at
 * the root). Sets the default content colour to `fg` and the text selection colours, and holds the tooltip provider
 * (delay and skip window) for the tooltips inside, like the web's provider.
 */
@Composable
fun HzTheme(
    dark: Boolean = isSystemInDarkTheme(),
    compact: Boolean = false,
    reducedMotion: Boolean = false,
    scale: HzScale = LocalHzTheme.current.scale,
    content: @Composable () -> Unit,
) {
    val theme = remember(dark, compact, reducedMotion, scale) { HzThemeValues(dark, compact, reducedMotion, scale) }
    val selection = remember(theme) { TextSelectionColors(theme.colors.focusRing, theme.colors.selectionText) }
    val tooltips = remember { HzTooltipProvider() }
    HzScaledDensity(theme.scaleTokens.unit) {
        CompositionLocalProvider(
            LocalHzTheme provides theme,
            LocalHzContentColor provides theme.colors.fg,
            LocalTextSelectionColors provides selection,
            LocalHzTooltipProvider provides tooltips,
            content = content,
        )
    }
}

/** Accessors for the current theme. */
object HzTheme {
    val colors: HzDesktopColors
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.colors
    val shadows: HzDesktopShadows
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.shadows
    val gradients: HzDesktopGradients
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.gradients
    /** Control and row heights of the density and scale. */
    val sizes: HzSizes
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.sizes
    /** Corner radii of the scale (web `rounded-hz-*`). */
    val radius: HzDesktopRadii
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.radius
    /** Type steps of the scale (web `text-hz-*`). */
    val type: HzDesktopTypeSteps
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.type
    /** Tray and menu padding of the scale (web `p-hz-tray-pad`). */
    val trayPad: Dp
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.trayPad
    val scale: HzScale
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.scale
    val dark: Boolean
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.dark
    val reducedMotion: Boolean
        @Composable @ReadOnlyComposable get() = LocalHzTheme.current.reducedMotion
}
