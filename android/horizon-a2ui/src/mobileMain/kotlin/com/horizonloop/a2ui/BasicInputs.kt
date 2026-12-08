package com.horizonloop.a2ui

import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicSecureTextField
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.core.DateLocale
import com.horizonloop.a2ui.core.MomentKind
import com.horizonloop.a2ui.horizon.MobileSheet
import com.horizonloop.a2ui.horizon.mobileFieldWell
import com.horizonloop.mobile.HzButton
import com.horizonloop.mobile.HzButtonSize
import com.horizonloop.mobile.HzButtonVariant
import com.horizonloop.mobile.HzChip
import com.horizonloop.mobile.HzField
import com.horizonloop.mobile.HzIcon
import com.horizonloop.mobile.HzIcons
import com.horizonloop.mobile.HzListGroup
import com.horizonloop.mobile.HzRow
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.LocalHzContentColor
import com.horizonloop.mobile.hzClickable
import com.horizonloop.mobile.hzDepth
import com.horizonloop.mobile.hzToggleable
import com.horizonloop.mobile.tokens.HzDepth
import com.horizonloop.mobile.tokens.HzTokens
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.roundToLong

// Basic Catalog input views: Button, TextField, CheckBox, ChoicePicker, Slider, DateTimeInput. Inputs write through
// HzProps.write (bound: the data model; literal: the instance's view state); a failing `@checks` rule shows its
// message under the field and disables buttons.

/** The first failing check under a control, in caption risk type. */
@Composable
private fun CheckError(props: HzProps) {
    props.error()?.let { HzText(it, style = HzType.caption, color = HzTheme.colors.risk) }
}

/**
 * `Button`: the kit's pill (52, or 36 for `sm`) in the variant's depth. `label` (or a Text child) with an optional
 * leading HorizonUI icon; any other child sits in the same pill. Loading shows the spinner and ignores taps; failing
 * checks and `disabled` disable it.
 */
@Composable
internal fun A2uiComponentScope.MobileButton(props: HzProps, modifier: Modifier) {
    val kind = when (props.string("variant")) {
        "primary" -> HzButtonVariant.Primary
        "borderless", "ghost" -> HzButtonVariant.Ghost
        "accent" -> HzButtonVariant.Accent
        "danger" -> HzButtonVariant.Danger
        "ai" -> HzButtonVariant.Ai
        else -> HzButtonVariant.Secondary
    }
    val small = props.string("size") == "sm"
    val size = if (small) HzButtonSize.Small else HzButtonSize.Regular
    val childId = props.child("child")
    val child = childId?.let { peek(child(it)) }
    val childText = if (child?.component == "Text") child.string("text") else null
    val title = props.string("label") ?: childText
    val leading = props.string("leading")
    val loading = props.flag("loading")
    val fullWidth = LocalFillButtons.current || props.flag("fullWidth")
    val enabled = props.valid && !props.flag("disabled") && !loading
    val press = { props.perform("action") }
    val m = modifier
        .then(if (fullWidth) Modifier.fillMaxWidth() else Modifier)
        .then(if (enabled || loading) Modifier else Modifier.alpha(0.5f))
    if (title != null && !loading) {
        HzButton(
            title, press, m, variant = kind, size = size,
            leadingIcon = leading?.let(::namedVector), enabled = enabled,
            contentPadding = if (fullWidth) 12.dp else size.padding,
        )
        return
    }
    // The spinner or a non-text child: the same pill drawn here.
    val depth = kind.depth()
    val iconOnly = child?.component == "Icon" && title == null
    val iconSize = if (small) HzTheme.size.iconXSmall else HzTheme.size.iconSmall
    Row(
        m.heightIn(min = size.height)
            .widthIn(min = size.height)
            .hzClickable(CircleShape, enabled = enabled, onClick = press)
            .then(if (depth != null) Modifier.hzDepth(depth, CircleShape) else Modifier)
            .padding(horizontal = if (iconOnly) 0.dp else if (fullWidth) 12.dp else size.padding),
        horizontalArrangement = Arrangement.spacedBy(size.gap, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(LocalHzContentColor provides kind.content()) {
            if (loading) Spinner(iconSize) else if (leading != null) NamedIcon(leading, size = iconSize)
            if (title != null) {
                HzText(title, style = if (small) HzType.buttonSmall else HzType.headline, maxLines = 1)
            } else if (childId != null) {
                HzChild(childId)
            }
        }
    }
}

@Composable
private fun HzButtonVariant.depth(): HzDepth? = with(HzTheme.depths) {
    when (this@depth) {
        HzButtonVariant.Primary -> ink
        HzButtonVariant.Secondary -> raised
        HzButtonVariant.Ghost -> null
        HzButtonVariant.Danger -> danger
        HzButtonVariant.Accent -> accent
        HzButtonVariant.Ai -> ai
    }
}

@Composable
private fun HzButtonVariant.content() = with(HzTheme.colors) {
    when (this@content) {
        HzButtonVariant.Primary -> onInk
        HzButtonVariant.Secondary, HzButtonVariant.Ghost -> fg
        else -> accentFg
    }
}

/**
 * `TextField`: the HzField well (sunken r14 52, or the 44 pill for `sm`) with a multi-line (`longText`), secure
 * (`obscured`) or number field, the `placeholder`, and the HorizonUI props: a leading icon, mono text, a clear key
 * while it has a value, disabled. The label is optional.
 */
@Composable
internal fun A2uiComponentScope.MobileTextField(props: HzProps, modifier: Modifier) {
    val value = props.string("value")
    val label = props.string("label")
    val variant = props.string("variant") ?: "shortText"
    val state = rememberTextFieldState(value.orEmpty())
    val latest by rememberUpdatedState(value.orEmpty())
    val current by rememberUpdatedState(props)
    LaunchedEffect(value) {
        if (value != null && state.text.toString() != value) state.setTextAndPlaceCursorAtEnd(value)
    }
    LaunchedEffect(state) {
        snapshotFlow { state.text.toString() }.collect { if (it != latest) current.write("value", it) }
    }
    val disabled = props.flag("disabled")
    val long = variant == "longText"
    val pill = props.string("size") == "sm" && !long
    val style = if (props.flag("mono")) HzType.codeLarge else HzType.body
    val placeholder = props.text("placeholder")
    val leading = props.string("leading")
    val clearable = props.flag("clearable") && !disabled
    FieldFrame(label, props.error(), modifier) {
        if (leading == null && !clearable && !disabled && variant == "shortText") {
            // The plain field is the kit's own.
            HzField(
                state, placeholder,
                Modifier.fillMaxWidth().a2uiInputBasis().semantics { contentDescription = label ?: placeholder },
                pill = pill, textStyle = style,
            )
            return@FieldFrame
        }
        WellField(state, variant, placeholder, style, leading, clearable, pill, !disabled, label)
    }
}

@Composable
private fun WellField(
    state: TextFieldState,
    variant: String,
    placeholder: String,
    style: TextStyle,
    leading: String?,
    clearable: Boolean,
    pill: Boolean,
    enabled: Boolean,
    label: String?,
) {
    val colors = HzTheme.colors
    val long = variant == "longText"
    val modifier = Modifier
        .fillMaxWidth()
        .mobileFieldWell(pill)
        .then(if (long) Modifier.heightIn(min = 22.dp * 3 + 30.dp) else Modifier.a2uiInputBasis(leading != null, clearable && state.text.isNotEmpty()))
        .then(if (enabled) Modifier else Modifier.alpha(0.5f))
        .semantics { contentDescription = label ?: placeholder }
    val decorator: @Composable (@Composable () -> Unit) -> Unit = { inner ->
        Row(
            Modifier.padding(vertical = if (long) 15.dp else 0.dp)
                .heightIn(min = if (pill) HzTheme.size.fieldPill else HzTheme.size.field - if (long) 30.dp else 0.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = if (long) Alignment.Top else Alignment.CenterVertically,
        ) {
            if (leading != null) NamedIcon(leading, size = HzTheme.size.iconSmall, tint = colors.muted)
            Box(Modifier.weight(1f), contentAlignment = if (long) Alignment.TopStart else Alignment.CenterStart) {
                if (state.text.isEmpty()) HzText(placeholder, style = style, color = colors.muted, maxLines = 1)
                inner()
            }
            if (clearable && state.text.isNotEmpty()) {
                Box(
                    Modifier.size(HzTheme.size.minTarget).offset(x = 12.dp)
                        .hzClickable(null, onClickLabel = "Clear") { state.setTextAndPlaceCursorAtEnd("") },
                    contentAlignment = Alignment.Center,
                ) { HzIcon(HzIcons.CircleX, size = HzTheme.size.iconSmall, tint = colors.muted) }
            }
        }
    }
    val textStyle = style.merge(color = colors.fg)
    val cursor = SolidColor(colors.accent)
    if (variant == "obscured") {
        BasicSecureTextField(
            state, modifier, enabled = enabled, textStyle = textStyle, cursorBrush = cursor,
            decorator = { decorator(it) },
        )
    } else {
        BasicTextField(
            state, modifier, enabled = enabled, textStyle = textStyle, cursorBrush = cursor,
            lineLimits = if (long) TextFieldLineLimits.MultiLine(3, 8) else TextFieldLineLimits.SingleLine,
            keyboardOptions = if (variant == "number") {
                KeyboardOptions(keyboardType = KeyboardType.Decimal)
            } else {
                KeyboardOptions.Default
            },
            decorator = { decorator(it) },
        )
    }
}

/**
 * `CheckBox`: a 56dp row (the whole row toggles) with a 22dp box (sunken, ink with a check when on), the label, the
 * HorizonUI `description` and `disabled`, and the first failing check.
 */
@Composable
internal fun A2uiComponentScope.MobileCheckBox(props: HzProps, modifier: Modifier) {
    val on = props.flag("value")
    val disabled = props.flag("disabled")
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.xs)) {
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = HzTheme.size.row)
                .hzToggleable(on, null, enabled = !disabled, role = Role.Checkbox) { props.write("value", it) }
                .padding(vertical = HzTheme.space.sm)
                .then(if (disabled) Modifier.alpha(0.5f) else Modifier),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            CheckMark(on)
            Column(Modifier.weight(1f)) {
                HzText(props.text("label"), style = HzType.bodyStrong, color = HzTheme.colors.fg)
                props.string("description")?.let { Caption(it) }
            }
        }
        CheckError(props)
    }
}

/** `ChoicePicker`: `HzChip`s (chips), else an `HzListGroup` of rows with a check on the chosen ones; a filter field. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun A2uiComponentScope.MobileChoicePicker(props: HzProps, modifier: Modifier) {
    val options = props.list("options").mapNotNull { option ->
        val entry = option as? Map<*, *> ?: return@mapNotNull null
        val value = entry["value"]?.toString() ?: return@mapNotNull null
        (entry["label"]?.toString() ?: value) to value
    }
    val selection = props.stringList("value") ?: listOfNotNull(props.string("value"))
    val single = props.string("variant") != "multipleSelection"
    fun toggle(option: String) {
        val next = when {
            single -> listOf(option)
            option in selection -> selection - option
            else -> selection + option
        }
        props.write("value", next)
    }
    val filter = rememberTextFieldState()
    val query = filter.text.toString()
    val shown = options.filter { query.isEmpty() || it.first.contains(query, ignoreCase = true) }
    FieldFrame(props.string("label"), props.error(), modifier) {
        if (props.flag("filterable")) {
            HzField(filter, "Filter", Modifier.fillMaxWidth(), leadingIcon = HzIcons.Search, pill = true)
        }
        if (props.string("displayStyle") == "chips") {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
                verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            ) {
                for ((label, value) in shown) HzChip(label, value in selection, { toggle(value) })
            }
        } else {
            HzListGroup(Modifier.fillMaxWidth()) {
                for ((label, value) in shown) {
                    val on = value in selection
                    HzRow(
                        label,
                        Modifier.semantics { stateDescription = if (on) "Selected" else "Not selected" },
                        onClick = { toggle(value) },
                        trailing = if (on) {
                            { HzIcon(HzIcons.Check, size = HzTheme.size.iconSmall, tint = HzTheme.colors.accent) }
                        } else {
                            null
                        },
                    )
                }
            }
        }
    }
}

/**
 * `Slider`: the phone slider row with the value readout (`showValue`), `steps` (else the web's step: 1 over a span
 * above 10, a hundredth of it otherwise), tick marks under the track (`marks`), the AI fill (`tone`), disabled.
 */
@Composable
internal fun A2uiComponentScope.MobileSlider(props: HzProps, modifier: Modifier) {
    val min = (props.number("min") ?: 0.0).toFloat()
    val max = (props.number("max") ?: 100.0).toFloat()
    val span = max - min
    val steps = props.number("steps")?.takeIf { it > 0 }
    val step = when {
        steps != null -> span / steps.toFloat()
        span > 10f -> 1f
        else -> span / 100f
    }
    val current = (props.number("value") ?: min.toDouble()).toFloat()
    val disabled = props.flag("disabled")
    val marks = props.list("marks").mapNotNull { (it as? Number)?.toFloat() }
    val fill = if (props.string("tone") == "ai") HzTheme.depths.ai else HzTheme.depths.accent
    FieldFrame(props.string("label"), props.error(), modifier) {
        Row(
            Modifier.fillMaxWidth().then(if (disabled) Modifier.alpha(0.5f) else Modifier),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            SliderTrack(current, min, max, step, marks, fill, !disabled, Modifier.weight(1f)) {
                props.write("value", it.toDouble())
            }
            if (props.bool("showValue") != false) {
                HzText(
                    formatSliderValue(current, step),
                    Modifier.widthIn(min = 36.dp),
                    style = HzType.code,
                    color = HzTheme.colors.muted,
                    textAlign = TextAlign.End,
                )
            }
        }
    }
}

/** Whole numbers when the step is whole, else one decimal (the readout's precision). */
private fun formatSliderValue(value: Float, step: Float): String {
    if (step % 1f == 0f && value % 1f == 0f) return value.roundToInt().toString()
    val tenths = (value * 10).roundToLong()
    val sign = if (tenths < 0) "-" else ""
    return "$sign${abs(tenths) / 10}.${abs(tenths) % 10}"
}

/**
 * The phone slider in the kit's language: a sunken 6dp track, the accent fill up to a raised 28dp knob, the whole
 * 44dp row draggable; values snap to [step]. [marks] draw as ticks under the track.
 */
@Composable
private fun SliderTrack(
    value: Float,
    min: Float,
    max: Float,
    step: Float,
    marks: List<Float>,
    fill: HzDepth,
    enabled: Boolean,
    modifier: Modifier,
    onChange: (Float) -> Unit,
) {
    val knob = 28.dp
    var width by remember { mutableIntStateOf(0) }
    val density = LocalDensity.current
    val knobPx = with(density) { knob.toPx() }
    val usable = (width - knobPx).coerceAtLeast(1f)
    val span = max - min
    val fraction = if (span > 0) ((value - min) / span).coerceIn(0f, 1f) else 0f
    val x = usable * fraction
    val change by rememberUpdatedState(onChange)
    val current by rememberUpdatedState(value)
    fun at(px: Float) {
        val position = ((px - knobPx / 2) / usable).coerceIn(0f, 1f)
        var next = min + position * span
        if (step > 0) next = min + ((next - min) / step).roundToInt() * step
        next = next.coerceIn(min, max)
        if (next != current) change(next)
    }
    val colors = HzTheme.colors
    val depths = HzTheme.depths
    Box(
        modifier
            .height(HzTheme.size.minTarget)
            .onSizeChanged { width = it.width }
            .semantics { stateDescription = formatSliderValue(value, step) }
            .then(
                if (enabled) {
                    Modifier
                        .pointerInput(usable, span, step) { detectTapGestures { at(it.x) } }
                        .pointerInput(usable, span, step) {
                            detectHorizontalDragGestures { change, _ -> at(change.position.x) }
                        }
                } else {
                    Modifier
                },
            ),
        contentAlignment = Alignment.CenterStart,
    ) {
        Box(Modifier.fillMaxWidth().height(6.dp).hzDepth(depths.sunken, CircleShape))
        if (span > 0) {
            for (mark in marks.filter { it in min..max }) {
                val mx = with(density) { (knobPx / 2 + usable * (mark - min) / span).toDp() }
                Box(Modifier.offset(x = mx - 0.75.dp, y = 10.dp).size(1.5.dp, 6.dp).background(colors.muted))
            }
        }
        Box(Modifier.size(with(density) { (x + knobPx / 2).toDp() }, 6.dp).hzDepth(fill, CircleShape))
        Box(
            Modifier
                .offset { IntOffset(x.roundToInt(), 0) }
                .size(knob)
                .hzDepth(depths.raised.copy(fill = listOf(colors.knob), stops = listOf(0f)), CircleShape),
        )
    }
}

/**
 * `DateTimeInput`: a row with the label and the value in a raised pill, in the locale's short form (`24.12.2026`,
 * `12/24/2026, 02:30 PM`); tapping it opens a Horizon sheet with the platform date and / or time picker and a Done
 * key. The data model keeps ISO 8601 local moments (`2026-12-24`, `14:30`, `2026-12-24T14:30`).
 */
@Composable
internal fun A2uiComponentScope.MobileDateTimeInput(props: HzProps, modifier: Modifier) {
    var open by remember { mutableStateOf(false) }
    val kind = MomentKind.of(props.flag("enableDate"), props.flag("enableTime"))
    val value = props.text("value")
    val locale = remember { DateLocale.system() }
    val display = if (value.isEmpty()) null else locale.format(kind, value) ?: value
    val label = props.string("label")
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.xs)) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = HzTheme.size.row),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzText(label.orEmpty(), Modifier.weight(1f), style = HzType.bodyStrong, color = HzTheme.colors.fg)
            Box(
                Modifier
                    .heightIn(min = HzTheme.size.minTarget)
                    .hzClickable(CircleShape, onClickLabel = label) { open = true },
                contentAlignment = Alignment.Center,
            ) {
                Box(
                    Modifier.height(HzTheme.size.chip).hzDepth(HzTheme.depths.raised, CircleShape)
                        .padding(horizontal = 14.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    HzText(
                        display ?: "Select",
                        style = HzType.chip,
                        color = if (display == null) HzTheme.colors.muted else HzTheme.colors.fg,
                        maxLines = 1,
                    )
                }
            }
        }
        CheckError(props)
    }
    MobileSheet(visible = open, onDismiss = { open = false }) {
        val now = remember { currentMoment() }
        val initial = remember { Moment.parse(value, now) ?: now }
        val min = Moment.parse(props.string("min"), now)
        val max = Moment.parse(props.string("max"), now)
        Column(
            Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(HzTheme.space.lg),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            MomentPicker(kind, initial, min, max) { props.write("value", it.iso(kind)) }
            HzButton("Done", { open = false }, Modifier.fillMaxWidth())
        }
    }
}
