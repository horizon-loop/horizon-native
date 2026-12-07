package com.horizonloop.a2ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.width
import androidx.compose.ui.Modifier
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.filter
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.runComposeUiTest
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.core.RendererMessage
import com.horizonloop.desktop.HzDialogStage
import com.horizonloop.desktop.HzTheme
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The desktop AI views (agent/DesktopAgent.kt): their props drawn with Horizon Desktop, two-way props written to the
 * data model before the action fires, action names and `extensions.horizonui` metadata as the web renderer sends them.
 */
@OptIn(ExperimentalTestApi::class)
class DesktopAgentTest {
    private class AgentSurface(val test: ComposeUiTest, components: String, data: String = "{}") {
        val sent = mutableListOf<A2uiOutbound>()
        val session = A2uiSession(onSend = { sent += it })

        init {
            session.process(
                """[{"version":"1.0","createSurface":{"surfaceId":"s","catalogId":"${HorizonA2ui.CatalogId}"}},
                {"version":"1.0","updateDataModel":{"surfaceId":"s","path":"/","value":$data}},
                {"version":"1.0","updateComponents":{"surfaceId":"s","components":$components}}]""",
            )
            test.mainClock.autoAdvance = false
            test.setContent {
                HzTheme(dark = false, reducedMotion = true) {
                    HzDialogStage {
                        Column(Modifier.width(760.dp)) { HorizonA2uiSurface(session, "s") }
                    }
                }
            }
            settle()
        }

        fun settle() = repeat(3) { test.mainClock.advanceTimeBy(500); test.waitForIdle() }

        fun data(path: String): JsonElement? = session.surface("s")!!.data.get(path)

        /** The one action sent with [name]. */
        fun action(name: String): JsonObject = sent.filter { it.message is RendererMessage.Action }
            .map { it.json["action"]!!.jsonObject }.single { it["name"]!!.jsonPrimitive.content == name }

        fun item(name: String, key: String): String =
            action(name)["metadata"]!!.jsonObject["extensions"]!!.jsonObject["horizonui"]!!.jsonObject[key]!!.jsonPrimitive.content

        fun noErrors() = assertTrue(sent.filter { it.message is RendererMessage.Error }.joinToString { it.text }, sent.none { it.message is RendererMessage.Error })
    }

    private fun ev(name: String) = """{"event":{"name":"$name"}}"""

    @Test fun markdownAndCodeBlock() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"Column","children":["md","code"]},
            {"id":"md","component":"Markdown","source":"# Plan\n\nShip **today**."},
            {"id":"code","component":"CodeBlock","code":"val x = 1","language":"kotlin","filename":"Main.kt",
             "onApply":${ev("apply")},"onInsert":${ev("insert")}}]""",
        )
        onNodeWithText("Plan").assertExists()
        onNodeWithText("Main.kt").assertExists()
        onNodeWithText("Insert").performClick()
        onNodeWithText("Apply").performClick()
        s.settle()
        s.action("insert"); s.action("apply")
        s.noErrors()
    }

    @Test fun toolRunAgentStatusTokenUsage() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"Column","children":["tool","agent","usage"]},
            {"id":"tool","component":"ToolRun","call":{"id":"t1","tool":"bash","title":"Run tests","status":"success",
              "durationMs":1200,"args":{"command":"gradle test"},"result":"BUILD SUCCESSFUL"}},
            {"id":"agent","component":"AgentStatus","state":"waiting","name":"Nova","detail":"Needs approval","model":"opus"},
            {"id":"usage","component":"TokenUsage","input":1200,"output":300,"cost":1.5,"budget":10,"period":"Today"}]""",
        )
        onNodeWithText("Run tests").assertExists()
        onNodeWithText("Run tests").performClick()
        s.settle()
        onNodeWithText("gradle test", substring = true).assertExists()
        onNodeWithText("Nova").assertExists()
        onNodeWithText("Waiting for you").assertExists()
        onNodeWithText("Today").assertExists()
        onNodeWithText("$1.50").assertExists()
        s.noErrors()
    }

    @Test fun planChecklistTogglesWithItemId() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"PlanChecklist","title":"Release","onToggle":${ev("toggle")},
              "items":[{"id":"a","label":"Build","status":"done"},{"id":"b","label":"Test","status":"active",
                "children":[{"id":"b1","label":"Unit","status":"pending","detail":"412 cases"}]}]}]""",
        )
        onNodeWithText("Release").assertExists()
        onNodeWithText("1 of 2").assertExists()
        onNodeWithText("412 cases").assertExists()
        onNodeWithContentDescription("Pending: Unit").performClick()
        s.settle()
        assertEquals("b1", s.item("toggle", "itemId"))
        s.noErrors()
    }

    @Test fun permissionPromptWritesDecisionThenFires() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"PermissionPrompt","assistantName":"Nova","decided":{"@path":"/decided"},
              "decidedNote":{"@path":"/note"},"onDecision":${ev("decide")},
              "action":{"tool":"bash","summary":"Delete build","command":"rm -rf build","risk":"high"}}]""",
        )
        onNodeWithText("Nova wants to run a command").assertExists()
        onNodeWithText("rm -rf build").assertExists()
        onAllNodesWithText("Allow once", substring = true).filter(hasClickAction()).onFirst().performClick()
        s.settle()
        s.action("decide")
        assertEquals("allow-once", s.data("/decided")!!.jsonPrimitive.content)
        assertEquals("", s.data("/note")!!.jsonPrimitive.content)
        s.noErrors()
    }

    @Test fun diffReviewDecisionsWriteStatusAndCarryMetadata() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"DiffReview","files":{"@path":"/files"},"onHunkDecision":${ev("hunk")},
              "onAcceptAll":${ev("all")}}]""",
            """{"files":[{"path":"src/Main.kt","added":1,"removed":1,"hunks":[
              {"id":"h1","header":"@@ -1,2 +1,2 @@","lines":[" fun main() {","-  println(1)","+  println(2)"]},
              {"id":"h2","header":"@@ -9 +9 @@","lines":["-a","+b"]}]}]}""",
        )
        onNodeWithText("src/Main.kt").assertExists()
        onNodeWithText("@@ -1,2 +1,2 @@").assertExists()
        onAllNodesWithText("Reject").onFirst().performClick()
        s.settle()
        assertEquals("0", s.item("hunk", "fileIndex"))
        assertEquals("h1", s.item("hunk", "hunkId"))
        assertEquals("rejected", s.item("hunk", "decision"))
        val hunks = { s.data("/files")!!.jsonArray[0].jsonObject["hunks"]!!.jsonArray.map { it.jsonObject["status"]?.jsonPrimitive?.content } }
        assertEquals(listOf("rejected", null), hunks())
        onNodeWithText("Accept all").performClick()
        s.settle()
        s.action("all")
        assertEquals(listOf("rejected", "accepted"), hunks())
        s.noErrors()
    }

    @Test fun decisionCardConfirmWritesValue() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"DecisionCard","title":"Pick a store","value":{"@path":"/pick"},"onConfirm":${ev("confirm")},
              "options":[{"id":"pg","title":"Postgres","recommended":true},{"id":"sqlite","title":"SQLite"}]}]""",
        )
        onNodeWithText("Pick a store").assertExists()
        onNodeWithText("SQLite").performClick()
        s.settle()
        assertEquals("sqlite", s.data("/pick")!!.jsonPrimitive.content)
        onNode(hasText("Confirm") and hasClickAction()).performClick()
        s.settle()
        s.action("confirm")
        assertEquals("sqlite", s.data("/pick")!!.jsonPrimitive.content)
        s.noErrors()
    }

    @Test fun workflowGraphAndInsights() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"Column","children":["flow","ins"]},
            {"id":"flow","component":"WorkflowGraph","onNodeClick":${ev("node")},
              "nodes":[{"id":"in","label":"Webhook","kind":"trigger","status":"done"},{"id":"ag","label":"Triage","kind":"agent","status":"running"}],
              "edges":[{"from":"in","to":"ag","label":"issue"}]},
            {"id":"ins","component":"InsightCarousel","pageSize":2,"insights":[
              {"id":"i1","title":"Latency","value":"120 ms","delta":-4.5},{"id":"i2","title":"Errors","value":"0.2%","tone":"danger"},
              {"id":"i3","title":"Cost","value":"$4"}]}]""",
        )
        onNodeWithText("Triage").performClick()
        s.settle()
        assertEquals("ag", s.item("node", "nodeId"))
        onNodeWithContentDescription("Latency").assertExists()
        onNodeWithContentDescription("Cost").assertDoesNotExist()
        onNodeWithContentDescription("Next page").performClick()
        s.settle()
        onNodeWithContentDescription("Cost").assertExists()
        s.noErrors()
    }

    @Test fun blueprintNodeClick() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"Blueprint","title":"Checkout","onNodeClick":${ev("node")},"flow":{"@path":"/flow"},
              "nodes":[{"id":"web","label":"Web app","kind":"client"},{"id":"api","label":"Orders API","kind":"service"}],
              "edges":[{"from":"web","to":"api","label":"POST /orders"}],
              "flows":[{"id":"buy","label":"Buy","steps":[{"from":"web","to":"api","text":"Place order"}]}]}]""",
        )
        onNodeWithText("Checkout").assertExists()
        onAllNodesWithText("Orders API").onFirst().performClick()
        s.settle()
        assertEquals("api", s.item("node", "nodeId"))
        s.noErrors()
    }

    @Test fun questionWritesValueAndAnswered() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"Question","title":"Which region?","value":{"@path":"/value"},"status":{"@path":"/status"},
              "onSubmit":${ev("submit")},"options":[{"id":"eu","label":"Europe"},{"id":"us","label":"United States"}]}]""",
        )
        onNodeWithText("Which region?").assertExists()
        onAllNodesWithText("Europe").onFirst().performClick()
        s.settle()
        assertEquals(listOf("eu"), s.data("/value")!!.jsonArray.map { it.jsonPrimitive.content })
        onNode(hasText("Send answer") and hasClickAction()).performClick()
        s.settle()
        s.action("submit")
        assertEquals("answered", s.data("/status")!!.jsonPrimitive.content)
        s.noErrors()
    }

    @Test fun questionTellMeMoreWritesMoreText() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"Question","title":"Where should notes live?","allowMore":true,
              "value":{"@path":"/value"},"moreText":{"@path":"/more"},"morePlaceholder":"Ask the agent","submitLabel":"Pick it",
              "options":[{"id":"sqlite","label":"SQLite"},{"id":"json","label":"JSON files"}]}]""",
            """{"value":[],"more":""}""",
        )
        onNode(hasText("Pick it") and hasClickAction()).assertExists()
        onNodeWithText("Tell me more").performClick()
        s.settle()
        assertEquals(listOf("more"), s.data("/value")!!.jsonArray.map { it.jsonPrimitive.content })
        onNode(hasText("Ask") and hasClickAction()).assertExists()
        onNodeWithText("Ask the agent").assertExists()
        onNodeWithContentDescription("What should the agent explain?").performTextInput("How fast?")
        s.settle()
        assertEquals("How fast?", s.data("/more")!!.jsonPrimitive.content)
        s.noErrors()
    }

    @Test fun reviewFindingDismissCarriesFindingId() = runComposeUiTest {
        val s = AgentSurface(
            this,
            """[{"id":"root","component":"ReviewFinding","findings":{"@path":"/findings"},"onDismiss":${ev("dismiss")}}]""",
            """{"findings":[{"id":"f1","severity":"major","title":"Null check missing","file":"src/Main.kt","line":12,
              "reasoning":"user may be null"}]}""",
        )
        onAllNodesWithText("Null check missing").onFirst().assertExists()
        onAllNodesWithText("Dismiss").filter(hasClickAction()).onFirst().performClick()
        s.settle()
        assertEquals("f1", s.item("dismiss", "findingId"))
        assertEquals("dismissed", s.data("/findings")!!.jsonArray[0].jsonObject["status"]!!.jsonPrimitive.content)
        s.noErrors()
    }
}
