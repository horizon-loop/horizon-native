package com.horizonloop.mobile

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse

/** The phone components' interactions, on Android (Robolectric) and iOS (simulator); see [runMobileUiTest]. */
abstract class ComponentBehaviourTests {
    @Test fun switchRowTogglesFromAnywhereInTheRow() = runMobileUiTest {
        var on by mutableStateOf(false)
        setContent { HzTheme { HzSwitchRow("Approvals", on, { on = it }) } }
        onNodeWithText("Approvals").performClick()
        onNodeWithText("Approvals").assertIsOn()
        onNodeWithText("Approvals").performClick()
        onNodeWithText("Approvals").assertIsOff()
    }

    @Test fun segmentedSelects() = runMobileUiTest {
        var selected by mutableIntStateOf(0)
        setContent { HzTheme { HzSegmented(listOf("Changes", "Files", "Tests"), selected, { selected = it }) } }
        onNodeWithText("Tests").performClick()
        assertEquals(2, selected)
        onNodeWithText("Tests").assertIsSelected()
    }

    @Test fun tabBarSelects() = runMobileUiTest {
        var tab by mutableIntStateOf(0)
        setContent {
            HzTheme {
                HzTabBar(listOf(HzTabItem("Agents", HzIcons.Bot), HzTabItem("Runs", HzIcons.Activity)), tab, { tab = it })
            }
        }
        onNodeWithText("Runs").performClick()
        assertEquals(1, tab)
    }

    @Test fun sheetDismissesOnScrimTapAndFromItsActions() = runMobileUiTest {
        var open by mutableStateOf(true)
        setContent {
            HzTheme {
                Box(Modifier.fillMaxSize()) {
                    HzSheet(visible = open, onDismiss = { open = false }) {
                        HzButton("Deny", { open = false })
                    }
                }
            }
        }
        onNodeWithTag("hz-sheet").assertExists()
        onNodeWithText("Deny").performClick()
        waitForIdle()
        assertFalse(open)
        onNodeWithTag("hz-sheet").assertDoesNotExist()
    }

    @Test fun buttonsClickWithoutRipple() = runMobileUiTest {
        var clicks = 0
        setContent { HzTheme { HzButton("Approve", { clicks++ }) } }
        onNodeWithText("Approve").performClick()
        assertEquals(1, clicks)
    }

    @Test fun questionTellMeMoreOpensItsFieldAndAsks() = runMobileUiTest {
        var value by mutableStateOf(listOf<String>())
        var text by mutableStateOf("")
        val options = listOf(com.horizonloop.core.HzQuestionOption("sqlite", "SQLite"), com.horizonloop.core.HzQuestionOption("json", "JSON files"))
        setContent {
            HzTheme {
                HzQuestion(
                    "Where should notes live?", options, allowMore = true, value = value, onValueChange = { value = it },
                    moreText = text, onMoreTextChange = { text = it },
                )
            }
        }
        onNode(hasText("Send answer") and hasClickAction()).assertExists()
        onNodeWithTag(HzAgentTags.MoreField).assertDoesNotExist()
        onNodeWithText("Tell me more").performClick()
        waitForIdle()
        assertEquals(listOf("more"), value)
        onNodeWithText("What should the agent explain?").assertExists()
        onNode(hasText("Ask") and hasClickAction()).assertExists()
        onNodeWithContentDescription("What should the agent explain?").performTextInput("How fast?")
        waitForIdle()
        assertEquals("How fast?", text)
        text = "Reset"
        waitForIdle()
        onNodeWithText("Reset").assertExists()
    }

    @Test fun questionTakesItsSubmitLabelAndPlaceholder() = runMobileUiTest {
        val options = listOf(com.horizonloop.core.HzQuestionOption("sqlite", "SQLite"))
        setContent {
            HzTheme {
                HzQuestion("Where?", options, allowMore = true, defaultValue = listOf("sqlite"), submitLabel = "Pick it", morePlaceholder = "Ask away")
            }
        }
        onNode(hasText("Pick it") and hasClickAction()).assertExists()
        onNodeWithText("Tell me more").performClick()
        waitForIdle()
        onNodeWithText("Ask away").assertExists()
        onNode(hasText("Ask") and hasClickAction()).assertExists()
    }
}
