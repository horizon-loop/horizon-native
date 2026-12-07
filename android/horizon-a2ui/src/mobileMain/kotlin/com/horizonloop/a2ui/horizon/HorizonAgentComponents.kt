package com.horizonloop.a2ui.horizon

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.horizonloop.a2ui.HzProps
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
import com.horizonloop.mobile.HzBlueprint
import com.horizonloop.mobile.HzDecisionCard
import com.horizonloop.mobile.HzQuestion
import com.horizonloop.mobile.HzReviewFinding

// The agent components on the phone, drawn by the Horizon Mobile library (HzBlueprint, HzQuestion, HzReviewFinding,
// HzDecisionCard): the props become the library's data, two-way props write back, events fire with their item data.

private fun enumOf(text: String?): String? = text?.takeIf { it.isNotEmpty() }?.replaceFirstChar { it.uppercase() }

private fun Json.reply(): HzThreadReply? {
    val author = str("author") ?: return null
    return HzThreadReply(author, str("text") ?: "", str("meta"), flag("agent"), str("id"))
}

private fun Json.option(label: String = "label"): HzQuestionOption? {
    val id = str("id") ?: return null
    return HzQuestionOption(
        id, str(label) ?: id, str("description"), strings("pros"), strings("cons"), flag("recommended"),
        enumOf(str("effort"))?.let { e -> HzEffort.entries.firstOrNull { it.name == e } }, str("detail"),
    )
}

/** `Blueprint`: the narrow (phone) diagram; `flow`, `step` and `level` write back, `onNodeClick` carries `nodeId`. */
@Composable
internal fun Blueprint(p: HzProps, modifier: Modifier) {
    val nodes = p.list("nodes").jsons().mapNotNull { n ->
        val id = n.str("id") ?: return@mapNotNull null
        HzBlueprintNode(
            id, n.str("label") ?: id, n.str("detail"),
            enumOf(n.str("kind"))?.let { k -> HzBlueprintKind.entries.firstOrNull { it.name == k } } ?: HzBlueprintKind.Service,
            n.str("group"),
        )
    }
    val groups = p.list("groups").jsons().mapNotNull { g -> g.str("id")?.let { HzBlueprintGroup(it, g.str("label") ?: it, g.str("parent")) } }
    val edges = p.list("edges").jsons().mapNotNull { e ->
        val from = e.str("from") ?: return@mapNotNull null
        val to = e.str("to") ?: return@mapNotNull null
        HzBlueprintEdge(from, to, e.str("label"), enumOf(e.str("kind"))?.let { k -> HzBlueprintEdgeKind.entries.firstOrNull { it.name == k } } ?: HzBlueprintEdgeKind.Data)
    }
    val flows = p.list("flows").jsons().mapNotNull { f ->
        val id = f.str("id") ?: return@mapNotNull null
        HzBlueprintFlow(id, f.str("label") ?: id, f.jsons("steps").mapNotNull { s ->
            HzBlueprintStep(s.str("from") ?: return@mapNotNull null, s.str("to") ?: return@mapNotNull null, s.str("text") ?: "")
        })
    }
    val flow = p.string("flow")?.takeIf { it.isNotEmpty() }
    val step = p.number("step")?.toInt()
    val level = p.string("level")
    val setFlow = p.writer("flow")
    val setStep = p.writer("step")
    val setLevel = p.writer("level")
    HzBlueprint(
        p.string("title") ?: "", nodes, modifier, groups, edges, flows,
        flow = flow, onFlowChange = setFlow, step = step ?: 0, onStepChange = setStep,
        level = level ?: "", onLevelChange = setLevel,
        onNodeClick = { id -> p.perform("onNodeClick", mapOf("nodeId" to id)) },
        height = p.number("height")?.let { androidx.compose.ui.unit.Dp(it.toFloat()) } ?: androidx.compose.ui.unit.Dp(380f),
    )
}

/** `Question`: `value`, `otherText`, `moreText` and `status` write back (Send writes `answered`), `onReply` carries `text`. */
@Composable
internal fun Question(p: HzProps, modifier: Modifier) {
    val value = p.stringList("value")
    val other = p.string("otherText")
    val status = p.string("status")?.takeIf { it.isNotEmpty() }
    val thread = p.list("thread").jsons()
    val setValue = p.writer("value")
    val setOther = p.writer("otherText")
    val setMore = p.writer("moreText")
    val setStatus = p.writer("status")
    val setThread = p.writer("thread")
    HzQuestion(
        p.string("title") ?: "", p.list("options").jsons().mapNotNull { it.option() }, modifier,
        description = p.string("description"), multiple = p.bool("multiple") == true,
        allowOther = p.bool("allowOther") == true, allowMore = p.bool("allowMore") == true,
        value = value ?: emptyList(), onValueChange = setValue,
        otherText = other ?: "", onOtherTextChange = setOther,
        moreText = p.string("moreText") ?: "", onMoreTextChange = setMore,
        morePlaceholder = p.string("morePlaceholder") ?: "What should the agent explain?",
        submitLabel = p.string("submitLabel"),
        status = enumOf(status)?.let { s -> HzQuestionStatus.entries.firstOrNull { it.name == s } } ?: HzQuestionStatus.Open,
        thread = thread.orEmpty().mapNotNull { it.reply() },
        onSubmit = { _, _ ->
            setStatus("answered")
            p.perform("onSubmit")
        },
        onReply = if (p.action("onReply") == null) null else { text ->
            setThread(thread.orEmpty() + mapOf("author" to "You", "text" to text))
            p.perform("onReply", mapOf("text" to text))
        },
        enabled = p.bool("disabled") != true,
    )
}

/**
 * `ReviewFinding`: `findings` (statuses and replies) and `active` write back; `onApplyFix` (→ applying),
 * `onDismiss` (→ dismissed), `onReopen` (→ open) carry `findingId`, `onReply` also `text`.
 */
@Composable
internal fun ReviewFinding(p: HzProps, modifier: Modifier) {
    val raw = p.list("findings").jsons()
    val active = p.string("active")?.takeIf { it.isNotEmpty() }
    val write = p.writer("findings")
    val setActive = p.writer("active")
    val list = raw.orEmpty()
    val findings = list.mapNotNull { f ->
        val id = f.str("id") ?: return@mapNotNull null
        HzFinding(
            id,
            enumOf(f.str("severity"))?.let { s -> HzFindingSeverity.entries.firstOrNull { it.name == s } } ?: HzFindingSeverity.Minor,
            f.str("title") ?: "", f.str("file") ?: "", f.num("line")?.toInt() ?: 1, f.num("endLine")?.toInt(),
            f.str("reviewer"), f.str("category"), f.str("code"), f.num("codeStart")?.toInt(), f.str("reasoning"),
            f.strings("fix"), f.num("fixStart")?.toInt(),
            enumOf(f.str("status"))?.let { s -> HzFindingStatus.entries.firstOrNull { it.name == s } } ?: HzFindingStatus.Open,
            f.str("resolution"), f.jsons("replies").mapNotNull { it.reply() },
        )
    }
    fun update(id: String, change: (Json) -> Json) = write(list.map { if (it.str("id") == id) change(it) else it })
    fun status(id: String, s: String, event: String) {
        update(id) { it + ("status" to s) }
        p.perform(event, mapOf("findingId" to id))
    }
    HzReviewFinding(
        findings, modifier, active = active ?: findings.firstOrNull { !it.status.settled }?.id ?: findings.firstOrNull()?.id,
        onActiveChange = setActive,
        onApplyFix = { status(it, "applying", "onApplyFix") },
        onDismiss = { status(it, "dismissed", "onDismiss") },
        onReopen = { status(it, "open", "onReopen") },
        onReply = { id, text ->
            update(id) { it + ("replies" to it.jsons("replies") + mapOf("author" to "You", "text" to text)) }
            p.perform("onReply", mapOf("findingId" to id, "text" to text))
        },
        enabled = p.bool("disabled") != true,
    )
}

/** `DecisionCard`: Question's single-answer rows ([HzDecisionCard]); the choice writes `value`, Confirm fires `onConfirm`. */
@Composable
internal fun DecisionCard(p: HzProps, modifier: Modifier) {
    val options = p.list("options").jsons().mapNotNull { it.option(label = "title") }
    val bound = p.string("value")?.takeIf { it.isNotEmpty() }
    val choose = p.writer("value")
    HzDecisionCard(
        p.string("title") ?: "", options, modifier,
        value = bound ?: options.firstOrNull { it.recommended }?.id ?: options.firstOrNull()?.id,
        onValueChange = choose,
        onConfirm = { p.perform("onConfirm") },
    )
}
