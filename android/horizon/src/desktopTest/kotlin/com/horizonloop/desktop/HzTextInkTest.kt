package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.ImageComposeScene
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.desktop.tokens.HzTextStep
import org.junit.Assume.assumeTrue
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertTrue

/**
 * Text ink against Chrome's: "Overview" in Inter Medium 13 px, grey text from black to white on black and on white.
 * Ink is the sum of |luminance − background| / 255 over the cell, per CSS pixel (`/tmp/hz-text-gamma/ink.py`'s
 * measure). Chrome on macOS blends grayscale glyph masks linearly, so its ink is proportional to the text's contrast
 * with the background whatever the text's own luminance; Skia's mask pre-blend made white on black 1.6 times as inky
 * as black on white until [hzTextBrush].
 */
@OptIn(ExperimentalComposeUiApi::class)
class HzTextInkTest {
    private val levels = listOf(0, 32, 64, 96, 128, 160, 192, 224, 255)
    private val cells = listOf(0, 255).flatMap { bg -> levels.filter { it != bg }.map { fg -> fg to bg } }

    /** Ink per CSS pixel of each of [cells], drawn with [HzText] at [density]. */
    private fun inks(density: Int): List<Double> {
        val w = 240
        val h = 48
        val scene = ImageComposeScene(w * density, h * cells.size * density, Density(density.toFloat())) {
            Column {
                for ((fg, bg) in cells) {
                    Box(Modifier.size(w.dp, h.dp).background(grey(bg)).padding(start = 16.dp, top = 15.dp)) {
                        HzText("Overview", step = HzTextStep(13.sp, 18.sp), color = grey(fg), weight = HzType.medium)
                    }
                }
            }
        }
        val image = try {
            scene.render().toComposeImageBitmap()
        } finally {
            scene.close()
        }
        val px = IntArray(image.width * image.height).also { image.readPixels(it) }
        val cw = w * density
        val ch = h * density
        return cells.mapIndexed { i, (fg, bg) ->
            var sum = 0L
            for (y in i * ch until (i + 1) * ch) for (x in 0 until cw) {
                val p = px[y * image.width + x]
                val l = (((p shr 16) and 255) * 19595 + ((p shr 8) and 255) * 38470 + (p and 255) * 7471 + 0x8000) shr 16
                sum += maxOf(0, if (fg > bg) l - bg else bg - l)
            }
            sum / 255.0 / (density * density)
        }
    }

    private fun grey(v: Int) = Color(v, v, v)

    /** Ink per unit of contrast is the same for every text luminance, on black and on white (Skia's default: 157–252). */
    private fun assertLinear(density: Int) {
        val perContrast = inks(density).zip(cells) { ink, (fg, bg) -> ink / (abs(fg - bg) / 255.0) }
        val spread = perContrast.max() / perContrast.min()
        assertTrue(spread < 1.05, "density $density: ink per contrast ${perContrast.map { "%.1f".format(it) }} spreads $spread")
    }

    @Test fun inkFollowsContrastAt1x() = assertLinear(1)

    @Test fun inkFollowsContrastAt2x() = assertLinear(2)

    /**
     * White on black and black on white as inky as Chrome's (Chrome 153 headless shell and Chrome Beta 160 on macOS,
     * the probe grid's B fonts: 194.35 at DPR 1, 180.09 at DPR 2). macOS only: Linux's FreeType rasterises other edges.
     */
    @Test fun inkMatchesChromeOnMac() {
        assumeTrue(System.getProperty("os.name").orEmpty().startsWith("Mac"))
        for ((density, chrome) in listOf(1 to 194.35, 2 to 180.09)) {
            val ink = inks(density)
            for ((fg, bg) in listOf(255 to 0, 0 to 255)) {
                val ratio = ink[cells.indexOf(fg to bg)] / chrome
                assertTrue(abs(ratio - 1) < 0.03, "density $density, $fg on $bg: app/Chrome ink $ratio")
            }
        }
    }
}
