package com.horizonloop.mobile

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.horizonloop.core.HzInlineText
import com.horizonloop.core.HzQuestionOption
import com.horizonloop.core.HzThreadReply
import com.horizonloop.core.initial
import com.horizonloop.mobile.tokens.HzColors

// The pieces the agent components share on the phone (web `ai/thread.tsx` and Question's option rows, narrow layout):
// web sizes in Geist, the phone palette (surface → card, canvas and panels → bg, subtle → muted at 75%, line → hair,
// line-strong → grab, hover-2 → press, wells → the sunken recipe, ink → the ink recipe), flat cards.

/** Base styles of [agentText]: only the family is taken from them. */
private val RegularText = HzScaleValues.all.getValue(com.horizonloop.core.HzScale.Regular).text

/** The agent components' text: Geist (or Geist Mono) at the web's size and line height. */
internal fun agentText(size: Int, line: Int, weight: Int = 400, mono: Boolean = false): TextStyle =
    (if (mono) RegularText.code else RegularText.body).copy(fontSize = size.sp, lineHeight = line.sp, fontWeight = FontWeight(weight))

/** Web type steps: xs 11/14, sm 12/16, base 13/18, md 14/20. */
internal object AgentType {
    val xs = agentText(11, 14)
    val xsMedium = agentText(11, 14, 500)
    val sm = agentText(12, 16)
    val smMedium = agentText(12, 16, 500)
    val smSemibold = agentText(12, 16, 600)
    val base = agentText(13, 18)
    val baseMedium = agentText(13, 18, 500)
    val mdSemibold = agentText(14, 20, 600)
    val monoXs = agentText(11, 14, mono = true)
    val monoSm = agentText(12, 16, mono = true)

    /** `hz-caps`: 11 mono, medium, upper case, 0.12em. */
    val caps = agentText(11, 14, 500, mono = true).copy(letterSpacing = 0.12.em)
}

/** Web `fg-subtle`. */
internal val HzColors.subtle: Color get() = muted.copy(alpha = muted.alpha * 0.75f)

/** Web `panel` (canvases, trade-offs, code headers): between the background and the card. */
internal val HzColors.panel: Color get() = lerp(bg, card, 0.6f)

/** The AI gradient (web `bg-hz-ai`): ai-1, ai-2 at 55%, ai-3, left to right. */
internal fun HzColors.aiBrush(): Brush = Brush.linearGradient(0f to ai1, 0.55f to ai2, 1f to ai3)

/** The agent card: the flat card recipe at the card radius (web: surface, shadow-1, a `line-soft` ring). */
@Composable
internal fun Modifier.agentCard(shape: Shape = RoundedCornerShape(12.dp)): Modifier = hzDepth(HzTheme.depths.card, shape)

/** A 1px [color] line along the top edge. */
internal fun Modifier.hairlineTop(color: Color): Modifier = drawBehind {
    drawRect(color, Offset.Zero, Size(size.width, 1.dp.toPx()))
}

/** A dashed 1px rounded border ([radius]). */
internal fun Modifier.dashedBorder(color: Color, radius: Dp, width: Dp = 1.dp): Modifier = drawBehind {
    val w = width.toPx()
    drawRoundRect(
        color, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), CornerRadius(radius.toPx() - w / 2),
        style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(3 * w, 3 * w))),
    )
}

/** Text with `inline code` (web `InlineText`): code in 12 mono on a `press` chip, or mono only when [plain]. */
@Composable
internal fun AgentText(
    text: String,
    modifier: Modifier = Modifier,
    style: TextStyle = AgentType.sm,
    color: Color = HzTheme.colors.fg,
    plain: Boolean = false,
) {
    val codeSize = if (plain) style.fontSize else 12.sp
    val (lineStyle, glyphs) = style.hzMixedSizes(codeSize != style.fontSize)
    HzInlineText(
        text, lineStyle.copy(color = color),
        SpanStyle(fontFamily = GeistMono, fontSize = codeSize),
        modifier, chip = if (plain) null else HzTheme.colors.press, radius = 6.dp, chipHeight = 17.dp,
        glyphs = glyphs,
    )
}

/** Text in the AI gradient (web `text-hz-ai`). */
@Composable
internal fun AiText(text: String, style: TextStyle = AgentType.smMedium, modifier: Modifier = Modifier) {
    BasicText(text, modifier, style = style.copy(brush = HzTheme.colors.aiBrush()), maxLines = 1, softWrap = false)
}

/** A [size] round key (the visual) with an [icon] in `subtle`; its touch target is the 44 around it. */
@Composable
internal fun AgentRoundButton(
    icon: ImageVector,
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    size: Dp = 24.dp,
    iconSize: Dp = 14.dp,
    enabled: Boolean = true,
    tint: Color = HzTheme.colors.subtle,
) {
    Box(
        modifier
            .size(size)
            .semantics { contentDescription = label }
            .hzClickable(CircleShape, enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) { HzIcon(icon, size = iconSize, tint = tint) }
}

@Composable
private fun ThreadAvatar(reply: HzThreadReply) {
    val c = HzTheme.colors
    if (reply.agent) {
        Box(Modifier.size(20.dp).background(c.aiBrush(), CircleShape), contentAlignment = Alignment.Center) {
            HzIcon(HzIcons.Sparkles, size = 12.dp, tint = c.accentFg)
        }
    } else {
        Box(Modifier.size(20.dp).background(c.press, CircleShape), contentAlignment = Alignment.Center) {
            HzText(reply.initial(), style = agentText(10, 12, 600), color = c.muted, maxLines = 1)
        }
    }
}

/** A thread's messages, oldest first, 10 apart: avatar, name and meta, the text with inline code. */
@Composable
internal fun ThreadMessages(replies: List<HzThreadReply>) {
    val c = HzTheme.colors
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (r in replies) {
            Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                ThreadAvatar(r)
                Column(Modifier.weight(1f)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        HzText(r.author, Modifier.alignByBaseline(), style = AgentType.smSemibold, color = c.fg, maxLines = 1)
                        if (r.meta != null) HzText(r.meta, Modifier.alignByBaseline(), style = AgentType.xs, color = c.subtle, maxLines = 1)
                    }
                    AgentText(r.text, Modifier.padding(top = 1.dp))
                }
            }
        }
    }
}

/** A one-line field well (web `hz-field`): 34 high, the sunken recipe, 10 padding, 13 text; [trailing] at its end. */
@Composable
internal fun AgentField(
    state: TextFieldState,
    placeholder: String,
    label: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    focus: FocusRequester = remember { FocusRequester() },
    onSend: () -> Unit = {},
    onEscape: (() -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val c = HzTheme.colors
    Row(
        modifier
            .height(34.dp)
            .hzDepth(HzTheme.depths.sunken, RoundedCornerShape(8.dp))
            .padding(start = 10.dp, end = if (trailing != null) 6.dp else 10.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        BasicTextField(
            state = state,
            modifier = Modifier
                .weight(1f)
                .focusRequester(focus)
                .onPreviewKeyEvent { e ->
                    if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                    when {
                        e.key == Key.Enter || e.key == Key.NumPadEnter -> { onSend(); true }
                        e.key == Key.Escape && onEscape != null -> { onEscape(); true }
                        else -> false
                    }
                }
                .semantics { contentDescription = label },
            enabled = enabled,
            textStyle = AgentType.base.copy(color = c.fg),
            lineLimits = TextFieldLineLimits.SingleLine,
            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
            onKeyboardAction = { onSend() },
            cursorBrush = SolidColor(c.accent),
            decorator = { inner ->
                Box(contentAlignment = Alignment.CenterStart) {
                    if (state.text.isEmpty()) HzText(placeholder, style = AgentType.base, color = c.subtle, maxLines = 1)
                    inner()
                }
            },
        )
        trailing?.invoke()
    }
}

/** The reply well (web `ReplyField`): Enter / Send sends and clears; Escape calls [onCancel]. */
@Composable
internal fun ReplyField(
    placeholder: String,
    label: String,
    onSend: (String) -> Unit,
    modifier: Modifier = Modifier,
    onCancel: (() -> Unit)? = null,
    enabled: Boolean = true,
    autoFocus: Boolean = false,
) {
    val state = rememberTextFieldState()
    val focus = remember { FocusRequester() }
    fun send() {
        val t = state.text.toString().trim()
        if (t.isEmpty()) return
        onSend(t)
        state.clearText()
    }
    if (autoFocus) LaunchedEffect(Unit) { runCatching { focus.requestFocus() } }
    AgentField(
        state, placeholder, label, modifier.fillMaxWidth(), enabled, focus, ::send, onCancel,
        trailing = { AgentRoundButton(HzIcons.Send, "Send reply", ::send, enabled = enabled && state.text.isNotBlank()) },
    )
}

/** The pick control: a 16 radio dot or checkbox in a sunken well, filled with ink when [on]. */
@Composable
internal fun PickMark(on: Boolean, multiple: Boolean) {
    val c = HzTheme.colors
    val shape = if (multiple) RoundedCornerShape(6.dp) else CircleShape
    Box(
        Modifier.size(16.dp).hzDepth(if (on) HzTheme.depths.ink else HzTheme.depths.sunken, shape),
        contentAlignment = Alignment.Center,
    ) {
        if (on && multiple) HzIcon(HzIcons.Check, size = 12.dp, tint = c.onInk)
        if (on && !multiple) Box(Modifier.size(6.dp).background(c.onInk, CircleShape))
    }
}

/** A dashed 1.5 ring of [size] (an open question's status mark). */
@Composable
internal fun DashedRing(size: Dp, color: Color, modifier: Modifier = Modifier) {
    Box(
        modifier.size(size).drawBehind {
            val w = 1.5.dp.toPx()
            drawCircle(color, (this.size.minDimension - w) / 2, style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(2 * w, 2 * w))))
        },
    )
}

/**
 * One answer row (web `OptionRow`, narrow), shared by [HzQuestion] and [HzDecisionCard]: the row picks, the chevron
 * opens; label, "★" when recommended, and the trade-offs while [open].
 */
@Composable
internal fun OptionRow(
    option: HzQuestionOption,
    on: Boolean,
    multiple: Boolean,
    open: Boolean,
    enabled: Boolean,
    first: Boolean,
    onPick: () -> Unit,
    onOpenChange: (Boolean) -> Unit,
) {
    val c = HzTheme.colors
    Column(
        Modifier
            .fillMaxWidth()
            .testTag(HzAgentTags.Option)
            .then(if (on) Modifier.background(c.accent.copy(alpha = 0.07f)) else Modifier)
            .then(if (first) Modifier else Modifier.hairlineTop(c.hair)),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 48.dp)
                .hzClickable(null, enabled = enabled, role = if (multiple) Role.Checkbox else Role.RadioButton, onClick = onPick)
                .semantics(mergeDescendants = true) { stateDescription = if (on) "Picked" else "Not picked" }
                .padding(horizontal = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            PickMark(on, multiple)
            Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                HzText(option.label, Modifier.weight(1f, fill = false), style = AgentType.baseMedium, color = c.fg, maxLines = 1)
                if (option.recommended) AiText("★")
            }
            if (option.hasDetails) {
                AgentRoundButton(
                    if (open) HzIcons.ChevronUp else HzIcons.ChevronDown,
                    "${if (open) "Hide" else "Show"} trade-offs: ${option.label}",
                    { onOpenChange(!open) },
                    Modifier.offset(x = 4.dp),
                )
            }
        }
        if (open) TradeOffs(option)
    }
}

@Composable
private fun TradeOffs(option: HzQuestionOption) {
    val c = HzTheme.colors
    Column(Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, bottom = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (option.description != null) HzText(option.description, style = AgentType.sm, color = c.fg)
        if (option.pros.isNotEmpty() || option.cons.isNotEmpty()) {
            val box = RoundedCornerShape(8.dp)
            Column(
                Modifier.fillMaxWidth().background(c.panel, box).border(1.dp, c.hair, box).padding(horizontal = 12.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                for ((pros, items) in listOf(true to option.pros, false to option.cons)) {
                    if (items.isEmpty()) continue
                    Column {
                        // An inline caption in a block: its line takes the 13/18 strut of the text around it.
                        Box(Modifier.height(18.dp), contentAlignment = Alignment.CenterStart) {
                            HzText(if (pros) "GAINS" else "COSTS", style = AgentType.caps, color = c.subtle, maxLines = 1)
                        }
                        Column(Modifier.padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            for (t in items) {
                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    HzIcon(if (pros) HzIcons.Check else HzIcons.Minus, Modifier.padding(top = 1.dp), 14.dp, if (pros) c.ok else c.subtle)
                                    HzText(t, style = AgentType.sm, color = c.fg)
                                }
                            }
                        }
                    }
                }
            }
        }
        option.footnote?.let { AgentText(it, style = AgentType.xs, color = c.subtle, plain = true) }
    }
}

/** The box the option rows sit in: a 1px `hair` ring outside it, the card radius, the rows clipped to it. */
@Composable
internal fun OptionList(content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(12.dp)
    val hair = HzTheme.colors.hair
    Column(
        Modifier
            .fillMaxWidth()
            .testTag(HzAgentTags.Options)
            .drawWithContent {
                drawContent()
                val w = 1.dp.toPx()
                drawRoundRect(hair, Offset(-w / 2, -w / 2), Size(size.width + w, size.height + w), CornerRadius(12.dp.toPx() + w / 2), style = Stroke(w))
            }
            .clip(shape),
    ) { content() }
}

/** Test tags of the agent components (Blueprint, Question, DecisionCard, ReviewFinding). */
object HzAgentTags {
    const val Question = "hz-question"
    const val Options = "hz-question-options"
    const val Option = "hz-question-option"
    const val Send = "hz-question-send"
    const val MoreField = "hz-question-more-field"
    const val Finding = "hz-finding-card"
    const val OtherFinding = "hz-finding-other"
    const val Blueprint = "hz-blueprint"
    const val BlueprintNode = "hz-blueprint-node"
    const val BlueprintGroup = "hz-blueprint-group"
    const val BlueprintNext = "hz-blueprint-next"
}
