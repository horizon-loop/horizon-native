package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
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
import androidx.compose.foundation.layout.width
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
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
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

/** Test tags of Question and DecisionCard. */
object HzQuestionTags {
    const val Root = "hz-question"
    const val Options = "hz-question-options"
    const val Option = "hz-question-option"
    const val Send = "hz-question-send"
    const val MoreField = "hz-question-more-field"
}

/**
 * A question for the user (web `ai/Question.tsx`, "Compact rows"): one answer (radio rows) or several ([multiple],
 * checkbox rows). Each option opens to its gains and costs and the recommended one is starred; [allowOther] adds an
 * Other row with a field (typing picks it), [allowMore] a "Tell me more" answer. Send answers it ([onSubmit] with the
 * value and the Other text), the [thread] under it carries the conversation ([onReply] shows the reply field; a reply
 * shows at once and stays until [thread] changes), and an answered question collapses to its answer with a chevron to
 * reopen it read-only.
 *
 * [value], [otherText], [moreText], [status] and [open] are controlled when set (with their callbacks), otherwise kept here from
 * [defaultValue] and friends; while [status] is null, Send answers in place. Sending shows Send busy and locks the
 * inputs; [enabled] false fades the choices to 45%. Under 512 wide it takes the narrow layout (14 padding, 48 rows,
 * no descriptions beside the labels, a 36 Send). Arrow keys move between the answers of a single-answer question;
 * Cmd/Ctrl+Enter sends from anywhere in it.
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
    // Answering collapses the question to its answer (once, when it becomes answered; the reader may open it again).
    var wasAnswered by remember { mutableStateOf(answered) }
    if (answered != wasAnswered) {
        wasAnswered = answered
        if (answered && open == null) ownOpen = false
    }
    val isOpen = open ?: ownOpen
    fun setOpen(v: Boolean) { ownOpen = v; onOpenChange(v) }
    var expanded by remember { mutableStateOf(hzQuestionFirstOpen(options, current, multiple)) }
    // A reply shows at once; it stays until `thread` changes (the host took it in).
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
    val canReply = onReply != null && !answered
    val answer = hzQuestionAnswerText(options, current, otherValue)

    BoxWithConstraints(modifier.fillMaxWidth()) {
        val narrow = maxWidth < HzAgentNarrow
        Column(
            Modifier
                .fillMaxWidth()
                .testTag(HzQuestionTags.Root)
                .semantics { contentDescription = title; stateDescription = st.name }
                .hzAgentCard()
                .onPreviewKeyEvent { e ->
                    if (e.type == KeyEventType.KeyDown && (e.key == Key.Enter || e.key == Key.NumPadEnter) && (e.isMetaPressed || e.isCtrlPressed)) {
                        submit()
                        true
                    } else {
                        false
                    }
                }
                .padding(if (narrow) 14.dp else 16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = if (answered) Alignment.CenterVertically else Alignment.Top,
            ) {
                if (answered) {
                    Box(Modifier.size(18.dp).background(c.success, CircleShape), contentAlignment = Alignment.Center) {
                        HzIcon(HzIcons.Check, size = 12.dp, color = c.onFill)
                    }
                } else {
                    HzDashedRing(18.dp, c.lineStrong, Modifier.padding(top = 1.dp))
                }
                Column(Modifier.weight(1f)) {
                    HzText(title, Modifier.semantics { heading() }, HzType.md, c.fg, HzType.semibold)
                    val replies = shown.size
                    when {
                        answered -> HzText(
                            "Answered" + if (replies > 0) " · $replies ${if (replies == 1) "reply" else "replies"}" else "",
                            step = HzType.sm, color = c.fgMuted,
                        )
                        description != null -> HzText(description, step = HzType.sm, color = c.fgMuted)
                    }
                }
                if (answered && answer.isNotEmpty()) {
                    Row(
                        Modifier.widthIn(max = this@BoxWithConstraints.maxWidth * 0.45f).height(18.dp)
                            .background(c.successTint, CircleShape).padding(horizontal = 7.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        HzIcon(HzIcons.Check, size = 11.dp, color = c.successFg)
                        HzText(answer, step = HzType.xs, color = c.successFg, weight = HzType.medium, maxLines = 1)
                    }
                }
                HzRoundIconButton(
                    if (isOpen) HzIcons.ChevronUp else HzIcons.ChevronDown,
                    if (isOpen) "Collapse question" else "Expand question",
                    { setOpen(!isOpen) },
                    Modifier.offset(x = 4.dp, y = if (answered) 0.dp else (-2).dp),
                )
            }
            if (isOpen) {
                Column(Modifier.alpha(if (enabled) 1f else 0.45f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    val focuses = remember(options.size) { List(options.size) { FocusRequester() } }
                    HzOptionList {
                        options.forEachIndexed { i, o ->
                            HzOptionRow(
                                o, o.id in current, multiple, o.hasDetails && expanded == o.id, narrow, !locked, i == 0,
                                onPick = { pick(o.id) },
                                onOpenChange = { expanded = if (it) o.id else null },
                                focus = focuses[i],
                                onStep = if (multiple) null else { d ->
                                    val n = (i + d).mod(options.size)
                                    pick(options[n].id)
                                    focuses[n].requestFocus()
                                },
                            )
                        }
                        if (allowOther) OtherRow(HzQuestionAnswer.Other in current, multiple, narrow, !locked, options.isEmpty(), other, { pick(HzQuestionAnswer.Other) }, ::submit)
                    }
                    if (allowMore) MoreRow(HzQuestionAnswer.More in current, narrow, !locked, more, morePlaceholder, { pick(HzQuestionAnswer.More) }, ::submit)
                }
                if (!answered) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        HzText(hzQuestionStatusLine(st, current, multiple), Modifier.weight(1f), HzType.xs, c.fgSubtle, maxLines = 1)
                        HzButton(
                            if (HzQuestionAnswer.More in current) "Ask" else submitLabel ?: "Send answer", ::submit, Modifier.testTag(HzQuestionTags.Send),
                            variant = HzButtonVariant.Primary, size = if (narrow) HzSize.Lg else HzSize.Sm,
                            enabled = enabled && ready, loading = st == HzQuestionStatus.Sending,
                            padding = if (narrow) androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp) else null,
                        )
                    }
                }
                if (shown.isNotEmpty() || canReply) {
                    Column(
                        Modifier.fillMaxWidth().hzHairlineTop(c.line).padding(top = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        HzCaps("Conversation")
                        if (shown.isNotEmpty()) HzThreadMessages(shown)
                        if (canReply) {
                            HzReplyField("Reply to the agent…", "Reply to the agent", { text ->
                                echo = thread to (echoed + HzThreadReply("You", text))
                                onReply?.invoke(text)
                            }, enabled = enabled)
                        }
                    }
                }
            }
        }
    }
}

/** The Other row: its mark and label (the pick covers them), then the field well. */
@Composable
private fun OtherRow(
    on: Boolean,
    multiple: Boolean,
    narrow: Boolean,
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
            .testTag(HzQuestionTags.Option)
            .then(if (on) Modifier.background(c.accent.copy(alpha = 0.07f)) else Modifier)
            .then(if (first) Modifier else Modifier.hzHairlineTop(c.line))
            .heightIn(min = if (narrow) 48.dp else 40.dp)
            .padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier
                .clickable(remember { MutableInteractionSource() }, null, enabled, role = if (multiple) Role.Checkbox else Role.RadioButton, onClick = onPick)
                .semantics(mergeDescendants = true) { stateDescription = if (on) "Picked" else "Not picked" },
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzPickMark(on, multiple)
            HzText("Other", step = HzType.base, color = c.fg, weight = HzType.medium, maxLines = 1)
        }
        HzAgentField(
            state, "Your own answer", "Your own answer", Modifier.weight(1f).padding(vertical = 4.dp), enabled,
            onKey = { e ->
                if (e.type == KeyEventType.KeyDown && (e.key == Key.Enter || e.key == Key.NumPadEnter) && !e.isMetaPressed && !e.isCtrlPressed) {
                    onSubmit()
                    true
                } else {
                    false
                }
            },
        )
    }
}

/**
 * Tell me more: a raised pill with a radio mark, the chat icon, its label and (wide) its hint. Picked, it becomes a card
 * with the field for what the user wants explained under the row (Enter sends); the pick covers the row only.
 */
@Composable
private fun MoreRow(
    on: Boolean,
    narrow: Boolean,
    enabled: Boolean,
    state: androidx.compose.foundation.text.input.TextFieldState,
    placeholder: String,
    onPick: () -> Unit,
    onSubmit: () -> Unit,
) {
    val c = HzTheme.colors
    Column(
        Modifier
            .fillMaxWidth()
            .testTag(HzQuestionTags.Option)
            .hzAgentCard(c.line, if (on) androidx.compose.foundation.shape.RoundedCornerShape(HzTheme.radius.card) else CircleShape),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .clickable(remember { MutableInteractionSource() }, null, enabled, role = Role.RadioButton, onClick = onPick)
                .semantics(mergeDescendants = true) { stateDescription = if (on) "Picked" else "Not picked" }
                .heightIn(min = 38.dp)
                .padding(horizontal = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzPickMark(on, multiple = false)
            HzIcon(HzIcons.Chat, size = 14.dp, color = c.fgMuted)
            HzText("Tell me more", step = HzType.sm, color = c.fg, weight = HzType.semibold, maxLines = 1)
            if (!narrow) {
                HzText("None of these yet: the agent answers before you pick.", Modifier.weight(1f, fill = false), HzType.sm, c.fgMuted, maxLines = 1)
            }
        }
        if (on) {
            HzAgentField(
                state, placeholder, "What should the agent explain?",
                Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, bottom = 10.dp).testTag(HzQuestionTags.MoreField), enabled,
                onKey = { e ->
                    if (e.type == KeyEventType.KeyDown && (e.key == Key.Enter || e.key == Key.NumPadEnter) && !e.isMetaPressed && !e.isCtrlPressed) {
                        onSubmit()
                        true
                    } else {
                        false
                    }
                },
            )
        }
    }
}

/**
 * A choice for the user to make (web `ai/DecisionCard.tsx`): Question's single-answer case with Question's rows. The
 * [title] under a sparkle, the [options] (the recommended one starred and, without [value] or [defaultValue], picked
 * first; the picked row starts open and picking a row opens it), and a right-aligned Confirm ([onConfirm] with the
 * picked id; disabled with nothing picked; it does not collapse the card). [value] is controlled when set.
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
    BoxWithConstraints(modifier.fillMaxWidth()) {
        val narrow = maxWidth < HzAgentNarrow
        Column(
            Modifier.fillMaxWidth().testTag(HzQuestionTags.Root).semantics { contentDescription = title }
                .hzDepth(HzTheme.shadows.elevation1, androidx.compose.foundation.shape.RoundedCornerShape(HzTheme.radius.card), c.surface)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                HzIcon(HzIcons.Sparkles, size = 16.dp, color = c.ai2)
                HzText(title, Modifier.semantics { heading() }, HzType.md, c.fg, HzType.semibold, maxLines = 1)
            }
            val focuses = remember(options.size) { List(options.size) { FocusRequester() } }
            HzOptionList {
                options.forEachIndexed { i, o ->
                    HzOptionRow(
                        o, o.id == current, multiple = false, open = open == o.id, narrow = narrow, enabled = true, first = i == 0,
                        onPick = { pick(o.id) },
                        onOpenChange = { open = if (it) o.id else null },
                        focus = focuses[i],
                        onStep = { d ->
                            val n = (i + d).mod(options.size)
                            pick(options[n].id)
                            focuses[n].requestFocus()
                        },
                    )
                }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                HzButton(
                    "Confirm", { onConfirm(current) }, Modifier.testTag(HzQuestionTags.Send),
                    variant = HzButtonVariant.Primary, size = if (narrow) HzSize.Lg else HzSize.Sm, enabled = current.isNotEmpty(),
                    padding = if (narrow) androidx.compose.foundation.layout.PaddingValues(horizontal = 16.dp) else null,
                )
            }
        }
    }
}
