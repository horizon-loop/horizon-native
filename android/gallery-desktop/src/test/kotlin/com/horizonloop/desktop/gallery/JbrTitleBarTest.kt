package com.horizonloop.desktop.gallery

import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.awt.ComposeWindow
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.application
import androidx.compose.ui.window.rememberWindowState
import com.horizonloop.desktop.HzIcons
import com.horizonloop.desktop.HzKey
import com.horizonloop.desktop.HzKeyLook
import com.horizonloop.desktop.HzKeyShape
import com.horizonloop.desktop.HzKeySize
import com.horizonloop.desktop.HzTheme
import com.horizonloop.desktop.HzTitleBar
import com.horizonloop.desktop.HzTitleBarHeight
import com.horizonloop.desktop.HzTitleBarTags
import com.horizonloop.desktop.HzWindow
import com.horizonloop.desktop.HzWindowControls
import com.horizonloop.desktop.LocalHzWindowControls
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import androidx.compose.ui.semantics.SemanticsNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import java.awt.event.MouseEvent
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger
import javax.swing.SwingUtilities
import kotlin.concurrent.thread

/**
 * The macOS custom title bar on JetBrains Runtime, in a real window (`./gradlew :gallery-desktop:jbrTest`): the bar is
 * 44pt high (or the window's `titleBarHeight`, which JBR centres its traffic lights in) and the title bar row as high,
 * the system's traffic lights fit the web's room (the project chip at 82), and over the bar a press on a key is client
 * (the key gets the click) while a press on free space is title bar (the system drags), as reported to JBR through
 * `CustomTitleBar.forceHitTest`.
 */
class JbrTitleBarTest {
    @Test fun customTitleBarCentresTheLightsAndHitTestsTheBar() = customTitleBar(null)

    @Test fun aTallerTitleBarHeightSetsTheBarAndTheRow() = customTitleBar(60.dp)

    private fun customTitleBar(titleBarHeight: Dp?) {
        val height = titleBarHeight?.value ?: 44f
        assumeTrue("run through :gallery-desktop:jbrTest", System.getProperty("hz.jbrTest") == "true")
        assumeTrue("the custom title bar is macOS chrome", System.getProperty("os.name").lowercase().startsWith("mac"))
        assertTrue("not on JetBrains Runtime: ${System.getProperty("java.vendor")}", System.getProperty("java.vendor").contains("JetBrains"))

        val shown = CountDownLatch(1)
        val searches = AtomicInteger()
        var controls: HzWindowControls? = null
        var composeWindow: ComposeWindow? = null
        var open by mutableStateOf(true)
        val app = thread(name = "hz-jbr-app") {
            application(exitProcessOnExit = false) {
                if (open) {
                    HzWindow(
                        onCloseRequest = { open = false }, state = rememberWindowState(size = DpSize(900.dp, 600.dp)),
                        titleBarHeight = titleBarHeight ?: HzTitleBarHeight.dp,
                    ) {
                        controls = LocalHzWindowControls.current
                        composeWindow = window
                        HzTheme(dark = false) {
                            HzTitleBar(
                                project = "kotlin-service", branch = "feature/rate-table",
                                actions = {
                                    HzKey(
                                        HzIcons.Search, "Search", onClick = { searches.incrementAndGet() },
                                        size = HzKeySize.Sm, shape = HzKeyShape.Round, look = HzKeyLook.Ghost, tooltip = false,
                                    )
                                },
                            )
                        }
                        LaunchedEffect(Unit) { shown.countDown() }
                    }
                }
            }
        }
        try {
            assertTrue("the window did not show", shown.await(30, TimeUnit.SECONDS))
            val native = waitFor("JBR's button inset") { controls?.nativeTitleBar?.takeIf { it.leftInset.value > 0f } }
            val window = composeWindow!!
            assertEquals("custom title bar height", height, native.height.value, 0f)
            println("JBR custom title bar: height ${native.height}, left inset ${native.leftInset}, right inset ${native.rightInset}")
            // The project chip where the web's mac title bar has it: 12 padding + 52 lights + 12 + the 6 gap; a taller
            // bar's lights sit further in (JBR keeps them as far from the left edge as from the top), and the chip
            // follows the system's inset.
            val chipAt = maxOf(native.leftInset.value - 12f, 76f) + 6f
            val chipX = waitFor("the project chip at $chipAt") {
                chipLeft(window, "Project kotlin-service")?.takeIf { kotlin.math.abs(it - chipAt) < 0.5f }
            }
            if (titleBarHeight == null) assertEquals("the web's 82", 82f, chipX, 0.5f)
            println("project chip at $chipX pt")
            val row = bounds(window, HzTitleBarTags.Bar) ?: error("no title bar row")
            assertEquals("the title bar row is as high as the bar", height, row.height, 0.5f)
            val chip = bounds(window, "Project kotlin-service") ?: error("no project chip")
            assertEquals("the chip is centred on the bar", height / 2, chip.center.y, 0.5f)
            val lights = lightsBounds(window, native.leftInset.value.toInt(), height.toInt())
            println("traffic lights at $lights pt")
            assertEquals("the system's lights are centred on the bar", height / 2, (lights.y + lights.height / 2f), 1f)

            val y = (height / 2).toInt()
            val keyX = window.width - 12 - 15
            mouse(window, MouseEvent.MOUSE_MOVED, keyX, y)
            mouse(window, MouseEvent.MOUSE_PRESSED, keyX, y)
            waitFor("the key's press reaches JBR as client") { native.lastHitClient?.takeIf { it } }
            mouse(window, MouseEvent.MOUSE_RELEASED, keyX, y)
            mouse(window, MouseEvent.MOUSE_CLICKED, keyX, y)
            waitFor("the key's click") { searches.get().takeIf { it == 1 } }

            val freeX = window.width / 2
            mouse(window, MouseEvent.MOUSE_MOVED, freeX, y)
            mouse(window, MouseEvent.MOUSE_PRESSED, freeX, y)
            waitFor("a press on free space reaches JBR as title bar") { native.lastHitClient?.takeIf { !it } }
            mouse(window, MouseEvent.MOUSE_RELEASED, freeX, y)
            assertEquals("free space never clicks the key", 1, searches.get())
        } finally {
            SwingUtilities.invokeAndWait { open = false }
            app.join(10_000)
        }
    }

    /** Dispatches a primary-button mouse event at ([x], [y]) in [window] to the component under it, on the EDT. */
    private fun mouse(window: ComposeWindow, id: Int, x: Int, y: Int) = SwingUtilities.invokeAndWait {
        val target = SwingUtilities.getDeepestComponentAt(window, x, y) ?: window
        val p = SwingUtilities.convertPoint(window, x, y, target)
        val down = id == MouseEvent.MOUSE_PRESSED || id == MouseEvent.MOUSE_DRAGGED
        val mask = if (down) MouseEvent.BUTTON1_DOWN_MASK else 0
        val button = if (id == MouseEvent.MOUSE_MOVED) MouseEvent.NOBUTTON else MouseEvent.BUTTON1
        target.dispatchEvent(MouseEvent(target, id, System.currentTimeMillis(), mask, p.x, p.y, 1, false, button))
    }

    /**
     * The box, in window points, of what the system draws over our title bar left of its button inset: the traffic
     * lights (a screen capture of the window's own pixels: anything unlike the bar's background near the inset's end).
     */
    private fun lightsBounds(window: ComposeWindow, inset: Int, height: Int): java.awt.Rectangle {
        var origin = java.awt.Point()
        SwingUtilities.invokeAndWait { origin = window.locationOnScreen }
        val image = java.awt.Robot().createScreenCapture(java.awt.Rectangle(origin.x, origin.y, inset, height))
        val bg = image.getRGB(inset - 2, 2)
        fun differs(p: Int) = (0..2).sumOf { kotlin.math.abs(((p shr (it * 8)) and 255) - ((bg shr (it * 8)) and 255)) } > 48
        var box: java.awt.Rectangle? = null
        // Clear of the window's rounded corner (the desktop shows through it) and its 1pt top edge.
        for (y in 2 until image.height) for (x in 14 until image.width - 8) {
            if (differs(image.getRGB(x, y))) box = box?.apply { add(x, y); add(x + 1, y + 1) } ?: java.awt.Rectangle(x, y, 1, 1)
        }
        return box ?: error("no traffic lights in the capture (screen recording permission?)")
    }

    /** The left edge, in window points, of the node whose content description is [description]. */
    private fun chipLeft(window: ComposeWindow, description: String): Float? = bounds(window, description)?.left

    /**
     * The bounds, in window points, of the node whose content description or test tag is [key] (the window's
     * semantics, a tooling API).
     */
    @OptIn(androidx.compose.runtime.tooling.ComposeToolingApi::class)
    private fun bounds(window: ComposeWindow, key: String): Rect? {
        val scale = window.graphicsConfiguration.defaultTransform.scaleX.toFloat()
        fun find(node: SemanticsNode): SemanticsNode? {
            if (node.config.getOrNull(SemanticsProperties.ContentDescription)?.contains(key) == true) return node
            if (node.config.getOrNull(SemanticsProperties.TestTag) == key) return node
            return node.children.firstNotNullOfOrNull { find(it) }
        }
        val r = window.semanticsOwners.firstNotNullOfOrNull { find(it.unmergedRootSemanticsNode) }?.boundsInWindow ?: return null
        return Rect(r.left / scale, r.top / scale, r.right / scale, r.bottom / scale)
    }

    private fun <T : Any> waitFor(what: String, value: () -> T?): T {
        val until = System.nanoTime() + TimeUnit.SECONDS.toNanos(10)
        while (System.nanoTime() < until) {
            var got: T? = null
            SwingUtilities.invokeAndWait { got = value() }
            got?.let { return it }
            Thread.sleep(20)
        }
        error("timed out waiting for $what")
    }
}
