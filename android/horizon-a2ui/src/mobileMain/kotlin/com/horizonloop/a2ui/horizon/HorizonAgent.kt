package com.horizonloop.a2ui.horizon

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.HzProps
import com.horizonloop.a2ui.NamedIcon
import com.horizonloop.mobile.HzButton
import com.horizonloop.mobile.HzButtonSize
import com.horizonloop.mobile.HzButtonVariant
import com.horizonloop.mobile.HzDiffHunk
import com.horizonloop.mobile.HzDiffKind
import com.horizonloop.mobile.HzDiffLine
import com.horizonloop.mobile.HzField
import com.horizonloop.mobile.HzIcon
import com.horizonloop.mobile.HzIconButton
import com.horizonloop.mobile.HzIcons
import com.horizonloop.mobile.HzRow
import com.horizonloop.mobile.HzSectionLabel
import com.horizonloop.mobile.HzSwitch
import com.horizonloop.mobile.HzTag
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzTone
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.hzClickable
import com.horizonloop.mobile.hzToggleable
import com.horizonloop.mobile.tokens.HzTokens
import com.horizonloop.a2ui.core.jsonOf
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.json.Json as JsonFormat
import kotlinx.serialization.json.JsonElement

// HorizonUI agent components on the phone: ToolRun, PlanChecklist, PermissionPrompt, DiffReview, DecisionCard,
// AgentStatus, TokenUsage, WorkflowGraph, InsightCarousel. They follow the Horizon Mobile session, review and
// approve screens.

// region ToolRun

private val toolLabels = mapOf("pending" to "Queued", "running" to "Running", "success" to "Done", "error" to "Failed", "denied" to "Denied")

private fun toolIcon(tool: String): String {
    val t = tool.lowercase()
    return when {
        listOf("bash", "shell", "run", "exec").any { it in t } -> "Terminal"
        listOf("search", "grep", "find").any { it in t } -> "Search"
        listOf("write", "edit", "patch").any { it in t } -> "PenLine"
        "read" in t || "file" in t -> "FileText"
        "test" in t -> "ListChecks"
        listOf("fetch", "http", "web").any { it in t } -> "Globe"
        else -> "Tool"
    }
}

/** JSON text for an argument value (strings as they are). */
private fun pretty(value: Any?): String? = when (value) {
    null -> null
    is String -> value
    is Map<*, *>, is List<*> -> prettyJson.encodeToString(JsonElement.serializer(), jsonOf(value))
    else -> scalarString(value) ?: value.toString()
}

@OptIn(ExperimentalSerializationApi::class)
private val prettyJson = JsonFormat {
    prettyPrint = true
    prettyPrintIndent = "  "
}

/** `tool · first argument value` (mono subtitle). */
private fun toolSummary(call: Json): String {
    val tool = call.str("tool") ?: ""
    val first = call["args"].asJson()?.values?.firstOrNull() ?: return tool
    val value = scalarString(first) ?: pretty(first) ?: ""
    return if (value.isEmpty()) tool else "$tool · $value"
}

/**
 * `ToolRun`: the session screen's tool row: a lead tile for the tool, the title over the mono call, the status tag
 * and duration, and a chevron that opens the arguments and the result.
 */
@Composable
internal fun ToolRun(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val call = p.map("call") ?: emptyMap()
    val status = call.str("status") ?: "pending"
    val tool = call.str("tool") ?: ""
    val tone = when (status) {
        "success" -> MobileTone.Ok
        "error" -> MobileTone.Risk
        "running" -> MobileTone.Accent
        else -> MobileTone.Neutral
    }
    val hasDetail = call["args"] != null || call.str("result") != null || call.str("error") != null
    var open by remember { mutableStateOf(false) }
    MobileRowGroup(modifier, separatorInset = 0.dp, edges = false) {
        HzRow(
            title = call.str("title") ?: tool,
            subtitle = toolSummary(call),
            subtitleStyle = mono(13, 20),
            lead = { MobileLead(toolIcon(tool), tone = if (status == "error") MobileTone.Risk else MobileTone.Neutral) },
            trailing = {
                Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    MobilePill(
                        toolLabels[status] ?: status,
                        tone = tone,
                        dot = if (status == "running") null else tone.fg(),
                        spinner = status == "running",
                    )
                    call.num("durationMs")?.let { HzText(duration(it), style = mono(12, 16, 500), color = c.muted, maxLines = 1) }
                }
            },
            chevron = hasDetail,
            chevronIcon = if (open) HzIcons.ChevronDown else HzIcons.ChevronRight,
            onClick = if (hasDetail) ({ open = !open }) else null,
        )
        if (open) ToolDetail(call)
    }
}

@Composable
private fun ToolDetail(call: Json) {
    Column(
        Modifier.fillMaxWidth().padding(start = HzTheme.space.lg, end = HzTheme.space.lg, bottom = HzTheme.space.lg),
        verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
    ) {
        pretty(call["args"])?.let {
            HzSectionLabel("Arguments", top = 0.dp)
            MobileCodeWell(it)
        }
        call.str("error")?.let { HzText(it, style = HzType.footnote, color = HzTheme.colors.riskFg) }
        call.str("result")?.let { result ->
            HzSectionLabel("Result", top = HzTheme.space.xs)
            if (call.str("resultKind") == "diff") {
                Column(Modifier.fillMaxWidth().mobileCodeWell().padding(vertical = HzTheme.space.sm)) {
                    result.split('\n').forEach { UnifiedLine(it) }
                }
            } else {
                MobileCodeWell(result, mono = call.str("resultKind") != "text")
            }
        }
    }
}

// endregion

// region PlanChecklist

private class PlanLine(val item: Json, val depth: Int, val path: List<Int>) {
    val id: String = item.str("id") ?: path.joinToString(".")
}

private fun flattenPlan(items: List<Json>, depth: Int, path: List<Int>): List<PlanLine> =
    items.flatMapIndexed { index, item ->
        listOf(PlanLine(item, depth, path + index)) + flattenPlan(item.jsons("children"), depth + 1, path + index)
    }

/** The items with the step at [path] set to [status] (children rebuilt along the way). */
private fun settingStatus(items: List<Json>, path: List<Int>, status: String): List<Json> {
    val index = path.firstOrNull() ?: return items
    if (index !in items.indices) return items
    return items.mapIndexed { i, item ->
        when {
            i != index -> item
            path.size == 1 -> item + ("status" to status)
            else -> item + ("children" to settingStatus(item.jsons("children"), path.drop(1), status))
        }
    }
}

/**
 * `PlanChecklist`: the plan as status rows (done check, active arc, pending ring, failed cross, skipped ban) with
 * the step's detail; sub-steps indent. With `onToggle` the mark ticks the step (`itemId`). `capsules`: status tags.
 */
@Composable
internal fun PlanChecklist(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val items = p.list("items").jsons()
    val setItems = p.writer("items")
    val lines = flattenPlan(items, 0, emptyList())
    val done = lines.count { it.item.str("status") == "done" }
    val toggles = p.action("onToggle") != null
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
        Row {
            HzText(
                p.string("title") ?: "",
                Modifier.weight(1f).alignByBaseline().semantics { heading() },
                style = HzType.headline,
                color = c.fg,
            )
            HzText("$done/${lines.size}", Modifier.alignByBaseline(), style = mono(13, 20, 500), color = c.muted)
        }
        if (p.string("variant") == "capsules") {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
                verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            ) {
                for (line in lines) {
                    val tone = MobileTone.status(line.item.str("status"))
                    MobilePill(line.item.str("label") ?: "", tone = tone, dot = tone.fg())
                }
            }
        } else {
            MobileRowGroup(separatorInset = 48.dp) {
                for (line in lines) {
                    val status = line.item.str("status") ?: "pending"
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(min = HzTheme.size.row)
                            .padding(start = 12.dp + 24.dp * line.depth, end = 16.dp, top = 4.dp, bottom = 4.dp),
                        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            Modifier
                                .size(24.dp, HzTheme.size.minTarget)
                                .hzClickable(null, enabled = toggles, role = Role.Checkbox) {
                                    setItems(settingStatus(items, line.path, if (status == "done") "pending" else "done"))
                                    p.perform("onToggle", mapOf("itemId" to line.id))
                                },
                            contentAlignment = Alignment.Center,
                        ) { MobileStatusMark(status, 20.dp) }
                        Column(Modifier.weight(1f)) {
                            HzText(
                                line.item.str("label") ?: "",
                                style = HzType.bodyStrong.copy(
                                    textDecoration = if (status == "skipped") TextDecoration.LineThrough else null,
                                ),
                                color = if (status == "done" || status == "skipped") c.muted else c.fg,
                                maxLines = 2,
                            )
                            line.item.str("detail")?.let {
                                HzText(it, style = HzType.footnote, color = if (status == "failed") c.riskFg else c.muted, maxLines = 2)
                            }
                        }
                    }
                }
            }
        }
    }
}

// endregion

// region PermissionPrompt

private val risks = mapOf(
    "low" to (MobileTone.Ok to "Low risk"),
    "medium" to (MobileTone.Warn to "Medium risk"),
    "high" to (MobileTone.Risk to "High risk"),
)

/**
 * `PermissionPrompt`: the approve sheet as a card: the risk tile, title and description, the tool and summary,
 * the command in a dark well, the files, an "Always allow" switch row, then Allow (primary, full width) over Deny.
 * Deny opens a note field first. The decision writes `decided` / `decidedNote` and fires `onDecision`; a decided
 * prompt collapses to its receipt.
 */
@Composable
internal fun PermissionPrompt(p: HzProps, modifier: Modifier) {
    val action = p.map("action") ?: emptyMap()
    val decided = p.string("decided")?.takeIf { it.isNotEmpty() }
    val assistant = p.string("assistantName") ?: "Apollo"
    val haptics = LocalHapticFeedback.current
    MobileCardIfNeeded(modifier) {
        if (decided != null) {
            Receipt(decided, p.string("decidedNote")?.takeIf { it.isNotEmpty() }, action)
        } else {
            PendingPrompt(p, action, assistant) { decision, note ->
                haptics.performHapticFeedback(HapticFeedbackType.Confirm)
                // Literal props keep the decision as view state, so the prompt collapses to its receipt either way.
                p.write("decidedNote", note?.takeIf { it.isNotEmpty() } ?: "")
                p.write("decided", decision)
                p.perform("onDecision")
            }
        }
    }
}

@Composable
private fun Receipt(decision: String, note: String?, action: Json) {
    val c = HzTheme.colors
    val (icon, text, tone) = when (decision) {
        "allow-always" -> Triple("ShieldCheck", "Always allowed", MobileTone.Ok)
        "deny" -> Triple("Ban", "Denied", MobileTone.Neutral)
        else -> Triple("Check", "Allowed once", MobileTone.Ok)
    }
    Row(
        Modifier.fillMaxWidth().heightIn(min = HzTheme.size.minTarget),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        MobileLead(icon, tone = tone)
        Column(Modifier.weight(1f)) {
            HzText(text, style = HzType.bodyStrong, color = c.fg)
            (action.str("command") ?: action.str("summary"))?.let { HzText(it, style = mono(13, 20), color = c.muted, maxLines = 1) }
            note?.let { HzText(it, style = HzType.footnote, color = c.muted) }
        }
    }
}

@Composable
private fun PendingPrompt(p: HzProps, action: Json, assistant: String, decide: (String, String?) -> Unit) {
    val c = HzTheme.colors
    val (riskTone, riskLabel) = risks[action.str("risk") ?: "low"] ?: (MobileTone.Ok to "Low risk")
    val tool = action.str("tool") ?: "command"
    var always by remember { mutableStateOf(false) }
    var noteOpen by remember { mutableStateOf(false) }
    val note = remember { TextFieldState() }
    Column(verticalArrangement = Arrangement.spacedBy(HzTheme.space.lg)) {
        Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
            MobileLead("Shield", tone = if (riskTone == MobileTone.Ok) MobileTone.Ai else riskTone, large = true)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(HzTheme.space.xs)) {
                HzText(p.string("title") ?: "$assistant wants to run a command", style = HzType.title, color = c.fg)
                HzText(
                    p.string("description") ?: "$assistant asks before actions it cannot undo.",
                    style = HzType.subhead,
                    color = c.muted,
                )
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
            Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm), verticalAlignment = Alignment.CenterVertically) {
                HzText(tool.uppercase(), style = HzType.sectionLabel, color = c.muted, maxLines = 1)
                MobilePill(riskLabel, tone = riskTone, dot = riskTone.fg())
            }
            action.str("summary")?.let { HzText(it, style = HzType.body, color = c.fg) }
        }
        action.str("command")?.let { command ->
            HzText(
                buildAnnotatedString {
                    withStyle(SpanStyle(color = c.muted)) { append("$ ") }
                    withStyle(SpanStyle(color = c.fg)) { append(command) }
                },
                Modifier.fillMaxWidth().mobileCodeWell().padding(HzTheme.space.lg),
                style = HzType.codeLarge,
            )
        }
        val files = action.strings("files")
        if (files.isNotEmpty()) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                for (file in files) {
                    Row(
                        Modifier.height(HzTheme.size.tag).background(c.hover, CircleShape).padding(horizontal = 10.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        NamedIcon("File", size = 14.dp, tint = c.muted)
                        MiddleEllipsisText(file, style = mono(12, 16, 500), color = c.muted)
                    }
                }
            }
        }
        if (noteOpen) {
            HzField(note, "Tell $assistant what to do instead", Modifier.fillMaxWidth())
        } else {
            val hair = c.hair
            Row(
                Modifier
                    .fillMaxWidth()
                    .heightIn(min = HzTheme.size.row)
                    .drawBehind {
                        val h = 1.dp.toPx()
                        drawRect(hair, Offset.Zero, Size(size.width, h))
                        drawRect(hair, Offset(0f, size.height - h), Size(size.width, h))
                    }
                    .hzToggleable(always, null) { always = it },
                horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                HzText("Always allow $tool here", Modifier.weight(1f), style = HzType.bodyStrong, color = c.fg)
                HzSwitch(always, null)
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(HzTheme.space.xs)) {
            if (noteOpen) {
                HzButton(
                    "Deny",
                    onClick = { decide("deny", note.text.toString().trim()) },
                    modifier = Modifier.fillMaxWidth(),
                    variant = HzButtonVariant.Danger,
                )
                HzButton("Cancel", onClick = { noteOpen = false }, modifier = Modifier.fillMaxWidth(), variant = HzButtonVariant.Ghost)
            } else {
                HzButton(
                    if (always) "Always allow" else "Allow once",
                    onClick = { decide(if (always) "allow-always" else "allow-once", null) },
                    modifier = Modifier.fillMaxWidth(),
                )
                HzButton("Deny", onClick = { noteOpen = true }, modifier = Modifier.fillMaxWidth(), variant = HzButtonVariant.Ghost)
            }
        }
    }
}

// endregion

// region DiffReview

private class NumberedLine(val text: String, val kind: HzDiffKind, val number: Int?)

/**
 * Unified-diff lines with their line numbers from the `@@ -a,b +c,d @@` header: the new number for context and
 * added lines, the old one for removed lines.
 */
private fun numbered(lines: List<String>, header: String): List<NumberedLine> {
    val numbers = header.split(' ').filter { it.startsWith("-") || it.startsWith("+") }
        .mapNotNull { it.drop(1).split(',').firstOrNull()?.toIntOrNull() }
    var old = numbers.getOrNull(0)
    var new = numbers.getOrNull(1)
    return lines.map { line ->
        when {
            line.startsWith("+") -> NumberedLine(line.drop(1), HzDiffKind.Add, new).also { new = new?.plus(1) }
            line.startsWith("-") -> NumberedLine(line.drop(1), HzDiffKind.Remove, old).also { old = old?.plus(1) }
            else -> NumberedLine(line.removePrefix(" "), HzDiffKind.Context, new).also {
                old = old?.plus(1)
                new = new?.plus(1)
            }
        }
    }
}

/**
 * `DiffReview`: the review screen's file cards: header row (file tile, path, directory, +added −removed, fold
 * chevron), each hunk as `HzDiffHunk` + numbered `HzDiffLine`s and an Accept / Reject bar (or its decision tag with
 * Undo). Accept all / Reject all close the review. Decisions write the hunk `status` into `files` and fire
 * `onHunkDecision` with `fileIndex`, `hunkId` and `decision`. Unified view only: split columns do not fit a phone.
 */
@Composable
internal fun DiffReview(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val files = p.list("files").jsons()
    val write = p.writer("files")
    val hunks = files.flatMap { it.jsons("hunks") }
    val pending = hunks.count { (it.str("status") ?: "pending") == "pending" }
    val added = files.sumOf { it.num("added")?.toInt() ?: 0 }
    val removed = files.sumOf { it.num("removed")?.toInt() ?: 0 }
    var folded by remember { mutableStateOf(emptySet<Int>()) }

    fun decide(hunkId: String, fileIndex: Int, decision: String) {
        write(files.mapIndexed { i, file ->
            if (i != fileIndex) file else file + ("hunks" to file.jsons("hunks").map { h -> if (h.str("id") == hunkId) h + ("status" to decision) else h })
        })
        if (decision != "pending") {
            p.perform("onHunkDecision", mapOf("fileIndex" to fileIndex, "hunkId" to hunkId, "decision" to decision))
        }
    }

    fun decideAll(decision: String) {
        write(files.map { file ->
            file + ("hunks" to file.jsons("hunks").map { h -> if ((h.str("status") ?: "pending") == "pending") h + ("status" to decision) else h })
        })
        p.perform(if (decision == "accepted") "onAcceptAll" else "onRejectAll")
    }

    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
        val summary = mono(15, 22, 500)
        Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
            HzText("${files.size} ${if (files.size == 1) "file" else "files"}", Modifier.alignByBaseline(), style = summary, color = c.fg)
            HzText("+$added", Modifier.alignByBaseline(), style = summary, color = c.okFg)
            HzText("\u2212$removed", Modifier.alignByBaseline(), style = summary, color = c.riskFg)
            Spacer(Modifier.weight(1f))
            HzText(
                if (pending == 0) "All reviewed" else "$pending of ${hunks.size} to review",
                Modifier.alignByBaseline(),
                style = HzType.footnote,
                color = c.muted,
            )
        }
        files.forEachIndexed { index, file ->
            val path = file.str("path") ?: ""
            val parts = path.split('/').filter { it.isNotEmpty() }
            val isFolded = index in folded
            MobileRowGroup(separatorInset = 0.dp) {
                Column {
                    HzRow(
                        title = parts.lastOrNull() ?: path,
                        subtitle = if (parts.size > 1) parts.dropLast(1).joinToString("/") else null,
                        titleStyle = mono(15, 22, 500),
                        lead = { MobileLead("FileCode") },
                        trailing = {
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                HzText("+${file.num("added")?.toInt() ?: 0}", style = mono(14, 20, 500), color = c.okFg)
                                HzText("\u2212${file.num("removed")?.toInt() ?: 0}", style = mono(14, 20, 500), color = c.riskFg)
                            }
                        },
                        chevron = true,
                        chevronIcon = if (isFolded) HzIcons.ChevronRight else HzIcons.ChevronDown,
                        onClick = { folded = if (isFolded) folded - index else folded + index },
                    )
                    if (!isFolded) {
                        for (hunk in file.jsons("hunks")) HunkView(hunk) { id, decision -> decide(id, index, decision) }
                    }
                }
            }
        }
        val acceptAll = p.action("onAcceptAll") != null
        val rejectAll = p.action("onRejectAll") != null
        if (pending > 0 && (acceptAll || rejectAll)) {
            Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
                if (rejectAll) {
                    HzButton("Reject all", onClick = { decideAll("rejected") }, modifier = Modifier.weight(1f), variant = HzButtonVariant.Ghost)
                }
                if (acceptAll) {
                    HzButton(
                        "Accept all",
                        onClick = { decideAll("accepted") },
                        modifier = Modifier.weight(1f),
                        variant = HzButtonVariant.Secondary,
                        leadingIcon = HzIcons.Check,
                    )
                }
            }
        }
    }
}

@Composable
private fun HunkView(hunk: Json, decide: (String, String) -> Unit) {
    val c = HzTheme.colors
    val header = hunk.str("header") ?: ""
    val status = hunk.str("status") ?: "pending"
    val id = hunk.str("id") ?: ""
    val hair = c.hair
    Column(Modifier.fillMaxWidth()) {
        HzDiffHunk(header)
        Column(Modifier.padding(vertical = HzTheme.space.sm).alpha(if (status == "rejected") 0.45f else 1f)) {
            numbered(hunk.strings("lines"), header).forEach { HzDiffLine(it.text, it.kind, number = it.number?.toString()) }
        }
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = HzTheme.size.row)
                .drawBehind { drawRect(hair, Offset.Zero, Size(size.width, 1.dp.toPx())) }
                .padding(horizontal = HzTheme.space.md),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (status == "pending") {
                Spacer(Modifier.weight(1f))
                HzButton(
                    "Reject",
                    onClick = { decide(id, "rejected") },
                    variant = HzButtonVariant.Ghost,
                    size = HzButtonSize.Small,
                    leadingIcon = HzIcons.X,
                )
                HzButton(
                    "Accept",
                    onClick = { decide(id, "accepted") },
                    variant = HzButtonVariant.Secondary,
                    size = HzButtonSize.Small,
                    leadingIcon = HzIcons.Check,
                )
            } else {
                HzTag(
                    if (status == "accepted") "Accepted" else "Rejected",
                    tone = if (status == "accepted") HzTone.Ok else HzTone.Risk,
                    dot = true,
                )
                Spacer(Modifier.weight(1f))
                HzButton("Undo", onClick = { decide(id, "pending") }, variant = HzButtonVariant.Ghost, size = HzButtonSize.Small)
            }
        }
    }
}

// endregion

// region AgentStatus

private val agentLabels = mapOf(
    "idle" to "Idle", "thinking" to "Thinking", "acting" to "Working", "waiting" to "Waiting for you", "error" to "Error",
    "done" to "Done",
)

/**
 * `AgentStatus`: the session header: the AI tile, the name and state tag, the detail and the model with the
 * elapsed time. `compact`: one 24 line.
 */
@Composable
internal fun AgentStatus(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val state = p.string("state") ?: "idle"
    val tone = when (state) {
        "thinking", "acting" -> MobileTone.Ai
        "waiting" -> MobileTone.Warn
        "error" -> MobileTone.Risk
        "done" -> MobileTone.Ok
        else -> MobileTone.Neutral
    }
    val name = p.string("name") ?: "Agent"
    val live = state == "thinking" || state == "acting"
    val label = agentLabels[state] ?: state
    val detail = p.string("detail")
    if (p.bool("compact") == true) {
        Row(
            modifier.heightIn(min = 24.dp),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(24.dp), contentAlignment = Alignment.Center) {
                MobileLead("Sparkles", Modifier.wrapContentSize(unbounded = true).scale(0.75f), tone = MobileTone.Ai)
            }
            HzText(name, style = HzType.subheadStrong, color = c.fg, maxLines = 1)
            HzText(label, style = HzType.footnote, color = tone.fg(), maxLines = 1)
            detail?.let { HzText(it, Modifier.weight(1f, fill = false), style = HzType.footnote, color = c.muted, maxLines = 1) }
        }
    } else {
        Row(modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
            MobileLead("Sparkles", tone = MobileTone.Ai)
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm), verticalAlignment = Alignment.CenterVertically) {
                    HzText(name, style = HzType.headline, color = c.fg, maxLines = 1)
                    MobilePill(label, tone = tone, dot = if (live) null else tone.fg(), spinner = live)
                }
                detail?.let { HzText(it, style = HzType.subhead, color = c.muted) }
                val meta = listOfNotNull(p.string("model"), p.number("elapsedMs")?.let { duration(it) })
                if (meta.isNotEmpty()) {
                    HzText(meta.joinToString(" · "), Modifier.padding(top = 2.dp), style = mono(12, 16, 500), color = c.muted)
                }
            }
        }
    }
}

// endregion

// region TokenUsage

/** `TokenUsage`: the period and cost, the budget bar (warning from 80%), the token totals and the trend. */
@Composable
internal fun TokenUsage(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val code = p.string("currency") ?: "USD"
    val cost = p.number("cost")
    val budget = p.number("budget") ?: 0.0
    val history = p.list("history").doubles()
    MobileCardIfNeeded(modifier) {
        Column(verticalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
            Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    HzText(p.string("period") ?: "Usage", style = HzType.footnote, color = c.muted)
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        HzText(cost?.let { currency(it, code) } ?: "—", Modifier.alignByBaseline(), style = HzType.title, color = c.fg)
                        if (budget > 0) {
                            HzText("of ${currency(budget, code)}", Modifier.alignByBaseline(), style = HzType.footnote, color = c.muted)
                        }
                    }
                }
                if (history.size > 1) MobileSparkline(history, c.ai2, Modifier.width(96.dp), area = true, height = 32.dp)
            }
            if (budget > 0 && cost != null) {
                val fraction = cost / budget
                MobileProgressTrack(fraction, if (fraction >= 0.8) c.warn else c.accent)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
                for ((label, key) in listOf("Input" to "input", "Output" to "output", "Cached" to "cached")) {
                    p.number(key)?.let { value ->
                        Column(Modifier.weight(1f)) {
                            HzText(label, style = HzType.caption, color = c.muted)
                            HzText(compact(value), style = HzType.codeLarge, color = c.fg, maxLines = 1)
                        }
                    }
                }
            }
        }
    }
}

// endregion

// region WorkflowGraph

private val workflowLabels = mapOf("idle" to "Not started", "running" to "Running", "done" to "Done", "error" to "Failed")

/** Breadth-first from the nodes nothing points to; unreachable nodes keep their order at the end. */
private fun flowOrder(nodes: List<Json>, edges: List<Json>): List<Json> {
    val ids = nodes.map { it.str("id") ?: "" }
    val targets = edges.mapNotNull { it.str("to") }.toSet()
    val queue = ArrayDeque(ids.filter { it !in targets }.ifEmpty { ids.take(1) })
    val seen = mutableListOf<String>()
    while (queue.isNotEmpty()) {
        val id = queue.removeFirst()
        if (id in seen) continue
        seen += id
        queue += edges.filter { it.str("from") == id }.mapNotNull { it.str("to") }
    }
    seen += ids.filter { it !in seen }
    return seen.mapNotNull { id -> nodes.firstOrNull { it.str("id") == id } }
}

private fun kindIcon(kind: String?): String = when (kind) {
    "trigger" -> "Zap"
    "agent" -> "Bot"
    "tool" -> "Tool"
    "condition" -> "GitBranch"
    "output" -> "Flag"
    else -> "Circle"
}

/**
 * `WorkflowGraph` on the phone: the nodes in flow order as rows (kind tile, label, detail, status tag), joined by
 * connectors carrying the edge labels; branches list their targets. A tap fires `onNodeClick` with `nodeId`.
 */
@Composable
internal fun WorkflowGraph(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val nodes = p.list("nodes").jsons()
    val edges = p.list("edges").jsons()
    val ordered = flowOrder(nodes, edges)
    val clickable = p.action("onNodeClick") != null
    Column(modifier.fillMaxWidth()) {
        ordered.forEachIndexed { index, item ->
            val id = item.str("id") ?: ""
            val status = item.str("status") ?: "idle"
            val tone = MobileTone.status(status)
            MobileRowGroup(separatorInset = 0.dp, edges = false) {
                HzRow(
                    title = item.str("label") ?: id,
                    subtitle = item.str("detail"),
                    lead = { MobileLead(kindIcon(item.str("kind")), tone = if (item.str("kind") == "agent") MobileTone.Ai else MobileTone.Neutral) },
                    trailing = {
                        MobilePill(
                            workflowLabels[status] ?: status,
                            tone = tone,
                            dot = if (status == "running") null else tone.fg(),
                            spinner = status == "running",
                        )
                    },
                    onClick = if (clickable) ({ p.perform("onNodeClick", mapOf("nodeId" to id)) }) else null,
                )
            }
            if (index < ordered.lastIndex) {
                val next = ordered[index + 1].str("id")
                val outgoing = edges.filter { it.str("from") == id }
                val toNext = outgoing.firstOrNull { it.str("to") == next }
                val others = outgoing.filter { it.str("to") != next }.map { edge ->
                    val target = nodes.firstOrNull { it.str("id") == edge.str("to") }
                    listOfNotNull(edge.str("label"), target?.str("label") ?: edge.str("to")).joinToString(" → ")
                }
                Row(
                    Modifier.fillMaxWidth().height(IntrinsicSize.Min).heightIn(min = 24.dp),
                    horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(
                        Modifier.padding(start = HzTheme.space.lg).width(HzTheme.size.rowLead).fillMaxHeight(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        Box(Modifier.width(1.5.dp).weight(1f).then(if (toNext != null) Modifier.background(c.hair) else Modifier))
                        if (toNext != null) HzIcon(HzIcons.ChevronDown, size = 12.dp, tint = c.muted)
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        toNext?.str("label")?.let { HzText(it, style = HzType.caption, color = c.muted) }
                        others.forEach { HzText("also $it", style = HzType.caption, color = c.muted) }
                    }
                }
            }
        }
    }
}

// endregion

// region InsightCarousel

/**
 * `InsightCarousel`: `pageSize` metric cards a page at a time (stacked on the phone), then the 44 previous and next
 * keys around one dot per page and "Page N of M".
 */
@Composable
internal fun InsightCarousel(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val insights = p.list("insights").jsons()
    val size = (p.number("pageSize")?.toInt() ?: 1).coerceAtLeast(1)
    val pages = maxOf((insights.size + size - 1) / size, 1)
    var page by remember { mutableIntStateOf(0) }
    val current = page.coerceAtMost(pages - 1)
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
        insights.drop(current * size).take(size).forEach { InsightCard(it) }
        if (pages > 1) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                HzIconButton(
                    HzIcons.ChevronLeft,
                    "Previous",
                    onClick = { page = maxOf(current - 1, 0) },
                    modifier = Modifier.alpha(if (current == 0) 0.4f else 1f),
                    enabled = current > 0,
                )
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        repeat(pages) { index ->
                            Box(Modifier.size(HzTheme.size.dot).background(if (index == current) c.fg else c.hair, CircleShape))
                        }
                    }
                    HzText("Page ${current + 1} of $pages", style = HzType.caption, color = c.muted)
                }
                HzIconButton(
                    HzIcons.ChevronRight,
                    "Next",
                    onClick = { page = minOf(current + 1, pages - 1) },
                    modifier = Modifier.alpha(if (current == pages - 1) 0.4f else 1f),
                    enabled = current < pages - 1,
                )
            }
        }
    }
}

@Composable
private fun InsightCard(insight: Json) {
    val c = HzTheme.colors
    val tone = MobileTone.of(insight.str("tone"), MobileTone.Accent)
    val series = insight.items("series").doubles()
    MobileCardIfNeeded {
        Column(verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
            HzText(insight.str("title") ?: "", style = HzType.subheadStrong, color = c.fg)
            insight.str("value")?.let { value ->
                Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
                    HzText(value, Modifier.alignByBaseline(), style = HzType.largeTitle, color = c.fg, maxLines = 1)
                    insight.num("delta")?.let { change ->
                        HzText(
                            delta(change),
                            Modifier.alignByBaseline(),
                            style = HzType.footnote,
                            color = MobileTone.of(insight.str("tone"), if (change < 0) MobileTone.Risk else MobileTone.Ok).fg(),
                        )
                    }
                }
            }
            insight.str("body")?.let { MobileCaption(it) }
            if (series.size > 1) {
                MobileSparkline(series, tone.solid(), Modifier.padding(top = HzTheme.space.xs), area = true, height = 40.dp)
            }
        }
    }
}

// endregion
