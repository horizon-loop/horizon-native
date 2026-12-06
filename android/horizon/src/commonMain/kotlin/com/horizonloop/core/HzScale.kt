package com.horizonloop.core

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.Density

/**
 * The whole-UI size (web `HorizonProvider scale`, after macOS control sizes). [Regular] is the default; [Small] and
 * [Large] change geometry only: spacing, control and row heights, radii and some type steps. Colours, depth and motion
 * are the same at every scale.
 */
enum class HzScale { Small, Regular, Large }

/**
 * The density of the window the outermost Horizon theme sits in, before any scale. A nested theme scales from it, so
 * a regular block inside a small one is regular again.
 */
val LocalHzWindowDensity = staticCompositionLocalOf<Density?> { null }

/**
 * Lays [content] out on a spacing unit of [unit] times the window's (web `--spacing`): inside, one dp is [unit] window
 * dp, so every padding, gap, margin, icon box and fixed size scales with it, while sp keep their window size (type
 * steps change only through the theme's type table). Values that must not scale (control heights, radii, shadows)
 * are divided by [unit] by the theme. [unit] 1 leaves the window density untouched.
 */
@Composable
fun HzScaledDensity(unit: Float, content: @Composable () -> Unit) {
    val window = LocalHzWindowDensity.current ?: LocalDensity.current
    val scaled = remember(window, unit) { if (unit == 1f) window else HzUnitDensity(window, unit) }
    CompositionLocalProvider(LocalHzWindowDensity provides window, LocalDensity provides scaled, content = content)
}

/**
 * [window] with dp [unit] times larger. Text converts through [window] (its own font scaling, linear or not), so an sp
 * is the same number of pixels inside and outside.
 */
private class HzUnitDensity(private val window: Density, private val unit: Float) : Density {
    override val density = window.density * unit
    override val fontScale = window.fontScale / unit

    override fun TextUnit.toDp(): Dp = with(window) { this@toDp.toDp() } / unit

    override fun Dp.toSp(): TextUnit = with(window) { (this@toSp * unit).toSp() }
}
