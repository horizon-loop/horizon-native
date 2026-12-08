package com.horizonloop.openui

import android.graphics.Bitmap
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
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.tokens.HzTokens
import com.horizonloop.openui.conformance.data.HorizonFixtures
import kotlinx.coroutines.Dispatchers
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/**
 * HorizonOpenUi with the Horizon Mobile views on Android (Robolectric): every component has a view; every HorizonUI
 * OpenUI fixture renders without errors in the A2UI fixture shots' frame (`HorizonA2uiTest`: 390dp wide, the screen
 * background and margin, 2x), dark and light, to `android/build/openui-shots/<fixture>-<theme>.png`; children in list
 * items (Tabs, Accordion) and Blueprint flows draw; two-way props and actions reach the state and the host as on the web.
 */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36], qualifiers = "w390dp-h2400dp-xhdpi")
class HorizonOpenUiTest {
    @get:Rule val rule = createComposeRule()

    private var dark by mutableStateOf(true)

    @Test
    fun everyComponentHasAView() {
        assertEquals(
            "components without a Horizon Mobile view",
            emptyList<String>(),
            HorizonOpenUi.library.componentNames.filter { HorizonOpenUi.renderers[it] == null },
        )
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

    /** `001-approval-card` is shot as the A2UI fixture `approval-card`. */
    private fun renders(case: String) {
        val session = OpenUiSession(coroutineContext = Dispatchers.Unconfined)
        session.update(HorizonFixtures.byPath.getValue("program/$case/input.oui"), isStreaming = false)
        assertEquals("$case errors", emptyList<String>(), session.errors.map { "${it.code.wire} ${it.statementId}: ${it.message}" })
        show { HorizonOpenUiSurface(session) }
        val name = case.substringAfter("-")
        val dir = File(System.getProperty("hz.openui.shots") ?: "build/openui-shots").apply { mkdirs() }
        for (theme in listOf("dark", "light")) {
            dark = theme == "dark"
            settle()
            val bitmap = rule.onNodeWithTag(SURFACE).captureToImage().asAndroidBitmap()
            File(dir, "$name-$theme.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        }
    }

    @Test
    fun tabsAccordionAndBlueprintFlowsDraw() {
        dark = false
        show { HorizonOpenUiSurface(ListItemChildren.PROGRAM, isStreaming = false) }
        rule.onNodeWithText(ListItemChildren.MENU).assertExists()
        rule.onNodeWithText("Directions").performClick()
        settle()
        rule.onNodeWithText(ListItemChildren.DIRECTIONS).assertExists()
        rule.onNodeWithText(ListItemChildren.SHIPPING).assertExists()
        rule.onNodeWithContentDescription("Flow: ${ListItemChildren.FLOW}").assertExists()
        rule.onNodeWithText(ListItemChildren.STEP).assertExists()
    }

    @Test
    fun twoWayPropsAndActionsReachTheHost() {
        val events = ArrayList<OpenUIActionEvent>()
        var state = OpenUIStateSnapshot.Empty
        dark = false
        show {
            HorizonOpenUiSurface(Interactions.PROGRAM, isStreaming = false, onAction = { events += it }, onStateUpdate = { state = it })
        }
        rule.onNode(hasSetTextAction()).performTextReplacement("Maria")
        settle()
        rule.onNodeWithText("Send").performClick()
        settle()
        rule.onNodeWithText("README.md").performClick()
        settle()
        Interactions.check(events, state)
    }

    /** [content] in `HzTheme` on the screen background, as `A2uiHarness` draws the A2UI surfaces. */
    private fun show(content: @Composable () -> Unit) {
        rule.mainClock.autoAdvance = false
        rule.setContent {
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

    private fun settle() = repeat(4) {
        rule.mainClock.advanceTimeBy(500)
        rule.waitForIdle()
    }

    private companion object {
        const val SURFACE = "openui-surface"
    }
}
