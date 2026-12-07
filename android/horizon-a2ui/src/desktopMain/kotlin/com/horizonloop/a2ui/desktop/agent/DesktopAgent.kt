package com.horizonloop.a2ui.desktop.agent

import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import com.horizonloop.desktop.HzWorkflowGraph
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.A2uiView
import com.horizonloop.a2ui.HzProps
import com.horizonloop.a2ui.core.jsonNumberText
import com.horizonloop.a2ui.core.jsonOf
import com.horizonloop.core.HzBlueprintEdge
import com.horizonloop.core.HzBlueprintEdgeKind
import com.horizonloop.core.HzBlueprintFlow
import com.horizonloop.core.HzBlueprintGroup
import com.horizonloop.core.HzBlueprintKind
import com.horizonloop.core.HzBlueprintNode
import com.horizonloop.core.HzBlueprintStep
import com.horizonloop.core.HzEffort
import com.horizonloop.core.HzFinding
import com.horizonloop.core.HzFindingSeverity
import com.horizonloop.core.HzFindingStatus
import com.horizonloop.core.HzQuestionOption
import com.horizonloop.core.HzQuestionStatus
import com.horizonloop.core.HzThreadReply
import com.horizonloop.desktop.HzAgentState
import com.horizonloop.desktop.HzAgentStatus
import com.horizonloop.desktop.HzBlueprint
import com.horizonloop.desktop.HzCodeBlock
import com.horizonloop.desktop.HzCodeLanguage
import com.horizonloop.desktop.HzCodeLine
import com.horizonloop.desktop.HzCodeToken
import com.horizonloop.desktop.HzDecisionCard
import com.horizonloop.desktop.HzDiff
import com.horizonloop.desktop.HzDiffFile
import com.horizonloop.desktop.HzDiffHunk
import com.horizonloop.desktop.HzDiffHunkStatus
import com.horizonloop.desktop.HzDiffReview
import com.horizonloop.desktop.HzDiffView
import com.horizonloop.desktop.HzFlowDirection
import com.horizonloop.desktop.HzFlowEdge
import com.horizonloop.desktop.HzFlowKind
import com.horizonloop.desktop.HzFlowNode
import com.horizonloop.desktop.HzFlowStatus
import com.horizonloop.desktop.HzInsight
import com.horizonloop.desktop.HzInsightCarousel
import com.horizonloop.desktop.HzMarkdown
import com.horizonloop.desktop.HzPermissionAction
import com.horizonloop.desktop.HzPermissionDecision
import com.horizonloop.desktop.HzPermissionPrompt
import com.horizonloop.desktop.HzPlanChecklist
import com.horizonloop.desktop.HzPlanItem
import com.horizonloop.desktop.HzPlanStatus
import com.horizonloop.desktop.HzPlanVariant
import com.horizonloop.desktop.HzQuestion
import com.horizonloop.desktop.HzReviewFinding
import com.horizonloop.desktop.HzRisk
import com.horizonloop.desktop.HzTokenUsage
import com.horizonloop.desktop.HzTone
import com.horizonloop.desktop.HzToolResultKind
import com.horizonloop.desktop.HzToolRun
import com.horizonloop.desktop.HzToolRunData
import com.horizonloop.desktop.HzToolStatus
import com.horizonloop.desktop.hzFileKindFromName
import com.horizonloop.desktop.hzHighlight
import com.horizonloop.desktop.hzLanguageOf

// HorizonUI's AI components on desktop, drawn with Horizon Desktop as the web renderer (views.tsx) maps them:
// Markdown, CodeBlock, ToolRun, PlanChecklist, PermissionPrompt, DiffReview, DecisionCard, AgentStatus, TokenUsage,
// WorkflowGraph, InsightCarousel, Blueprint, Question, ReviewFinding. Two-way props write back before the action
// fires (horizon-gpui `render/horizon/agents.rs`); item actions carry their metadata.

private fun view(v: A2uiView): A2uiView = v

internal object DesktopAgent {
    val views: Map<String, A2uiView> = mapOf(
        "Markdown" to view { p, m -> HzMarkdown(p.text("source"), m, streaming = p.flag("streaming")) },
        "CodeBlock" to view { p, m -> CodeBlockView(p, m) },
        "ToolRun" to view { p, m -> p.map("call")?.let { HzToolRun(toolData(it), m) } },
        "PlanChecklist" to view { p, m -> PlanChecklistView(p, m) },
        "PermissionPrompt" to view { p, m -> PermissionPromptView(p, m) },
        "DiffReview" to view { p, m -> DiffReviewView(p, m) },
        "DecisionCard" to view { p, m -> DecisionCardView(p, m) },
        "AgentStatus" to view { p, m -> AgentStatusView(p, m) },
        "TokenUsage" to view { p, m -> TokenUsageView(p, m) },
        "WorkflowGraph" to view { p, m -> WorkflowGraphView(p, m) },
        "InsightCarousel" to view { p, m -> InsightCarouselView(p, m) },
        "Blueprint" to view { p, m -> BlueprintView(p, m) },
        "Question" to view { p, m -> QuestionView(p, m) },
        "ReviewFinding" to view { p, m -> ReviewFindingView(p, m) },
    )

    val substitutes: Map<String, String> = emptyMap()
}

// region Plain JSON readers

private typealias Obj = Map<String, Any?>

@Suppress("UNCHECKED_CAST")
private fun Any?.obj(): Obj? = this as? Map<String, Any?>
private fun List<Any?>.objs(): List<Obj> = mapNotNull { it.obj() }
private fun Obj.str(key: String): String? = when (val v = this[key]) {
    is String -> v
    is Number -> jsonNumberText(v.toDouble())
    is Boolean -> v.toString()
    else -> null
}
private fun Obj.num(key: String): Double? = (this[key] as? Number)?.toDouble()
private fun Obj.flag(key: String): Boolean = this[key] == true
@Suppress("UNCHECKED_CAST")
private fun Obj.items(key: String): List<Any?> = this[key] as? List<Any?> ?: emptyList()
private fun Obj.objs(key: String): List<Obj> = items(key).objs()
private fun Obj.strings(key: String): List<String> = items(key).mapNotNull { it as? String }
private fun List<Any?>.floats(): List<Float> = mapNotNull { (it as? Number)?.toFloat() }

/** `"allow-once"` → `AllowOnce`: a catalog enum value as a Kotlin enum name. */
private fun enumName(text: String?): String? =
    text?.takeIf { it.isNotEmpty() }?.split('-')?.joinToString("") { part -> part.replaceFirstChar { it.uppercase() } }

private inline fun <reified E : Enum<E>> enumOf(text: String?): E? = enumName(text)?.let { n -> enumValues<E>().firstOrNull { it.name == n } }

private fun display(value: Any?): String = when (value) {
    null -> "null"
    is String -> value
    is Number -> jsonNumberText(value.toDouble())
    else -> jsonOf(value).toString()
}

// endregion

// region CodeBlock, ToolRun

/** The kit's code block with its header actions: `onInsert` and `onApply` (Applied once `applied`). */
@Composable
private fun CodeBlockView(p: HzProps, m: Modifier) {
    val diff = p.string("variant") == "diff"
    val language = hzLanguageOf(p.string("language") ?: if (diff) "diff" else "plain")
    HzCodeBlock(
        p.text("code"), m.fillMaxWidth(), language = language, filename = p.string("filename"),
        diff = diff || language == HzCodeLanguage.Diff, maxHeight = p.number("maxHeight")?.dp, label = p.string("label"),
        showLineNumbers = p.flag("showLineNumbers"), wrap = p.flag("wrap"), applied = p.flag("applied"),
        onApply = if (p.hasAction("onApply")) ({ p.perform("onApply") }) else null,
        onInsert = if (p.hasAction("onInsert")) ({ p.perform("onInsert") }) else null,
    )
}

private fun toolData(call: Obj): HzToolRunData = HzToolRunData(
    id = call.str("id") ?: "",
    tool = call.str("tool") ?: "tool",
    title = call.str("title"),
    status = enumOf<HzToolStatus>(call.str("status")) ?: HzToolStatus.Pending,
    durationMs = call.num("durationMs")?.toLong(),
    args = call["args"].obj()?.map { (k, v) -> k to display(v) } ?: emptyList(),
    result = call.str("result"),
    resultKind = enumOf<HzToolResultKind>(call.str("resultKind")) ?: HzToolResultKind.Text,
    error = call.str("error"),
)

// endregion

// region PlanChecklist

private fun planItem(o: Obj): HzPlanItem = HzPlanItem(
    id = o.str("id") ?: "",
    label = o.str("label") ?: "",
    status = enumOf<HzPlanStatus>(o.str("status")) ?: HzPlanStatus.Pending,
    detail = o.str("detail"),
    children = o.objs("children").map(::planItem),
)

/** `onToggle` fires with the step's id as `itemId`. */
@Composable
private fun PlanChecklistView(p: HzProps, m: Modifier) {
    HzPlanChecklist(
        p.list("items").objs().map(::planItem), m.fillMaxWidth(), title = p.string("title"),
        variant = if (p.string("variant") == "capsules") HzPlanVariant.Capsules else HzPlanVariant.List,
        onToggle = if (p.hasAction("onToggle")) ({ id -> p.perform("onToggle", mapOf("itemId" to id)) }) else null,
    )
}

// endregion

// region PermissionPrompt, DecisionCard, AgentStatus, TokenUsage, WorkflowGraph, InsightCarousel

private fun decisionCode(d: HzPermissionDecision): String = when (d) {
    HzPermissionDecision.AllowOnce -> "allow-once"
    HzPermissionDecision.AllowAlways -> "allow-always"
    HzPermissionDecision.Deny -> "deny"
}

/** Deciding writes `decided` and `decidedNote`, then fires `onDecision`. */
@Composable
private fun PermissionPromptView(p: HzProps, m: Modifier) {
    val action = p.map("action") ?: emptyMap()
    val assistant = p.string("assistantName") ?: "Apollo"
    HzPermissionPrompt(
        HzPermissionAction(
            tool = action.str("tool") ?: "", summary = action.str("summary") ?: "", command = action.str("command"),
            files = action.strings("files"), risk = enumOf<HzRisk>(action.str("risk")) ?: HzRisk.Low,
        ),
        m, assistantName = assistant, title = p.string("title") ?: "$assistant wants to run a command",
        description = p.string("description"),
        decided = enumOf<HzPermissionDecision>(p.string("decided")),
        decidedNote = p.string("decidedNote")?.takeIf { it.isNotEmpty() },
        onDecision = { decision, note ->
            p.write("decided", decisionCode(decision))
            p.write("decidedNote", note ?: "")
            p.perform("onDecision")
        },
    )
}

private fun Obj.option(label: String = "label"): HzQuestionOption? {
    val id = str("id") ?: return null
    return HzQuestionOption(
        id, str(label) ?: id, str("description"), strings("pros"), strings("cons"), flag("recommended"),
        enumOf<HzEffort>(str("effort")), str("detail"),
    )
}

/** Picking writes `value`; Confirm writes the pick and fires `onConfirm`. */
@Composable
private fun DecisionCardView(p: HzProps, m: Modifier) {
    HzDecisionCard(
        p.string("title") ?: "", p.list("options").objs().mapNotNull { it.option(label = "title") }, m,
        value = p.string("value")?.takeIf { it.isNotEmpty() },
        onValueChange = { p.write("value", it) },
        onConfirm = { id ->
            p.write("value", id)
            p.perform("onConfirm")
        },
    )
}

@Composable
private fun AgentStatusView(p: HzProps, m: Modifier) {
    HzAgentStatus(
        enumOf<HzAgentState>(p.string("state")) ?: HzAgentState.Idle, m, name = p.string("name") ?: "Apollo",
        detail = p.string("detail"), elapsedMs = p.number("elapsedMs")?.toLong(), model = p.string("model"), compact = p.flag("compact"),
    )
}

@Composable
private fun TokenUsageView(p: HzProps, m: Modifier) {
    HzTokenUsage(
        m, input = p.number("input")?.toLong(), output = p.number("output")?.toLong(), cached = p.number("cached")?.toLong(),
        cost = p.number("cost"), currency = p.string("currency") ?: "USD", period = p.string("period"),
        history = p.list("history").floats(), budget = p.number("budget") ?: 0.0,
    )
}

/** `onNodeClick` fires with the node's id as `nodeId`. */
@Composable
private fun WorkflowGraphView(p: HzProps, m: Modifier) {
    HzWorkflowGraph(
        nodes = p.list("nodes").objs().map { n ->
            val id = n.str("id") ?: ""
            HzFlowNode(
                id, n.str("label") ?: id, enumOf<HzFlowKind>(n.str("kind")) ?: HzFlowKind.Tool,
                enumOf<HzFlowStatus>(n.str("status")) ?: HzFlowStatus.Idle, n.str("detail"),
            )
        },
        edges = p.list("edges").objs().map { HzFlowEdge(it.str("from") ?: "", it.str("to") ?: "", it.str("label")) },
        modifier = m,
        direction = if (p.string("direction") == "horizontal") HzFlowDirection.Horizontal else HzFlowDirection.Vertical,
        onNodeClick = { id -> if (p.hasAction("onNodeClick")) p.perform("onNodeClick", mapOf("nodeId" to id)) },
    )
}

@Composable
private fun InsightCarouselView(p: HzProps, m: Modifier) {
    HzInsightCarousel(
        p.list("insights").objs().mapIndexed { i, it ->
            HzInsight(
                it.str("id") ?: i.toString(), it.str("title") ?: "", it.str("value"), it.num("delta")?.toFloat(), it.str("body"),
                it.items("series").floats(), enumOf<HzTone>(it.str("tone")),
            )
        },
        m, pageSize = maxOf(1, p.number("pageSize")?.toInt() ?: 3),
    )
}

// endregion

// region DiffReview

private fun Obj.status(): String = str("status") ?: "pending"

/** [files] with [status] on the hunks [matching] (file index, hunk id); [onlyPending] skips decided hunks. */
private fun setting(files: List<Obj>, status: String, onlyPending: Boolean = false, matching: (Int, String) -> Boolean): List<Obj> =
    files.mapIndexed { i, file ->
        file + ("hunks" to file.objs("hunks").mapIndexed { k, h ->
            if (!matching(i, h.str("id") ?: "h$k") || (onlyPending && h.status() != "pending")) h else h + ("status" to status)
        })
    }

private fun diffLine(raw: String, language: HzCodeLanguage): HzCodeLine {
    val diff = when { raw.startsWith("+") -> HzDiff.Add; raw.startsWith("-") -> HzDiff.Remove; else -> null }
    val text = if (raw.startsWith("+") || raw.startsWith("-") || raw.startsWith(" ")) raw.drop(1) else raw
    return (hzHighlight(text, language).firstOrNull() ?: HzCodeLine(listOf(HzCodeToken(text)))).copy(diff = diff)
}

/** A catalog `DiffFile`: its lines highlighted in the path's language; `added` / `removed` as given, else counted. */
private fun diffFile(file: Obj): HzDiffFile {
    val path = file.str("path") ?: ""
    val language = hzLanguageOf(path.substringAfterLast('.', ""))
    val hunks = file.objs("hunks").mapIndexed { k, h ->
        HzDiffHunk(
            h.str("id") ?: "h$k", h.str("header") ?: "", h.strings("lines").map { diffLine(it, language) },
            enumOf<HzDiffHunkStatus>(h.str("status")),
        )
    }
    val counted = HzDiffFile(path, hunks, hzFileKindFromName(path))
    return counted.copy(added = file.num("added")?.toInt() ?: counted.added, removed = file.num("removed")?.toInt() ?: counted.removed)
}

/**
 * HzDiffReview (summary tray, Unified / Split, file cards, per-hunk Accept / Reject, decided receipts); `view` is the
 * initial layout. A decision writes the hunk `status` into `files`, then fires `onHunkDecision` with `fileIndex`,
 * `hunkId` and `decision`. Accept all / Reject all, when set, write every pending hunk's status, then fire; without
 * them the kit decides each pending hunk (one `onHunkDecision` each).
 */
@Composable
private fun DiffReviewView(p: HzProps, m: Modifier) {
    val files = p.list("files").objs()
    val hz = remember(files) { files.map(::diffFile) }
    // Decisions of one gesture (the kit's own Accept all) build on each other until the data comes back.
    var current = files
    fun settleAll(status: String, action: String) {
        p.write("files", setting(files, status, onlyPending = true) { _, _ -> true })
        p.perform(action)
    }
    HzDiffReview(
        hz, m.fillMaxWidth(),
        defaultView = if (p.string("view") == "split") HzDiffView.Split else HzDiffView.Unified,
        onHunkDecision = { index, hunkId, d ->
            val decision = d.name.lowercase()
            current = setting(current, decision) { i, id -> i == index && id == hunkId }
            p.write("files", current)
            p.perform("onHunkDecision", mapOf("fileIndex" to index, "hunkId" to hunkId, "decision" to decision))
        },
        onAcceptAll = if (p.hasAction("onAcceptAll")) ({ settleAll("accepted", "onAcceptAll") }) else null,
        onRejectAll = if (p.hasAction("onRejectAll")) ({ settleAll("rejected", "onRejectAll") }) else null,
    )
}

// endregion

// region Blueprint, Question, ReviewFinding

private fun Obj.reply(): HzThreadReply? {
    val author = str("author") ?: return null
    return HzThreadReply(author, str("text") ?: "", str("meta"), flag("agent"), str("id"))
}

/** `flow`, `step` and `level` write back; `onNodeClick` carries `nodeId`. */
@Composable
private fun BlueprintView(p: HzProps, m: Modifier) {
    val nodes = p.list("nodes").objs().mapNotNull { n ->
        val id = n.str("id") ?: return@mapNotNull null
        HzBlueprintNode(id, n.str("label") ?: id, n.str("detail"), enumOf<HzBlueprintKind>(n.str("kind")) ?: HzBlueprintKind.Service, n.str("group"))
    }
    val groups = p.list("groups").objs().mapNotNull { g -> g.str("id")?.let { HzBlueprintGroup(it, g.str("label") ?: it, g.str("parent")) } }
    val edges = p.list("edges").objs().mapNotNull { e ->
        val from = e.str("from") ?: return@mapNotNull null
        val to = e.str("to") ?: return@mapNotNull null
        HzBlueprintEdge(from, to, e.str("label"), enumOf<HzBlueprintEdgeKind>(e.str("kind")) ?: HzBlueprintEdgeKind.Data)
    }
    val flows = p.list("flows").objs().mapNotNull { f ->
        val id = f.str("id") ?: return@mapNotNull null
        HzBlueprintFlow(id, f.str("label") ?: id, f.objs("steps").mapNotNull { s ->
            HzBlueprintStep(s.str("from") ?: return@mapNotNull null, s.str("to") ?: return@mapNotNull null, s.str("text") ?: "")
        })
    }
    HzBlueprint(
        p.string("title") ?: "", nodes, m, groups, edges, flows,
        flow = p.string("flow")?.takeIf { it.isNotEmpty() } ?: flows.firstOrNull()?.id ?: "",
        onFlowChange = { p.write("flow", it) },
        step = p.number("step")?.toInt() ?: 0, onStepChange = { p.write("step", it) },
        level = p.string("level") ?: "", onLevelChange = { p.write("level", it) },
        onNodeClick = { id -> if (p.hasAction("onNodeClick")) p.perform("onNodeClick", mapOf("nodeId" to id)) },
        height = p.number("height")?.dp,
    )
}

/** `value`, `otherText`, `moreText` and `status` write back (Send writes `answered`); `onReply` appends to `thread` and carries `text`. */
@Composable
private fun QuestionView(p: HzProps, m: Modifier) {
    val thread = p.list("thread").objs()
    HzQuestion(
        p.string("title") ?: "", p.list("options").objs().mapNotNull { it.option() }, m,
        description = p.string("description"), multiple = p.flag("multiple"), allowOther = p.flag("allowOther"), allowMore = p.flag("allowMore"),
        value = p.stringList("value") ?: emptyList(), onValueChange = { p.write("value", it) },
        otherText = p.string("otherText") ?: "", onOtherTextChange = { p.write("otherText", it) },
        moreText = p.string("moreText") ?: "", onMoreTextChange = { p.write("moreText", it) },
        morePlaceholder = p.string("morePlaceholder") ?: "What should the agent explain?",
        submitLabel = p.string("submitLabel"),
        status = enumOf<HzQuestionStatus>(p.string("status")) ?: HzQuestionStatus.Open,
        thread = thread.mapNotNull { it.reply() },
        onSubmit = { _, _ ->
            p.write("status", "answered")
            p.perform("onSubmit")
        },
        onReply = if (!p.hasAction("onReply")) null else { text ->
            p.write("thread", thread + mapOf("author" to "You", "text" to text))
            p.perform("onReply", mapOf("text" to text))
        },
        enabled = !p.flag("disabled"),
    )
}

/**
 * `findings` (statuses, replies) and `active` write back; `onApplyFix` (→ applying), `onDismiss` (→ dismissed),
 * `onReopen` (→ open) carry `findingId`, `onReply` also `text`.
 */
@Composable
private fun ReviewFindingView(p: HzProps, m: Modifier) {
    val list = p.list("findings").objs()
    val findings = list.mapNotNull { f ->
        val id = f.str("id") ?: return@mapNotNull null
        HzFinding(
            id, enumOf<HzFindingSeverity>(f.str("severity")) ?: HzFindingSeverity.Minor,
            f.str("title") ?: "", f.str("file") ?: "", f.num("line")?.toInt() ?: 1, f.num("endLine")?.toInt(),
            f.str("reviewer"), f.str("category"), f.str("code"), f.num("codeStart")?.toInt(), f.str("reasoning"),
            f.strings("fix"), f.num("fixStart")?.toInt(), enumOf<HzFindingStatus>(f.str("status")) ?: HzFindingStatus.Open,
            f.str("resolution"), f.objs("replies").mapNotNull { it.reply() },
        )
    }
    fun update(id: String, change: (Obj) -> Obj) = p.write("findings", list.map { if (it.str("id") == id) change(it) else it })
    fun status(id: String, s: String, event: String) {
        update(id) { it + ("status" to s) }
        p.perform(event, mapOf("findingId" to id))
    }
    HzReviewFinding(
        findings, m, active = p.string("active")?.takeIf { it.isNotEmpty() }, onActiveChange = { p.write("active", it) },
        onApplyFix = { status(it, "applying", "onApplyFix") },
        onDismiss = { status(it, "dismissed", "onDismiss") },
        onReopen = { status(it, "open", "onReopen") },
        onReply = { id, text ->
            update(id) { it + ("replies" to it.objs("replies") + mapOf("author" to "You", "text" to text)) }
            p.perform("onReply", mapOf("findingId" to id, "text" to text))
        },
        applyHint = p.string("applyHint"), enabled = !p.flag("disabled"),
    )
}

// endregion
