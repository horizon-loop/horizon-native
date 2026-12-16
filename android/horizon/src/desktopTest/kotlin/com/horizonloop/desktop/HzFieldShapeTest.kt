package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.ImageComposeScene
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toComposeImageBitmap
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlin.math.abs
import kotlin.test.Test
import kotlin.test.assertTrue

/**
 * A field's `shape` reaches everything drawn around it: the well's fill and the focus glow both follow a pill
 * (`CircleShape`, the web's `rounded-full`), while `null` keeps the 6 radius `rounded-hz-field`. Fields render focused
 * at 1x on pure red, 20 in from the corner of the scene, 200 x 34 (md).
 */
@OptIn(ExperimentalComposeUiApi::class)
class HzFieldShapeTest {
    private val red = Color(0xFFFF0000)
    private val surface = HzDesktopTokens.Color.light.surface

    /** ARGB pixels of [field] drawn focused; read with [at] in field coordinates. */
    private fun render(field: @Composable () -> Unit): (Int, Int) -> Color {
        val scene = ImageComposeScene(240, 74, Density(1f)) {
            HzTheme(dark = false, reducedMotion = true) {
                Box(Modifier.background(red).padding(20.dp)) { Box(Modifier.width(200.dp)) { field() } }
            }
        }
        val image = try {
            scene.render().toComposeImageBitmap()
        } finally {
            scene.close()
        }
        val px = IntArray(image.width * image.height).also { image.readPixels(it) }
        return { x, y -> Color(px[(y + 20) * image.width + x + 20]) }
    }

    private fun Color.near(o: Color) = abs(red - o.red) + abs(green - o.green) + abs(blue - o.blue) < 0.03f

    @Test fun defaultFieldKeepsItsSixRadius() {
        val at = render { HzTextField(TextFieldState(), state = HzControlState.Focused) }
        assertTrue(at(3, 3).near(surface), "inside the 6 radius corner the well is filled: ${at(3, 3)}")
        val glow = at(1, 1)
        assertTrue(!glow.near(red) && !glow.near(surface), "the focus glow hugs the corner: $glow")
    }

    @Test fun pillTextFieldShapesTheWellAndTheFocusGlow() = assertPill { HzTextField(TextFieldState(), state = HzControlState.Focused, shape = CircleShape) }

    @Test fun pillSearchFieldShapesTheWellAndTheFocusGlow() =
        assertPill { HzSearchField(TextFieldState(), state = HzControlState.Focused, shape = CircleShape) }

    private fun assertPill(field: @Composable () -> Unit) {
        val at = render(field)
        // The corner of the box is outside a 17 radius pill: no fill there, only the 4 wide glow.
        val ring = at(3, 3)
        assertTrue(!ring.near(surface) && !ring.near(red), "the glow follows the pill's curve: $ring")
        assertTrue(at(1, 1).near(red), "the glow ends 4 outside the pill: ${at(1, 1)}")
        assertTrue(at(3, 17).near(surface), "the pill is filled out to its round end: ${at(3, 17)}")
        val side = at(-2, 17)
        assertTrue(!side.near(red) && !side.near(surface), "the glow runs along the round end: $side")
        assertTrue(at(100, 1).near(surface), "the straight top edge is filled: ${at(100, 1)}")
    }
}
