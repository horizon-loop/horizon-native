package com.horizonloop.a2ui.desktop

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.draganddrop.dragAndDropTarget
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draganddrop.DragAndDropEvent
import androidx.compose.ui.draganddrop.DragAndDropTarget
import androidx.compose.ui.draganddrop.DragData
import androidx.compose.ui.draganddrop.dragData
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.a2ui.A2uiComponentScope
import com.horizonloop.a2ui.A2uiIcons
import com.horizonloop.a2ui.A2uiView
import com.horizonloop.a2ui.HzChild
import com.horizonloop.a2ui.HzProps
import com.horizonloop.desktop.HzAvatar
import com.horizonloop.desktop.HzAvatarSize
import com.horizonloop.desktop.HzAvatarStatus
import com.horizonloop.desktop.HzBadge
import com.horizonloop.desktop.HzBadgeSize
import com.horizonloop.desktop.HzBadgeVariant
import com.horizonloop.desktop.HzButton
import com.horizonloop.desktop.HzButtonGroup
import com.horizonloop.desktop.HzButtonVariant
import com.horizonloop.desktop.HzCursor
import com.horizonloop.desktop.HzFormField
import com.horizonloop.desktop.HzFormFieldOrientation
import com.horizonloop.desktop.HzGroupButton
import com.horizonloop.desktop.HzIcon
import com.horizonloop.desktop.HzIconButton
import com.horizonloop.desktop.HzIcons
import com.horizonloop.desktop.HzLook
import com.horizonloop.desktop.HzOrientation
import com.horizonloop.desktop.HzRadioGroup
import com.horizonloop.desktop.HzRadioOption
import com.horizonloop.desktop.HzSegmentedControl
import com.horizonloop.desktop.HzSegmentedOption
import com.horizonloop.desktop.HzSelect
import com.horizonloop.desktop.HzSelectOption
import com.horizonloop.desktop.HzSize
import com.horizonloop.desktop.HzStatusPill
import com.horizonloop.desktop.HzStatusPillStatus
import com.horizonloop.desktop.HzSwitch
import com.horizonloop.desktop.HzSwitchSize
import com.horizonloop.desktop.HzText
import com.horizonloop.desktop.HzTextField
import com.horizonloop.desktop.HzTheme
import com.horizonloop.desktop.HzTone
import com.horizonloop.desktop.HzTray
import com.horizonloop.desktop.HzTrayPadding
import com.horizonloop.desktop.HzTrayRadius
import com.horizonloop.desktop.HzType
import com.horizonloop.desktop.HzValidation
import com.horizonloop.desktop.hzCatIndex
import com.horizonloop.desktop.hzCursor
import com.horizonloop.desktop.hzDepth
import com.horizonloop.desktop.hzFocusRing
import com.horizonloop.desktop.hzInitials
import com.horizonloop.desktop.hzLook
import com.horizonloop.desktop.hzOpacity
import com.horizonloop.desktop.hzTextStyle
import com.horizonloop.desktop.hzWebBaseline
import com.horizonloop.desktop.tokens.HzDesktopTokens as T
import com.horizonloop.desktop.tokens.HzTextStep
import java.awt.FileDialog
import java.awt.Frame
import java.io.File
import java.net.URI
import java.nio.file.Files
import java.util.Locale
import kotlin.math.max
import kotlin.math.pow
import kotlin.math.roundToLong

// The HorizonUI layout and action components, inputs, labels and people drawn with Horizon Desktop, mapped as the
// web renderer (views.tsx) maps them onto the web library: Tray, IconButton, ButtonGroup, SegmentedControl, Link,
// FormField, TextArea, NumberField, RadioGroup, Switch, Select, TagInput, FileDrop, Badge, Tag, ResourceChip, Avatar,
// AvatarStack, StatusPill. Inputs write the user's value to the bound path (a literal keeps it as view state) and
// show failing `@checks` under them, as the web's A2UI `Field`.

private fun view(v: A2uiView): A2uiView = v

internal object DesktopInputs {
    val views: Map<String, A2uiView> = mapOf(
        // Layout and actions
        "Tray" to view { p, m -> TrayView(p, m) },
        "IconButton" to view { p, m -> IconButtonView(p, m) },
        "ButtonGroup" to view { p, m -> ButtonGroupView(p, m) },
        "SegmentedControl" to view { p, m -> SegmentedControlView(p, m) },
        "Link" to view { p, m -> LinkView(p, m) },
        // Inputs
        "FormField" to view { p, m -> FormFieldView(p, m) },
        "TextArea" to view { p, m -> Field(null, p, m.fillMaxWidth()) { TextAreaView(p) } },
        "NumberField" to view { p, m -> Field(null, p, m.fillMaxWidth()) { NumberFieldView(p) } },
        "RadioGroup" to view { p, m -> Field(null, p, m) { RadioGroupView(p) } },
        "Switch" to view { p, m -> Field(null, p, m) { SwitchView(p) } },
        "Select" to view { p, m -> Field(null, p, m.fillMaxWidth()) { SelectView(p) } },
        "TagInput" to view { p, m -> Field(null, p, m.fillMaxWidth()) { TagInputView(p) } },
        "FileDrop" to view { p, m -> FileDropView(p, m) },
        // Labels and people
        "Badge" to view { p, m -> BadgeView(p, m) },
        "Tag" to view { p, m -> TagView(p, m) },
        "ResourceChip" to view { p, m -> ResourceChipView(p, m) },
        "Avatar" to view { p, m -> AvatarView(p, m) },
        "AvatarStack" to view { p, m -> AvatarStackView(p, m) },
        "StatusPill" to view { p, m -> StatusPillView(p, m) },
    )

    /** What stands in where Horizon Desktop has no counterpart. */
    val substitutes: Map<String, String> = mapOf(
        "ButtonGroup" to "HzButtonGroup when every child is a labelled Button; otherwise the children in a row (attached: 1px overlap)",
        "Link" to "accent (or muted) text, underlined on hover, with the external-link glyph (no Horizon Desktop link)",
        "TextArea" to "the hz-field well around a multi-line input (no Horizon Desktop text area)",
        "NumberField" to "HzTextField with the unit and stacked stepper chevrons as its trailing content (no Horizon Desktop number field)",
        "TagInput" to "removable tag chips and a bare text field in the hz-field well; suggestions as small soft HzButtons while focused",
        "FileDrop" to "a dashed drop zone taking dropped files, a FileDialog browse and an accent progress line",
        "Tag" to "a hover-2 capsule with a categorical dot, a glyph and a remove key",
        "ResourceChip" to "a keycap chip with a categorical monogram tile (or the avatarUrl image)",
        "Avatar" to "HzAvatar; `src` loads into its image over the initials",
        "AvatarStack" to "overlapping HzAvatars ringed in the surface colour and a +N counter",
    )
}

/* ------------------------------------------------------------------------------------------------ helpers */

/** `cat-1` … `cat-8` (cat-2 when absent or unknown). */
@Composable
internal fun a2uiCategory(name: String?): Color {
    val c = HzTheme.colors
    val all = listOf(c.cat1, c.cat2, c.cat3, c.cat4, c.cat5, c.cat6, c.cat7, c.cat8)
    val index = name?.removePrefix("cat-")?.toIntOrNull() ?: 2
    return all[index.coerceIn(1, 8) - 1]
}

private fun controlSize(name: String?): HzSize = when (name) {
    "sm" -> HzSize.Sm
    "lg" -> HzSize.Lg
    else -> HzSize.Md
}

private fun tone(name: String?): HzTone? = when (name) {
    "accent" -> HzTone.Accent
    "danger" -> HzTone.Danger
    "ai" -> HzTone.Ai
    "warning" -> HzTone.Warning
    "success" -> HzTone.Success
    "neutral", "ink" -> HzTone.Neutral
    "info" -> HzTone.Info
    else -> null
}

private fun avatarSize(px: Double?): HzAvatarSize = when (px?.toInt()) {
    16 -> HzAvatarSize.S16
    20 -> HzAvatarSize.S20
    32 -> HzAvatarSize.S32
    40 -> HzAvatarSize.S40
    else -> HzAvatarSize.S24
}

/** The web's `safeUrl` plus local files (as the Basic Catalog Image): what an image may load. */
private fun imageUrl(url: String?): String? = url?.trim()?.takeIf { DesktopImages.isLoadable(it) }

/** A `List<Map>` prop's objects. */
private fun HzProps.items(key: String): List<Map<*, *>> = list(key).filterIsInstance<Map<*, *>>()

private fun Map<*, *>.str(key: String): String? = this[key]?.toString()

private fun Map<*, *>.flag(key: String): Boolean = this[key] == true

/** The `hz-key` keycap on [shape]: key gradient and shadow, hover tint, the sunk face while pressed, focus ring. */
@Composable
private fun Modifier.keycap(look: HzLook, shape: Shape): Modifier {
    val c = HzTheme.colors
    val d = HzTheme.shadows
    return this
        .hzFocusRing(look.focused, shape, c.focusRing)
        .then(
            if (look.pressed) Modifier.hzDepth(d.keyDown, shape, c.keyDown)
            else Modifier.hzDepth(d.key, shape, HzTheme.gradients.key, if (look.hovered) c.hover else null),
        )
}

private val REST = HzLook(hovered = false, pressed = false, focused = false)

/* ------------------------------------------------------------------------------------------------ layout and actions */

@Composable
private fun A2uiComponentScope.TrayView(p: HzProps, m: Modifier) {
    HzTray(
        m,
        padding = if (p.string("padding") == "sm") HzTrayPadding.Sm else HzTrayPadding.Md,
        radius = when (p.string("radius")) {
            "key" -> HzTrayRadius.Key
            "full" -> HzTrayRadius.Full
            else -> HzTrayRadius.Tray
        },
    ) {
        p.children().forEach { HzChild(it) }
    }
}

private fun iconButtonVariant(name: String?): HzButtonVariant = when (name) {
    "secondary" -> HzButtonVariant.Secondary
    "ai" -> HzButtonVariant.Ai
    else -> HzButtonVariant.Ghost
}

@Composable
private fun A2uiComponentScope.IconButtonView(p: HzProps, m: Modifier) {
    HzIconButton(
        a2uiHzIcon(p.string("icon")) ?: HzIcons.Help,
        p.text("label"),
        { p.perform("onClick") },
        m,
        variant = iconButtonVariant(p.string("variant")),
        size = controlSize(p.string("size")),
        enabled = !p.flag("disabled"),
        loading = p.flag("loading"),
        selected = p.flag("selected"),
        tooltip = p.bool("tooltip") ?: true,
    )
}

private fun buttonVariant(name: String?): HzButtonVariant = when (name) {
    "borderless", "ghost" -> HzButtonVariant.Ghost
    "primary" -> HzButtonVariant.Primary
    "accent" -> HzButtonVariant.Accent
    "soft" -> HzButtonVariant.Soft
    "danger" -> HzButtonVariant.Danger
    "ai" -> HzButtonVariant.Ai
    else -> HzButtonVariant.Secondary
}

/**
 * ButtonGroup: HzButtonGroup over the children when every one is a labelled Button (each fires its own `action`);
 * any other child (an IconButton, a Row) is drawn as itself in a row with the group's spacing.
 */
@Composable
private fun A2uiComponentScope.ButtonGroupView(p: HzProps, m: Modifier) {
    val attached = p.flag("attached")
    val children = p.children()
    val buttons = children.map { child ->
        val props = peek(child)?.takeIf { it.component == "Button" } ?: return@map null
        val text = props.string("label")?.takeIf { it.isNotEmpty() } ?: label(child) ?: return@map null
        HzGroupButton(
            text,
            { props.perform("action") },
            variant = buttonVariant(props.string("variant")),
            enabled = !props.flag("disabled") && props.valid,
            leading = a2uiHzIcon(props.string("leading")),
        )
    }
    if (children.isNotEmpty() && buttons.all { it != null }) {
        HzButtonGroup(buttons.filterNotNull(), m, attached = attached)
    } else {
        Row(
            m,
            horizontalArrangement = Arrangement.spacedBy(if (attached) (-1).dp else T.Space.s8),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            children.forEach { HzChild(it) }
        }
    }
}

@Composable
private fun A2uiComponentScope.SegmentedControlView(p: HzProps, m: Modifier) {
    val options = p.items("options").map { o ->
        HzSegmentedOption(o.str("value").orEmpty(), o.str("label").orEmpty(), a2uiHzIcon(o.str("icon")), enabled = !o.flag("disabled"))
    }
    HzSegmentedControl(
        options,
        p.string("value").orEmpty(),
        { p.write("value", it) },
        m,
        size = controlSize(p.string("size")),
        enabled = !p.flag("disabled"),
    )
}

/** Link: md text in accent (muted: fg-muted, fg on hover), underlined on hover, opening `href` (http(s), mailto). */
@Composable
private fun A2uiComponentScope.LinkView(p: HzProps, m: Modifier) {
    val c = HzTheme.colors
    val uri = LocalUriHandler.current
    val href = p.string("href")?.trim()?.takeIf { SAFE_LINK.containsMatchIn(it) }
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val muted = p.flag("muted")
    val color = when {
        muted && look.hovered -> c.fg
        muted -> c.fgMuted
        else -> c.accentFg
    }
    Row(
        m
            .hzFocusRing(look.focused, RoundedCornerShape(HzTheme.radius.chip), c.focusRing)
            .clickable(source, null, enabled = href != null, role = Role.Button) {
                if (href != null) (session.openUrl ?: uri::openUri)(href)
            }
            .hzCursor(if (href != null) HzCursor.Pointer else HzCursor.Default),
        horizontalArrangement = Arrangement.spacedBy(T.Space.s4),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        val style = hzTextStyle(HzType.md, color = color).copy(textDecoration = if (look.hovered) TextDecoration.Underline else null)
        androidx.compose.foundation.text.BasicText(p.text("label"), Modifier.hzWebBaseline(style), style = style)
        if (p.flag("external")) HzIcon(HzIcons.ExternalLink, size = 14.dp, color = color)
    }
}

private val SAFE_LINK = Regex("^(https?:|mailto:)", RegexOption.IGNORE_CASE)

/* ------------------------------------------------------------------------------------------------ inputs */

private fun validation(name: String?): HzValidation = when (name) {
    "error" -> HzValidation.Error
    "warning" -> HzValidation.Warning
    "success" -> HzValidation.Success
    else -> HzValidation.None
}

@Composable
private fun A2uiComponentScope.FormFieldView(p: HzProps, m: Modifier) {
    val child = p.child("child")
    HzFormField(
        m.fillMaxWidth(),
        label = p.string("label")?.takeIf { it.isNotEmpty() },
        hint = p.string("hint")?.takeIf { it.isNotEmpty() },
        message = p.string("message")?.takeIf { it.isNotEmpty() },
        validation = validation(p.string("validation")),
        required = p.flag("required"),
        orientation = if (p.string("orientation") == "horizontal") HzFormFieldOrientation.Horizontal else HzFormFieldOrientation.Vertical,
    ) {
        if (child != null) HzChild(child, Modifier.fillMaxWidth())
    }
}

/** TextArea: the hz-field well around a multi-line input, `minRows` tall, growing to `maxRows` unless `autoGrow` is off. */
@Composable
private fun A2uiComponentScope.TextAreaView(p: HzProps) {
    val c = HzTheme.colors
    val enabled = !p.flag("disabled")
    val text = rememberBoundText(p.text("value")) { p.write("value", it) }
    val minRows = (p.number("minRows")?.toInt() ?: 3).coerceAtLeast(1)
    val maxRows = if (p.bool("autoGrow") == false) minRows else (p.number("maxRows")?.toInt() ?: 12).coerceAtLeast(minRows)
    val mono = p.flag("mono")
    val placeholder = p.string("placeholder")
    val source = remember { MutableInteractionSource() }
    val style = hzTextStyle(HzType.md, color = c.fg, mono = mono)
    FieldWell(source, p.error() != null, enabled, Modifier.fillMaxWidth()) {
        BasicTextField(
            text, Modifier.fillMaxWidth(), enabled = enabled, textStyle = style, interactionSource = source,
            lineLimits = TextFieldLineLimits.MultiLine(minRows, maxRows), cursorBrush = SolidColor(c.fg),
            decorator = { inner ->
                Box {
                    if (text.text.isEmpty() && placeholder != null) HzText(placeholder, step = HzType.md, color = c.fgSubtle, mono = mono)
                    Box(Modifier.hzWebBaseline(style)) { inner() }
                }
            },
        )
    }
}

/** The number of decimals [step] has (0.25 → 2). */
private fun decimals(step: Double): Int {
    val text = step.toBigDecimal().stripTrailingZeros().toPlainString()
    return text.substringAfter('.', "").length
}

private fun formatNumber(value: Double, step: Double): String {
    val d = decimals(step)
    return if (d == 0 && value == value.roundToLong().toDouble()) value.roundToLong().toString()
    else String.format(Locale.ROOT, "%.${max(d, 1)}f", value)
}

/**
 * NumberField: HzTextField with the unit and stacked stepper chevrons; Enter or leaving the field commits the typed
 * value, the chevrons step; values round to `step`'s decimals and clamp to `min` … `max` (web defaults 0 and 100).
 */
@Composable
private fun A2uiComponentScope.NumberFieldView(p: HzProps) {
    val c = HzTheme.colors
    val low = p.number("min") ?: 0.0
    val high = max(p.number("max") ?: 100.0, low)
    val step = p.number("step")?.takeIf { it > 0 } ?: 1.0
    val value = p.number("value") ?: low
    val enabled = !p.flag("disabled")
    val factor = 10.0.pow(decimals(step))
    val clamp = { n: Double -> ((n * factor).roundToLong() / factor).coerceIn(low, high) }
    val shown = formatNumber(value, step)
    val text = remember { TextFieldState(shown) }
    LaunchedEffect(shown) { if (text.text.toString() != shown) text.setTextAndPlaceCursorAtEnd(shown) }
    val set = { n: Double ->
        val next = clamp(n)
        if (next != value) p.write("value", next)
        text.setTextAndPlaceCursorAtEnd(formatNumber(next, step))
    }
    val commit = {
        val typed = text.text.toString().trim().toDoubleOrNull()
        if (typed != null) set(typed) else text.setTextAndPlaceCursorAtEnd(shown)
    }
    var focused by remember { mutableStateOf(false) }
    HzTextField(
        text,
        Modifier
            .fillMaxWidth()
            .onFocusChanged {
                if (focused && !it.hasFocus) commit()
                focused = it.hasFocus
            }
            .onPreviewKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                when (e.key) {
                    Key.Enter, Key.NumPadEnter -> { commit(); true }
                    Key.DirectionUp -> { set(value + step); true }
                    Key.DirectionDown -> { set(value - step); true }
                    else -> false
                }
            },
        size = controlSize(p.string("size")),
        enabled = enabled,
        validation = if (p.error() != null) HzValidation.Error else null,
        mono = p.flag("mono"),
        contentDescription = p.accessibility.label,
        trailing = {
            Row(horizontalArrangement = Arrangement.spacedBy(T.Space.s6), verticalAlignment = Alignment.CenterVertically) {
                p.string("unit")?.takeIf { it.isNotEmpty() }?.let { HzText(it, step = HzType.sm, color = c.fgSubtle, maxLines = 1) }
                Column(Modifier.offset(x = T.Space.s6)) {
                    StepChevron(HzIcons.ChevronUp, "Increase", enabled && value < high) { set(value + step) }
                    StepChevron(HzIcons.ChevronDown, "Decrease", enabled && value > low) { set(value - step) }
                }
            }
        },
    )
}

@Composable
private fun StepChevron(icon: HzIcon, label: String, enabled: Boolean, onClick: () -> Unit) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val hovered by source.collectIsHoveredAsState()
    Box(
        Modifier
            .size(20.dp, 14.dp)
            .hzOpacity(if (enabled) 1f else 0.45f)
            .background(if (hovered && enabled) c.hover else Color.Transparent, RoundedCornerShape(HzTheme.radius.chip))
            .semantics { contentDescription = label }
            .clickable(source, null, enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        HzIcon(icon, size = 12.dp, color = if (hovered) c.fg else c.fgSubtle)
    }
}

@Composable
private fun A2uiComponentScope.SwitchView(p: HzProps) {
    HzSwitch(
        p.flag("checked"),
        { p.write("checked", it) },
        label = p.string("label")?.takeIf { it.isNotEmpty() },
        size = if (p.string("size") == "sm") HzSwitchSize.Sm else HzSwitchSize.Md,
        enabled = !p.flag("disabled"),
        contentDescription = p.string("label") ?: p.accessibility.label,
    )
}

@Composable
private fun A2uiComponentScope.SelectView(p: HzProps) {
    val options = p.items("options").map { o ->
        HzSelectOption(
            o.str("value").orEmpty(), o.str("label") ?: o.str("value").orEmpty(),
            icon = a2uiHzIcon(o.str("icon")),
            description = o.str("description"),
            disabled = o.flag("disabled"),
            group = o.str("group"),
        )
    }
    HzSelect(
        options,
        p.string("value")?.takeIf { it.isNotEmpty() },
        { p.write("value", it) },
        Modifier.fillMaxWidth(),
        placeholder = p.string("placeholder"),
        size = controlSize(p.string("size")),
        enabled = !p.flag("disabled"),
        validation = if (p.error() != null) HzValidation.Error else null,
        contentDescription = p.accessibility.label,
    )
}

/** RadioGroup: HzRadioGroup, vertical or wrapping (`orientation`). */
@Composable
private fun A2uiComponentScope.RadioGroupView(p: HzProps) {
    HzRadioGroup(
        p.items("options").map { o ->
            val value = o.str("value").orEmpty()
            HzRadioOption(value, o.str("label") ?: value, o.str("description"), enabled = !o.flag("disabled"))
        },
        p.string("value"),
        { p.write("value", it) },
        orientation = if (p.string("orientation") == "horizontal") HzOrientation.Horizontal else HzOrientation.Vertical,
        enabled = !p.flag("disabled"),
        contentDescription = p.accessibility.label,
    )
}

/**
 * TagInput: removable tags and a bare text field in the hz-field well; Enter or a comma adds (trimmed, no duplicates
 * ignoring case, up to `max`), Backspace on an empty field removes the last tag. While the field is focused, the
 * unused suggestions matching the typed text show under it as small soft buttons.
 */
@Composable
private fun A2uiComponentScope.TagInputView(p: HzProps) {
    val c = HzTheme.colors
    val tags = p.stringList("value").orEmpty()
    val limit = p.number("max")?.toInt()
    val disabled = p.flag("disabled")
    val full = limit != null && tags.size >= limit
    val draft = remember { TextFieldState() }
    val source = remember { MutableInteractionSource() }
    val focused by source.collectIsFocusedAsState()
    val taken = { tag: String -> tags.any { it.equals(tag, ignoreCase = true) } }
    val add = { raw: String ->
        val tag = raw.trim().trim(',').trim()
        draft.clearText()
        if (tag.isNotEmpty() && !full && !taken(tag)) p.write("value", tags + tag)
    }
    val addLatest by rememberUpdatedState(add)
    LaunchedEffect(draft) {
        snapshotFlow { draft.text.toString() }.collect { if (it.endsWith(",")) addLatest(it) }
    }
    val query = draft.text.toString().trim()
    val offered = if (full || disabled) emptyList()
    else p.stringList("suggestions").orEmpty().filter { !taken(it) && it.contains(query, ignoreCase = true) }
    val style = hzTextStyle(HzType.md, color = c.fg)
    val placeholder = if (tags.isEmpty()) p.string("placeholder") ?: "Add tag…" else ""
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(T.Space.s6)) {
        FieldWell(source, p.error() != null, !disabled, Modifier.fillMaxWidth().heightIn(min = HzTheme.sizes.field)) {
            @OptIn(ExperimentalLayoutApi::class)
            FlowRow(
                Modifier.align(Alignment.CenterStart),
                horizontalArrangement = Arrangement.spacedBy(T.Space.s6),
                verticalArrangement = Arrangement.spacedBy(T.Space.s6),
            ) {
                tags.forEach { tag ->
                    TagChip(tag, onRemove = if (disabled) null else ({ p.write("value", tags - tag) }))
                }
                BasicTextField(
                    draft,
                    Modifier
                        .align(Alignment.CenterVertically)
                        .widthIn(min = 64.dp, max = 200.dp)
                        .semantics { contentDescription = p.accessibility.label ?: "Tags" }
                        .onPreviewKeyEvent { e ->
                            if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                            when {
                                e.key == Key.Enter || e.key == Key.NumPadEnter -> { add(draft.text.toString()); true }
                                e.key == Key.Backspace && draft.text.isEmpty() && tags.isNotEmpty() -> {
                                    p.write("value", tags.dropLast(1)); true
                                }
                                else -> false
                            }
                        },
                    enabled = !disabled && !full,
                    textStyle = style,
                    lineLimits = TextFieldLineLimits.SingleLine,
                    interactionSource = source,
                    cursorBrush = SolidColor(c.fg),
                    decorator = { inner ->
                        Box {
                            if (draft.text.isEmpty()) HzText(placeholder, step = HzType.md, color = c.fgSubtle, maxLines = 1)
                            Box(Modifier.hzWebBaseline(style)) { inner() }
                        }
                    },
                )
            }
        }
        if (focused && offered.isNotEmpty()) {
            @OptIn(ExperimentalLayoutApi::class)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(T.Space.s6), verticalArrangement = Arrangement.spacedBy(T.Space.s6)) {
                offered.forEach { suggestion ->
                    HzButton(
                        // Not focusable, as the web tray (mousedown keeps the input's focus): the field stays open.
                        suggestion, { add(suggestion) }, Modifier.focusProperties { canFocus = false },
                        variant = HzButtonVariant.Soft, size = HzSize.Sm,
                        leading = { HzIcon(HzIcons.Plus) },
                    )
                }
            }
        }
    }
}

/**
 * FileDrop: a dashed zone (idle, dragging, uploading with an accent progress line, done, error). Dropped files or a
 * click to browse (a FileDialog filtered by `accept`) fire `onFiles` with `files`: name, size, type.
 */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
private fun A2uiComponentScope.FileDropView(p: HzProps, m: Modifier) {
    val c = HzTheme.colors
    val status = p.string("status") ?: "idle"
    val disabled = p.flag("disabled")
    val locked = disabled || status == "uploading"
    val multiple = p.flag("multiple")
    val accept = p.string("accept")
    var targeted by remember { mutableStateOf(false) }
    val shown = if (targeted && status == "idle" && !disabled) "dragging" else status
    val send = { files: List<File> -> fileDropItem(files, multiple)?.let { p.perform("onFiles", it) } }
    val sendLatest by rememberUpdatedState(send)
    val lockedLatest by rememberUpdatedState(locked)
    val target = remember {
        object : DragAndDropTarget {
            override fun onEntered(event: DragAndDropEvent) { targeted = true }
            override fun onExited(event: DragAndDropEvent) { targeted = false }
            override fun onEnded(event: DragAndDropEvent) { targeted = false }
            override fun onDrop(event: DragAndDropEvent): Boolean {
                targeted = false
                if (lockedLatest) return false
                val files = (event.dragData() as? DragData.FilesList)?.readFiles().orEmpty()
                    .mapNotNull { runCatching { File(URI(it)) }.getOrNull() }
                sendLatest(files)
                return files.isNotEmpty()
            }
        }
    }
    val (fill, border, iconColor) = when (shown) {
        "dragging" -> Triple(c.accentTint, c.accent, c.accent)
        "uploading" -> Triple(c.inset, c.lineStrong, c.fgSubtle)
        "done" -> Triple(c.successTint, c.success, c.successFg)
        "error" -> Triple(c.dangerTint, c.danger, c.dangerFg)
        else -> Triple(Color.Transparent, c.lineStrong, c.fgSubtle)
    }
    val cardRadius = HzTheme.radius.card
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val title = p.string("title")?.takeIf { it.isNotEmpty() }
    Box(
        m
            .fillMaxWidth()
            .hzOpacity(if (disabled) 0.45f else 1f)
            .clip(shape)
            .background(fill)
            .drawBehind {
                val w = 1.dp.toPx()
                drawRoundRect(
                    border, Offset(w / 2, w / 2), Size(size.width - w, size.height - w), CornerRadius(cardRadius.toPx()),
                    style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))),
                )
            }
            .dragAndDropTarget({ !lockedLatest && it.dragData() is DragData.FilesList }, target)
            .semantics { contentDescription = title ?: "Upload files" }
            .clickable(enabled = !locked, role = Role.Button) { browseFiles(accept, multiple)?.let(send) }
            .hzCursor(if (locked) HzCursor.Default else HzCursor.Pointer),
    ) {
        Column(
            Modifier.fillMaxWidth().padding(horizontal = T.Space.s16, vertical = T.Space.s24),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(T.Space.s4),
        ) {
            HzIcon(
                when (shown) {
                    "done" -> HzIcons.Success
                    "error" -> HzIcons.Error
                    else -> HzIcons.Upload
                },
                size = 20.dp, color = iconColor,
            )
            if (title != null) HzText(title, step = HzType.md, color = c.fg, weight = HzType.medium, align = TextAlign.Center)
            p.string("hint")?.takeIf { it.isNotEmpty() }?.let { HzText(it, step = HzType.sm, color = c.fgSubtle, align = TextAlign.Center) }
        }
        if (shown == "uploading") {
            val progress = ((p.number("progress") ?: 0.0) / 100).coerceIn(0.0, 1.0).toFloat()
            Box(Modifier.align(Alignment.BottomStart).fillMaxWidth().height(2.dp).background(c.lineSoft)) {
                Box(Modifier.fillMaxWidth(progress).fillMaxSize().background(c.accent))
            }
        }
    }
}

/** The `onFiles` item for dropped or picked [files] (the first one unless [multiple]); null when there are none. */
internal fun fileDropItem(files: List<File>, multiple: Boolean): Map<String, Any?>? {
    val chosen = if (multiple) files else files.take(1)
    return if (chosen.isEmpty()) null else mapOf("files" to chosen.map(::fileInfo))
}

/** A file as `onFiles` reports it (the web `File`'s name, size and MIME type). */
private fun fileInfo(file: File): Map<String, Any?> = mapOf(
    "name" to file.name,
    "size" to file.length(),
    "type" to (runCatching { Files.probeContentType(file.toPath()) }.getOrNull() ?: ""),
)

/** Whether [file] matches an `accept` entry (`.png`, `image/png`, `image/` wildcards); anything when empty. */
private fun accepts(accept: String?, file: File): Boolean {
    val entries = accept.orEmpty().split(',').map { it.trim().lowercase() }.filter { it.isNotEmpty() }
    if (entries.isEmpty()) return true
    val name = file.name.lowercase()
    val type = runCatching { Files.probeContentType(file.toPath()) }.getOrNull().orEmpty().lowercase()
    return entries.any { e ->
        when {
            e.startsWith(".") -> name.endsWith(e)
            e.endsWith("/*") -> type.startsWith(e.dropLast(1))
            else -> type == e
        }
    }
}

/** The platform's file dialog; null when cancelled (or headless). */
private fun browseFiles(accept: String?, multiple: Boolean): List<File>? {
    if (java.awt.GraphicsEnvironment.isHeadless()) return null
    val dialog = FileDialog(null as Frame?, "Choose files", FileDialog.LOAD)
    dialog.isMultipleMode = multiple
    dialog.setFilenameFilter { dir, name -> accepts(accept, File(dir, name)) }
    dialog.isVisible = true
    return dialog.files?.toList()?.takeIf { it.isNotEmpty() }
}

/* ------------------------------------------------------------------------------------------------ labels and people */

@Composable
private fun A2uiComponentScope.BadgeView(p: HzProps, m: Modifier) {
    HzBadge(
        p.text("label"),
        m,
        tone = tone(p.string("tone")) ?: HzTone.Accent,
        variant = when (p.string("variant")) {
            "solid" -> HzBadgeVariant.Solid
            "outline" -> HzBadgeVariant.Outline
            else -> HzBadgeVariant.Soft
        },
        size = if (p.string("size") == "sm") HzBadgeSize.Sm else HzBadgeSize.Md,
        icon = a2uiHzIcon(p.string("icon")),
    )
}

@Composable
private fun A2uiComponentScope.TagView(p: HzProps, m: Modifier) {
    TagChip(
        p.text("label"), m,
        color = p.string("color")?.let { a2uiCategory(it) },
        icon = a2uiHzIcon(p.string("icon")),
        onRemove = if (p.hasAction("onRemove")) ({ p.perform("onRemove") }) else null,
    )
}

/** The web `Tag`: a 22 high hover-2 capsule, sm muted text, a 6 categorical dot, 12 glyphs, a remove key. */
@Composable
private fun TagChip(
    label: String,
    modifier: Modifier = Modifier,
    color: Color? = null,
    icon: HzIcon? = null,
    onRemove: (() -> Unit)? = null,
) {
    val c = HzTheme.colors
    Row(
        modifier
            .height(22.dp)
            .background(c.hover2, CircleShape)
            .padding(start = T.Space.s10, end = if (onRemove != null) T.Space.s6 else T.Space.s10),
        horizontalArrangement = Arrangement.spacedBy(T.Space.s4),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (color != null) Box(Modifier.size(6.dp).background(color, CircleShape))
        if (icon != null) HzIcon(icon, size = 12.dp, color = c.fgMuted)
        HzText(label, step = HzType.sm, color = c.fgMuted, maxLines = 1)
        if (onRemove != null) {
            val source = remember { MutableInteractionSource() }
            val look = hzLook(source)
            Box(
                Modifier
                    .size(14.dp)
                    .hzFocusRing(look.focused, CircleShape, c.focusRing)
                    .semantics { contentDescription = "Remove $label" }
                    .clickable(source, null, role = Role.Button, onClick = onRemove)
                    .hzCursor(HzCursor.Pointer),
                contentAlignment = Alignment.Center,
            ) {
                HzIcon(HzIcons.Close, size = 12.dp, color = if (look.hovered) c.fg else c.fgSubtle)
            }
        }
    }
}

/** ResourceChip: a keycap capsule, a 20 categorical tile with the monogram (or the avatarUrl image) and the name. */
@Composable
private fun A2uiComponentScope.ResourceChipView(p: HzProps, m: Modifier) {
    val c = HzTheme.colors
    val name = p.text("name")
    val clickable = p.hasAction("onClick")
    val enabled = !p.flag("disabled")
    val source = remember { MutableInteractionSource() }
    val look = if (clickable) hzLook(source, enabled = enabled) else REST
    val image by rememberA2uiImage(imageUrl(p.string("avatarUrl")))
    val tile = RoundedCornerShape(HzTheme.radius.chip)
    Row(
        m
            .height(24.dp)
            .hzOpacity(if (enabled) 1f else 0.45f)
            .keycap(look, CircleShape)
            .then(
                if (clickable) Modifier.clickable(source, null, enabled = enabled, role = Role.Button) { p.perform("onClick") }
                    .hzCursor(if (enabled) HzCursor.Pointer else HzCursor.Default)
                else Modifier,
            )
            .padding(start = T.Space.s2, end = T.Space.s8),
        horizontalArrangement = Arrangement.spacedBy(T.Space.s6),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(20.dp).clip(tile).background(a2uiCategory(p.string("color") ?: "cat-2")), contentAlignment = Alignment.Center) {
            val bitmap = image
            if (bitmap != null) Image(bitmap, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            else HzText(
                p.string("monogram")?.takeIf { it.isNotEmpty() } ?: hzInitials(name),
                step = HzTextStep(9.sp, 9.sp), color = c.onFill, weight = HzType.semibold, maxLines = 1,
            )
        }
        HzText(name, step = HzType.sm, color = c.fg, maxLines = 1)
    }
}

@Composable
private fun AvatarFace(name: String, src: String?, size: HzAvatarSize, modifier: Modifier = Modifier, status: HzAvatarStatus? = null, bot: Boolean = false) {
    val image by rememberA2uiImage(imageUrl(src))
    val bitmap = image
    HzAvatar(name, modifier, size, status, bot, remember(bitmap) { bitmap?.let(::BitmapPainter) })
}

@Composable
private fun A2uiComponentScope.AvatarView(p: HzProps, m: Modifier) {
    AvatarFace(
        p.text("name"), p.string("src"), avatarSize(p.number("size")), m,
        status = when (p.string("status")) {
            "online" -> HzAvatarStatus.Online
            "busy" -> HzAvatarStatus.Busy
            "away" -> HzAvatarStatus.Away
            "offline" -> HzAvatarStatus.Offline
            else -> null
        },
        bot = p.flag("bot"),
    )
}

/** AvatarStack: up to `max` (3) avatars overlapping by 6, each ringed 2 in the surface colour, then a +N counter. */
@Composable
private fun A2uiComponentScope.AvatarStackView(p: HzProps, m: Modifier) {
    val c = HzTheme.colors
    val people = p.items("people")
    val limit = (p.number("max")?.toInt() ?: 3).coerceAtLeast(0)
    val size = avatarSize(p.number("size"))
    val extra = people.size - minOf(limit, people.size)
    // The 2px surface ring outside each face (the faces keep their edge).
    val ring = Modifier.background(c.surface, CircleShape).padding(2.dp)
    Row(m, horizontalArrangement = Arrangement.spacedBy((-6).dp - 4.dp), verticalAlignment = Alignment.CenterVertically) {
        people.take(limit).forEach { person ->
            Box(ring) { AvatarFace(person.str("name").orEmpty(), person.str("src"), size) }
        }
        if (extra > 0) {
            Box(
                Modifier.size(size.edge + 4.dp).then(ring).background(c.hover2, CircleShape)
                    .semantics { contentDescription = "$extra more" },
                contentAlignment = Alignment.Center,
            ) {
                HzText(
                    "+$extra", step = HzTextStep(max(size.edge.value * 0.4f, 8f).sp, max(size.edge.value * 0.4f, 8f).sp),
                    color = c.fgMuted, weight = HzType.semibold, tabular = true, maxLines = 1,
                )
            }
        }
    }
}

@Composable
private fun StatusPillView(p: HzProps, m: Modifier) {
    val status = p.string("status")
    HzStatusPill(
        HzStatusPillStatus.entries.firstOrNull { it.name.lowercase() == status } ?: HzStatusPillStatus.Ok, m,
        label = p.string("label"), detail = p.string("detail"),
    )
}
