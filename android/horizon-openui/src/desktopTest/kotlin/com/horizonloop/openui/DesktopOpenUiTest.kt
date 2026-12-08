package com.horizonloop.openui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.ui.ImageComposeScene
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performMouseInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.HzDialogStage
import com.horizonloop.desktop.HzTheme
import com.horizonloop.openui.conformance.data.HorizonFixtures
import kotlinx.coroutines.Dispatchers
import org.jetbrains.skia.EncodedImageFormat
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File

/**
 * HorizonOpenUi on Compose Desktop: every component has a Horizon Desktop view; HorizonUI's OpenUI fixtures render
 * without errors in the A2UI fixture shots' frame (760 wide, 24 padding; the contact form 560 wide, 16 padding), dark
 * and light, at 2x, to `<hz.openui.shots>/<fixture>-<theme>.png` (android/build/openui-shots-desktop); children in list
 * items (Tabs, Accordion) and Blueprint flows draw; two-way props and actions reach the state and the host as on the web.
 */
@OptIn(ExperimentalTestApi::class)
class DesktopOpenUiTest {
    private val shots = File(System.getProperty("hz.openui.shots") ?: error("hz.openui.shots not set")).apply { mkdirs() }

    @Test
    fun everyComponentHasADesktopView() {
        assertEquals(
            "components without a Horizon Desktop view",
            emptyList<String>(),
            HorizonOpenUi.library.componentNames.filter { HorizonOpenUi.renderers[it] == null },
        )
    }

    @Test
    fun fixtures() {
        val programs = HorizonFixtures.byPath.filterKeys { it.startsWith("program/") && it.endsWith("/input.oui") }
        assertEquals(9, programs.size)
        for ((path, program) in programs) {
            // `program/001-approval-card/input.oui` is the A2UI fixture `approval-card`.
            val name = path.split("/")[1].substringAfter("-")
            val contact = name == "contact-form"
            shoot(name, program, width = if (contact) 560 else 760, padding = if (contact) 16 else 24)
        }
    }

    private fun shoot(name: String, program: String, width: Int, padding: Int, height: Int = 1400) {
        val session = OpenUiSession(coroutineContext = Dispatchers.Unconfined)
        session.update(program, isStreaming = false)
        assertEquals("$name errors", emptyList<String>(), session.errors.map { "${it.code.wire} ${it.statementId}: ${it.message}" })
        for (dark in listOf(true, false)) {
            val scene = ImageComposeScene(width * SCALE, height * SCALE, Density(SCALE.toFloat())) {
                HzTheme(dark = dark, reducedMotion = true) {
                    HzDialogStage(Modifier.fillMaxSize()) {
                        Box(Modifier.fillMaxSize().background(HzTheme.colors.canvas).padding(padding.dp)) {
                            HorizonOpenUiSurface(session)
                        }
                    }
                }
            }
            try {
                var image = scene.render(0)
                for (t in listOf(100L, 1_000L)) image = scene.render(t * 1_000_000)
                shots.resolve("$name-${if (dark) "dark" else "light"}.png").writeBytes(image.encodeToData(EncodedImageFormat.PNG)!!.bytes)
            } finally {
                scene.close()
            }
        }
    }

    @Test
    fun tabsAccordionAndBlueprintFlowsDraw() = runComposeUiTest {
        mainClock.autoAdvance = false
        setContent {
            HzTheme(dark = false, reducedMotion = true) {
                HzDialogStage {
                    Column(Modifier.width(760.dp)) { HorizonOpenUiSurface(ListItemChildren.PROGRAM, isStreaming = false) }
                }
            }
        }
        settle()
        onNodeWithText(ListItemChildren.MENU).assertExists()
        onNodeWithText("Directions").performClick()
        settle()
        onNodeWithText(ListItemChildren.DIRECTIONS).assertExists()
        onNodeWithText(ListItemChildren.SHIPPING).assertExists()
        onNodeWithContentDescription("Flow: ${ListItemChildren.FLOW}").assertExists()
        onNodeWithText(ListItemChildren.STEP).assertExists()
    }

    @Test
    fun twoWayPropsAndActionsReachTheHost() = runComposeUiTest {
        val events = ArrayList<OpenUIActionEvent>()
        var state = OpenUIStateSnapshot.Empty
        mainClock.autoAdvance = false
        setContent {
            HzTheme(dark = false, reducedMotion = true) {
                HzDialogStage {
                    Column(Modifier.width(760.dp)) {
                        HorizonOpenUiSurface(
                            Interactions.PROGRAM, isStreaming = false,
                            onAction = { events += it }, onStateUpdate = { state = it },
                        )
                    }
                }
            }
        }
        settle()
        onNode(hasSetTextAction()).performTextReplacement("Maria")
        settle()
        onNodeWithText("Send").performClick()
        settle()
        // Horizon Desktop's tree activates a row on double click (a single click selects it).
        onNodeWithText("README.md").performMouseInput { doubleClick() }
        settle()
        Interactions.check(events, state)
    }

    private fun androidx.compose.ui.test.ComposeUiTest.settle() = repeat(3) {
        mainClock.advanceTimeBy(500)
        waitForIdle()
    }

    private companion object {
        const val SCALE = 2
    }
}
