package com.horizonloop.desktop

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.test.click

/** Records what the title bar and resize edges ask of their window. */
private class FakeWindow(
    override val chrome: HzWindowChrome,
    override val nativeTitleBar: HzNativeTitleBar? = null,
    override val titleBarHeight: Dp = HzTitleBarHeight.dp,
) : HzWindowControls {
    var isMaximized by mutableStateOf(false)
    override val maximized: Boolean get() = isMaximized
    val calls = mutableListOf<String>()
    override fun minimize() { calls += "minimize" }
    override fun toggleMaximize() {
        calls += "toggleMaximize"
        isMaximized = !isMaximized
    }
    override fun close() { calls += "close" }
    override fun startDrag(edge: HzWindowEdge?) { calls += "start:${edge?.name ?: "move"}" }
    override fun drag() { if (calls.lastOrNull() != "drag") calls += "drag" }
    override fun endDrag() { calls += "end" }
}

/** A system title bar [height] high whose buttons take [leftInset]; records every hit test. */
private class FakeNativeBar(override val leftInset: Dp, override val height: Dp = 44.dp) : HzNativeTitleBar {
    override val rightInset = 0.dp
    val hits = mutableListOf<Boolean>()
    override val lastHitClient: Boolean? get() = hits.lastOrNull()
    override fun hitTest(client: Boolean) { hits += client }
}

/**
 * The window chrome: the drawn title bar (Windows and Linux, or forced with `hz.chrome=drawn`) acting on its window,
 * the macOS native mode leaving the traffic lights' room, and the drag and resize geometry.
 */
@OptIn(ExperimentalTestApi::class)
class WindowChromeTest {
    private fun ComposeUiTest.bar(window: FakeWindow?, onSearch: () -> Unit = {}) = setContent {
        HzTheme(dark = false, reducedMotion = true) {
            Box(Modifier.size(1000.dp, 600.dp)) {
                val content = @androidx.compose.runtime.Composable {
                    HzTitleBar(
                        project = "kotlin-service", branch = "feature/rate-table",
                        actions = { HzKey(HzIcons.Search, "Search", onClick = onSearch, size = HzKeySize.Sm, shape = HzKeyShape.Round, look = HzKeyLook.Ghost) },
                    )
                }
                if (window != null) HzWindowFrame(window) { content() } else content()
            }
        }
    }

    @Test fun overASystemTitleBarControlsAreClientAndFreeSpaceIsTitleBar() = runComposeUiTest {
        val native = FakeNativeBar(84.dp)
        val window = FakeWindow(HzWindowChrome.MacNative, native)
        var searches = 0
        bar(window) { searches++ }
        val d = density.density
        // JBR's 44pt bar reports an 84 inset (its trailing margin included): the chip still starts at the web's 82.
        assertEquals(82f, onNodeWithContentDescription("Project kotlin-service").fetchSemanticsNode().boundsInRoot.left / d, 0.5f)
        onNodeWithContentDescription("Search").performMouseInput { click(center) }
        waitForIdle()
        assertEquals(1, searches)
        // Press and release on the key are client (a hover move afterwards, consumed by nothing, is title bar).
        assertEquals("the key's press and release are client: ${native.hits}", listOf(true, true), native.hits.take(2))
        native.hits.clear()
        val bar = onNodeWithTag(HzTitleBarTags.Bar, useUnmergedTree = true)
        bar.performMouseInput { moveTo(Offset(500f * d, 22f * d)); press(); release() }
        waitForIdle()
        assertTrue("the free space is title bar: ${native.hits}", native.hits.isNotEmpty() && native.hits.none { it })
        // The system drags and zooms: our own drag area is off.
        bar.performMouseInput { doubleClick(Offset(500f * d, 22f * d)) }
        waitForIdle()
        assertTrue(window.calls.isEmpty())
    }

    @Test fun aWiderSystemButtonInsetPushesTheChips() = runComposeUiTest {
        bar(FakeWindow(HzWindowChrome.MacNative, FakeNativeBar(100.dp)))
        val chip = onNodeWithContentDescription("Project kotlin-service").fetchSemanticsNode().boundsInRoot
        assertEquals("100 inset, 12 of its trailing margin shared, the 6 gap", 94f, chip.left / density.density, 0.5f)
    }

    @Test fun forcedDrawnChromeDrawsWorkingWindowButtonsDragAndResizeEdges() {
        val saved = System.getProperty("hz.chrome")
        System.setProperty("hz.chrome", "drawn")
        try {
            assertEquals(HzWindowChrome.Drawn, hzDefaultWindowChrome())
            runComposeUiTest {
                val window = FakeWindow(hzDefaultWindowChrome())
                bar(window)
                onNodeWithTag(HzTitleBarTags.WindowButtons, useUnmergedTree = true).assertExists()
                onNodeWithTag(HzTitleBarTags.Lights, useUnmergedTree = true).assertDoesNotExist()
                for (edge in HzWindowEdge.entries) onNodeWithTag(HzResizeTag + edge.name, useUnmergedTree = true).assertExists()

                onNodeWithContentDescription("Minimize window").performClick()
                onNodeWithContentDescription("Maximize window").performClick()
                waitForIdle()
                assertEquals(listOf("minimize", "toggleMaximize"), window.calls)
                // Maximised: no resize edges, the middle button restores.
                onNodeWithTag(HzResizeTag + "Right", useUnmergedTree = true).assertDoesNotExist()
                onNodeWithContentDescription("Restore window").performClick()
                waitForIdle()
                onNodeWithTag(HzResizeTag + "Right", useUnmergedTree = true).assertExists()
                onNodeWithContentDescription("Close window").performClick()
                assertEquals(listOf("minimize", "toggleMaximize", "toggleMaximize", "close"), window.calls)
                window.calls.clear()

                // The bar's free middle: double click maximises, a drag moves the window.
                val d = density.density
                val bar = onNodeWithTag(HzTitleBarTags.Bar, useUnmergedTree = true)
                bar.performMouseInput { doubleClick(Offset(500f * d, 22f * d)) }
                waitForIdle()
                assertEquals(listOf("toggleMaximize"), window.calls)
                window.isMaximized = false
                window.calls.clear()
                bar.performMouseInput {
                    moveTo(Offset(500f * d, 22f * d))
                    press()
                    moveBy(Offset(30f * d, 10f * d))
                    moveBy(Offset(30f * d, 10f * d))
                    release()
                }
                waitForIdle()
                assertEquals(listOf("start:move", "drag", "end"), window.calls)
                window.calls.clear()

                onNodeWithTag(HzResizeTag + "BottomRight", useUnmergedTree = true).performMouseInput {
                    moveTo(center)
                    press()
                    moveBy(Offset(-30f * d, -30f * d))
                    moveBy(Offset(-30f * d, -30f * d))
                    release()
                }
                waitForIdle()
                assertEquals(listOf("start:BottomRight", "drag", "end"), window.calls)
            }
        } finally {
            if (saved == null) System.clearProperty("hz.chrome") else System.setProperty("hz.chrome", saved)
        }
    }

    @Test fun macNativeChromeKeepsTheLightsRoomAndHasNoWindowButtons() = runComposeUiTest {
        val window = FakeWindow(HzWindowChrome.MacNative)
        bar(window)
        onNodeWithTag(HzTitleBarTags.WindowButtons, useUnmergedTree = true).assertDoesNotExist()
        onNodeWithTag(HzTitleBarTags.Lights, useUnmergedTree = true).assertDoesNotExist()
        onNodeWithTag(HzResizeTag + "Right", useUnmergedTree = true).assertDoesNotExist()
        // 12 padding, 52 of lights, 12 after them, the 6 gap: the project chip starts at 82, as on the web.
        val chip = onNodeWithContentDescription("Project kotlin-service").fetchSemanticsNode().boundsInRoot
        assertEquals(82f, chip.left / density.density, 0.5f)
        val d = density.density
        onNodeWithTag(HzTitleBarTags.Bar, useUnmergedTree = true).performMouseInput { doubleClick(Offset(500f * d, 22f * d)) }
        waitForIdle()
        assertEquals(listOf("toggleMaximize"), window.calls)
    }

    @Test fun aWindowsTitleBarHeightSetsTheRowAndCentresItOnTheSystemLights() = runComposeUiTest {
        // JBR centres its lights in the custom bar: in a 60pt bar their centre is 30 down, where the row centres its items.
        val native = FakeNativeBar(84.dp, height = 60.dp)
        bar(FakeWindow(HzWindowChrome.MacNative, native, titleBarHeight = 60.dp))
        val d = density.density
        val row = onNodeWithTag(HzTitleBarTags.Bar, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot
        assertEquals(60f, row.height / d, 0.5f)
        val chip = onNodeWithContentDescription("Project kotlin-service").fetchSemanticsNode().boundsInRoot
        assertEquals("the chip is centred on the lights", native.height.value / 2, chip.center.y / d, 0.5f)
        assertEquals("the lights' room is unchanged", 82f, chip.left / d, 0.5f)
        val search = onNodeWithContentDescription("Search").fetchSemanticsNode().boundsInRoot
        assertEquals(30f, search.center.y / d, 0.5f)
    }

    @Test fun aDrawnWindowsTitleBarHeightSetsTheRowAndCentresItsButtons() = runComposeUiTest {
        bar(FakeWindow(HzWindowChrome.Drawn, titleBarHeight = 60.dp))
        val d = density.density
        assertEquals(60f, onNodeWithTag(HzTitleBarTags.Bar, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.height / d, 0.5f)
        assertEquals(30f, onNodeWithContentDescription("Close window").fetchSemanticsNode().boundsInRoot.center.y / d, 0.5f)
    }

    @Test fun outsideAWindowTheTitleBarKeepsTheWebsHeight() = runComposeUiTest {
        bar(null)
        assertEquals(44f, onNodeWithTag(HzTitleBarTags.Bar, useUnmergedTree = true).fetchSemanticsNode().boundsInRoot.height / density.density, 0.5f)
    }

    @Test fun withoutAWindowTheMacMockDrawsItsLights() = runComposeUiTest {
        bar(null)
        onNodeWithTag(HzTitleBarTags.Lights, useUnmergedTree = true).assertExists()
        onNodeWithTag(HzTitleBarTags.WindowButtons, useUnmergedTree = true).assertDoesNotExist()
        val chip = onNodeWithContentDescription("Project kotlin-service").fetchSemanticsNode().boundsInRoot
        assertEquals("the mock lights take the same room", 82f, chip.left / density.density, 0.5f)
    }

    @Test fun draggedBoundsMoveResizeAndStopAtTheMinimum() {
        val start = IntRect(100, 100, 900, 700)
        val min = IntSize(640, 480)
        assertEquals(IntRect(130, 90, 930, 690), hzDraggedBounds(start, null, 30, -10, min))
        assertEquals(IntRect(100, 100, 950, 760), hzDraggedBounds(start, HzWindowEdge.BottomRight, 50, 60, min))
        assertEquals(IntRect(80, 100, 900, 700), hzDraggedBounds(start, HzWindowEdge.Left, -20, 99, min))
        // Shrinking past the minimum stops the dragged side; the opposite side never moves.
        assertEquals(IntRect(260, 220, 900, 700), hzDraggedBounds(start, HzWindowEdge.TopLeft, 400, 400, min))
        assertEquals(IntRect(100, 100, 740, 580), hzDraggedBounds(start, HzWindowEdge.BottomRight, -400, -400, min))
        assertEquals(IntRect(100, 50, 900, 700), hzDraggedBounds(start, HzWindowEdge.Top, 0, -50, min))
        assertTrue(hzDraggedBounds(start, HzWindowEdge.Right, -1000, 0, min).width >= min.width)
    }

    @Test fun defaultChromeFollowsTheOs() {
        val saved = System.getProperty("hz.chrome")
        try {
            System.clearProperty("hz.chrome")
            val mac = System.getProperty("os.name").lowercase().startsWith("mac")
            assertEquals(if (mac) HzWindowChrome.MacNative else HzWindowChrome.Drawn, hzDefaultWindowChrome())
            System.setProperty("hz.chrome", "mac")
            assertEquals(HzWindowChrome.MacNative, hzDefaultWindowChrome())
        } finally {
            if (saved == null) System.clearProperty("hz.chrome") else System.setProperty("hz.chrome", saved)
        }
    }
}
