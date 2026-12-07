package com.horizonloop.desktop

import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.horizonloop.core.HzQuestionOption
import org.junit.Assert.assertEquals
import org.junit.Test

/** Question's Tell me more: the field under its row, the two-way text, the placeholder and the send button's label. */
@OptIn(ExperimentalTestApi::class)
class QuestionBehaviourTest {
    private fun ComposeUiTest.show(content: @Composable () -> Unit) =
        setContent { HzTheme(dark = false, reducedMotion = true) { content() } }

    private val options = listOf(HzQuestionOption("sqlite", "SQLite", recommended = true), HzQuestionOption("json", "JSON files"))

    @Test fun defaultsAreUnchanged() = runComposeUiTest {
        show { HzQuestion("Where should notes live?", options, Modifier.width(640.dp), allowMore = true) }
        onNode(hasText("Send answer") and hasClickAction()).assertExists()
        onNodeWithText("None of these yet: the agent answers before you pick.").assertExists()
        onNodeWithTag(HzQuestionTags.MoreField).assertDoesNotExist()
    }

    @Test fun pickingTellMeMoreOpensTheFieldAndTheButtonAsks() = runComposeUiTest {
        var value by mutableStateOf(listOf<String>())
        show { HzQuestion("Where should notes live?", options, Modifier.width(640.dp), allowMore = true, value = value, onValueChange = { value = it }, submitLabel = "Pick it") }
        onNode(hasText("Pick it") and hasClickAction()).assertExists()
        onNodeWithText("Tell me more").performClick()
        waitForIdle()
        assertEquals(listOf("more"), value)
        onNodeWithTag(HzQuestionTags.MoreField).assertExists()
        onNodeWithText("What should the agent explain?").assertExists()
        onNode(hasText("Ask") and hasClickAction()).assertExists()
        onNodeWithText("Tell me more · not sent yet").assertExists()
        onNodeWithText("SQLite").performClick()
        waitForIdle()
        onNodeWithTag(HzQuestionTags.MoreField).assertDoesNotExist()
        onNode(hasText("Pick it") and hasClickAction()).assertExists()
    }

    @Test fun moreTextIsTwoWayAndEnterAsks() = runComposeUiTest {
        var text by mutableStateOf("How much slower?")
        var sent: List<String>? = null
        show {
            HzQuestion(
                "Where should notes live?", options, Modifier.width(640.dp), allowMore = true, defaultValue = listOf("more"),
                moreText = text, onMoreTextChange = { text = it }, morePlaceholder = "Ask away", onSubmit = { v, _ -> sent = v },
            )
        }
        onNodeWithText("How much slower?").assertExists()
        val field = onNodeWithContentDescription("What should the agent explain?")
        field.performTextInput(" At 5,000?")
        waitForIdle()
        assertEquals("How much slower? At 5,000?", text)
        text = ""
        waitForIdle()
        onNodeWithText("Ask away").assertExists()
        field.performKeyInput { pressKey(Key.Enter) }
        waitForIdle()
        assertEquals(listOf("more"), sent)
    }
}
