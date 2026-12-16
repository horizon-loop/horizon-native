package com.horizonloop.desktop

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopColors
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzShadowLayer
import kotlin.math.cbrt
import kotlin.math.pow

/** Web `Validation`: the ring a field wears and the tone of its [HzFormField] message. */
enum class HzValidation { None, Error, Warning, Success }

/** What a surrounding [HzFormField] tells the field inside it (web `FormFieldContext`). */
@Immutable
data class HzFormFieldContext(val validation: HzValidation, val required: Boolean, val label: String?)

/** The [HzFormField] around a field, or null outside one. */
val LocalHzFormField = compositionLocalOf<HzFormFieldContext?> { null }

/** Web `WELL_HEIGHT`: `sm` the small control height, `md` the field height, `lg` the large field height. */
@Composable
internal fun hzFieldHeight(size: HzSize): Dp = when (size) {
    HzSize.Sm -> HzTheme.sizes.controlSm
    HzSize.Md -> HzTheme.sizes.field
    HzSize.Lg -> HzTheme.sizes.fieldLg
}

/** `ring-2 ring-hz-<validation>` colour, or null for none. */
private fun HzValidation.ring(c: HzDesktopColors): Color? = when (this) {
    HzValidation.None -> null
    HzValidation.Error -> c.danger
    HzValidation.Warning -> c.warning
    HzValidation.Success -> c.success
}

/**
 * The `hz-field` look (tactile.css) on [shape]: the sunken well at rest, `color-mix(in oklch, well 92%, fg)` on hover,
 * the surface and the focus glow (`--hz-shadow-focus`) while [HzLook.focused] (web `:focus-within`), a 2px validation
 * ring stacked over that shadow, and the 45% disabled fade. Colour changes take `hz-transition` (d1) unless motion is
 * reduced.
 */
@Composable
internal fun Modifier.hzFieldLook(look: HzLook, validation: HzValidation, enabled: Boolean, shape: Shape): Modifier {
    val c = HzTheme.colors
    val d = HzTheme.shadows
    val focused = look.focused
    val target = when {
        focused -> c.surface
        look.hovered -> hzMixOklab(c.well, c.fg, 0.08f)
        else -> c.well
    }
    val fill by animateColorAsState(
        target,
        if (HzTheme.reducedMotion) tween(0) else tween(HzDesktopTokens.Motion.d1Ms, easing = HzDesktopTokens.Motion.out),
        label = "hz-field",
    )
    val ring = validation.ring(c)
    val shadow = buildList<HzShadowLayer> {
        if (ring != null) add(HzShadowLayer(0.dp, 0.dp, 0.dp, 2.dp, ring, false))
        addAll(if (focused) d.focus else d.well)
    }
    return this
        .hzOpacity(if (enabled) 1f else 0.45f)
        .hzDepth(shadow, shape, fill)
        .then(if (enabled) Modifier else Modifier.hzCursor(HzCursor.NotAllowed))
}

/**
 * CSS `color-mix(in oklch, a, b t)` for the near-neutral HorizonUI greys: mixed in OKLab (the hue term vanishes at
 * the chroma these tokens have), alpha mixed linearly.
 */
internal fun hzMixOklab(a: Color, b: Color, t: Float): Color {
    val la = a.toOklab()
    val lb = b.toOklab()
    val m = FloatArray(3) { la[it] + (lb[it] - la[it]) * t }
    return oklabToColor(m, a.alpha + (b.alpha - a.alpha) * t)
}

private fun Color.toOklab(): FloatArray {
    fun lin(v: Float) = if (v <= 0.04045f) v / 12.92f else ((v + 0.055f) / 1.055f).pow(2.4f)
    val r = lin(red)
    val g = lin(green)
    val b = lin(blue)
    val l = cbrt(0.4122214708f * r + 0.5363325363f * g + 0.0514459929f * b)
    val m = cbrt(0.2119034982f * r + 0.6806995451f * g + 0.1073969566f * b)
    val s = cbrt(0.0883024619f * r + 0.2817188376f * g + 0.6299787005f * b)
    return floatArrayOf(
        0.2104542553f * l + 0.7936177850f * m - 0.0040720468f * s,
        1.9779984951f * l - 2.4285922050f * m + 0.4505937099f * s,
        0.0259040371f * l + 0.7827717662f * m - 0.8086757660f * s,
    )
}

private fun oklabToColor(lab: FloatArray, alpha: Float): Color {
    val l = (lab[0] + 0.3963377774f * lab[1] + 0.2158037573f * lab[2]).pow(3)
    val m = (lab[0] - 0.1055613458f * lab[1] - 0.0638541728f * lab[2]).pow(3)
    val s = (lab[0] - 0.0894841775f * lab[1] - 1.2914855480f * lab[2]).pow(3)
    fun enc(v: Float): Float {
        val c = v.coerceIn(0f, 1f)
        return if (c <= 0.0031308f) 12.92f * c else 1.055f * c.pow(1f / 2.4f) - 0.055f
    }
    return Color(
        enc(4.0767416621f * l - 3.3077115913f * m + 0.2309699292f * s),
        enc(-1.2684380046f * l + 2.6097574011f * m - 0.3413193965f * s),
        enc(-0.0041960863f * l - 0.7034186147f * m + 1.7076147010f * s),
        alpha.coerceIn(0f, 1f),
    )
}

/**
 * Single-line text input in a sunken well (web `TextField`) editing [text]: `rounded-hz-field`, 12 horizontal
 * padding, `text-md`, 26 / 34 / 40 high for [size] sm / md / lg, an 8 gap between [leading] (16px `fg-subtle` icons),
 * the input, the clear button and [trailing]. [emptyTrailing] shows instead of nothing while the field is empty (a
 * shortcut hint).
 *
 * The well follows the `hz-field` focus model: hover tint, then the surface and focus glow while the input has focus
 * ([state] renders hover or focused statically). Pressing the padding or an adornment focuses the input. [validation]
 * draws a 2px ring; without it the surrounding [HzFormField]'s validation applies. [clearable] adds a 20px round
 * clear button while there is text (it empties [text], refocuses the input and calls [onClear]). Disabled fades the
 * well to 45% with the not-allowed cursor. [contentDescription] defaults to the surrounding form field's label.
 * [shape] replaces the well's `rounded-hz-field` shape (null keeps it); the fill, well shadow, validation ring and focus
 * glow all follow it, so `CircleShape` gives the web's `rounded-full` pill.
 */
@Composable
fun HzTextField(
    text: TextFieldState,
    modifier: Modifier = Modifier,
    size: HzSize = HzSize.Md,
    placeholder: String? = null,
    enabled: Boolean = true,
    readOnly: Boolean = false,
    state: HzControlState? = null,
    validation: HzValidation? = null,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
    emptyTrailing: (@Composable () -> Unit)? = null,
    clearable: Boolean = false,
    onClear: (() -> Unit)? = null,
    mono: Boolean = false,
    contentDescription: String? = null,
    interactionSource: MutableInteractionSource? = null,
    shape: Shape? = null,
) {
    val empty = text.text.isEmpty()
    val source = interactionSource ?: remember { MutableInteractionSource() }
    val focus = remember { FocusRequester() }
    val look = hzLook(source, state, enabled)
    val form = LocalHzFormField.current
    val c = HzTheme.colors
    val wellShape = shape ?: RoundedCornerShape(HzTheme.radius.field)
    val style = hzTextStyle(HzType.md, color = c.fg, mono = mono)
    val name = contentDescription ?: form?.label
    Row(
        modifier
            .hzFieldLook(look, validation ?: form?.validation ?: HzValidation.None, enabled, wellShape)
            .height(hzFieldHeight(size))
            .hoverable(source, enabled)
            .pointerInput(enabled) {
                // web focusField: a press on the padding or an adornment focuses the input.
                if (enabled) awaitEachGesture { awaitFirstDown(requireUnconsumed = false); focus.requestFocus() }
            }
            .padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (leading != null) {
            Box(Modifier.testTag(HzTags.Item), contentAlignment = Alignment.Center) {
                CompositionLocalProvider(LocalHzContentColor provides c.fgSubtle, LocalHzIconSize provides 16.dp) { leading() }
            }
        }
        BasicTextField(
            state = text,
            modifier = Modifier
                .weight(1f)
                .testTag(HzTags.Item)
                .focusRequester(focus)
                .hzCursor(if (enabled) HzCursor.Text else HzCursor.NotAllowed)
                .semantics { if (name != null) this.contentDescription = name },
            enabled = enabled,
            readOnly = readOnly,
            textStyle = style,
            lineLimits = TextFieldLineLimits.SingleLine,
            interactionSource = source,
            cursorBrush = SolidColor(c.fg),
            decorator = { inner ->
                Box(contentAlignment = Alignment.CenterStart) {
                    if (empty && placeholder != null) {
                        HzText(placeholder, step = HzType.md, color = c.fgSubtle, mono = mono, maxLines = 1)
                    }
                    HzSingleLineInput(style, inner)
                }
            },
        )
        if (clearable && !empty && enabled && !readOnly) {
            HzFieldClearButton(Modifier.testTag(HzTags.Item)) {
                text.clearText()
                focus.requestFocus()
                onClear?.invoke()
            }
        }
        if (empty && emptyTrailing != null) {
            Box(Modifier.testTag(HzTags.Item), contentAlignment = Alignment.Center) { emptyTrailing() }
        }
        if (trailing != null) Box(Modifier.testTag(HzTags.Item), contentAlignment = Alignment.Center) { trailing() }
    }
}

/**
 * A single-line field's inner text ([inner], from the `BasicTextField` decorator) in [style] on the web's baseline
 * ([hzWebBaseline]), one line high: Compose sizes an empty field a device pixel or two taller than its line, which
 * would move a centred placeholder off the line the typed text sits on.
 */
@Composable
internal fun HzSingleLineInput(style: TextStyle, inner: @Composable () -> Unit) {
    val line = with(LocalDensity.current) { style.lineHeight.toDp() }
    Box(Modifier.height(line).hzWebBaseline(style)) { inner() }
}

/** The 20px round clear button of a field: 12px close icon, `fg-subtle`, hover tint and `fg`, keyboard focus ring. */
@Composable
private fun HzFieldClearButton(modifier: Modifier, onClick: () -> Unit) {
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val c = HzTheme.colors
    Box(
        modifier
            .hzFocusRing(look.focused, CircleShape, c.focusRing)
            .size(20.dp)
            .background(if (look.hovered) c.hover else Color.Transparent, CircleShape)
            .clickable(source, indication = null, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = "Clear" },
        contentAlignment = Alignment.Center,
    ) {
        HzIcon(HzIcons.Close, size = 12.dp, color = if (look.hovered) c.fg else c.fgSubtle)
    }
}

/** Web `FormField` orientation: label above the field, or in a 144 wide column beside it. */
enum class HzFormFieldOrientation { Vertical, Horizontal }

/**
 * Label, hint and validation message around a field (web `FormField`). Vertical: the label block (`text-sm` medium,
 * a red `*` when [required], the `text-xs` subtle [hint] 2 below) 6 above the field; horizontal: the label block in
 * a 144 column 8 down from the top, 12 beside the field. The [message] sits 6 under the field in `text-xs`, toned and
 * iconed by [validation]. Fields inside read [validation], [required] and the label (their accessible name) from
 * [LocalHzFormField].
 */
@Composable
fun HzFormField(
    modifier: Modifier = Modifier,
    label: String? = null,
    hint: String? = null,
    message: String? = null,
    validation: HzValidation = HzValidation.None,
    required: Boolean = false,
    orientation: HzFormFieldOrientation = HzFormFieldOrientation.Vertical,
    content: @Composable () -> Unit,
) {
    val c = HzTheme.colors
    val horizontal = orientation == HzFormFieldOrientation.Horizontal
    val labelBlock: @Composable () -> Unit = {
        Column(
            if (horizontal) Modifier.width(144.dp).padding(top = 8.dp) else Modifier,
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            if (label != null) HzText(requiredLabel(label, required, c.danger), step = HzType.sm, color = c.fg, weight = HzType.medium)
            if (hint != null) HzText(hint, step = HzType.xs, color = c.fgSubtle)
        }
    }
    val fieldBlock: @Composable () -> Unit = {
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            CompositionLocalProvider(LocalHzFormField provides HzFormFieldContext(validation, required, label)) { content() }
            if (label == null && hint != null) HzText(hint, step = HzType.xs, color = c.fgSubtle)
            if (message != null) {
                val tone = when (validation) {
                    HzValidation.None -> c.fgMuted
                    HzValidation.Error -> c.dangerFg
                    HzValidation.Warning -> c.warningFg
                    HzValidation.Success -> c.successFg
                }
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                    val icon = when (validation) {
                        HzValidation.None -> null
                        HzValidation.Error -> HzIcons.Error
                        HzValidation.Warning -> HzIcons.Warning
                        HzValidation.Success -> HzIcons.Success
                    }
                    if (icon != null) HzIcon(icon, size = 12.dp, color = tone)
                    HzText(message, step = HzType.xs, color = tone)
                }
            }
        }
    }
    val hasLabel = label != null
    if (horizontal) {
        Row(modifier, horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
            if (hasLabel) labelBlock()
            fieldBlock()
        }
    } else {
        Column(modifier, verticalArrangement = Arrangement.spacedBy(6.dp)) {
            if (hasLabel) labelBlock()
            fieldBlock()
        }
    }
}

/** The label with the `ml-0.5 text-hz-danger` asterisk of required fields. */
private fun requiredLabel(label: String, required: Boolean, danger: Color): AnnotatedString = buildAnnotatedString {
    append(label)
    if (required) {
        append("\u2009") // web: ml-0.5 (2px), a thin space at 12px
        withStyle(SpanStyle(brush = hzTextBrush(danger))) { append("*") }
    }
}
