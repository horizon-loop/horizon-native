package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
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
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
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
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.core.HzInlineText
import com.horizonloop.core.HzQuestionOption
import com.horizonloop.core.HzThreadReply
import com.horizonloop.core.initial
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzShadowLayer
import com.horizonloop.desktop.tokens.HzTextStep
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import com.horizonloop.core.hzInlineCode
import androidx.compose.foundation.layout.requiredHeight
import androidx.compose.foundation.layout.wrapContentHeight

// The pieces the agent components share (web `ai/thread.tsx` and the option rows of `ai/Question.tsx`): the card
// look, hairlines, text with inline code, the thread, the reply well, the pick marks and the option rows.

/** Web "narrow": the component's own width under 512 (a container query on Question, ReviewFinding, DecisionCard). */
internal val HzAgentNarrow = 512.dp

/** The agent card: `surface`, `shadow-hz-1` and a 1px `line-soft` ring, card radius. */
@Composable
internal fun Modifier.hzAgentCard(
    ring: Color = HzTheme.colors.lineSoft,
    shape: androidx.compose.ui.graphics.Shape = RoundedCornerShape(HzTheme.radius.card),
): Modifier = hzDepth(listOf(HzShadowLayer(0.dp, 0.dp, 0.dp, 1.dp, ring, false)) + HzTheme.shadows.elevation1, shape, HzTheme.colors.surface)

/** Web `hz-hairline-t`: a 1px [color] line along the top edge, under the content. */
internal fun Modifier.hzHairlineTop(color: Color): Modifier = drawBehind {
    drawRect(color, Offset.Zero, Size(size.width, 1.dp.toPx()))
}

/** Text with `inline code` (web `InlineText`): code in 12 mono on a `hover-2` chip, or mono only when [plain]. */
@Composable
internal fun HzAgentText(
    text: String,
    modifier: Modifier = Modifier,
    step: HzTextStep = HzType.sm,
    color: Color = HzTheme.colors.fg,
    weight: FontWeight = HzType.regular,
    lineHeight: androidx.compose.ui.unit.TextUnit = step.lineHeight,
    plain: Boolean = false,
    maxLines: Int = Int.MAX_VALUE,
) {
    val style = hzTextStyle(HzTextStep(step.size, lineHeight), weight, color)
    val code = hzTextStyle(HzTextStep(HzType.sm.size, lineHeight), color = color, mono = true)
    val prose = hzBaselinePlan(false, style.fontSize, style.lineHeight)
    val mono = hzBaselinePlan(true, code.fontSize, code.lineHeight)
    if (plain || prose == null || mono == null) {
        HzInlineText(
            text, style, SpanStyle(fontFamily = HzDesktopFonts.jetBrainsMono, fontSize = if (plain) step.size else HzType.sm.size),
            modifier.hzWebBaseline(style), maxLines = maxLines,
        )
        return
    }
    HzChipText(text, style, code, prose.compose, prose.compose - mono.compose, modifier, maxLines)
}

/**
 * [text] in [style] with its `inline code` runs as chips: [code] (`sm` mono on the prose's line height) on a 17 high
 * `hover-2` chip centred on the line, 4 each side (web `rounded-hz-chip bg-hz-hover-2 px-1`). Each chip is an inline
 * placeholder from the line top to the baseline ([baseline] below it), so it never makes its line taller: a mono run
 * among the prose would, as Compose fits each run's own ascent and descent into the line, where the web sets the code
 * in its own shorter line box. The code is moved down by [drop] to sit on the prose's baseline; the chips move with
 * the prose glyphs ([hzWebBaseline]).
 */
@Composable
private fun HzChipText(text: String, style: TextStyle, code: TextStyle, baseline: Float, drop: Float, modifier: Modifier, maxLines: Int) {
    val c = HzTheme.colors
    val runs = remember(text) { hzInlineCode(text) }
    val measurer = rememberTextMeasurer()
    val density = LocalDensity.current
    val inline = HashMap<String, InlineTextContent>()
    val annotated = buildAnnotatedString {
        runs.forEachIndexed { i, (run, isCode) ->
            if (!isCode) {
                append(run)
                return@forEachIndexed
            }
            val id = "hz-code-$i"
            val width = with(density) { (measurer.measure(run, code, softWrap = false, maxLines = 1).size.width + 8.dp.toPx()).toSp() }
            inline[id] = InlineTextContent(Placeholder(width, baseline.sp, PlaceholderVerticalAlign.AboveBaseline)) {
                val line = style.lineHeight.value
                Box(Modifier.fillMaxSize()) {
                    Box(
                        Modifier.offset(y = ((line - 17f) / 2f).dp).fillMaxWidth().requiredHeight(17.dp)
                            .background(c.hover2, RoundedCornerShape(HzTheme.radius.chip)),
                    )
                    BasicText(
                        run, Modifier.offset(4.dp, drop.dp).wrapContentHeight(Alignment.Top, unbounded = true),
                        style = code, maxLines = 1, softWrap = false,
                    )
                }
            }
            appendInlineContent(id, run)
        }
    }
    BasicText(
        annotated, modifier.hzWebBaseline(style), style = style, inlineContent = inline,
        maxLines = maxLines, softWrap = maxLines != 1, overflow = TextOverflow.Ellipsis,
    )
}

/** Text in the AI text gradient (web `text-hz-ai`: 110°, ai-text-1, ai-text-2 at 55%, ai-text-3). */
@Composable
internal fun HzAiText(text: String, modifier: Modifier = Modifier, step: HzTextStep = HzType.sm, weight: FontWeight = HzType.medium) {
    val brush = with(HzTheme.colors) { hzLinearGradient(110f, 0f to aiText1, 0.55f to aiText2, 1f to aiText3) }.brush()
    val style = hzTextStyle(step, weight).copy(brush = brush)
    BasicText(text, modifier.hzWebBaseline(style), style = style, maxLines = 1, softWrap = false)
}

/** A thread avatar: 20 round, the author's initial on `hover-2`, or the AI gradient with a 12 sparkle. */
@Composable
private fun HzThreadAvatar(reply: HzThreadReply) {
    val c = HzTheme.colors
    if (reply.agent) {
        Box(Modifier.size(20.dp).background(hzAiBrush(), CircleShape), contentAlignment = Alignment.Center) {
            HzIcon(HzIcons.Sparkles, size = 12.dp, color = c.fgOnAccent)
        }
    } else {
        Box(Modifier.size(20.dp).background(c.hover2, CircleShape), contentAlignment = Alignment.Center) {
            HzText(reply.initial(), step = HzTextStep(10.sp, 12.sp), color = c.fgMuted, weight = HzType.semibold, maxLines = 1)
        }
    }
}

/** The messages of a thread, oldest first, 10 apart. */
@Composable
internal fun HzThreadMessages(replies: List<HzThreadReply>) {
    val c = HzTheme.colors
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        for (r in replies) {
            Row(Modifier.semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                HzThreadAvatar(r)
                Column(Modifier.weight(1f)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        HzText(r.author, Modifier.alignByBaseline(), HzType.sm, c.fg, HzType.semibold, maxLines = 1)
                        if (r.meta != null) HzText(r.meta, Modifier.alignByBaseline(), HzType.xs, c.fgSubtle, maxLines = 1)
                    }
                    HzAgentText(r.text, Modifier.padding(top = 1.dp))
                }
            }
        }
    }
}

/**
 * A one-line field well (web `hz-field`, 34 high, field radius, 10 padding, 13px): [state] holds the text, [trailing]
 * sits at its end. [onKey] sees the keys first.
 */
@Composable
internal fun HzAgentField(
    state: TextFieldState,
    placeholder: String,
    label: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    focus: FocusRequester = remember { FocusRequester() },
    onKey: (androidx.compose.ui.input.key.KeyEvent) -> Boolean = { false },
    trailing: (@Composable () -> Unit)? = null,
) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source, null, enabled)
    Row(
        modifier
            .hzFieldLook(look, HzValidation.None, enabled, RoundedCornerShape(HzTheme.radius.field))
            .height(HzTheme.sizes.field)
            .hoverable(source, enabled)
            .padding(start = 10.dp, end = if (trailing != null) 6.dp else 10.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val style = hzTextStyle(HzType.base, color = c.fg)
        BasicTextField(
            state = state,
            modifier = Modifier
                .weight(1f)
                .focusRequester(focus)
                .onPreviewKeyEvent(onKey)
                .hzCursor(if (enabled) HzCursor.Text else HzCursor.NotAllowed)
                .semantics { contentDescription = label },
            enabled = enabled,
            textStyle = style,
            lineLimits = TextFieldLineLimits.SingleLine,
            interactionSource = source,
            cursorBrush = SolidColor(c.fg),
            decorator = { inner ->
                Box(contentAlignment = Alignment.CenterStart) {
                    if (state.text.isEmpty()) HzText(placeholder, step = HzType.base, color = c.fgSubtle, maxLines = 1)
                    HzSingleLineInput(style, inner)
                }
            },
        )
        trailing?.invoke()
    }
}

/** A 24 round ghost icon button with a 14 `fg-subtle` icon (hover: `hover` fill, `fg`). */
@Composable
internal fun HzRoundIconButton(icon: HzIcon, label: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source, null, enabled)
    Box(
        modifier
            .hzFocusRing(look.focused, CircleShape, c.focusRing)
            .size(24.dp)
            .background(if (look.hovered) c.hover else Color.Transparent, CircleShape)
            .hzCursor(if (enabled) HzCursor.Default else HzCursor.NotAllowed)
            .clickable(source, indication = null, enabled = enabled, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label },
        contentAlignment = Alignment.Center,
    ) {
        HzIcon(icon, size = 14.dp, color = if (look.hovered) c.fg else c.fgSubtle)
    }
}

/** The reply well (web `ReplyField`): Enter sends and clears, Escape calls [onCancel]; the send button at its end. */
@Composable
internal fun HzReplyField(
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
    HzAgentField(
        state, placeholder, label, modifier.fillMaxWidth(), enabled, focus,
        onKey = { e ->
            if (e.type != KeyEventType.KeyDown) return@HzAgentField false
            when {
                (e.key == Key.Enter || e.key == Key.NumPadEnter) && !e.isMetaPressed && !e.isCtrlPressed -> { send(); true }
                e.key == Key.Escape && onCancel != null -> { onCancel(); true }
                else -> false
            }
        },
        trailing = { HzRoundIconButton(HzIcons.Send, "Send reply", ::send, enabled = enabled && state.text.isNotBlank()) },
    )
}

/** The pick control (web `Mark`): a 16 radio dot or checkbox in a well, filled with ink when [on]. */
@Composable
internal fun HzPickMark(on: Boolean, multiple: Boolean) {
    val c = HzTheme.colors
    val shape = if (multiple) RoundedCornerShape(HzTheme.radius.chip) else CircleShape
    Box(
        Modifier.size(16.dp).then(if (on) Modifier.background(HzTheme.gradients.ink.brush(), shape) else Modifier.hzWell(shape)),
        contentAlignment = Alignment.Center,
    ) {
        if (on && multiple) HzIcon(HzIcons.Check, size = 12.dp, color = c.onInk)
        if (on && !multiple) Box(Modifier.size(6.dp).background(c.onInk, CircleShape))
    }
}

/** The dashed 18 status ring of an open question or of nothing yet (1.5 `line-strong`). */
@Composable
internal fun HzDashedRing(size: Dp, color: Color, modifier: Modifier = Modifier) {
    Box(
        modifier.size(size).drawBehind {
            val w = 1.5.dp.toPx()
            val r = (this.size.minDimension - w) / 2
            // CSS dashed borders on a circle: dashes about three times the width, gaps the same.
            val dash = w * 2f
            drawCircle(color, r, style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash, dash))))
        },
    )
}

/**
 * One answer row (web `OptionRow`, shared by Question and DecisionCard): the pick over the row, the mark, label, star
 * and description, a chevron when the option has details, and its trade-offs while [open].
 */
@Composable
internal fun HzOptionRow(
    option: HzQuestionOption,
    on: Boolean,
    multiple: Boolean,
    open: Boolean,
    narrow: Boolean,
    enabled: Boolean,
    first: Boolean,
    onPick: () -> Unit,
    onOpenChange: (Boolean) -> Unit,
    focus: FocusRequester? = null,
    onStep: ((Int) -> Unit)? = null,
) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source, null, enabled)
    Column(
        Modifier
            .fillMaxWidth()
            .testTag(HzQuestionTags.Option)
            .then(if (on) Modifier.background(c.accent.copy(alpha = 0.07f)) else Modifier)
            .then(if (first) Modifier else Modifier.hzHairlineTop(c.line)),
    ) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = if (narrow) 48.dp else 40.dp)
                .hzFocusRing(look.focused, RoundedCornerShape(HzTheme.radius.card), c.focusRing)
                .hzCursor(if (enabled) HzCursor.Pointer else HzCursor.Default)
                .then(if (focus != null) Modifier.focusRequester(focus) else Modifier)
                .onPreviewKeyEvent { e ->
                    val step = when (e.key) {
                        Key.DirectionDown, Key.DirectionRight -> 1
                        Key.DirectionUp, Key.DirectionLeft -> -1
                        else -> 0
                    }
                    if (onStep == null || step == 0 || e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                    onStep(step)
                    true
                }
                .clickable(source, indication = null, enabled = enabled, role = if (multiple) Role.Checkbox else Role.RadioButton, onClick = onPick)
                .semantics(mergeDescendants = true) { stateDescription = if (on) "Picked" else "Not picked" }
                .padding(horizontal = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzPickMark(on, multiple)
            HzText(option.label, step = HzType.base, color = c.fg, weight = HzType.medium, maxLines = 1)
            if (option.recommended) HzAiText(if (narrow) "★" else "★ Recommended")
            Box(Modifier.weight(1f)) {
                if (option.description != null && !open && !narrow) {
                    HzText(option.description, step = HzType.sm, color = c.fgMuted, maxLines = 1)
                }
            }
            if (on && open && !multiple && !narrow) HzText("Your pick", step = HzType.xs, color = c.fgSubtle, maxLines = 1)
            if (option.hasDetails) {
                HzRoundIconButton(
                    if (open) HzIcons.ChevronUp else HzIcons.ChevronDown,
                    "${if (open) "Hide" else "Show"} trade-offs: ${option.label}",
                    { onOpenChange(!open) },
                    Modifier.offset(x = 4.dp),
                )
            }
        }
        if (open) HzTradeOffs(option, narrow)
    }
}

/** An open row's body: its description, the Gains / Costs box and the effort footnote. */
@Composable
private fun HzTradeOffs(option: HzQuestionOption, narrow: Boolean) {
    val c = HzTheme.colors
    Column(
        Modifier.fillMaxWidth().padding(start = if (narrow) 12.dp else 38.dp, end = 12.dp, bottom = 12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (option.description != null) HzText(option.description, step = HzType.sm, color = c.fg)
        if (option.pros.isNotEmpty() || option.cons.isNotEmpty()) {
            val box = RoundedCornerShape(HzTheme.radius.key)
            val lists = @Composable { m: Modifier, pros: Boolean ->
                val items = if (pros) option.pros else option.cons
                Column(m) {
                    if (items.isNotEmpty()) {
                        // An inline caption in a block: its line takes the 13/18 strut of the text around it.
                        Box(Modifier.height(18.dp), contentAlignment = Alignment.CenterStart) { HzCaps(if (pros) "Gains" else "Costs") }
                        Column(Modifier.padding(top = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            for (t in items) {
                                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    HzIcon(
                                        if (pros) HzIcons.Check else HzIcons.Minus,
                                        Modifier.padding(top = 1.dp), 14.dp, if (pros) c.success else c.fgSubtle,
                                    )
                                    HzText(t, step = HzType.sm, color = c.fg)
                                }
                            }
                        }
                    }
                }
            }
            val boxed = Modifier.fillMaxWidth().background(c.panel, box).border(1.dp, c.lineSoft, box).padding(horizontal = 12.dp, vertical = 10.dp)
            if (narrow) {
                Column(boxed, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (option.pros.isNotEmpty()) lists(Modifier, true)
                    if (option.cons.isNotEmpty()) lists(Modifier, false)
                }
            } else {
                Row(boxed, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    lists(Modifier.weight(1f), true)
                    lists(Modifier.weight(1f), false)
                }
            }
        }
        option.footnote?.let { HzAgentText(it, step = HzType.xs, color = c.fgSubtle, plain = true) }
    }
}

/** The box the option rows sit in: a 1px `line` ring outside it, card radius, rows clipped to it. */
@Composable
internal fun HzOptionList(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val cardRadius = HzTheme.radius.card
    val line = HzTheme.colors.line
    Column(
        modifier
            .fillMaxWidth()
            .testTag(HzQuestionTags.Options)
            .drawWithContent {
                drawContent()
                val w = 1.dp.toPx()
                drawRoundRect(
                    line, Offset(-w / 2, -w / 2), Size(size.width + w, size.height + w),
                    CornerRadius(cardRadius.toPx() + w / 2),
                    style = Stroke(w),
                )
            }
            .clip(shape),
    ) { content() }
}
