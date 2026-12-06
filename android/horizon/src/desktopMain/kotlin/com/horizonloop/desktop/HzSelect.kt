package com.horizonloop.desktop

import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.key.utf16CodePoint
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.onPointerEvent
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** One choice of an [HzSelect] (web `SelectOption`). */
@Immutable
data class HzSelectOption(
    val value: String,
    val label: String,
    /** A 16px `fg-subtle` icon before the label (list rows only; the trigger shows the label). */
    val icon: HzIcon? = null,
    /** `text-sm fg-subtle` after the label (list rows only). */
    val description: String? = null,
    val disabled: Boolean = false,
    /** Grouped options are listed under a caps label, after the ungrouped ones (first-seen group order). */
    val group: String? = null,
)

/** One line of the open list: a group label or an option. */
private sealed interface SelectLine {
    data class Label(val name: String) : SelectLine
    data class Option(val option: HzSelectOption) : SelectLine
}

/** Ungrouped options first, then the groups in first-seen order (web `Select` grouping). */
private fun selectLines(options: List<HzSelectOption>): List<SelectLine> {
    val groups = LinkedHashMap<String?, MutableList<HzSelectOption>>()
    for (o in options) groups.getOrPut(o.group) { mutableListOf() } += o
    return groups.entries.sortedBy { it.key != null }.flatMap { (name, list) ->
        (if (name != null) listOf(SelectLine.Label(name)) else emptyList()) + list.map { SelectLine.Option(it) }
    }
}

/** How long typed characters keep extending one typeahead search (Radix: 1s). */
private const val TYPEAHEAD_MS = 1000L

/**
 * Single choice from a list (web `Select`). The trigger is a field well like [HzTextField] (same sizes, `hz-field`
 * hover and focus look, validation ring, falling back to the surrounding [HzFormField]) showing the chosen label, or
 * [placeholder] in `fg-subtle`, and a 16px chevron that turns over while open.
 *
 * The list opens 6 below in a tray (`hz-tray`, tray radius, 8 padding), at least as wide as the trigger: 36px rows
 * (10 padding, 8 gap) with the option's icon, label, description and a 14px check on the chosen one; groups under a
 * caps label; disabled rows at 45%. The highlighted row is raised like a keycap; the pointer highlights the row it is
 * over.
 *
 * Keyboard: Enter, Space and the arrows open it from the trigger, highlighting the chosen option; in the list the
 * arrows, Home and End move the highlight over enabled rows, typed characters jump to a matching label, Enter or Space
 * chooses, Escape or a click outside closes; focus returns to the trigger. [open] makes the open state controlled
 * (with [onOpenChange]); [state] renders hover or focused statically.
 */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun HzSelect(
    options: List<HzSelectOption>,
    value: String?,
    onValueChange: (String) -> Unit,
    modifier: Modifier = Modifier,
    open: Boolean? = null,
    onOpenChange: ((Boolean) -> Unit)? = null,
    placeholder: String? = null,
    size: HzSize = HzSize.Md,
    enabled: Boolean = true,
    validation: HzValidation? = null,
    state: HzControlState? = null,
    contentDescription: String? = null,
    interactionSource: MutableInteractionSource? = null,
) {
    val source = interactionSource ?: remember { MutableInteractionSource() }
    val c = HzTheme.colors
    val form = LocalHzFormField.current
    val lines = remember(options) { selectLines(options) }
    val chosen = options.firstOrNull { it.value == value }
    var innerOpen by remember { mutableStateOf(false) }
    val isOpen = enabled && (open ?: innerOpen)
    var highlighted by remember { mutableStateOf<Int?>(null) }
    var triggerWidth by remember { mutableIntStateOf(0) }
    val trigger = remember { FocusRequester() }
    val look = hzLook(source, state, enabled).let { if (isOpen) it.copy(hovered = false, focused = false) else it }

    fun setOpen(v: Boolean) {
        if (open == null) innerOpen = v
        onOpenChange?.invoke(v)
    }
    fun enabledIndex(from: Int, step: Int): Int? {
        var i = from
        while (i in lines.indices) {
            val line = lines[i]
            if (line is SelectLine.Option && !line.option.disabled) return i
            i += step
        }
        return null
    }
    fun openFromKeyboard() {
        val current = lines.indexOfFirst { it is SelectLine.Option && it.option.value == value && !it.option.disabled }
        highlighted = if (current >= 0) current else enabledIndex(0, 1)
        setOpen(true)
    }
    fun close() {
        highlighted = null
        setOpen(false)
        trigger.requestFocus()
    }
    fun choose(i: Int) {
        val o = (lines[i] as SelectLine.Option).option
        if (o.disabled) return
        if (o.value != value) onValueChange(o.value)
        close()
    }

    val shape = RoundedCornerShape(HzTheme.radius.field)
    val name = contentDescription ?: form?.label
    Box(modifier.fillMaxWidth()) {
        Row(
            Modifier
                .fillMaxWidth()
                .hzFieldLook(look, validation ?: form?.validation ?: HzValidation.None, enabled, shape)
                .height(hzFieldHeight(size))
                .onSizeChanged { triggerWidth = it.width }
                .focusRequester(trigger)
                .onPreviewKeyEvent { e ->
                    if (!enabled || isOpen || e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                    when (e.key) {
                        Key.Enter, Key.NumPadEnter, Key.Spacebar, Key.DirectionDown, Key.DirectionUp -> {
                            openFromKeyboard()
                            true
                        }
                        else -> false
                    }
                }
                .hoverable(source, enabled)
                .focusable(enabled, source)
                .pointerInput(enabled, isOpen) {
                    if (enabled) {
                        detectTapGestures(onPress = { trigger.requestFocus() }) {
                            highlighted = null
                            setOpen(!isOpen)
                        }
                    }
                }
                .semantics {
                    role = Role.DropdownList
                    if (name != null) this.contentDescription = name
                    if (!enabled) disabled()
                    onClick { if (enabled) openFromKeyboard(); enabled }
                }
                .padding(horizontal = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzText(
                chosen?.label ?: placeholder.orEmpty(),
                Modifier.weight(1f).testTag(HzTags.Item),
                step = HzType.md,
                color = if (chosen != null) c.fg else c.fgSubtle,
                maxLines = 1,
            )
            HzIcon(
                HzIcons.ChevronDown,
                Modifier.testTag(HzTags.Item).rotate(if (isOpen) 180f else 0f),
                size = 16.dp,
                color = c.fgSubtle,
            )
        }
        if (isOpen) {
            HzAnchoredPopup(onDismiss = ::close, sideOffset = 6.dp, collisionPadding = 10.dp) {
                SelectList(
                    lines = lines,
                    value = value,
                    minWidth = with(LocalDensity.current) { triggerWidth.toDp() },
                    highlighted = highlighted,
                    onHighlight = { highlighted = it },
                    onChoose = ::choose,
                    onClose = ::close,
                    move = { step ->
                        val h = highlighted
                        highlighted = when {
                            h == null -> if (step > 0) enabledIndex(0, 1) else enabledIndex(lines.lastIndex, -1)
                            else -> enabledIndex(h + step, step) ?: h
                        }
                    },
                    jump = { first -> highlighted = if (first) enabledIndex(0, 1) else enabledIndex(lines.lastIndex, -1) },
                )
            }
        }
    }
}

/** The open list: tray, rows, keyboard (arrows, Home/End, typeahead, Enter/Space, Escape). */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
private fun SelectList(
    lines: List<SelectLine>,
    value: String?,
    minWidth: androidx.compose.ui.unit.Dp,
    highlighted: Int?,
    onHighlight: (Int?) -> Unit,
    onChoose: (Int) -> Unit,
    onClose: () -> Unit,
    move: (Int) -> Unit,
    jump: (first: Boolean) -> Unit,
) {
    val focus = remember { FocusRequester() }
    var typed by remember { mutableStateOf("") }
    var typedAt by remember { mutableStateOf(0L) }
    LaunchedEffect(Unit) {
        withFrameNanos { } // focus targets attach with the first frame's layout
        focus.requestFocus()
    }

    fun typeahead(e: KeyEvent): Boolean {
        val cp = e.utf16CodePoint
        if (cp <= ' '.code || e.isCtrlPressed || e.isMetaPressed || e.isAltPressed) return false
        val now = System.currentTimeMillis()
        typed = (if (now - typedAt > TYPEAHEAD_MS) "" else typed) + cp.toChar()
        typedAt = now
        val start = (highlighted ?: -1) + if (typed.length == 1) 1 else 0
        val order = lines.indices.map { (start.coerceAtLeast(0) + it) % lines.size }
        val hit = order.firstOrNull { i ->
            val line = lines[i]
            line is SelectLine.Option && !line.option.disabled && line.option.label.startsWith(typed, ignoreCase = true)
        }
        if (hit != null) onHighlight(hit)
        return true
    }

    Column(
        Modifier
            .testTag(HzTags.Tray)
            .widthIn(min = minWidth)
            .width(IntrinsicSize.Max)
            .hzOverlayPopIn()
            .hzDepth(HzTheme.shadows.tray, RoundedCornerShape(HzTheme.radius.tray), HzTheme.gradients.tray)
            .focusRequester(focus)
            .focusable()
            .onKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown) return@onKeyEvent false
                when (e.key) {
                    Key.DirectionDown -> move(1)
                    Key.DirectionUp -> move(-1)
                    Key.MoveHome -> jump(true)
                    Key.MoveEnd -> jump(false)
                    Key.Enter, Key.NumPadEnter, Key.Spacebar -> highlighted?.let(onChoose)
                    Key.Escape -> onClose()
                    Key.Tab -> Unit
                    else -> return@onKeyEvent typeahead(e)
                }
                true
            }
            .onPointerEvent(PointerEventType.Exit) { onHighlight(null) }
            .verticalScroll(rememberScrollState())
            .padding(HzTheme.trayPad),
    ) {
        lines.forEachIndexed { i, line ->
            when (line) {
                is SelectLine.Label -> HzCaps(line.name, Modifier.padding(start = 10.dp, end = 10.dp, top = 8.dp, bottom = 4.dp))
                is SelectLine.Option -> SelectRow(
                    option = line.option,
                    chosen = line.option.value == value,
                    highlighted = highlighted == i,
                    onHover = { if (!line.option.disabled) onHighlight(i) },
                    onClick = { onChoose(i) },
                )
            }
        }
    }
}

/** One 36px option row (web `OPTION`): raised like a keycap while highlighted, 45% while disabled. */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
private fun SelectRow(option: HzSelectOption, chosen: Boolean, highlighted: Boolean, onHover: () -> Unit, onClick: () -> Unit) {
    val c = HzTheme.colors
    val shape = RoundedCornerShape(HzTheme.radius.key)
    Row(
        Modifier
            .fillMaxWidth()
            .testTag(HzTags.Key)
            .hzOpacity(if (option.disabled) 0.45f else 1f)
            .then(if (highlighted) Modifier.hzDepth(HzTheme.shadows.key, shape, HzTheme.gradients.key) else Modifier)
            .height(HzTheme.sizes.listRow)
            .hzCursor(if (option.disabled) HzCursor.NotAllowed else HzCursor.Default)
            .onPointerEvent(PointerEventType.Move) { onHover() }
            .onPointerEvent(PointerEventType.Enter) { onHover() }
            .pointerInput(option.disabled) { if (!option.disabled) detectTapGestures { onClick() } }
            .semantics {
                selected = chosen
                if (option.disabled) disabled()
                onClick { onClick(); !option.disabled }
            }
            .padding(horizontal = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (option.icon != null) HzIcon(option.icon, Modifier.testTag(HzTags.Item), size = 16.dp, color = c.fgSubtle)
        HzText(option.label, Modifier.testTag(HzTags.Item), step = HzType.md, color = c.fg, maxLines = 1)
        if (option.description != null) {
            HzText(option.description, Modifier.testTag(HzTags.Item), step = HzType.sm, color = c.fgSubtle, maxLines = 1)
        }
        Spacer(Modifier.weight(1f))
        if (chosen) HzIcon(HzIcons.Check, Modifier.testTag(HzTags.Item), size = 14.dp, color = c.fg)
    }
}
