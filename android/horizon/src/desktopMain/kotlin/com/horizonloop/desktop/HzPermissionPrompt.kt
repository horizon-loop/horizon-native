package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.focusable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** Web `PermissionDecision`. */
enum class HzPermissionDecision(val text: String) { AllowOnce("Allowed once"), AllowAlways("Always allowed"), Deny("Denied") }

/** Web `PermissionAction.risk`, with its badge. */
enum class HzRisk(val tone: HzTone, val label: String) { Low(HzTone.Success, "Low risk"), Medium(HzTone.Warning, "Medium risk"), High(HzTone.Danger, "High risk") }

/** The action awaiting approval (web `PermissionAction`). */
data class HzPermissionAction(
    val tool: String,
    val summary: String,
    val command: String? = null,
    val files: List<String> = emptyList(),
    val risk: HzRisk = HzRisk.Low,
)

/** Test tags of the permission prompt. */
object HzPermissionTags {
    const val Root = "hz-permission"
    const val Command = "hz-permission-command"
}

/**
 * The approval tray for one risky action (web `ai/PermissionPrompt.tsx`): `hz-tray`, card radius, 18 padding, 12
 * gap, the AI ring while pending. A header (18 shield in `ai-2`, the `md` medium [title], the risk badge), the
 * [description] (`base` muted), the action (caps tool name, the summary, the command in a well behind a `$`, the files
 * as `xs` mono chips), then Deny (Esc), Allow once (⏎) and Always allow (⌘⏎; accent unless the risk is high), right
 * aligned 8 apart, each with its key hint.
 *
 * While pending it owns the keys for focus inside it: Escape opens the denial note (a second Escape, or Enter in the
 * note, denies with it), Enter allows once (except on a button), Cmd/Ctrl+Enter always allows. Deciding collapses it
 * to a receipt with the decision, the command and the note; [decided] controls the outcome.
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun HzPermissionPrompt(
    action: HzPermissionAction,
    modifier: Modifier = Modifier,
    assistantName: String = "Apollo",
    title: String = "$assistantName wants to run a command",
    description: String? = null,
    decided: HzPermissionDecision? = null,
    decidedNote: String? = null,
    defaultNoteOpen: Boolean = false,
    onDecision: (HzPermissionDecision, String?) -> Unit = { _, _ -> },
) {
    val c = HzTheme.colors
    var local by remember { mutableStateOf<Pair<HzPermissionDecision, String?>?>(null) }
    var noteOpen by remember { mutableStateOf(defaultNoteOpen) }
    var noteFocus by remember { mutableStateOf(false) }
    val note = rememberTextFieldState()
    val root = remember { FocusRequester() }
    var inside by remember { mutableStateOf(false) }
    var refocus by remember { mutableStateOf(false) }
    // Where focus is inside the tray: the denial note owns Enter and Cmd+Enter; a focused button keeps Enter.
    val noteFocusState = remember { mutableStateOf(false) }
    val buttonFocus = remember { mutableStateOf(false) }
    val decision = decided ?: local?.first
    val receiptNote = if (decided != null) decidedNote else local?.second
    val pending = decision == null
    val shape = RoundedCornerShape(HzTheme.radius.card)

    fun decide(d: HzPermissionDecision, n: String? = null) {
        refocus = inside
        local = d to n
        noteOpen = false
        onDecision(d, n)
    }
    fun submitDeny() = decide(HzPermissionDecision.Deny, note.text.toString().trim().ifEmpty { null })
    LaunchedEffect(decision) {
        if (decision != null && refocus) {
            refocus = false
            withFrameNanos { }
            runCatching { root.requestFocus() }
        }
    }

    Column(
        modifier
            .testTag(HzPermissionTags.Root)
            .semantics {
                contentDescription = title
                if (decision != null) stateDescription = decision.text
            }
            .hzDepth(HzTheme.shadows.tray, shape, HzTheme.gradients.tray)
            .then(if (pending) Modifier.hzAiRing(shape) else Modifier)
            .onFocusChanged { inside = it.hasFocus }
            .focusRequester(root)
            .focusGroup()
            .focusable()
            .onPreviewKeyEvent { e ->
                if (!pending || e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                val inNote = noteFocusState.value
                when {
                    e.key == Key.Escape -> { if (noteOpen) submitDeny() else { noteFocus = true; noteOpen = true }; true }
                    (e.key == Key.Enter || e.key == Key.NumPadEnter) && (e.isMetaPressed || e.isCtrlPressed) -> {
                        if (inNote) submitDeny() else decide(HzPermissionDecision.AllowAlways)
                        true
                    }
                    (e.key == Key.Enter || e.key == Key.NumPadEnter) && !e.isAltPressed && !e.isShiftPressed -> when {
                        inNote -> { submitDeny(); true }
                        buttonFocus.value -> false
                        else -> { decide(HzPermissionDecision.AllowOnce); true }
                    }
                    else -> false
                }
            }
            .padding(18.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        if (decision != null) {
            Row(Modifier.heightIn(min = 24.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                when (decision) {
                    HzPermissionDecision.AllowOnce -> HzIcon(HzIcons.Check, size = 16.dp, color = c.successFg)
                    HzPermissionDecision.AllowAlways -> HzIcon(HzIcons.ShieldCheck, size = 16.dp, color = c.successFg)
                    HzPermissionDecision.Deny -> HzIcon(HzIcons.Ban, size = 16.dp, color = c.fgMuted)
                }
                HzText(decision.text, step = HzType.base, color = c.fg, weight = HzType.medium, maxLines = 1)
                if (action.command != null) HzText(action.command, Modifier.weight(1f, fill = false), HzType.sm, c.fgMuted, mono = true, maxLines = 1)
                if (receiptNote != null) HzText(receiptNote, step = HzType.sm, color = c.fgMuted, maxLines = 1)
            }
            return@Column
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
            HzIcon(HzIcons.Shield, Modifier.padding(top = 2.dp), 18.dp, c.ai2)
            HzText(title, Modifier.weight(1f), HzType.md, c.fg, HzType.medium)
            HzBadge(action.risk.label, tone = action.risk.tone, size = HzBadgeSize.Sm)
        }
        // The description slot is always there (web: an empty div still takes its 12 gap).
        Box { if (description != null) HzText(description, step = HzType.base, color = c.fgMuted) }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                HzCaps(action.tool, Modifier.padding(end = 8.dp))
                HzText(action.summary, step = HzType.base, color = c.fg)
            }
            if (action.command != null) {
                Row(
                    Modifier.testTag(HzPermissionTags.Command).fillMaxWidth()
                        .hzWell(RoundedCornerShape(HzTheme.radius.field))
                        .horizontalScroll(rememberScrollState())
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    HzText("$", step = HzType.sm, color = c.fgSubtle, mono = true, maxLines = 1)
                    HzText(action.command, step = HzType.sm, color = c.fg, mono = true, maxLines = 1)
                }
            }
            if (action.files.isNotEmpty()) {
                FlowRow(
                    Modifier.semantics { contentDescription = "Files" },
                    horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    for (f in action.files) {
                        Box(
                            Modifier.height(22.dp).background(c.hover2, RoundedCornerShape(HzTheme.radius.chip)).padding(horizontal = 8.dp),
                            contentAlignment = Alignment.Center,
                        ) { HzText(f, step = HzType.xs, color = c.fgMuted, mono = true, maxLines = 1) }
                    }
                }
            }
        }
        if (noteOpen) {
            val focus = remember { FocusRequester() }
            LaunchedEffect(Unit) {
                if (noteFocus) {
                    withFrameNanos { }
                    runCatching { focus.requestFocus() }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f).focusRequester(focus).onFocusChanged { noteFocusState.value = it.hasFocus }) {
                    HzTextField(
                        note, Modifier.fillMaxWidth(), size = HzSize.Sm,
                        placeholder = "Tell $assistantName what to do instead",
                        contentDescription = "Tell $assistantName what to do instead",
                    )
                }
                HzButton("Send", { submitDeny() }, size = HzSize.Sm)
            }
        }
        FlowRow(
            Modifier.fillMaxWidth().onFocusChanged { buttonFocus.value = it.hasFocus },
            horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            HzButton("Deny", { noteFocus = true; noteOpen = true }, trailing = { HzKbd(listOf("Esc")) })
            HzButton("Allow once", { decide(HzPermissionDecision.AllowOnce) }, trailing = { HzKbd(listOf("⏎")) })
            HzButton(
                "Always allow", { decide(HzPermissionDecision.AllowAlways) },
                variant = if (action.risk == HzRisk.High) HzButtonVariant.Secondary else HzButtonVariant.Accent,
                trailing = { HzKbd(listOf("⌘⏎")) },
            )
        }
    }
}
