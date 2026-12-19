package com.horizonloop.desktop

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzShadowLayer
import kotlinx.coroutines.launch

// ---------------------------------------------------------------------------------------------------------------
// Attachments
// ---------------------------------------------------------------------------------------------------------------

/**
 * A file attached to a message or the composer (web `Attachment`): [tokens] or [size] show after the name. [file] is the
 * file on disk when the user picked or dropped one in [HzPromptComposer], so the app can read what was attached; null for
 * mentions and attachments the app builds itself.
 */
data class HzAttachment(
    val id: String,
    val name: String,
    val kind: HzFileKind? = null,
    val size: String? = null,
    val tokens: Long? = null,
    val file: java.io.File? = null,
)

/** Test tags of chat parts. */
object HzChatTags {
    const val Chip = "hz-attachment"
    const val Remove = "hz-attachment-remove"
    const val Thread = "hz-chat-thread"
    const val Message = "hz-chat-message"
    const val Bubble = "hz-chat-bubble"
    const val Trace = "hz-thought-trace"
}

/**
 * One attachment (web `AttachmentChip`): a 24 high keycap (key radius, `sm`), its file icon, the name (truncated at
 * 224), the token count or size in `fg-subtle`, 6 apart, 8 padding; with [onRemove] a 16 round remove button (12px
 * close, `fg-subtle`, `fg` on hover) ends it and the right padding drops to 4.
 */
@Composable
fun HzAttachmentChip(attachment: HzAttachment, modifier: Modifier = Modifier, onRemove: (() -> Unit)? = null, enabled: Boolean = true) {
    val c = HzTheme.colors
    val shape = RoundedCornerShape(HzTheme.radius.key)
    Row(
        modifier
            .testTag(HzChatTags.Chip)
            .widthIn(max = 224.dp)
            .height(24.dp)
            .hzDepth(HzTheme.shadows.key, shape, HzTheme.gradients.key)
            .padding(start = 8.dp, end = if (onRemove != null) 4.dp else 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzFileIcon(attachment.kind ?: hzFileKindFromName(attachment.name), Modifier.testTag(HzTags.Item))
        HzText(attachment.name, Modifier.weight(1f, fill = false).testTag(HzTags.Item), HzType.sm, c.fg, maxLines = 1)
        val extra = attachment.tokens?.let { hzFormatTokens(it) } ?: attachment.size
        if (extra != null) HzText(extra, Modifier.testTag(HzTags.Item), HzType.sm, c.fgSubtle, tabular = true, maxLines = 1)
        if (onRemove != null) {
            val source = remember { MutableInteractionSource() }
            val look = hzLook(source, enabled = enabled)
            Box(
                Modifier
                    .testTag(HzChatTags.Remove)
                    .size(16.dp)
                    .hzFocusRing(look.focused, CircleShape, c.focusRing)
                    .clickable(source, indication = null, enabled = enabled, role = Role.Button, onClick = onRemove)
                    .semantics { contentDescription = "Remove ${attachment.name}" },
                contentAlignment = Alignment.Center,
            ) {
                HzIcon(HzIcons.Close, size = 12.dp, color = if (look.hovered) c.fg else c.fgSubtle)
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Thought trace
// ---------------------------------------------------------------------------------------------------------------

/** Web `ThoughtStep.status`. */
enum class HzStepStatus(val text: String) { Pending("Pending"), Active("In progress"), Done("Completed") }

/** One step of a [HzThoughtTrace]. */
data class HzThoughtStep(val id: String, val label: String, val status: HzStepStatus, val detail: String? = null)

/** One source a searching trace read. */
data class HzThoughtSource(val title: String, val url: String? = null)

/** Web `ThoughtTrace.variant`. */
enum class HzThoughtVariant { Steps, Reasoning, Search, Coding }

/** A message's thinking (web `ThoughtTraceProps` as carried by `ChatMessageData.thinking`). */
data class HzThought(
    val variant: HzThoughtVariant = HzThoughtVariant.Steps,
    val steps: List<HzThoughtStep> = emptyList(),
    val reasoning: String = "",
    val sources: List<HzThoughtSource> = emptyList(),
    val code: String = "",
    val elapsedMs: Long? = null,
    val defaultCollapsed: Boolean = false,
)

private fun formatElapsed(ms: Long): String {
    val s = maxOf(1L, (ms + 500) / 1000)
    return if (s < 60) "${s}s" else "${s / 60}m ${s % 60}s"
}

/**
 * The agent's visible working (web `ai/ThoughtTrace.tsx`): a 28 high toggle (16 sparkle in `ai-2`, turning while
 * busy; the label, muted "Thought for 8s" once settled or a shimmering "Thinking…"; a 16 chevron, up while open), then
 * the body 8 below: steps on a 1px `line-strong` rail (6 in, 16 to the text, 10 apart; a spinner, a success check or
 * a subtle dot), streamed reasoning (italic muted, 4 lines when collapsed), source chips, or a mini code box. Steps
 * settle when all are done; the other variants when [HzThought.elapsedMs] is set.
 */
@Composable
fun HzThoughtTrace(
    thought: HzThought,
    modifier: Modifier = Modifier,
    collapsed: Boolean? = null,
    onCollapsedChange: (Boolean) -> Unit = {},
) {
    val c = HzTheme.colors
    var own by remember { mutableStateOf(thought.defaultCollapsed) }
    val isCollapsed = collapsed ?: own
    val setCollapsed = { v: Boolean -> if (collapsed == null) own = v; onCollapsedChange(v) }
    val settled = if (thought.variant == HzThoughtVariant.Steps) thought.steps.all { it.status == HzStepStatus.Done } else thought.elapsedMs != null
    val label = when {
        !settled -> "Thinking…"
        thought.elapsedMs != null -> "Thought for ${formatElapsed(thought.elapsedMs)}"
        else -> "Thought"
    }
    val bodyShown = !isCollapsed || thought.variant == HzThoughtVariant.Reasoning
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    Column(modifier.testTag(HzChatTags.Trace), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            Modifier
                .height(28.dp)
                .hzFocusRing(look.focused, RoundedCornerShape(HzTheme.radius.control), c.focusRing)
                .clickable(source, indication = null, role = Role.Button) { setCollapsed(!isCollapsed) }
                .semantics { stateDescription = if (isCollapsed) "collapsed" else "expanded" }
                .padding(end = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val spin = if (settled || HzTheme.reducedMotion) {
                0f
            } else {
                val t = rememberInfiniteTransition("trace")
                t.animateFloat(0f, 360f, infiniteRepeatable(tween(3000, easing = LinearEasing), RepeatMode.Restart), "spin").value
            }
            HzIcon(HzIcons.Sparkle, Modifier.rotate(spin), 16.dp, c.ai2)
            if (settled) HzText(label, step = HzType.base, color = c.fgMuted, weight = HzType.medium, maxLines = 1) else HzAiShimmerText(label, weight = HzType.medium)
            val turn by animateFloatAsState(if (isCollapsed) 0f else 180f, tween(if (HzTheme.reducedMotion) 0 else HzDesktopTokens.Motion.d1Ms), label = "chev")
            HzIcon(HzIcons.ChevronDown, Modifier.rotate(turn), 16.dp, c.fgSubtle)
        }
        if (bodyShown) {
            when (thought.variant) {
                HzThoughtVariant.Steps -> Column(
                    Modifier.padding(start = 6.dp)
                        .drawBehind { drawRect(c.lineStrong, Offset.Zero, Size(1.dp.toPx(), size.height)) }
                        .padding(start = 17.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    for (s in thought.steps) {
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.Top) {
                            Box(Modifier.padding(top = 1.dp).size(16.dp), contentAlignment = Alignment.Center) {
                                when (s.status) {
                                    HzStepStatus.Active -> HzSpinner(size = 14.dp, tone = HzSpinnerTone.Ai)
                                    HzStepStatus.Done -> HzIcon(HzIcons.Check, size = 16.dp, color = c.success)
                                    HzStepStatus.Pending -> Box(Modifier.size(6.dp).background(c.fgSubtle, CircleShape))
                                }
                            }
                            Column(Modifier.semantics { stateDescription = s.status.text }) {
                                when (s.status) {
                                    HzStepStatus.Active -> HzAiShimmerText(s.label)
                                    HzStepStatus.Done -> HzText(s.label, step = HzType.base, color = c.fg)
                                    HzStepStatus.Pending -> HzText(s.label, step = HzType.base, color = c.fgMuted)
                                }
                                if (s.detail != null) HzText(s.detail, step = HzType.sm, color = c.fgMuted)
                            }
                        }
                    }
                }
                HzThoughtVariant.Reasoning -> Box(Modifier.padding(start = 6.dp)) {
                    val style = hzTextStyle(HzType.md, color = c.fgMuted).copy(fontStyle = FontStyle.Italic)
                    BasicText(
                        thought.reasoning,
                        Modifier.hzWebBaseline(style),
                        style = style,
                        maxLines = if (isCollapsed) 4 else Int.MAX_VALUE,
                        overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                    )
                }
                HzThoughtVariant.Search -> Column(Modifier.padding(start = 6.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val n = thought.sources.size
                    HzText("$n ${if (n == 1) "source" else "sources"}", step = HzType.sm, color = c.fgMuted)
                    HzChipFlow { for (s in thought.sources) HzSourceChip(s.title, s.url, leadingIcon = HzIcons.Globe) }
                }
                HzThoughtVariant.Coding -> Box(Modifier.padding(start = 6.dp)) {
                    HzCodeBlockBare(thought.code)
                }
            }
        }
    }
}

/** A wrapping row of chips 6 apart (web `flex flex-wrap gap-1.5`). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun HzChipFlow(content: @Composable () -> Unit) {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { content() }
}

/**
 * A source chip (web `SourceChip`): a 24 high `hover-2` pill, `sm`, 10 / 8 padding, a 14 icon or a numbered 16 disc;
 * with a safe [url] it opens it in the browser.
 */
@Composable
internal fun HzSourceChip(title: String, url: String?, leadingIcon: HzIcon? = null, number: String? = null) {
    val c = HzTheme.colors
    val link = url?.takeIf { hzIsSafeUrl(it) }
    Row(
        Modifier
            .widthIn(max = 224.dp)
            .height(24.dp)
            .background(c.hover2, CircleShape)
            .then(if (link != null) Modifier.hzCursor(HzCursor.Pointer).clickable { runCatching { java.awt.Desktop.getDesktop().browse(java.net.URI(link)) } } else Modifier)
            .padding(horizontal = if (number != null) 8.dp else 10.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (number != null) {
            Box(Modifier.size(16.dp).background(c.inset, CircleShape), contentAlignment = Alignment.Center) {
                HzText(number, step = HzType.xs, color = c.fgMuted, weight = HzType.medium, tabular = true, maxLines = 1)
            }
        } else if (leadingIcon != null) {
            HzIcon(leadingIcon, size = 14.dp, color = c.fgSubtle)
        }
        HzText(title, step = HzType.sm, color = c.fg, maxLines = 1)
    }
}

/** The coding trace's box: card radius on `inset`, 12 / 8 padding, `sm` mono on 20 lines, Kotlin-coloured. */
@Composable
private fun HzCodeBlockBare(code: String) {
    val c = HzTheme.colors
    val lines = remember(code) { hzHighlight(code, HzCodeLanguage.Kotlin) }
    Column(Modifier.fillMaxWidth().background(c.inset, RoundedCornerShape(HzTheme.radius.card)).padding(horizontal = 12.dp, vertical = 8.dp)) {
        val style = hzCodeLineStyle(c.fg)
        for (l in lines) {
            BasicText(
                androidx.compose.ui.text.buildAnnotatedString {
                    for (t in l.tokens) {
                        pushStyle(androidx.compose.ui.text.SpanStyle(brush = hzTextBrush(t.kind?.color(c) ?: c.fg)))
                        append(t.text)
                        pop()
                    }
                },
                Modifier.hzWebBaseline(style),
                style = style,
                softWrap = false,
            )
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Streamed answer
// ---------------------------------------------------------------------------------------------------------------

/** A numbered citation of an answer. */
data class HzAnswerSource(val id: String, val title: String, val url: String? = null)

/**
 * An assistant answer (web `ai/StreamedAnswer.tsx`): [HzMarkdown] of [content]; while [streaming] the last block's
 * tail fades and the AI caret follows the text; once done, numbered [sources] chips and [followUps] buttons, 12 apart.
 */
@Composable
fun HzStreamedAnswer(
    content: String,
    modifier: Modifier = Modifier,
    streaming: Boolean = false,
    sources: List<HzAnswerSource> = emptyList(),
    followUps: List<String> = emptyList(),
    onFollowUp: (String) -> Unit = {},
    onCopyCode: (String) -> Unit = {},
) {
    Column(modifier.semantics { if (streaming) stateDescription = "busy" }, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        HzMarkdown(content, streaming = streaming, onCopyCode = onCopyCode, caret = streaming)
        if (!streaming && sources.isNotEmpty()) {
            HzChipFlow { for (s in sources) HzSourceChip(s.title, s.url, number = s.id) }
        }
        if (!streaming && followUps.isNotEmpty()) {
            HzChipFlow { for (q in followUps) HzButton(q, { onFollowUp(q) }, size = HzSize.Sm) }
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Chat message and thread
// ---------------------------------------------------------------------------------------------------------------

/** Web `ChatMessageData.role`. */
enum class HzChatRole { User, Assistant, System, Tool }

/** One chat turn (web `ChatMessageData`): Markdown [content] for the assistant, plain text otherwise. */
data class HzChatMessageData(
    val id: String,
    val role: HzChatRole,
    val content: String? = null,
    val streaming: Boolean = false,
    val thinking: HzThought? = null,
    val toolCalls: List<HzToolRunData> = emptyList(),
    val attachments: List<HzAttachment> = emptyList(),
    val createdAt: String? = null,
    val model: String? = null,
    val error: String? = null,
)

/**
 * Web `InlineAlert`: a tone tint with a 1px tone ring at 25% (`ring-1`: outside the box), card radius, 12 padding, a
 * 16 icon 10 before the text.
 */
@Composable
fun HzInlineAlert(tone: HzTone, title: String?, modifier: Modifier = Modifier, icon: HzIcon? = null, content: @Composable ColumnScope.() -> Unit = {}) {
    val c = HzTheme.colors
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val ring = if (tone == HzTone.Neutral) c.line else tone.hue(c).copy(alpha = 0.25f)
    Row(
        modifier
            .fillMaxWidth()
            .hzDepth(listOf(HzShadowLayer(0.dp, 0.dp, 0.dp, 1.dp, ring, inset = false)), shape, tone.softTint(c))
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        val fg = tone.onTint(c)
        HzIcon(
            icon ?: when (tone) {
                HzTone.Success -> HzIcons.Success
                HzTone.Warning -> HzIcons.Warning
                HzTone.Danger -> HzIcons.Error
                HzTone.Ai -> HzIcons.Sparkles
                else -> HzIcons.Info
            },
            Modifier.padding(top = 2.dp), 16.dp, if (tone == HzTone.Ai) c.ai2 else fg,
        )
        Column(Modifier.weight(1f)) {
            androidx.compose.runtime.CompositionLocalProvider(LocalHzContentColor provides fg) {
                if (title != null) HzText(title, step = HzType.base, color = fg, weight = HzType.semibold)
                Column(Modifier.padding(top = if (title != null) 2.dp else 0.dp)) { content() }
            }
        }
    }
}

/**
 * One chat turn (web `ai/ChatMessage.tsx`). User: attachment chips, then the bubble (`hover-2`, card radius with a chip
 * corner bottom right, 14 / 10 padding, `md`, at most 85% wide) and the time, right-aligned 6 apart. Assistant: the
 * 24 bot avatar, 12 before a column 8 apart: name (medium), model (mono `xs` muted) and time in a 24 high row, the
 * [HzThoughtTrace], the [HzToolRunGroup], the [HzStreamedAnswer], an error alert with Retry, and the actions (Copy,
 * Retry, Good / Bad response) that show on hover or focus. System: a centred `hover-2` pill. Tool: the tool calls and
 * their output, 36 in.
 */
@Composable
fun HzChatMessage(
    message: HzChatMessageData,
    modifier: Modifier = Modifier,
    assistantName: String = "Apollo",
    onCopy: (String) -> Unit = {},
    onRetry: (() -> Unit)? = null,
    onFeedback: (Boolean) -> Unit = {},
) {
    val c = HzTheme.colors
    when (message.role) {
        HzChatRole.System -> Box(modifier.fillMaxWidth().testTag(HzChatTags.Message), contentAlignment = Alignment.Center) {
            Box(Modifier.background(c.hover2, CircleShape).padding(horizontal = 12.dp, vertical = 4.dp)) {
                HzText(message.content.orEmpty(), step = HzType.sm, color = c.fgMuted)
            }
        }
        HzChatRole.User -> BoxWithConstraints(modifier.fillMaxWidth().testTag(HzChatTags.Message)) {
            val max = maxWidth * 0.85f
            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (message.attachments.isNotEmpty()) {
                    Box(Modifier.widthIn(max = max)) {
                        HzChipFlow { for (a in message.attachments) HzAttachmentChip(a) }
                    }
                }
                if (!message.content.isNullOrEmpty()) {
                    val r = HzTheme.radius
                    Box(
                        Modifier.testTag(HzChatTags.Bubble).widthIn(max = max)
                            .background(c.hover2, RoundedCornerShape(r.card, r.card, r.chip, r.card))
                            .padding(horizontal = 14.dp, vertical = 10.dp),
                    ) {
                        HzText(message.content, step = HzType.md, color = c.fg)
                    }
                }
                if (message.createdAt != null) HzText(message.createdAt, step = HzType.xs, color = c.fgSubtle)
            }
        }
        HzChatRole.Tool -> Column(modifier.fillMaxWidth().testTag(HzChatTags.Message).padding(start = 36.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (message.toolCalls.isNotEmpty()) HzToolRunGroup(message.toolCalls)
            if (!message.content.isNullOrEmpty()) {
                Box(Modifier.fillMaxWidth().background(c.inset, RoundedCornerShape(HzTheme.radius.key)).padding(horizontal = 12.dp, vertical = 8.dp)) {
                    HzText(message.content, step = HzType.sm, color = c.fgMuted, mono = true)
                }
            }
        }
        HzChatRole.Assistant -> {
            val hover = remember { MutableInteractionSource() }
            val hovered by hover.collectIsHoveredAsState()
            var focusWithin by remember { mutableStateOf(false) }
            var feedback by remember { mutableStateOf<Boolean?>(null) }
            val content = message.content.orEmpty()
            val showActions = !message.streaming && content.isNotEmpty() && message.error == null
            Row(
                modifier.fillMaxWidth().testTag(HzChatTags.Message).hoverable(hover)
                    .semantics { if (message.streaming) stateDescription = "busy" },
                horizontalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                HzAvatar(assistantName, Modifier.padding(top = 2.dp), bot = true)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(Modifier.height(24.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        HzText(assistantName, step = HzType.base, color = c.fg, weight = HzType.medium, maxLines = 1)
                        if (message.model != null) HzText(message.model, step = HzType.xs, color = c.fgMuted, mono = true, maxLines = 1)
                        if (message.createdAt != null) HzText(message.createdAt, step = HzType.xs, color = c.fgSubtle, maxLines = 1)
                    }
                    if (message.thinking != null) HzThoughtTrace(message.thinking)
                    if (message.toolCalls.isNotEmpty()) HzToolRunGroup(message.toolCalls)
                    if (content.isNotEmpty() || message.streaming) HzStreamedAnswer(content, streaming = message.streaming, onCopyCode = onCopy)
                    if (message.error != null) {
                        HzInlineAlert(HzTone.Danger, "$assistantName could not finish", icon = HzIcons.Error) {
                            HzChipFlow {
                                HzText(message.error, step = HzType.base)
                                if (onRetry != null) HzButton("Retry", onRetry, size = HzSize.Sm, leading = { HzIcon(HzIcons.Refresh) })
                            }
                        }
                    }
                    if (showActions) {
                        Row(
                            Modifier.offset(x = (-4).dp).alpha(if (hovered || focusWithin) 1f else 0f)
                                .onFocusChanged { focusWithin = it.hasFocus }
                                .semantics { contentDescription = "Message actions" },
                            horizontalArrangement = Arrangement.spacedBy(2.dp),
                        ) {
                            HzIconButton(HzIcons.Copy, "Copy", { onCopy(content); hzCopyToClipboard(content) }, size = HzSize.Sm)
                            if (onRetry != null) HzIconButton(HzIcons.Refresh, "Retry", onRetry, size = HzSize.Sm)
                            HzIconButton(HzIcons.ThumbsUp, "Good response", { feedback = true; onFeedback(true) }, size = HzSize.Sm, selected = feedback == true)
                            HzIconButton(HzIcons.ThumbsDown, "Bad response", { feedback = false; onFeedback(false) }, size = HzSize.Sm, selected = feedback == false)
                        }
                    }
                }
            }
        }
    }
}

private val TYPING = HzChatMessageData(
    "typing", HzChatRole.Assistant, streaming = true,
    thinking = HzThought(steps = listOf(HzThoughtStep("think", "Thinking…", HzStepStatus.Active))),
)

/**
 * A scrolling conversation (web `ai/ChatThread.tsx`): the messages in a centred column at most 768 wide, 16 / 24
 * padding, 24 apart, then [footer] (a pending permission prompt), on the surface. With [autoScroll] it stays at the
 * bottom as content arrives unless the reader scrolled up (more than 24 from the end); then a small "Jump to latest"
 * button floats 12 above the bottom. [typing] adds a thinking placeholder; with no messages [emptyState] (by default
 * the assistant hero with [suggestions] as small buttons) shows instead.
 */
@Composable
fun HzChatThread(
    messages: List<HzChatMessageData>,
    modifier: Modifier = Modifier,
    assistantName: String = "Apollo",
    typing: Boolean = false,
    autoScroll: Boolean = true,
    suggestions: List<String> = emptyList(),
    onSuggestion: (String) -> Unit = {},
    onCopy: (String) -> Unit = {},
    onRetry: ((String) -> Unit)? = null,
    onFeedback: (String, Boolean) -> Unit = { _, _ -> },
    emptyState: (@Composable () -> Unit)? = null,
    footer: (@Composable () -> Unit)? = null,
) {
    val c = HzTheme.colors
    val scroll = rememberScrollState()
    var stuck by remember { mutableStateOf(true) }
    var away by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val reduced = HzTheme.reducedMotion
    LaunchedEffect(scroll) {
        snapshotFlow { Triple(scroll.value, scroll.maxValue, scroll.isScrollInProgress) }.collect { (v, max, user) ->
            val near = max - v <= 24
            if (user || near) { stuck = near; away = !near }
        }
    }
    LaunchedEffect(scroll.maxValue, autoScroll) {
        if (autoScroll && stuck) scroll.scrollTo(scroll.maxValue)
    }
    Box(modifier.testTag(HzChatTags.Thread).background(c.surface)) {
        Column(
            Modifier.fillMaxSize().verticalScroll(scroll).semantics { contentDescription = "Conversation" },
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(
                Modifier.widthIn(max = 768.dp).fillMaxWidth().padding(horizontal = 16.dp, vertical = 24.dp),
                verticalArrangement = Arrangement.spacedBy(24.dp),
            ) {
                Column(Modifier.semantics { contentDescription = "Messages" }, verticalArrangement = Arrangement.spacedBy(24.dp)) {
                    if (messages.isEmpty() && !typing) {
                        if (emptyState != null) emptyState() else ChatEmpty(assistantName, suggestions, onSuggestion)
                    }
                    for (m in messages) androidx.compose.runtime.key(m.id) {
                        HzChatMessage(
                            m, assistantName = assistantName, onCopy = onCopy,
                            onRetry = onRetry?.let { r -> { r(m.id) } },
                            onFeedback = { onFeedback(m.id, it) },
                        )
                    }
                    if (typing) HzChatMessage(TYPING, assistantName = assistantName)
                }
                footer?.invoke()
            }
        }
        if (away && autoScroll) {
            HzButton(
                "Jump to latest",
                { stuck = true; away = false; scope.launch { if (reduced) scroll.scrollTo(scroll.maxValue) else scroll.animateScrollTo(scroll.maxValue) } },
                Modifier.align(Alignment.BottomCenter).padding(bottom = 12.dp),
                size = HzSize.Sm,
                leading = { HzIcon(HzIcons.ArrowDown) },
            )
        }
    }
}

@Composable
private fun ChatEmpty(name: String, suggestions: List<String>, onSuggestion: (String) -> Unit) {
    val c = HzTheme.colors
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.size(40.dp).background(c.hover2, RoundedCornerShape(HzTheme.radius.card)), contentAlignment = Alignment.Center) {
            HzIcon(HzIcons.Sparkles, size = 20.dp, color = c.fgMuted)
        }
        HzText("Ask $name", step = HzType.md, color = c.fg, weight = HzType.semibold)
        HzText(
            "Describe a change, ask a question, or hand over a task.", Modifier.widthIn(max = 320.dp), HzType.base, c.fgMuted,
            align = androidx.compose.ui.text.style.TextAlign.Center,
        )
        Box(Modifier.padding(top = 8.dp).widthIn(max = 576.dp)) {
            HzChipFlow { for (s in suggestions) HzButton(s, { onSuggestion(s) }, size = HzSize.Sm) }
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Agent status
// ---------------------------------------------------------------------------------------------------------------

/** Web `AgentState`, with its label (ruling R95). */
enum class HzAgentState(val text: String, val live: Boolean) {
    Idle("Idle", false), Thinking("Thinking", true), Acting("Working", true), Waiting("Waiting for you", false),
    Error("Error", false), Done("Done", false),
}

/**
 * The agent's live state (web `ai/AgentStatus.tsx`): the bot avatar (32, or 20 [compact]) with the AI glow while
 * thinking or acting (and a pulsing ring with motion), a warning, error or done badge at its corner; the name
 * (medium), the state label (shimmering while live, muted otherwise), the model (mono `xs`) and the elapsed `MM:SS` at
 * the end; [detail] below in `sm` muted (beside the label when compact).
 */
@Composable
fun HzAgentStatus(
    state: HzAgentState,
    modifier: Modifier = Modifier,
    name: String = "Apollo",
    detail: String? = null,
    elapsedMs: Long? = null,
    model: String? = null,
    compact: Boolean = false,
) {
    val c = HzTheme.colors
    val avatar = @Composable {
        Box(
            if (state.live) Modifier.hzRingPulse(c.ai2, CircleShape).hzShadow(HzTheme.shadows.aiGlow, CircleShape) else Modifier,
        ) {
            HzAvatar(name, size = if (compact) HzAvatarSize.S20 else HzAvatarSize.S32, bot = true)
            val badge = when (state) {
                HzAgentState.Waiting -> c.warning to 10.dp
                HzAgentState.Error -> c.danger to 10.dp
                HzAgentState.Done -> c.success to 14.dp
                else -> null
            }
            if (badge != null) {
                Box(
                    Modifier.align(Alignment.BottomEnd).offset(2.dp, 2.dp).size(badge.second + 4.dp).background(c.surface, CircleShape).padding(2.dp)
                        .background(badge.first, CircleShape),
                    contentAlignment = Alignment.Center,
                ) {
                    if (state == HzAgentState.Done) HzIcon(HzIcons.Check, size = 10.dp, color = c.onFill)
                }
            }
        }
    }
    val label = @Composable {
        if (state.live) HzAiShimmerText(state.text) else HzText(state.text, step = HzType.base, color = c.fgMuted, maxLines = 1)
    }
    val elapsed = @Composable { if (elapsedMs != null) HzText(hzFormatClock(elapsedMs), step = HzType.sm, color = c.fgMuted, tabular = true, maxLines = 1) }
    if (compact) {
        Row(modifier.height(24.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            avatar()
            HzText(name, step = HzType.base, color = c.fg, weight = HzType.medium, maxLines = 1)
            label()
            if (detail != null) HzText(detail, Modifier.weight(1f), HzType.base, c.fgMuted, maxLines = 1) else Box(Modifier.weight(1f))
            elapsed()
        }
        return
    }
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        avatar()
        Column(Modifier.weight(1f)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                HzText(name, step = HzType.base, color = c.fg, weight = HzType.medium, maxLines = 1)
                label()
                if (model != null) HzText(model, step = HzType.xs, color = c.fgMuted, mono = true, maxLines = 1)
                Box(Modifier.weight(1f))
                elapsed()
            }
            if (detail != null) HzText(detail, step = HzType.sm, color = c.fgMuted, maxLines = 1)
        }
    }
}
