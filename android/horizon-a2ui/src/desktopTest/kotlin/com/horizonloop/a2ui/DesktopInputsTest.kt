package com.horizonloop.a2ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.ui.ImageComposeScene
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsNodeInteraction
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performKeyInput
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.pressKey
import androidx.compose.ui.test.requestFocus
import androidx.compose.ui.test.v2.runComposeUiTest
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.core.Scope
import com.horizonloop.a2ui.core.jsonObjectOf
import com.horizonloop.a2ui.core.jsonOf
import com.horizonloop.a2ui.core.RendererMessage
import com.horizonloop.a2ui.desktop.fileDropItem
import com.horizonloop.desktop.HzDialogStage
import com.horizonloop.desktop.HzTheme
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.double
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.jetbrains.skia.EncodedImageFormat
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * The desktop views of the HorizonUI layout and action components, inputs, labels and people: every one draws (no
 * "Unsupported component", no `error` to the agent), inputs write the data model, actions fire under their names
 * with the web renderer's metadata (`files` for FileDrop's `onFiles`).
 */
@OptIn(ExperimentalTestApi::class)
class DesktopInputsTest {
    private class Run(val session: A2uiSession, val sent: List<A2uiOutbound>) {
        fun data(path: String): JsonElement? = session.surface(SURFACE)!!.data.get(path)
        val errors: List<String> get() = sent.filter { it.message is RendererMessage.Error }.map { it.text }
        val actions: List<JsonObject> get() = sent.filter { it.message is RendererMessage.Action }.map { it.json["action"]!!.jsonObject }
        fun action(name: String): JsonObject = actions.single { it["name"]!!.jsonPrimitive.content == name }
    }

    private fun messages(components: String, data: String = "{}"): String = """
        [{"version":"1.0","createSurface":{"surfaceId":"$SURFACE","catalogId":"${HorizonA2ui.CatalogId}"}},
         {"version":"1.0","updateDataModel":{"surfaceId":"$SURFACE","path":"/","value":$data}},
         {"version":"1.0","updateComponents":{"surfaceId":"$SURFACE","components":$components}}]
    """

    private fun ui(components: String, data: String = "{}", test: ComposeUiTest.(Run) -> Unit) = runComposeUiTest {
        val sent = mutableListOf<A2uiOutbound>()
        val session = A2uiSession(onSend = { sent += it })
        val failures = session.process(messages(components, data))
        assertTrue("process failed: $failures", failures.isEmpty())
        setContent {
            HzTheme(dark = false, reducedMotion = true) {
                HzDialogStage(Modifier.fillMaxSize()) {
                    Box(Modifier.fillMaxSize().padding(16.dp)) { HorizonA2uiSurface(session, SURFACE) }
                }
            }
        }
        val run = Run(session, sent)
        test(run)
        assertEquals("errors sent", emptyList<String>(), run.errors)
    }

    private fun SemanticsNodeInteraction.key(k: Key) = performKeyInput { pressKey(k) }

    private fun event(name: String, context: String = "{}") = """{"event":{"name":"$name","context":$context}}"""

    @Test fun everyViewDraws() = ui(ALL, ALL_DATA) {
        shots("horizon-inputs", ALL, ALL_DATA)
        waitForIdle()
        assertEquals(0, onAllNodesWithText("Unsupported component", substring = true).fetchSemanticsNodes().size)
        for (text in listOf("Docs", "Ship it", "Weekly", "Notify me", "Choose files", "BETA", "frontend", "repo-api", "ONLINE · 3 SYNCED", "Option A", "Email", "Your email address.")) {
            onAllNodesWithText(text, substring = true, ignoreCase = true).onFirst().assertExists()
        }
        onNodeWithContentDescription("Settings").assertExists()
        // The Avatar and the stack's first face.
        assertEquals(2, onAllNodesWithContentDescription("Ada Lovelace").fetchSemanticsNodes().size)
        onNodeWithContentDescription("2 more").assertExists()
    }

    @Test fun segmentedSwitchRadioWriteTheDataModel() = ui(
        """[{"id":"root","component":"Column","children":["seg","sw","radio"]},
            {"id":"seg","component":"SegmentedControl","value":{"@path":"/seg"},"options":[{"value":"a","label":"Alpha"},{"value":"b","label":"Beta"}]},
            {"id":"sw","component":"Switch","label":"Notify me","checked":{"@path":"/on"}},
            {"id":"radio","component":"RadioGroup","value":{"@path":"/plan"},"options":[{"value":"free","label":"Free"},{"value":"pro","label":"Pro","description":"For teams"}]}]""",
        """{"seg":"a","on":false,"plan":"free"}""",
    ) { run ->
        onNodeWithText("Beta").performClick()
        onNodeWithContentDescription("Notify me").performClick()
        onNodeWithText("Pro").performClick()
        waitForIdle()
        assertEquals(JsonPrimitive("b"), run.data("/seg"))
        assertEquals(JsonPrimitive(true), run.data("/on"))
        assertEquals(JsonPrimitive("pro"), run.data("/plan"))
    }

    /**
     * A Row without weights is the web's flex row: two full-width fields (OpenUI drops `weight`) each take the web
     * input's width, side by side; the first no longer takes the whole row. Weighted children keep their 1 : 2 share.
     */
    @Test fun weightlessRowLaysOutLikeTheWebAndWeightsKeepTheirRatio() = ui(
        """[{"id":"root","component":"Column","children":["fields","weighted"]},
            {"id":"fields","component":"Row","children":["a","b"]},
            {"id":"a","component":"TextField","label":"First","value":"John"},
            {"id":"b","component":"TextField","label":"Last","value":"Doe"},
            {"id":"weighted","component":"Row","children":["one","two"]},
            {"id":"one","component":"Text","text":"One","weight":1},
            {"id":"two","component":"Text","text":"Two","weight":2}]""",
    ) {
        fun bounds(label: String) = onNodeWithContentDescription(label).fetchSemanticsNode().boundsInRoot
        val first = bounds("First")
        val last = bounds("Last")
        assertEquals("weightless fields get equal widths", first.width, last.width, 1f)
        assertTrue("side by side: ${first.right} < ${last.left}", first.right < last.left)
        assertTrue("the web input's width, not the row's: ${first.width}", first.width <= 190 * density.density)
        val one = onNodeWithText("One").fetchSemanticsNode().boundsInRoot
        val two = onNodeWithText("Two").fetchSemanticsNode().boundsInRoot
        assertEquals("weights keep their 1 : 2 share", 2 * one.width, two.width, 2f)
    }

    @Test fun selectWritesTheChoice() = ui(
        """[{"id":"root","component":"Select","value":{"@path":"/model"},"placeholder":"Pick a model",
             "options":[{"value":"fast","label":"Fast"},{"value":"deep","label":"Deep","group":"Reasoning"}]}]""",
    ) { run ->
        onNodeWithText("Pick a model").performClick()
        waitForIdle()
        onNodeWithText("Deep").performClick()
        waitForIdle()
        assertEquals(JsonPrimitive("deep"), run.data("/model"))
    }

    @Test fun textAreaAndNumberFieldWrite() = ui(
        """[{"id":"root","component":"Column","children":["area","num"]},
            {"id":"area","component":"TextArea","value":{"@path":"/notes"},"placeholder":"Notes"},
            {"id":"num","component":"NumberField","value":{"@path":"/n"},"min":0,"max":10,"step":0.5,"unit":"GB"}]""",
        """{"notes":"","n":2}""",
    ) { run ->
        val fields = onAllNodes(hasSetTextAction())
        fields[0].performTextInput("Ship on Friday")
        waitForIdle()
        assertEquals(JsonPrimitive("Ship on Friday"), run.data("/notes"))
        onNodeWithContentDescription("Increase").performClick()
        waitForIdle()
        assertEquals(2.5, run.data("/n")!!.jsonPrimitive.double, 0.0)
        fields[1].performTextReplacement("40")
        fields[1].key(Key.Enter)
        waitForIdle()
        assertEquals(10.0, run.data("/n")!!.jsonPrimitive.double, 0.0)
        onNodeWithContentDescription("Increase").performClick()
        onNodeWithContentDescription("Decrease").performClick()
        waitForIdle()
        assertEquals(9.5, run.data("/n")!!.jsonPrimitive.double, 0.0)
    }

    @Test fun tagInputAddsAndRemoves() = ui(
        """[{"id":"root","component":"TagInput","value":{"@path":"/tags"},"suggestions":["infra","ui"],"max":4}]""",
        """{"tags":["alpha"]}""",
    ) { run ->
        fun tags() = run.data("/tags")!!.jsonArray.map { it.jsonPrimitive.content }
        val field = onNode(hasSetTextAction())
        field.performTextInput("beta")
        field.key(Key.Enter)
        waitForIdle()
        assertEquals(listOf("alpha", "beta"), tags())
        field.performTextInput("ALPHA,")
        waitForIdle()
        assertEquals(listOf("alpha", "beta"), tags())
        field.key(Key.Backspace)
        waitForIdle()
        assertEquals(listOf("alpha"), tags())
        onNodeWithContentDescription("Remove alpha").performClick()
        waitForIdle()
        assertEquals(emptyList<String>(), tags())
        field.requestFocus()
        waitForIdle()
        onNodeWithText("infra").performClick()
        waitForIdle()
        assertEquals(listOf("infra"), tags())
    }

    @Test fun actionsFireUnderTheirNames() = ui(
        """[{"id":"root","component":"Column","children":["icon","group","tag","chip","link"]},
            {"id":"icon","component":"IconButton","icon":"Settings","label":"Settings","onClick":${event("settings", """{"from":"icon"}""")}},
            {"id":"group","component":"ButtonGroup","attached":true,"children":["save","cancel"]},
            {"id":"save","component":"Button","label":"Save","action":${event("save")}},
            {"id":"cancel","component":"Button","label":"Cancel","action":${event("cancel")}},
            {"id":"tag","component":"Tag","label":"frontend","color":"cat-3","onRemove":${event("removeTag")}},
            {"id":"chip","component":"ResourceChip","name":"repo-api","onClick":${event("openRepo")}},
            {"id":"link","component":"Link","label":"Docs","href":"javascript:alert(1)"}]""",
    ) { run ->
        onNodeWithContentDescription("Settings").performClick()
        onNodeWithText("Save").performClick()
        onNodeWithText("Cancel").performClick()
        onNodeWithContentDescription("Remove frontend").performClick()
        onNodeWithText("repo-api").performClick()
        onNodeWithText("Docs").performClick()
        waitForIdle()
        assertEquals(listOf("settings", "save", "cancel", "removeTag", "openRepo"), run.actions.map { it["name"]!!.jsonPrimitive.content })
        assertEquals("icon", run.action("settings")["context"]!!.jsonObject["from"]!!.jsonPrimitive.content)
        assertNull(run.action("openRepo")["metadata"])
    }

    @Test fun fileDropSendsTheFilesAsMetadata() {
        val a = File.createTempFile("brief", ".txt").apply { writeText("hello"); deleteOnExit() }
        val b = File.createTempFile("logo", ".png").apply { writeBytes(ByteArray(3)); deleteOnExit() }
        val one = fileDropItem(listOf(a, b), multiple = false)!!
        assertEquals(listOf(mapOf("name" to a.name, "size" to 5L, "type" to "text/plain")), one["files"])
        val both = fileDropItem(listOf(a, b), multiple = true)!!["files"] as List<*>
        assertEquals(listOf(a.name, b.name), both.map { (it as Map<*, *>)["name"] })
        assertNull(fileDropItem(emptyList(), multiple = true))
        // Through the session, the item arrives as `action.metadata.extensions.horizonui`.
        val sent = mutableListOf<A2uiOutbound>()
        val session = A2uiSession(onSend = { sent += it })
        session.process(messages("""[{"id":"root","component":"FileDrop","title":"Drop","onFiles":${event("upload")}}]"""))
        session.dispatch(SURFACE, "root", "onFiles", Scope.Root, jsonObjectOfItem(one))
        val files = sent.single().json["action"]!!.jsonObject["metadata"]!!.jsonObject["extensions"]!!.jsonObject["horizonui"]!!
            .jsonObject["files"] as JsonArray
        assertEquals(a.name, files.single().jsonObject["name"]!!.jsonPrimitive.content)
    }

    private fun jsonObjectOfItem(item: Map<String, Any?>): JsonObject =
        jsonObjectOf("extensions" to jsonObjectOf("horizonui" to jsonOf(item)))

    /** The surface drawn offscreen at 2x, dark and light, to `<hz.a2ui.shots>/<name>-<theme>.png` (for review). */
    private fun shots(name: String, components: String, data: String) {
        val dir = File(System.getProperty("hz.a2ui.shots") ?: return).apply { mkdirs() }
        val session = A2uiSession(onSend = {})
        session.process(messages(components, data))
        for (dark in listOf(true, false)) {
            val scene = ImageComposeScene(760 * 2, 1100 * 2, Density(2f)) {
                HzTheme(dark = dark, reducedMotion = true) {
                    HzDialogStage(Modifier.fillMaxSize()) {
                        Box(Modifier.fillMaxSize().background(HzTheme.colors.canvas).padding(24.dp)) {
                            HorizonA2uiSurface(session, SURFACE)
                        }
                    }
                }
            }
            try {
                var image = scene.render(0)
                image = scene.render(1_000_000_000)
                dir.resolve("$name-${if (dark) "dark" else "light"}.png").writeBytes(image.encodeToData(EncodedImageFormat.PNG)!!.bytes)
            } finally {
                scene.close()
            }
        }
    }

    private companion object {
        const val SURFACE = "s"

        val ALL = """[
          {"id":"root","component":"Column","gap":4,"children":["tray","actions","seg","link","email","area","num","radio","sw","sel","tags","drop","labels","people"]},
          {"id":"tray","component":"Tray","radius":"full","children":["t1","t2"]},
          {"id":"t1","component":"IconButton","icon":"Settings","label":"Settings","onClick":{"event":{"name":"settings"}}},
          {"id":"t2","component":"IconButton","icon":"Sparkles","label":"Ask","variant":"ai","selected":true},
          {"id":"actions","component":"ButtonGroup","attached":true,"children":["b1","b2"]},
          {"id":"b1","component":"Button","label":"Ship it","variant":"primary","action":{"event":{"name":"ship"}}},
          {"id":"b2","component":"Button","label":"Later","action":{"event":{"name":"later"}}},
          {"id":"seg","component":"SegmentedControl","value":{"@path":"/range"},"options":[{"value":"d","label":"Daily"},{"value":"w","label":"Weekly","icon":"Calendar"},{"value":"m","label":"Monthly","disabled":true}]},
          {"id":"link","component":"Link","label":"Docs","href":"https://horizonui.dev","external":true},
          {"id":"email","component":"FormField","label":"Email","hint":"Your email address.","required":true,"child":"emailInput"},
          {"id":"emailInput","component":"TextField","value":{"@path":"/email"},"placeholder":"you@example.com"},
          {"id":"area","component":"TextArea","value":{"@path":"/notes"},"placeholder":"Notes for the reviewer","minRows":2},
          {"id":"num","component":"NumberField","value":{"@path":"/budget"},"min":0,"max":500,"step":5,"unit":"USD"},
          {"id":"radio","component":"RadioGroup","orientation":"horizontal","value":{"@path":"/plan"},"options":[{"value":"a","label":"Option A"},{"value":"b","label":"Option B","description":"Recommended"}]},
          {"id":"sw","component":"Switch","label":"Notify me","checked":{"@path":"/notify"}},
          {"id":"sel","component":"Select","value":{"@path":"/model"},"placeholder":"Model","options":[{"value":"fast","label":"Fast","icon":"Zap"},{"value":"deep","label":"Deep"}]},
          {"id":"tags","component":"TagInput","value":{"@path":"/tags"},"suggestions":["infra"]},
          {"id":"drop","component":"FileDrop","title":"Choose files","hint":"PNG or PDF, up to 10 MB","status":"uploading","progress":40,"onFiles":{"event":{"name":"upload"}}},
          {"id":"labels","component":"Row","wrap":true,"gap":2,"children":["badge","badge2","tag","chip","pill"]},
          {"id":"badge","component":"Badge","label":"Beta","tone":"ai","icon":"Sparkles"},
          {"id":"badge2","component":"Badge","label":"Failed","tone":"danger","variant":"solid","size":"sm"},
          {"id":"tag","component":"Tag","label":"frontend","color":"cat-4","icon":"GitBranch","onRemove":{"event":{"name":"rm"}}},
          {"id":"chip","component":"ResourceChip","name":"repo-api","color":"cat-5","onClick":{"event":{"name":"open"}}},
          {"id":"pill","component":"StatusPill","status":"syncing","label":"Online","detail":"3 synced"},
          {"id":"people","component":"Row","gap":3,"children":["avatar","bot","stack"]},
          {"id":"avatar","component":"Avatar","name":"Ada Lovelace","size":32,"status":"online"},
          {"id":"bot","component":"Avatar","name":"Agent","bot":true,"size":32},
          {"id":"stack","component":"AvatarStack","size":24,"max":3,"people":[{"name":"Ada Lovelace"},{"name":"Grace Hopper"},{"name":"Alan Turing"},{"name":"Edsger Dijkstra"},{"name":"Barbara Liskov"}]}
        ]"""

        val ALL_DATA = """{"range":"w","email":"","notes":"","budget":120,"plan":"b","notify":true,"model":"fast","tags":["design","a11y"]}"""
    }
}
