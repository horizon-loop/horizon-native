package com.horizonloop.a2ui.horizon

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.KeyboardActionHandler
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.HzProps
import com.horizonloop.a2ui.NamedIcon
import com.horizonloop.mobile.HzButton
import com.horizonloop.mobile.HzButtonSize
import com.horizonloop.mobile.HzButtonVariant
import com.horizonloop.mobile.HzChip
import com.horizonloop.mobile.HzIcon
import com.horizonloop.mobile.HzIcons
import com.horizonloop.mobile.HzRow
import com.horizonloop.mobile.HzSectionLabel
import com.horizonloop.mobile.HzSwitch
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.hzClickable
import com.horizonloop.mobile.hzDepth
import com.horizonloop.mobile.hzToggleable
import com.horizonloop.mobile.tokens.HzTokens

// HorizonUI form inputs on the phone: TextArea, NumberField, RadioGroup, Switch, Select, TagInput, FileDrop. Each
// writes the user's value to its bound path.

/** A text field state kept in step with [value] both ways: edits go to [write], outside changes replace the text. */
@Composable
private fun rememberSyncedText(value: String?, write: (String) -> Unit): TextFieldState {
    val state = remember { TextFieldState(value ?: "") }
    val latest by rememberUpdatedState(value)
    val writeLatest by rememberUpdatedState(write)
    LaunchedEffect(value) {
        if (value != null && value != state.text.toString()) state.setTextAndPlaceCursorAtEnd(value)
    }
    LaunchedEffect(state) {
        snapshotFlow { state.text.toString() }.collect { if (it != (latest ?: "")) writeLatest(it) }
    }
    return state
}

/** A text field in the phone type with a muted placeholder while empty. */
@Composable
private fun WellTextField(
    state: TextFieldState,
    placeholder: String,
    style: TextStyle,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    lineLimits: TextFieldLineLimits = TextFieldLineLimits.SingleLine,
    keyboardOptions: KeyboardOptions = KeyboardOptions.Default,
    onSubmit: (() -> Unit)? = null,
) {
    val c = HzTheme.colors
    BasicTextField(
        state = state,
        modifier = modifier,
        enabled = enabled,
        lineLimits = lineLimits,
        textStyle = style.merge(color = c.fg),
        cursorBrush = SolidColor(c.accent),
        keyboardOptions = keyboardOptions,
        onKeyboardAction = onSubmit?.let { submit -> KeyboardActionHandler { submit() } },
        decorator = { inner ->
            Box(contentAlignment = Alignment.CenterStart) {
                if (state.text.isEmpty()) HzText(placeholder, style = style, color = c.muted, maxLines = 1)
                inner()
            }
        },
    )
}

/** `TextArea`: the sunken r14 well, `minRows`…`maxRows` lines tall (fixed at `minRows` unless `autoGrow`). */
@Composable
internal fun TextArea(p: HzProps, modifier: Modifier) {
    val value = p.string("value")
    val set = p.writer("value")
    val state = rememberSyncedText(value, set)
    val minRows = (p.number("minRows")?.toInt() ?: 3).coerceAtLeast(1)
    val maxRows = (p.number("maxRows")?.toInt() ?: 8).coerceAtLeast(minRows)
    val disabled = p.bool("disabled") == true
    WellTextField(
        state = state,
        placeholder = p.string("placeholder") ?: "",
        style = if (p.bool("mono") == true) HzType.code else HzType.body,
        modifier = modifier.fillMaxWidth().alpha(if (disabled) 0.5f else 1f).mobileFieldWell().padding(vertical = 15.dp),
        enabled = !disabled,
        lineLimits = TextFieldLineLimits.MultiLine(minRows, if (p.bool("autoGrow") == false) minRows else maxRows),
    )
}

/**
 * `NumberField`: a sunken well with the number (and its unit) between − and + keys (44 each); the keys step by
 * `step` within `min`…`max`.
 */
@Composable
internal fun NumberField(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val low = p.number("min") ?: Double.NEGATIVE_INFINITY
    val high = p.number("max") ?: Double.POSITIVE_INFINITY
    val step = p.number("step") ?: 1.0
    val set = p.writer("value")
    val value = p.number("value") ?: p.number("min") ?: 0.0
    val disabled = p.bool("disabled") == true
    val style = (if (p.bool("mono") == true) HzType.codeLarge else HzType.bodyStrong).copy(textAlign = TextAlign.Center)
    val state = remember { TextFieldState(number(value)) }
    val latest by rememberUpdatedState(value)
    val setLatest by rememberUpdatedState(set)
    LaunchedEffect(value) {
        if (state.text.toString().toDoubleOrNull() != value) state.setTextAndPlaceCursorAtEnd(number(value))
    }
    LaunchedEffect(state) {
        snapshotFlow { state.text.toString().toDoubleOrNull() }.collect { if (it != null && it != latest) setLatest(it) }
    }
    Row(
        modifier
            .fillMaxWidth()
            .height(if (p.string("size") == "sm") HzTheme.size.fieldPill else HzTheme.size.field)
            .alpha(if (disabled) 0.5f else 1f)
            .hzDepth(HzTheme.depths.sunken, RoundedCornerShape(HzTheme.radius.field))
            .padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        StepKey("Minus", "Decrease", !disabled && value - step >= low) { set(maxOf(low, value - step)) }
        Row(
            Modifier.weight(1f),
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            WellTextField(
                state = state,
                placeholder = "",
                style = style,
                modifier = Modifier.width(IntrinsicSize.Min).widthIn(min = 16.dp),
                enabled = !disabled,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
            )
            p.string("unit")?.let { HzText(it, style = style, color = c.muted, maxLines = 1) }
        }
        StepKey("Plus", "Increase", !disabled && value + step <= high) { set(minOf(high, value + step)) }
    }
}

@Composable
private fun StepKey(icon: String, label: String, enabled: Boolean, onClick: () -> Unit) {
    Box(
        Modifier
            .size(HzTheme.size.minTarget)
            .alpha(if (enabled) 1f else 0.4f)
            .semantics { contentDescription = label }
            .hzClickable(CircleShape, enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        NamedIcon(icon, size = HzTheme.size.iconSmall, tint = HzTheme.colors.fg)
    }
}

/** `Switch`: the 56 setting row with `HzSwitch`; the whole row toggles it. */
@Composable
internal fun SwitchRow(p: HzProps, modifier: Modifier) {
    val on = p.bool("checked") == true
    val set = p.writer("checked")
    val disabled = p.bool("disabled") == true
    Row(
        modifier
            .fillMaxWidth()
            .heightIn(min = HzTheme.size.row)
            .alpha(if (disabled) 0.5f else 1f)
            .hzToggleable(on, null, enabled = !disabled) { set(it) },
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzText(p.string("label") ?: "", Modifier.weight(1f), style = HzType.bodyStrong, color = HzTheme.colors.fg)
        HzSwitch(on, null)
    }
}

/** `RadioGroup`: a row group with a check on the chosen row (vertical), or `HzChip`s (horizontal). */
@Composable
internal fun RadioGroup(p: HzProps, modifier: Modifier) {
    val options = p.list("options").jsons()
    val current = p.string("value")
    val choose = p.writer("value")
    val disabled = p.bool("disabled") == true
    if (p.string("orientation") == "horizontal") {
        FlowRow(
            modifier.fillMaxWidth().alpha(if (disabled) 0.5f else 1f),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
        ) {
            for (option in options) {
                val value = option.str("value") ?: ""
                val off = disabled || option.flag("disabled")
                HzChip(
                    option.str("label") ?: value,
                    selected = value == current,
                    onClick = { if (!off) choose(value) },
                    modifier = Modifier.alpha(if (option.flag("disabled")) 0.5f else 1f),
                )
            }
        }
    } else {
        MobileRowGroup(modifier.alpha(if (disabled) 0.5f else 1f)) {
            for (option in options) {
                val value = option.str("value") ?: ""
                val off = disabled || option.flag("disabled")
                HzRow(
                    title = option.str("label") ?: value,
                    modifier = Modifier.alpha(if (option.flag("disabled")) 0.5f else 1f),
                    subtitle = option.str("description"),
                    onClick = if (off) null else ({ choose(value) }),
                    trailing = if (value == current) {
                        { HzIcon(HzIcons.Check, size = HzTheme.size.iconSmall, tint = HzTheme.colors.accent) }
                    } else {
                        null
                    },
                )
            }
        }
    }
}

/**
 * `Select`: a sunken field showing the choice; tapping it opens a Horizon sheet with the options as rows (grouped,
 * with icons and descriptions).
 */
@Composable
internal fun Select(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val options = p.list("options").jsons()
    val current = p.string("value")
    val choose = p.writer("value")
    val chosen = options.firstOrNull { it.str("value") == current }
    val disabled = p.bool("disabled") == true
    var open by remember { mutableStateOf(false) }
    Row(
        modifier
            .fillMaxWidth()
            .alpha(if (disabled) 0.5f else 1f)
            .hzClickable(RoundedCornerShape(HzTheme.radius.field), enabled = !disabled) { open = true }
            .mobileFieldWell(pill = p.string("size") == "sm"),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        chosen?.str("icon")?.let { NamedIcon(it, size = HzTheme.size.iconSmall, tint = c.muted) }
        HzText(
            chosen?.str("label") ?: p.string("placeholder") ?: "Select",
            Modifier.weight(1f),
            style = HzType.body,
            color = if (chosen == null) c.muted else c.fg,
            maxLines = 1,
        )
        NamedIcon("ChevronsUpDown", size = HzTheme.size.iconSmall, tint = c.muted)
    }
    MobileSheet(visible = open, onDismiss = { open = false }) {
        val groups = options.groupBy { it.str("group") ?: "" }
        Column(Modifier.padding(bottom = HzTheme.space.sm)) {
            for ((name, items) in groups) {
                if (name.isNotEmpty()) HzSectionLabel(name, top = HzTheme.space.sm)
                MobileRowGroup(separatorInset = if (items.any { it.str("icon") != null }) 60.dp else 16.dp) {
                    for (option in items) {
                        val value = option.str("value") ?: ""
                        val icon = option.str("icon")
                        HzRow(
                            title = option.str("label") ?: value,
                            modifier = Modifier.alpha(if (option.flag("disabled")) 0.5f else 1f),
                            subtitle = option.str("description"),
                            lead = icon?.let { { MobileLead(it) } },
                            onClick = if (option.flag("disabled")) null else ({
                                choose(value)
                                open = false
                            }),
                            trailing = if (value == current) {
                                { HzIcon(HzIcons.Check, size = HzTheme.size.iconSmall, tint = c.accent) }
                            } else {
                                null
                            },
                        )
                    }
                }
            }
        }
    }
}

/** A removable chip (the `HzChip` 36 pill, hover fill) whose remove key keeps a wide target. */
@Composable
internal fun MobileRemovableChip(title: String, dot: Color? = null, icon: String? = null, onRemove: (() -> Unit)?) {
    val c = HzTheme.colors
    Row(
        Modifier
            .height(HzTheme.size.chip)
            .background(c.hover, CircleShape)
            .padding(start = 14.dp, end = if (onRemove != null) 6.dp else 14.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (dot != null) Box(Modifier.size(HzTheme.size.dot).background(dot, CircleShape))
        if (icon != null) NamedIcon(icon, size = HzTheme.size.iconXSmall, tint = c.muted)
        HzText(title, style = HzType.chip, color = c.fg, maxLines = 1)
        if (onRemove != null) {
            Box(
                Modifier
                    .size(24.dp, HzTheme.size.chip)
                    .semantics { contentDescription = "Remove $title" }
                    .hzClickable(CircleShape, role = Role.Button, onClick = onRemove),
                contentAlignment = Alignment.Center,
            ) {
                HzIcon(HzIcons.X, size = 14.dp, tint = c.muted)
            }
        }
    }
}

/** `TagInput`: the tags as removable chips and a field in a sunken well; unused suggestions follow as `HzChip`s. */
@Composable
internal fun TagInput(p: HzProps, modifier: Modifier) {
    val tags = p.stringList("value").orEmpty()
    val set = p.writer("value")
    val limit = p.number("max")?.toInt()
    val full = limit != null && tags.size >= limit
    val suggestions = p.stringList("suggestions").orEmpty().filter { it !in tags }
    val disabled = p.bool("disabled") == true
    val draft = remember { TextFieldState() }
    Column(
        modifier.fillMaxWidth().alpha(if (disabled) 0.5f else 1f),
        verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
    ) {
        FlowRow(
            Modifier
                .fillMaxWidth()
                .heightIn(min = HzTheme.size.field)
                .hzDepth(HzTheme.depths.sunken, RoundedCornerShape(HzTheme.radius.field))
                .padding(HzTheme.space.sm),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
        ) {
            for (tag in tags) {
                MobileRemovableChip(tag, onRemove = if (disabled) null else ({ set(tags - tag) }))
            }
            if (!full) {
                WellTextField(
                    state = draft,
                    placeholder = p.string("placeholder") ?: "Add",
                    style = HzType.body,
                    // As wide as the placeholder or draft (at least 120dp), like the iOS field: a single-line
                    // BasicTextField alone takes the line's whole width, so it always wrapped below the chips.
                    modifier = Modifier
                        .align(Alignment.CenterVertically)
                        .widthIn(min = 120.dp)
                        .width(IntrinsicSize.Max)
                        .padding(horizontal = HzTheme.space.sm),
                    enabled = !disabled,
                    onSubmit = {
                        val tag = draft.text.toString().trim()
                        if (tag.isNotEmpty() && tag !in tags) set(tags + tag)
                        draft.clearText()
                    },
                )
            }
        }
        if (suggestions.isNotEmpty() && !full) {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
                verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            ) {
                for (suggestion in suggestions) {
                    HzChip("+ $suggestion", selected = false, onClick = { if (!disabled) set(tags + suggestion) })
                }
            }
        }
    }
}

/**
 * `FileDrop`: a dashed r16 zone with the upload tile, title and hint, and a Choose files button that opens the
 * system document picker; the picked files go to `onFiles` as `files` (name, size, type). Uploading shows the bar.
 */
@Composable
internal fun FileDrop(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val status = p.string("status") ?: "idle"
    val disabled = p.bool("disabled") == true || status == "uploading"
    val multiple = p.bool("multiple") == true
    val tone = when (status) {
        "error" -> MobileTone.Risk
        "done" -> MobileTone.Ok
        "dragging" -> MobileTone.Accent
        else -> MobileTone.Neutral
    }
    val tint = tone.tint().let { if (tone == MobileTone.Neutral) it.copy(alpha = it.alpha * 0.5f) else it }
    val border = if (status == "dragging") c.accent else c.hair
    val cardRadius = HzTheme.radius.card
    val pick = rememberDocumentPicker(p.string("accept"), multiple) { files -> p.perform("onFiles", mapOf("files" to files)) }
    Column(
        modifier
            .fillMaxWidth()
            .alpha(if (p.bool("disabled") == true) 0.5f else 1f)
            .drawBehind {
                val radius = CornerRadius(cardRadius.toPx())
                drawRoundRect(tint, cornerRadius = radius)
                val w = 1.5.dp.toPx()
                drawRoundRect(
                    border,
                    topLeft = androidx.compose.ui.geometry.Offset(w / 2, w / 2),
                    size = androidx.compose.ui.geometry.Size(size.width - w, size.height - w),
                    cornerRadius = radius,
                    style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(6.dp.toPx(), 5.dp.toPx()))),
                )
            }
            .padding(HzTheme.space.xxl),
        verticalArrangement = Arrangement.spacedBy(HzTheme.space.md),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        MobileLead(
            icon = when (status) {
                "done" -> "Check"
                "error" -> "Error"
                else -> "Upload"
            },
            tone = tone,
            large = true,
        )
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(2.dp)) {
            HzText(
                p.string("title") ?: if (multiple) "Add files" else "Add a file",
                style = HzType.headline,
                color = c.fg,
                textAlign = TextAlign.Center,
            )
            (p.string("hint") ?: p.string("accept"))?.let {
                HzText(inline(it), style = HzType.footnote, color = c.muted, textAlign = TextAlign.Center)
            }
        }
        if (status == "uploading") {
            MobileProgressTrack(
                fraction = p.number("progress")?.let { it / 100 },
                color = c.accent,
                modifier = Modifier.padding(horizontal = HzTheme.space.xxl),
            )
        } else {
            HzButton(
                "Choose files",
                onClick = pick,
                variant = HzButtonVariant.Secondary,
                size = HzButtonSize.Small,
                enabled = !disabled,
            )
        }
    }
}

/**
 * Opens the system document picker for `accept` (".png", "image/" wildcards, MIME types, comma-separated; anything
 * when empty) and hands the picked files to [onPicked] as `name`, `size`, `type` maps.
 */
@Composable
internal expect fun rememberDocumentPicker(
    accept: String?,
    multiple: Boolean,
    onPicked: (List<Map<String, Any?>>) -> Unit,
): () -> Unit
