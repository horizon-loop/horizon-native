package com.horizonloop.mobile

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.horizonloop.core.HzQuestionAnswer
import com.horizonloop.core.HzQuestionOption
import com.horizonloop.core.HzQuestionStatus
import com.horizonloop.core.HzThreadReply
import com.horizonloop.core.hzQuestionAnswerText
import com.horizonloop.core.hzQuestionFirstOpen
import com.horizonloop.core.hzQuestionPick
import com.horizonloop.core.hzQuestionReady
import com.horizonloop.core.hzQuestionStatusLine
import com.horizonloop.core.hzQuestionTypeOther
import kotlinx.coroutines.flow.drop

/**
 * A question for the user (web `ai/Question.tsx`, "Compact rows", in its narrow layout): one answer (radio rows) or
 * several ([multiple], checkbox rows). Each option opens to its gains and costs and the recommended one is starred;
 * [allowOther] adds an Other row with a field (typing picks it), [allowMore] a "Tell me more" answer. Send answers it
 * ([onSubmit] with the value and the Other text), the [thread] carries the conversation ([onReply] shows the reply
 * field; a reply shows at once and stays until [thread] changes), and an answered question collapses to its answer,
 * with a chevron to reopen it read-only.
 *
 * [value], [otherText], [moreText], [status] and [open] are controlled when set (with their callbacks), otherwise kept here from
 * [defaultValue] and friends; while [status] is null, Send answers in place. Sending shows Send busy and locks the
 * inputs; [enabled] false fades the choices to 45%.
 */
@Composable
fun HzQuestion(
    title: String,
    options: List<HzQuestionOption>,
    modifier: Modifier = Modifier,
    description: String? = null,
    multiple: Boolean = false,
    allowOther: Boolean = false,
    allowMore: Boolean = false,
    value: List<String>? = null,
    defaultValue: List<String> = emptyList(),
    onValueChange: (List<String>) -> Unit = {},
    otherText: String? = null,
    onOtherTextChange: (String) -> Unit = {},
    moreText: String? = null,
    onMoreTextChange: (String) -> Unit = {},
    morePlaceholder: String = "What should the agent explain?",
    submitLabel: String? = null,
    status: HzQuestionStatus? = null,
    thread: List<HzThreadReply> = emptyList(),
    onSubmit: ((List<String>, String?) -> Unit)? = null,
    onReply: ((String) -> Unit)? = null,
    open: Boolean? = null,
    defaultOpen: Boolean? = null,
    onOpenChange: (Boolean) -> Unit = {},
    enabled: Boolean = true,
) {
    val c = HzTheme.colors
    var ownValue by remember { mutableStateOf(defaultValue) }
    val current = value ?: ownValue
    fun setValue(v: List<String>) { ownValue = v; onValueChange(v) }
    val other = rememberTextFieldState(otherText ?: "")
    LaunchedEffect(otherText) { if (otherText != null && otherText != other.text.toString()) other.setTextAndPlaceCursorAtEnd(otherText) }
    val more = rememberTextFieldState(moreText ?: "")
    LaunchedEffect(moreText) { if (moreText != null && moreText != more.text.toString()) more.setTextAndPlaceCursorAtEnd(moreText) }
    LaunchedEffect(more) { snapshotFlow { more.text.toString() }.drop(1).collect { onMoreTextChange(it) } }
    var sent by remember { mutableStateOf(false) }
    val st = status ?: if (sent) HzQuestionStatus.Answered else HzQuestionStatus.Open
    val answered = st == HzQuestionStatus.Answered
    val locked = !enabled || st != HzQuestionStatus.Open
    var ownOpen by remember { mutableStateOf(defaultOpen ?: !answered) }
    var wasAnswered by remember { mutableStateOf(answered) }
    if (answered != wasAnswered) {
        wasAnswered = answered
        if (answered && open == null) ownOpen = false
    }
    val isOpen = open ?: ownOpen
    var expanded by remember { mutableStateOf(hzQuestionFirstOpen(options, current, multiple)) }
    var echo by remember { mutableStateOf<Pair<List<HzThreadReply>, List<HzThreadReply>>?>(null) }
    val echoed = echo?.takeIf { it.first === thread }?.second.orEmpty()
    val shown = thread + echoed

    fun pick(id: String) {
        if (locked) return
        setValue(hzQuestionPick(current, id, multiple))
        val o = options.firstOrNull { it.id == id }
        if (!multiple && o != null && o.hasDetails) expanded = o.id
    }
    LaunchedEffect(other) {
        snapshotFlow { other.text.toString() }.drop(1).collect { t ->
            onOtherTextChange(t)
            val next = hzQuestionTypeOther(value ?: ownValue, t, multiple)
            if (next != (value ?: ownValue)) setValue(next)
        }
    }
    val otherValue = other.text.toString()
    val ready = hzQuestionReady(current, otherValue)
    fun submit() {
        if (locked || !ready) return
        if (status == null) sent = true
        onSubmit?.invoke(current, if (HzQuestionAnswer.Other in current) otherValue.trim() else null)
    }
    val answer = hzQuestionAnswerText(options, current, otherValue)

    BoxWithConstraints(modifier.fillMaxWidth()) {
        val width = maxWidth
        Column(
            Modifier
                .fillMaxWidth()
                .testTag(HzAgentTags.Question)
                .semantics { contentDescription = title; stateDescription = st.name }
                .agentCard()
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = if (answered) Alignment.CenterVertically else Alignment.Top,
            ) {
                if (answered) {
                    Box(Modifier.size(18.dp).background(c.ok, CircleShape), contentAlignment = Alignment.Center) {
                        HzIcon(HzIcons.Check, size = 12.dp, tint = c.accentFg)
                    }
                } else {
                    DashedRing(18.dp, c.grab, Modifier.padding(top = 1.dp))
                }
                Column(Modifier.weight(1f)) {
                    HzText(title, Modifier.semantics { heading() }, style = AgentType.mdSemibold, color = c.fg)
                    val replies = shown.size
                    when {
                        answered -> HzText(
                            "Answered" + if (replies > 0) " · $replies ${if (replies == 1) "reply" else "replies"}" else "",
                            style = AgentType.sm, color = c.muted,
                        )
                        description != null -> HzText(description, style = AgentType.sm, color = c.muted)
                    }
                }
                if (answered && answer.isNotEmpty()) {
                    Row(
                        Modifier.widthIn(max = width * 0.45f).height(18.dp).background(c.okTint, CircleShape).padding(horizontal = 7.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        HzIcon(HzIcons.Check, size = 11.dp, tint = c.okFg)
                        HzText(answer, style = AgentType.xsMedium, color = c.okFg, maxLines = 1)
                    }
                }
                AgentRoundButton(
                    if (isOpen) HzIcons.ChevronUp else HzIcons.ChevronDown,
                    if (isOpen) "Collapse question" else "Expand question",
                    { ownOpen = !isOpen; onOpenChange(!isOpen) },
                    Modifier.offset(x = 4.dp, y = if (answered) 0.dp else (-2).dp),
                )
            }
            if (isOpen) {
                Column(Modifier.alpha(if (enabled) 1f else 0.45f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    OptionList {
                        options.forEachIndexed { i, o ->
                            OptionRow(
                                o, o.id in current, multiple, o.hasDetails && expanded == o.id, !locked, i == 0,
                                onPick = { pick(o.id) }, onOpenChange = { expanded = if (it) o.id else null },
                            )
                        }
                        if (allowOther) OtherRow(HzQuestionAnswer.Other in current, multiple, !locked, options.isEmpty(), other, { pick(HzQuestionAnswer.Other) }, ::submit)
                    }
                    if (allowMore) MoreRow(HzQuestionAnswer.More in current, !locked, more, morePlaceholder, { pick(HzQuestionAnswer.More) }, ::submit)
                }
                if (!answered) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        HzText(hzQuestionStatusLine(st, current, multiple), Modifier.weight(1f), style = AgentType.xs, color = c.subtle, maxLines = 1)
                        // Sending: the status line says so and Send waits (the phone kit's buttons have no busy state).
                        val canSend = enabled && ready && st == HzQuestionStatus.Open
                        Box(Modifier.alpha(if (canSend) 1f else 0.45f)) {
                            HzButton(if (HzQuestionAnswer.More in current) "Ask" else submitLabel ?: "Send answer", ::submit, Modifier.testTag(HzAgentTags.Send), size = HzButtonSize.Small, enabled = canSend)
                        }
                    }
                }
                if (shown.isNotEmpty() || (onReply != null && !answered)) {
                    Column(Modifier.fillMaxWidth().hairlineTop(c.hair).padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        HzText("CONVERSATION", style = AgentType.caps, color = c.subtle, maxLines = 1)
                        if (shown.isNotEmpty()) ThreadMessages(shown)
                        if (onReply != null && !answered) {
                            ReplyField("Reply to the agent…", "Reply to the agent", { text ->
                                echo = thread to (echoed + HzThreadReply("You", text))
                                onReply(text)
                            }, enabled = enabled)
                        }
                    }
                }
            }
        }
    }
}

/** The Other row: its mark and label pick it; the field takes the answer (typing picks it, Enter sends). */
@Composable
private fun OtherRow(
    on: Boolean,
    multiple: Boolean,
    enabled: Boolean,
    first: Boolean,
    state: androidx.compose.foundation.text.input.TextFieldState,
    onPick: () -> Unit,
    onSubmit: () -> Unit,
) {
    val c = HzTheme.colors
    Row(
        Modifier
            .fillMaxWidth()
            .testTag(HzAgentTags.Option)
            .then(if (on) Modifier.background(c.accent.copy(alpha = 0.07f)) else Modifier)
            .then(if (first) Modifier else Modifier.hairlineTop(c.hair))
            .heightIn(min = 48.dp)
            .padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier
                .heightIn(min = 44.dp)
                .hzClickable(null, enabled = enabled, role = if (multiple) Role.Checkbox else Role.RadioButton, onClick = onPick)
                .semantics(mergeDescendants = true) { stateDescription = if (on) "Picked" else "Not picked" },
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PickMark(on, multiple)
            HzText("Other", style = AgentType.baseMedium, color = c.fg, maxLines = 1)
        }
        AgentField(state, "Your own answer", "Your own answer", Modifier.weight(1f).padding(vertical = 4.dp), enabled, onSend = onSubmit)
    }
}

/**
 * Tell me more: a pill with a radio mark, the chat icon and its label. Picked, it becomes a card with the field for what
 * the user wants explained under the row (Enter sends); the pick covers the row only.
 */
@Composable
private fun MoreRow(
    on: Boolean,
    enabled: Boolean,
    state: androidx.compose.foundation.text.input.TextFieldState,
    placeholder: String,
    onPick: () -> Unit,
    onSubmit: () -> Unit,
) {
    val c = HzTheme.colors
    val shape = if (on) androidx.compose.foundation.shape.RoundedCornerShape(12.dp) else CircleShape
    Column(Modifier.fillMaxWidth().testTag(HzAgentTags.Option).agentCard(shape)) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 44.dp)
                .hzClickable(shape, enabled = enabled, role = Role.RadioButton, onClick = onPick)
                .semantics(mergeDescendants = true) { stateDescription = if (on) "Picked" else "Not picked" }
                .padding(horizontal = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PickMark(on, multiple = false)
            HzIcon(HzIcons.Chat, size = 14.dp, tint = c.muted)
            HzText("Tell me more", style = AgentType.smSemibold, color = c.fg, maxLines = 1)
        }
        if (on) {
            AgentField(
                state, placeholder, "What should the agent explain?",
                Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, bottom = 12.dp).testTag(HzAgentTags.MoreField),
                enabled, onSend = onSubmit,
            )
        }
    }
}

/**
 * A choice for the user to make (web `ai/DecisionCard.tsx`): Question's single-answer case with Question's rows. The
 * [title] under a sparkle, the [options] (the recommended one starred and, without [value] or [defaultValue], picked
 * first; the picked row starts open and picking a row opens it), then Confirm ([onConfirm] with the picked id;
 * disabled with nothing picked; the card stays as it is). [value] is controlled when set.
 */
@Composable
fun HzDecisionCard(
    title: String,
    options: List<HzQuestionOption>,
    modifier: Modifier = Modifier,
    value: String? = null,
    defaultValue: String? = null,
    onValueChange: (String) -> Unit = {},
    onConfirm: (String) -> Unit = {},
) {
    val c = HzTheme.colors
    var own by remember { mutableStateOf(defaultValue ?: options.firstOrNull { it.recommended }?.id ?: options.firstOrNull()?.id ?: "") }
    val current = value ?: own
    var open by remember { mutableStateOf(current.ifEmpty { null }) }
    fun pick(id: String) { own = id; open = id; onValueChange(id) }
    Column(
        modifier.fillMaxWidth().testTag(HzAgentTags.Question).semantics { contentDescription = title }.agentCard().padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            HzIcon(HzIcons.Sparkles, size = 16.dp, tint = c.ai2)
            HzText(title, Modifier.semantics { heading() }, style = AgentType.mdSemibold, color = c.fg, maxLines = 1)
        }
        OptionList {
            options.forEachIndexed { i, o ->
                OptionRow(
                    o, o.id == current, multiple = false, open = open == o.id, enabled = true, first = i == 0,
                    onPick = { pick(o.id) }, onOpenChange = { open = if (it) o.id else null },
                )
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
            Box(Modifier.alpha(if (current.isNotEmpty()) 1f else 0.45f)) {
                HzButton("Confirm", { onConfirm(current) }, Modifier.testTag(HzAgentTags.Send), size = HzButtonSize.Small, enabled = current.isNotEmpty())
            }
        }
    }
}
