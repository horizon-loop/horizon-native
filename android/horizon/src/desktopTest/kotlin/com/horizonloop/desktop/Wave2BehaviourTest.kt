package com.horizonloop.desktop

import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.ui.test.assertTextContains
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.graphics.toPixelMap
import com.horizonloop.desktop.tokens.HzDesktopTokens
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.requestFocus
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.test.withKeyDown
import androidx.compose.ui.unit.dp
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Keyboard and pointer behaviour of wave 2: data grid, track list, composer, tool runs, approval, model picker, settings. */
@OptIn(ExperimentalTestApi::class)
class Wave2BehaviourTest {
    private fun ComposeUiTest.show(content: @Composable () -> Unit) =
        setContent { HzTheme(dark = false, reducedMotion = true) { content() } }

    private class R(val id: String, val name: String, val ms: Int)

    private val rows = listOf(R("a", "Beta", 30), R("b", "alpha", 10), R("c", "Gamma2", 20))
    private val columns = listOf(
        HzColumn<R>("name", "Name", sortable = true, value = { it.name }),
        HzColumn<R>("ms", "Ms", sortable = true, width = 80.dp, value = { it.ms }),
    )

    @Test fun sortingAndNaturalOrder() {
        assertEquals(listOf("b", "c", "a"), hzSortRows(rows, columns, HzSort("ms")).map { it.id })
        assertEquals(listOf("a", "c", "b"), hzSortRows(rows, columns, HzSort("ms", descending = true)).map { it.id })
        assertEquals(listOf("b", "a", "c"), hzSortRows(rows, columns, HzSort("name")).map { it.id })
        assertTrue(hzCompare("Test2", "Test10") < 0)
        assertEquals(listOf(400f, 300f, 300f), hzTrackWidths(1000f, listOf(400f, null, null), listOf(60f, 60f, 60f)))
        assertEquals(listOf(180f, 150f), hzTrackWidths(200f, listOf(null, null), listOf(180f, 150f)))
    }

    @Test fun dataGridSortsFromItsHeaderAndSelectsWithTheKeyboard() = runComposeUiTest {
        val state = HzDataGridState()
        var activated: String? = null
        show { HzDataGrid(rows, columns, { it.id }, Modifier.width(400.dp), state = state, selectable = true, onRowActivate = { activated = it.id }) }
        onNodeWithContentDescription("Ms").performClick()
        assertEquals(HzSort("ms"), state.sort)
        onNodeWithContentDescription("Ms").performClick()
        assertEquals(HzSort("ms", descending = true), state.sort)
        onNodeWithContentDescription("Ms").performClick()
        assertNull(state.sort)
        val first = onAllNodesWithTag(HzDataGridTags.Row)[0]
        first.requestFocus()
        first.performKeyInput { pressKey(Key.DirectionDown) }
        waitForIdle()
        assertEquals("b", state.focusRow)
        onAllNodesWithTag(HzDataGridTags.Row)[1].performKeyInput { pressKey(Key.Spacebar); pressKey(Key.Enter) }
        assertEquals(setOf("b"), state.selected)
        assertEquals("b", activated)
    }

    @Test fun trackListMovesAndActivatesWithTheKeyboard() = runComposeUiTest {
        var value by mutableStateOf("a")
        var activated: String? = null
        show {
            HzTrackList(
                listOf(HzTrackItem("a", "One"), HzTrackItem("b", "Two", disabled = true), HzTrackItem("c", "Three")),
                value = value, onValueChange = { value = it }, onActivate = { activated = it },
            )
        }
        val rows = onAllNodesWithTag(HzTags.Key)
        rows[0].requestFocus()
        rows[0].performKeyInput { pressKey(Key.DirectionDown) }
        waitForIdle()
        rows[2].performKeyInput { pressKey(Key.Enter) }
        assertEquals("disabled rows are skipped", "c", value)
        assertEquals("c", activated)
    }

    @Test fun composerCompletesSlashCommandsAndSendsOnEnter() = runComposeUiTest {
        val text = TextFieldState()
        var sent: HzComposerSubmit? = null
        show { HzPromptComposer(Modifier.width(576.dp), text = text, onSubmit = { sent = it }) }
        val input = onNodeWithTag(HzComposerTags.Input)
        input.performTextInput("/te")
        waitForIdle()
        onNodeWithText("/test").assertExists()
        input.performKeyInput { pressKey(Key.Enter) }
        waitForIdle()
        assertEquals("/test ", text.text.toString())
        assertNull("choosing a command does not send", sent)
        input.performTextInput("now")
        input.performKeyInput { withKeyDown(Key.ShiftLeft) { pressKey(Key.Enter) } }
        assertNull("Shift+Enter does not send", sent)
        input.performKeyInput { pressKey(Key.Enter) }
        waitForIdle()
        assertEquals("/test now", sent?.text)
        assertEquals("", text.text.toString())
    }

    @Test fun mentionsBecomeAttachments() = runComposeUiTest {
        val text = TextFieldState()
        var atts by mutableStateOf(emptyList<HzAttachment>())
        show { HzPromptComposer(Modifier.width(576.dp), text = text, attachments = atts, onAttachmentsChange = { atts = it }) }
        onNodeWithTag(HzComposerTags.Input).performTextInput("Check @Rate")
        waitForIdle()
        onNodeWithTag(HzComposerTags.Input).performKeyInput { pressKey(Key.Tab) }
        waitForIdle()
        assertTrue(text.text.toString().startsWith("Check @RateTable.kt "))
        assertEquals(listOf("RateTable.kt"), atts.map { it.name })
        onNodeWithContentDescription("Remove RateTable.kt").performClick()
        assertTrue(atts.isEmpty())
    }

    @Test fun droppedFilesCarryTheFileAndSkipFolders() {
        val dir = java.nio.file.Files.createTempDirectory("hz-drop").toFile()
        try {
            val notes = java.io.File(dir, "notes v2.md").apply { writeText("x".repeat(2048)) }
            val got = hzDroppedFiles(listOf(notes.toURI().toString(), dir.toURI().toString(), "https://example.com/a.png", "not a uri"))
            assertEquals(1, got.size)
            assertEquals(notes, got[0].file)
            assertEquals("notes v2.md", got[0].name)
            assertEquals("2 KB", got[0].size)
            assertEquals(HzFileKind.Md, got[0].kind)
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test fun detectsTriggers() {
        assertEquals(HzComposerTrigger(true, "te", 0, 3), hzDetectTrigger("/te", 3))
        assertEquals(HzComposerTrigger(false, "Inv", 6, 10), hzDetectTrigger("Check @Inv", 10))
        assertNull(hzDetectTrigger("a/te", 4))
        assertEquals("1.9k", hzFormatTokens(1850))
        assertEquals("1.24M", hzFormatTokens(1_240_000))
        assertEquals("920ms", hzFormatDuration(920))
        assertEquals("5.1s", hzFormatDuration(5120))
    }

    @Test fun markdownParsesEveryBlock() {
        val blocks = hzParseMarkdown("Intro **b**\n\n### Head\n\n- one\n- two\n\n```kotlin\nval x = 1\n```\n\n| A | B |\n|---|---|\n| 1 | 2 |\n\n> quote")
        assertEquals(
            listOf(HzMdBlock.Paragraph::class, HzMdBlock.Heading::class, HzMdBlock.BulletList::class, HzMdBlock.Code::class, HzMdBlock.Table::class, HzMdBlock.Quote::class),
            blocks.map { it::class },
        )
        assertEquals("Say ", hzHideDangling("Say **"))
        assertTrue(!hzIsSafeUrl("javascript:alert(1)") && hzIsSafeUrl("https://example.com") && !hzIsSafeUrl("//evil"))
    }

    @Test fun toolRunOpensToItsArguments() = runComposeUiTest {
        show { HzToolRun(HzToolRunData("x", "edit_file", "Edit A.kt", HzToolStatus.Success, 340, args = listOf("path" to "billing/A.kt"))) }
        assertTrue(onAllNodesWithText("billing/A.kt").fetchSemanticsNodes().isEmpty())
        onNodeWithTag(HzToolRunTags.Trigger).performClick()
        waitForIdle()
        onNodeWithText("billing/A.kt").assertExists()
    }

    @Test fun permissionPromptOwnsItsKeys() = runComposeUiTest {
        var decision: Pair<HzPermissionDecision, String?>? = null
        show { HzPermissionPrompt(HzPermissionAction("bash", "Run tests", "./build test"), onDecision = { d, n -> decision = d to n }) }
        val root = onNodeWithTag(HzPermissionTags.Root)
        root.requestFocus()
        root.performKeyInput { pressKey(Key.Escape) }
        waitForIdle()
        val note = onNodeWithContentDescription("Tell Apollo what to do instead")
        note.performTextInput("unit tests only")
        note.performKeyInput { pressKey(Key.Enter) }
        waitForIdle()
        assertEquals(HzPermissionDecision.Deny to "unit tests only", decision)
        onNodeWithText("Denied").assertExists()
    }

    @Test fun permissionPromptAlwaysAllowsWithCmdEnter() = runComposeUiTest {
        var decision: HzPermissionDecision? = null
        show { HzPermissionPrompt(HzPermissionAction("bash", "Run tests", "./build test"), onDecision = { d, _ -> decision = d }) }
        val root = onNodeWithTag(HzPermissionTags.Root)
        root.requestFocus()
        root.performKeyInput { withKeyDown(Key.MetaLeft) { pressKey(Key.Enter) } }
        assertEquals(HzPermissionDecision.AllowAlways, decision)
    }

    @Test fun modelPickerChoosesFromItsList() = runComposeUiTest {
        var model by mutableStateOf("apollo-deep")
        show { HzModelPicker(value = model, onValueChange = { model = it }) }
        onNodeWithText("Apollo Deep").performClick()
        waitForIdle()
        onNodeWithText("Apollo Fast").performClick()
        waitForIdle()
        assertEquals("apollo-fast", model)
        onNodeWithText("Apollo Fast").performClick()
        waitForIdle()
        onNodeWithTag(HzModelPickerTags.List).performKeyInput { pressKey(Key.DirectionUp); pressKey(Key.Enter) }
        waitForIdle()
        assertEquals("apollo-balanced", model)
    }

    @Test fun thoughtTraceCollapses() = runComposeUiTest {
        show { HzThoughtTrace(HzThought(steps = listOf(HzThoughtStep("a", "Reading A.kt", HzStepStatus.Done)), elapsedMs = 8000)) }
        onNodeWithText("Reading A.kt").assertExists()
        onNodeWithText("Thought for 8s").performClick()
        waitForIdle()
        assertTrue(onAllNodesWithText("Reading A.kt").fetchSemanticsNodes().isEmpty())
    }

    @Test fun settingsSearchFiltersThePages() = runComposeUiTest {
        var selected by mutableStateOf("models")
        show {
            HzSettingsLayout(
                listOf(
                    HzSettingsNode("editor", "Editor", listOf(HzSettingsNode("font", "Font"))),
                    HzSettingsNode("apollo", "Apollo", listOf(HzSettingsNode("models", "Models"))),
                ),
                Modifier.width(800.dp).height(400.dp),
                selected = selected, onSelectedChange = { selected = it },
            ) { HzText("page") }
        }
        onNodeWithContentDescription("Search settings").performTextInput("fnt")
        waitForIdle()
        onNodeWithText("Font").assertExists()
        assertTrue(onAllNodesWithText("Models").fetchSemanticsNodes().isEmpty())
        onNodeWithText("Font").performClick()
        assertEquals("font", selected)
    }

    @Test fun settingsNodeIconsDrawLikeTreeRowIcons() = runComposeUiTest {
        val c = HzDesktopTokens.Color.light
        show {
            androidx.compose.foundation.layout.Column {
                HzSettingsLayout(
                    listOf(
                        HzSettingsNode("general", "General", listOf(HzSettingsNode("appearance", "Appearance", icon = HzIcons.Palette)), icon = HzIcons.Settings),
                        HzSettingsNode("build", "Build"),
                    ),
                    Modifier.width(800.dp).height(300.dp),
                    selected = "build",
                ) { HzText("page") }
                HzTree(
                    listOf(HzTreeNode("tree-general", "General", icon = HzIcons.Settings, children = listOf(HzTreeNode("tree-appearance", "Appearance", icon = HzIcons.Palette)))),
                    Modifier.width(240.dp), defaultExpanded = setOf("tree-general"),
                )
            }
        }
        val d = density.density
        fun label(text: String, i: Int = 0) = onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes()[i].boundsInRoot
        val general = label("General")
        // A node with an icon puts the 16 icon and a 6 gap between the chevron slot and the label; without one the
        // label follows the slot.
        assertEquals(22f, (general.left - label("Build").left) / d, 0.5f)
        // The same rows as HzTree's: label positions and row pitch at both depths.
        assertEquals(label("General", 1).left, general.left, 0.5f)
        assertEquals(label("Appearance", 1).left, label("Appearance").left, 0.5f)
        assertEquals(label("Appearance", 1).top - label("General", 1).top, label("Appearance").top - general.top, 0.5f)
        // The icon is drawn in its 16 box, 6 before the label.
        val image = onRoot().captureToImage().toPixelMap()
        val y0 = (general.center.y - 8 * d).toInt()
        val x0 = (general.left - 22 * d).toInt()
        var ink = 0
        for (y in y0 until y0 + (16 * d).toInt()) for (x in x0 until x0 + (16 * d).toInt()) {
            val p = image[x, y]
            if (kotlin.math.abs(p.red - c.panel.red) + kotlin.math.abs(p.green - c.panel.green) + kotlin.math.abs(p.blue - c.panel.blue) > 0.5f) ink++
        }
        assertTrue("the icon box has ink: $ink px", ink > 20 * d * d)
    }

    @Test fun pagesWithoutIconsStartOnTheirIconParentsLabel() = runComposeUiTest {
        show {
            androidx.compose.foundation.layout.Column {
                HzSettingsLayout(
                    listOf(
                        HzSettingsNode("ledger", "Ledger", listOf(HzSettingsNode("forecast", "Forecast defaults")), icon = HzIcons.Settings),
                        HzSettingsNode("plain", "Plain", listOf(HzSettingsNode("under", "Under plain"))),
                    ),
                    Modifier.width(800.dp).height(300.dp),
                ) { HzText("page") }
                // The same in a tree: a bare row under an iconed one, an iconed row beside it.
                HzTree(
                    listOf(
                        HzTreeNode("t", "Parent", icon = HzIcons.Settings, children = listOf(HzTreeNode("t-bare", "Bare", noIcon = true), HzTreeNode("t-icon", "Iconed", icon = HzIcons.Palette))),
                    ),
                    Modifier.width(240.dp), defaultExpanded = setOf("t"),
                )
            }
        }
        val d = density.density
        // The tree row, not the page title in the header (which starts right of the 240 aside).
        fun left(text: String) = onAllNodesWithText(text, useUnmergedTree = true).fetchSemanticsNodes().minOf { it.boundsInRoot.left } / d
        assertEquals("a bare page starts on its iconed parent's label", left("Ledger"), left("Forecast defaults"), 0.5f)
        assertEquals("under a bare parent the 16 step stays", 16f, left("Under plain") - left("Plain"), 0.5f)
        assertEquals(left("Parent"), left("Bare"), 0.5f)
        assertEquals("an iconed child keeps the 16 step", 16f, left("Iconed") - left("Parent"), 0.5f)
    }

    @Test fun fuzzyMatchesWordStartsAndRanksRuns() {
        assertEquals(listOf(0..3), hzFuzzyMatch("rate", "RateTable")?.ranges)
        assertNull("a match only enters a new word at its start", hzFuzzyMatch("rate", "Reformat Code"))
        assertEquals(listOf(0..0, 2..3), hzFuzzyMatch("fnt", "Font")?.ranges)
        val sections = hzPaletteSections(HzDefaultCommandItems, HzDefaultCommandTabs, "All", "rate")
        assertEquals(listOf("f2", "f7"), sections.first { it.first == "Files" }.second.map { it.item.id })
        assertTrue(hzPaletteSections(HzDefaultCommandItems, HzDefaultCommandTabs, "Actions", "").all { it.first == "Actions" })
    }

    @Test fun commandPaletteFiltersCyclesTabsAndSelects() = runComposeUiTest {
        var open by mutableStateOf(true)
        var picked: String? = null
        val items = HzDefaultCommandItems.map { item -> item.copy(onSelect = { picked = item.id }) }
        show { HzCommandPalette(open, { open = it }, items = items, hotkey = false) }
        waitForIdle()
        val input = onNodeWithTag(HzCommandPaletteTags.Input)
        input.performTextInput("rate")
        waitForIdle()
        onAllNodesWithTag(HzCommandPaletteTags.Row)[0].assertTextContains("RateTable.kt")
        onAllNodesWithTag(HzCommandPaletteTags.Row)[0].assertIsSelected()
        input.performKeyInput { pressKey(Key.DirectionDown); pressKey(Key.Enter) }
        waitForIdle()
        assertEquals("Down then Enter picks the second match", "f7", picked)
        assertTrue("selecting closes", !open)
        open = true
        waitForIdle()
        onNodeWithTag(HzCommandPaletteTags.Input).performKeyInput { pressKey(Key.Tab) }
        waitForIdle()
        onAllNodesWithTag(HzCommandPaletteTags.Tab)[1].assertIsSelected()
        onNodeWithTag(HzCommandPaletteTags.Input).performKeyInput { pressKey(Key.Escape) }
        waitForIdle()
        assertTrue("Escape closes", !open)
    }

    @Test fun sessionListSelects() = runComposeUiTest {
        show { HzSessionList(listOf(HzSessionItem("s1", "One", HzAgentState.Acting, "now"), HzSessionItem("s2", "Two", HzAgentState.Waiting, "2m")), defaultValue = "s1") }
        onAllNodesWithTag(HzSessionListTags.Row)[1].performClick()
        onAllNodesWithTag(HzSessionListTags.Row)[1].assertIsSelected()
    }
}
