package com.horizonloop.openui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asSkiaBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.v2.runSkikoComposeUiTest
import androidx.compose.ui.unit.Density
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.tokens.HzTokens
import com.horizonloop.openui.conformance.data.HorizonFixtures
import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.cinterop.addressOf
import kotlinx.cinterop.toKString
import kotlinx.cinterop.usePinned
import kotlinx.coroutines.Dispatchers
import org.jetbrains.skia.EncodedImageFormat
import org.jetbrains.skia.Image
import platform.Foundation.NSFileManager
import platform.posix.fclose
import platform.posix.fopen
import platform.posix.fwrite
import platform.posix.getenv
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * HorizonOpenUi with the Horizon Mobile views on Compose for iOS (the simulator), framed as the Android twin
 * (`HorizonOpenUiTest`): every component has a view; every HorizonUI OpenUI fixture renders without errors, 390pt wide,
 * at 2x, dark and light, to `$HZ_OPENUI_SHOTS/<fixture>-<theme>.png` (android/build/openui-shots-ios); children in list
 * items (Tabs, Accordion) and Blueprint flows draw; two-way props and actions reach the state and the host.
 */
@OptIn(ExperimentalTestApi::class)
class IosOpenUiTest {
    private var dark by mutableStateOf(true)

    @Test
    fun everyComponentHasAView() {
        assertEquals(emptyList(), HorizonOpenUi.library.componentNames.filter { HorizonOpenUi.renderers[it] == null })
    }

    @Test fun approvalCard() = renders("001-approval-card")

    @Test fun blueprint() = renders("002-blueprint")

    @Test fun diffReview() = renders("003-diff-review")

    @Test fun question() = renders("004-question")

    @Test fun reviewFinding() = renders("005-review-finding")

    @Test fun runSummary() = renders("006-run-summary")

    @Test fun settingsForm() = renders("007-settings-form")

    @Test fun basicCatalogAll() = renders("008-basic-catalog-all")

    @Test fun contactForm() = renders("009-contact-form")

    private fun renders(case: String) = scene {
        val session = OpenUiSession(coroutineContext = Dispatchers.Unconfined)
        session.update(HorizonFixtures.byPath.getValue("program/$case/input.oui"), isStreaming = false)
        assertEquals(emptyList(), session.errors.map { "${it.code.wire} ${it.statementId}: ${it.message}" }, "$case errors")
        show { HorizonOpenUiSurface(session) }
        val name = case.substringAfter("-")
        for (theme in listOf("dark", "light")) {
            dark = theme == "dark"
            settle()
            val image = onNodeWithTag(SURFACE).captureToImage()
            assertEquals((WIDTH * SCALE).toInt(), image.width, "$name-$theme width")
            assertTrue(image.height < (HEIGHT * SCALE).toInt(), "$name-$theme is taller than the scene")
            save(image, "$name-$theme.png")
        }
    }

    @Test
    fun tabsAccordionAndBlueprintFlowsDraw() = scene {
        dark = false
        show { HorizonOpenUiSurface(ListItemChildren.PROGRAM, isStreaming = false) }
        onNodeWithText(ListItemChildren.MENU).assertExists()
        onNodeWithText("Directions").performClick()
        settle()
        onNodeWithText(ListItemChildren.DIRECTIONS).assertExists()
        onNodeWithText(ListItemChildren.SHIPPING).assertExists()
        onNodeWithContentDescription("Flow: ${ListItemChildren.FLOW}").assertExists()
        onNodeWithText(ListItemChildren.STEP).assertExists()
    }

    @Test
    fun twoWayPropsAndActionsReachTheHost() = scene {
        val events = ArrayList<OpenUIActionEvent>()
        var state = OpenUIStateSnapshot.Empty
        dark = false
        show { HorizonOpenUiSurface(Interactions.PROGRAM, isStreaming = false, onAction = { events += it }, onStateUpdate = { state = it }) }
        onNode(hasSetTextAction()).performTextReplacement("Maria")
        settle()
        onNodeWithText("Send").performClick()
        settle()
        onNodeWithText("README.md").performClick()
        settle()
        Interactions.check(events, state)
    }

    private fun scene(block: ComposeUiTest.() -> Unit) =
        runSkikoComposeUiTest(size = Size(WIDTH * SCALE, HEIGHT * SCALE), density = Density(SCALE)) { block() }

    /** [content] in `HzTheme` on the screen background, framed as the A2UI shots are (`IosShotsTest`). */
    private fun ComposeUiTest.show(content: @Composable () -> Unit) {
        mainClock.autoAdvance = false
        setContent {
            HzTheme(dark = dark) {
                val bg = if (dark) HzTokens.darkColors.bg else HzTokens.lightColors.bg
                Box(Modifier.fillMaxSize().background(bg)) {
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .wrapContentHeight(Alignment.Top, unbounded = true)
                            .testTag(SURFACE)
                            .background(bg)
                            .padding(HzTokens.Space.screenMargin),
                    ) { content() }
                }
            }
        }
        settle()
    }

    private fun ComposeUiTest.settle() = repeat(4) {
        mainClock.advanceTimeBy(500)
        waitForIdle()
    }

    @OptIn(ExperimentalForeignApi::class)
    private fun save(image: ImageBitmap, name: String) {
        val dir = getenv("HZ_OPENUI_SHOTS")?.toKString() ?: error("HZ_OPENUI_SHOTS is not set (the Gradle test task sets it)")
        NSFileManager.defaultManager.createDirectoryAtPath(dir, withIntermediateDirectories = true, attributes = null, error = null)
        val png = Image.makeFromBitmap(image.asSkiaBitmap()).encodeToData(EncodedImageFormat.PNG)!!.bytes
        val file = fopen("$dir/$name", "wb") ?: error("cannot write $dir/$name")
        try {
            png.usePinned { fwrite(it.addressOf(0), 1u, png.size.toULong(), file) }
        } finally {
            fclose(file)
        }
    }

    private companion object {
        const val SURFACE = "openui-surface"
        const val WIDTH = 390f
        const val HEIGHT = 2400f
        const val SCALE = 2f
    }
}
