package com.horizonloop.a2ui.desktop

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicSecureTextField
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.setTextAndPlaceCursorAtEnd
import androidx.compose.foundation.interaction.collectIsFocusedAsState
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.rememberVectorPainter
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.A2uiChild
import com.horizonloop.a2ui.A2uiComponentScope
import com.horizonloop.a2ui.A2uiFlexRow
import com.horizonloop.a2ui.A2uiIcons
import com.horizonloop.a2ui.A2uiRenderers
import com.horizonloop.a2ui.A2uiView
import com.horizonloop.a2ui.HzChild
import com.horizonloop.a2ui.HzProps
import com.horizonloop.a2ui.ProvideA2uiActionInterceptor
import com.horizonloop.a2ui.a2uiInputBasis
import com.horizonloop.a2ui.core.DateLocale
import com.horizonloop.a2ui.core.MomentKind
import com.horizonloop.a2ui.core.asArray
import com.horizonloop.a2ui.core.asObject
import com.horizonloop.a2ui.core.asString
import com.horizonloop.desktop.HzButton
import com.horizonloop.desktop.HzButtonVariant
import com.horizonloop.desktop.HzCard
import com.horizonloop.desktop.HzCardPadding
import com.horizonloop.desktop.HzCheckbox
import com.horizonloop.desktop.HzDialog
import com.horizonloop.desktop.HzFormField
import com.horizonloop.desktop.HzIcon
import com.horizonloop.desktop.HzIcons
import com.horizonloop.desktop.HzMarkdown
import com.horizonloop.desktop.HzRadioGroup
import com.horizonloop.desktop.HzRadioOption
import com.horizonloop.desktop.HzSearchField
import com.horizonloop.desktop.HzSize
import com.horizonloop.desktop.HzSlider
import com.horizonloop.desktop.HzSliderTone
import com.horizonloop.desktop.HzTabItem
import com.horizonloop.desktop.HzTabPanel
import com.horizonloop.desktop.HzTabs
import com.horizonloop.desktop.HzTabsSize
import com.horizonloop.desktop.HzTabsVariant
import com.horizonloop.desktop.HzText
import com.horizonloop.desktop.HzTextField
import com.horizonloop.desktop.HzTheme
import com.horizonloop.desktop.HzToggleButton
import com.horizonloop.desktop.HzType
import com.horizonloop.desktop.hzWebBaseline
import com.horizonloop.desktop.HzValidation
import com.horizonloop.desktop.LocalHzContentColor
import com.horizonloop.desktop.hzDepth
import com.horizonloop.desktop.hzOpacity
import com.horizonloop.desktop.tokens.HzDesktopTokens as T
import com.horizonloop.desktop.tokens.HzShadowLayer

// The 18 A2UI Basic Catalog components drawn with Horizon Desktop, mapped as the web renderer (views.tsx) maps them
// onto the web library the desktop kit follows, with the HorizonUI catalog's extra props on the basic components.


private fun view(v: A2uiView): A2uiView = v

internal object DesktopBasic {
    val views: Map<String, A2uiView> = mapOf(
        "Text" to view { p, m -> TextView(p, m) },
        "Image" to view { p, m -> ImageView(p, m) },
        "Icon" to view { p, m -> IconView(p, m) },
        "Video" to view { p, m -> MediaView(p, m, video = true) },
        "AudioPlayer" to view { p, m -> MediaView(p, m, video = false) },
        "Row" to view { p, m -> RowView(p, m) },
        "Column" to view { p, m -> ColumnView(p, m) },
        "List" to view { p, m -> ListView(p, m) },
        "Card" to view { p, m -> CardView(p, m) },
        "Tabs" to view { p, m -> TabsView(p, m) },
        "Modal" to view { p, m -> ModalView(p, m) },
        "Divider" to view { p, m -> DividerView(p, m) },
        "Button" to view { p, m -> ButtonView(p, m) },
        "TextField" to view { p, m -> TextFieldView(p, m) },
        "CheckBox" to view { p, m -> CheckBoxView(p, m) },
        "ChoicePicker" to view { p, m -> ChoicePickerView(p, m) },
        "Slider" to view { p, m -> SliderView(p, m) },
        "DateTimeInput" to view { p, m -> DateTimeView(p, m) },
    )

    val renderers: A2uiRenderers = A2uiRenderers(views, pending = { m -> Pending(m) }, unsupported = { c, m -> Unsupported(c, m) })

    /** What stands in where Horizon Desktop has no counterpart. */
    val substitutes: Map<String, String> = mapOf(
        "Image" to "a Skia-decoded image on the card radius (no Horizon Desktop image view)",
        "Video" to "an HzCard row with the poster, the file name and an Open button (no JVM video player)",
        "AudioPlayer" to "an HzCard row with the description and an Open button (no JVM audio player)",
        "Modal" to "HzDialog opened by its trigger's action",
        "TextField" to "HzTextField; longText and obscured draw the hz-field well around a multi-line / secure input",
        "DateTimeInput" to "HzTextField with the locale's short date/time form and a calendar or clock glyph (no date picker)",
        "Divider" to "a 1px line-token rule (no Horizon Desktop divider)",
    )
}

/* ------------------------------------------------------------------------------------------------ helpers */

private val MARKDOWN_HINT = Regex("""(\*\*|__|`|^#{1,6} |^\s*[-*+] |^\s*\d+\. |\[[^\]]+\]\()""", RegexOption.MULTILINE)

private fun size(name: String?): HzSize = when (name) {
    "sm" -> HzSize.Sm
    "lg" -> HzSize.Lg
    else -> HzSize.Md
}

/** The HorizonUI `gap` prop (web spacing steps of 4px), 3 by default. */
private fun HzProps.gap(): Dp = ((number("gap") ?: 3.0) * 4).dp

/** An outline icon from the A2UI icon table, tinted with the content colour. */
@Composable
internal fun A2uiGlyph(vector: ImageVector, size: Dp, modifier: Modifier = Modifier, color: Color = LocalHzContentColor.current) {
    Image(rememberVectorPainter(vector), null, modifier.size(size), colorFilter = ColorFilter.tint(color))
}

/** A named icon (Basic Catalog or HorizonUI name) for a `leading` prop, or null when there is none. */
private fun leadingIcon(name: String?): (@Composable () -> Unit)? {
    val vector = name?.takeIf { it.isNotEmpty() }?.let { A2uiIcons.named(it, 1.6f) } ?: return null
    return { A2uiGlyph(vector, 16.dp) }
}

/** The web `Field`: label and failing `@checks` through HzFormField; the bare input when there is neither. */
@Composable
internal fun Field(label: String?, props: HzProps, modifier: Modifier, content: @Composable () -> Unit) {
    val error = props.error()
    if (label.isNullOrEmpty() && error == null) {
        Box(modifier) { content() }
        return
    }
    HzFormField(
        modifier,
        label = label?.takeIf { it.isNotEmpty() },
        message = error,
        validation = if (error == null) HzValidation.None else HzValidation.Error,
        content = content,
    )
}

/**
 * A TextFieldState following [shown] (the prop's display text): the agent's or another view's change replaces the
 * text; the user's edit goes to [onEdit].
 */
@Composable
internal fun rememberBoundText(shown: String, onEdit: (String) -> Unit): TextFieldState {
    val state = remember { TextFieldState(shown) }
    val current by rememberUpdatedState(shown)
    val edit by rememberUpdatedState(onEdit)
    LaunchedEffect(shown) {
        if (state.text.toString() != shown) state.setTextAndPlaceCursorAtEnd(shown)
    }
    LaunchedEffect(state) {
        snapshotFlow { state.text.toString() }.collect { text -> if (text != current) edit(text) }
    }
    return state
}

/** The `hz-field` well for inputs HzTextField does not cover (multi-line, secure). */
@Composable
internal fun FieldWell(
    source: MutableInteractionSource,
    invalid: Boolean,
    enabled: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit,
) {
    val c = HzTheme.colors
    val focused by source.collectIsFocusedAsState()
    val shape = RoundedCornerShape(HzTheme.radius.field)
    val shadow = buildList<HzShadowLayer> {
        if (invalid) add(HzShadowLayer(0.dp, 0.dp, 0.dp, 2.dp, c.danger, false))
        addAll(if (focused) HzTheme.shadows.focus else HzTheme.shadows.well)
    }
    Box(
        modifier
            .hzOpacity(if (enabled) 1f else 0.45f)
            .hzDepth(shadow, shape, if (focused) c.surface else c.well)
            .padding(horizontal = 12.dp, vertical = 8.dp),
        content = content,
    )
}

/* ------------------------------------------------------------------------------------------------ display */

@Composable
private fun A2uiComponentScope.TextView(p: HzProps, m: Modifier) {
    val text = p.text("text")
    val c = HzTheme.colors
    when {
        p.string("variant") == "caption" -> HzText(text, m, step = HzType.sm, color = c.fgMuted)
        MARKDOWN_HINT.containsMatchIn(text) -> HzMarkdown(text, m)
        else -> {
            // A2UI 0.9 heading variants (`h1`…`h5`) as markdown headings; 1.0 writes `#` markers.
            val variant = p.string("variant").orEmpty()
            val level = if (variant.length == 2 && variant[0] == 'h') variant[1].digitToIntOrNull() else null
            if (level != null) HzMarkdown("#".repeat(level) + " " + text, m)
            else HzText(text, m, step = HzType.md)
        }
    }
}

@Composable
private fun A2uiComponentScope.ImageView(p: HzProps, m: Modifier) {
    val url = p.string("url")?.trim()?.takeIf { DesktopImages.isLoadable(it) } ?: return
    val variant = p.string("variant") ?: "mediumFeature"
    val image by rememberA2uiImage(url)
    val shape = if (variant == "avatar") CircleShape else RoundedCornerShape(HzTheme.radius.card)
    val scale = when (p.string("fit")) {
        "contain" -> ContentScale.Fit
        "cover" -> ContentScale.Crop
        "none" -> ContentScale.None
        "scaleDown" -> ContentScale.Inside
        else -> ContentScale.FillBounds
    }
    val bitmap = image
    val aspect = bitmap?.let { it.width.toFloat() / it.height.coerceAtLeast(1) } ?: (16f / 9f)
    val sized = when (variant) {
        "icon" -> Modifier.size(24.dp)
        "avatar" -> Modifier.size(40.dp)
        "smallFeature" -> Modifier.size(96.dp)
        "largeFeature" -> Modifier.fillMaxWidth().aspectRatio(aspect)
        "header" -> Modifier.fillMaxWidth().height(200.dp)
        else -> Modifier.widthIn(max = 240.dp).fillMaxWidth().aspectRatio(aspect)
    }
    val box = m.then(sized).clip(shape)
    if (bitmap == null) Box(box.background(HzTheme.colors.well))
    else Image(bitmap, p.string("description"), box, contentScale = scale)
}

@Composable
private fun A2uiComponentScope.IconView(p: HzProps, m: Modifier) {
    val name = p.json("name")
    val vector = name.asObject?.get("svgPath").asString?.let { A2uiIcons.svg(it, 1.6f) }
        ?: A2uiIcons.namedOrHelp(name.asString.orEmpty(), 1.6f)
    A2uiGlyph(vector, 20.dp, m, HzTheme.colors.fg)
}

/** Video and AudioPlayer: no JVM player without new dependencies, so a card row that opens the media externally. */
@Composable
private fun A2uiComponentScope.MediaView(p: HzProps, m: Modifier, video: Boolean) {
    val url = p.string("url")?.trim()?.takeIf { DesktopImages.isLoadable(it) }
    val c = HzTheme.colors
    val uri = LocalUriHandler.current
    val poster = if (video) p.string("posterUrl")?.trim()?.takeIf { DesktopImages.isLoadable(it) } else null
    val posterImage by rememberA2uiImage(poster)
    val title = p.string("description")?.takeIf { it.isNotEmpty() }
        ?: url?.substringBefore('?')?.substringAfterLast('/')?.takeIf { it.isNotEmpty() && !url.startsWith("data:") }
        ?: if (video) "Video" else "Audio"
    HzCard(m.fillMaxWidth(), padding = HzCardPadding.Sm) {
        posterImage?.let { bitmap ->
            Image(
                bitmap, null,
                Modifier.fillMaxWidth().aspectRatio(bitmap.width.toFloat() / bitmap.height.coerceAtLeast(1))
                    .clip(RoundedCornerShape(HzTheme.radius.control)),
                contentScale = ContentScale.Crop,
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(T.Space.s8), verticalAlignment = Alignment.CenterVertically) {
            HzIcon(if (video) HzIcons.Play else HzIcons.Play, color = c.fgMuted)
            HzText(title, Modifier.weight(1f), step = HzType.sm, color = c.fgMuted, maxLines = 1)
            if (url != null) {
                HzButton(
                    "Open", { uri.openUri(url) }, variant = HzButtonVariant.Ghost, size = HzSize.Sm,
                    leading = { HzIcon(HzIcons.ExternalLink) },
                )
            }
        }
    }
}

/* ------------------------------------------------------------------------------------------------ layout */

private fun A2uiComponentScope.weight(child: A2uiChild): Float? =
    peek(child)?.number("weight")?.toFloat()?.takeIf { it > 0f }

@Composable
private fun A2uiComponentScope.RowView(p: HzProps, m: Modifier) {
    val children = p.children()
    val justify = p.string("justify")
    val gap = p.gap()
    val arrangement = when (justify) {
        "center" -> Arrangement.spacedBy(gap, Alignment.CenterHorizontally)
        "end" -> Arrangement.spacedBy(gap, Alignment.End)
        "spaceBetween" -> Arrangement.SpaceBetween
        "spaceAround" -> Arrangement.SpaceAround
        "spaceEvenly" -> Arrangement.SpaceEvenly
        else -> Arrangement.spacedBy(gap)
    }
    val align = when (p.string("align") ?: "center") {
        "start" -> Alignment.Top
        "end" -> Alignment.Bottom
        else -> Alignment.CenterVertically
    }
    val weights = children.map { weight(it) }
    val fill = (justify != null && justify != "start") || weights.any { it != null }
    val row = if (fill) m.fillMaxWidth() else m
    if (p.flag("wrap")) {
        @OptIn(ExperimentalLayoutApi::class)
        FlowRow(row, horizontalArrangement = arrangement, verticalArrangement = Arrangement.spacedBy(gap)) {
            children.forEach { HzChild(it) }
        }
        return
    }
    if (weights.all { it == null }) {
        // No weights: the web's flex row, each child at its content's width (A2uiFlexRow).
        A2uiFlexRow(gap, justify ?: "start", align, row) { children.forEach { HzChild(it) } }
        return
    }
    // Weighted children take all free space, so a CSS flex `justify` has nothing left to distribute: keep the gap.
    Row(row, horizontalArrangement = Arrangement.spacedBy(gap), verticalAlignment = align) {
        children.forEachIndexed { i, child ->
            HzChild(child, weights[i]?.let { Modifier.weight(it) } ?: Modifier)
        }
    }
}

@Composable
private fun A2uiComponentScope.ColumnView(p: HzProps, m: Modifier) {
    val gap = p.gap()
    val arrangement = when (p.string("justify")) {
        "center" -> Arrangement.spacedBy(gap, Alignment.CenterVertically)
        "end" -> Arrangement.spacedBy(gap, Alignment.Bottom)
        "spaceBetween" -> Arrangement.SpaceBetween
        "spaceAround" -> Arrangement.SpaceAround
        "spaceEvenly" -> Arrangement.SpaceEvenly
        else -> Arrangement.spacedBy(gap)
    }
    val alignName = p.string("align") ?: "stretch"
    val align = when (alignName) {
        "center" -> Alignment.CenterHorizontally
        "end" -> Alignment.End
        else -> Alignment.Start
    }
    // CSS flex column: `stretch` (the default) gives every child the column's width. A column's height is its
    // content's, so `weight` (a main-axis share) has nothing to share here.
    val childModifier = if (alignName == "stretch") Modifier.fillMaxWidth() else Modifier
    Column(m.fillMaxWidth(), verticalArrangement = arrangement, horizontalAlignment = align) {
        p.children().forEach { HzChild(it, childModifier) }
    }
}

@Composable
private fun A2uiComponentScope.ListView(p: HzProps, m: Modifier) {
    val children = p.children()
    val gap = T.Space.s12
    if (p.string("direction") == "horizontal") {
        @OptIn(ExperimentalLayoutApi::class)
        FlowRow(m.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(gap), verticalArrangement = Arrangement.spacedBy(gap)) {
            children.forEach { HzChild(it) }
        }
    } else {
        val align = when (p.string("align")) {
            "center" -> Alignment.CenterHorizontally
            "end" -> Alignment.End
            else -> Alignment.Start
        }
        val childModifier = if (p.string("align") == "stretch" || p.string("align") == null) Modifier.fillMaxWidth() else Modifier
        Column(m.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(gap), horizontalAlignment = align) {
            children.forEach { HzChild(it, childModifier) }
        }
    }
}

@Composable
private fun A2uiComponentScope.CardView(p: HzProps, m: Modifier) {
    val padding = when (p.string("padding")) {
        "none" -> HzCardPadding.None
        "sm" -> HzCardPadding.Sm
        "lg" -> HzCardPadding.Lg
        else -> HzCardPadding.Md
    }
    val actions = p.child("actions")
    val footer = p.child("footer")
    val child = p.child("child")
    HzCard(
        m.fillMaxWidth(),
        elevation = p.number("elevation")?.toInt()?.coerceIn(0, 4) ?: 1,
        padding = padding,
        title = p.string("title")?.takeIf { it.isNotEmpty() },
        description = p.string("description")?.takeIf { it.isNotEmpty() },
        actions = actions?.let { { HzChild(it) } },
        footer = footer?.let { { HzChild(it) } },
        onClick = if (p.flag("interactive") || p.hasAction("onClick")) ({ p.perform("onClick") }) else null,
        enabled = !p.flag("disabled"),
    ) {
        if (child != null) HzChild(child, Modifier.fillMaxWidth())
    }
}

@Composable
private fun A2uiComponentScope.TabsView(p: HzProps, m: Modifier) {
    val titles = p.list("tabs").map { (it as? Map<*, *>)?.get("title")?.toString().orEmpty() }
    val ids = p.raw["tabs"].asArray?.map { it.asObject?.get("child").asString } ?: emptyList()
    var selected by remember { mutableStateOf("0") }
    HzTabs(
        titles.mapIndexed { i, title -> HzTabItem(i.toString(), title) },
        m.fillMaxWidth(),
        value = selected,
        onValueChange = { selected = it },
        variant = if (p.string("variant") == "underline") HzTabsVariant.Underline else HzTabsVariant.Pill,
        size = if (p.string("size") == "sm") HzTabsSize.Sm else HzTabsSize.Md,
    ) {
        ids.forEachIndexed { i, id ->
            HzTabPanel(i.toString()) { if (id != null) HzChild(id, Modifier.fillMaxWidth()) }
        }
    }
}

/** Modal: the trigger drawn in place; its action (any action below it) opens an HzDialog with the content. */
@Composable
private fun A2uiComponentScope.ModalView(p: HzProps, m: Modifier) {
    var open by remember { mutableStateOf(false) }
    val trigger = p.child("trigger")
    val content = p.child("content")
    Box(m) {
        ProvideA2uiActionInterceptor({ _, _ -> open = true; false }) {
            if (trigger != null) HzChild(trigger)
        }
    }
    if (open) {
        HzDialog(open, { open = it }) {
            if (content != null) HzChild(content, Modifier.fillMaxWidth())
        }
    }
}

/** Divider: a 1px hairline; `label` splits it around caps text; `dashed` draws a dashed line-strong rule. */
@Composable
private fun A2uiComponentScope.DividerView(p: HzProps, m: Modifier) {
    val c = HzTheme.colors
    val label = p.string("label")?.takeIf { it.isNotEmpty() }
    when {
        p.string("axis") == "vertical" -> Box(m.width(1.dp).heightIn(min = 16.dp).background(c.line))
        label != null -> Row(m.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(T.Space.s12), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.weight(1f).height(1.dp).background(c.line))
            HzText(label.uppercase(), step = HzType.xs, color = c.fgSubtle, tracking = T.Type.Tracking.wide, maxLines = 1)
            Box(Modifier.weight(1f).height(1.dp).background(c.line))
        }
        p.string("variant") == "dashed" -> Canvas(m.fillMaxWidth().height(1.dp)) {
            drawLine(c.lineStrong, Offset(0f, size.height / 2), Offset(size.width, size.height / 2), 1.dp.toPx(),
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(3.dp.toPx(), 3.dp.toPx())))
        }
        else -> Box(m.fillMaxWidth().height(1.dp).background(c.line))
    }
}

/* ------------------------------------------------------------------------------------------------ inputs */

private fun buttonVariant(name: String?): HzButtonVariant = when (name) {
    null, "default", "secondary" -> HzButtonVariant.Secondary
    "borderless", "ghost" -> HzButtonVariant.Ghost
    "primary" -> HzButtonVariant.Primary
    "accent" -> HzButtonVariant.Accent
    "soft" -> HzButtonVariant.Soft
    "danger" -> HzButtonVariant.Danger
    "ai" -> HzButtonVariant.Ai
    else -> HzButtonVariant.Secondary
}

/** Button: HzButton titled by `label` or a Text child; any other child (an Icon, a Row) inside the same control. */
@Composable
private fun A2uiComponentScope.ButtonView(p: HzProps, m: Modifier) {
    val childId = p.child("child")
    val child = childId?.let(::child)
    val childProps = child?.let(::peek)
    val title = p.string("label")?.takeIf { it.isNotEmpty() }
        ?: childProps?.takeIf { it.component == "Text" }?.string("text")
    val enabled = !p.flag("disabled") && p.valid
    val modifier = if (p.flag("fullWidth")) m.fillMaxWidth() else m
    val onClick = { p.perform("action") }
    if (title != null || child == null) {
        HzButton(
            title ?: "", onClick, modifier,
            variant = buttonVariant(p.string("variant")),
            size = size(p.string("size")),
            enabled = enabled,
            loading = p.flag("loading"),
            leading = leadingIcon(p.string("leading")),
        )
    } else {
        HzButton(
            null, onClick, modifier,
            variant = buttonVariant(p.string("variant")),
            size = size(p.string("size")),
            enabled = enabled,
            loading = p.flag("loading"),
            square = childProps?.component == "Icon",
            leading = { HzChild(child) },
            contentDescription = label(child),
        )
    }
}

@Composable
private fun A2uiComponentScope.TextFieldView(p: HzProps, m: Modifier) {
    val label = p.string("label")
    val error = p.error()
    val enabled = !p.flag("disabled")
    val text = rememberBoundText(p.text("value")) { p.write("value", it) }
    val placeholder = p.string("placeholder")
    val mono = p.flag("mono")
    val variant = p.string("variant") ?: "shortText"
    Field(label, p, m.fillMaxWidth()) {
        when (variant) {
            "longText" -> {
                val source = remember { MutableInteractionSource() }
                // The web TextArea: 3 rows of 20 (md) in the well's 8 + 8, 76 high.
                FieldWell(source, error != null, enabled, Modifier.fillMaxWidth()) {
                    TextInput(text, source, placeholder, enabled, mono, secure = false)
                }
            }
            "obscured" -> {
                val source = remember { MutableInteractionSource() }
                FieldWell(source, error != null, enabled, Modifier.fillMaxWidth().height(HzTheme.sizes.field).a2uiInputBasis()) {
                    Box(Modifier.align(Alignment.CenterStart)) { TextInput(text, source, placeholder, enabled, mono, secure = true) }
                }
            }
            else -> HzTextField(
                text, Modifier.fillMaxWidth().a2uiInputBasis(p.string("leading") != null, p.flag("clearable") && text.text.isNotEmpty()),
                size = size(p.string("size")),
                placeholder = placeholder,
                enabled = enabled,
                validation = if (error != null) HzValidation.Error else null,
                leading = leadingIcon(p.string("leading")),
                clearable = p.flag("clearable"),
                mono = mono || variant == "number",
                contentDescription = label,
            )
        }
    }
}

/** The input inside [FieldWell]: multi-line text, or a secure single line. */
@Composable
private fun TextInput(
    text: TextFieldState,
    source: MutableInteractionSource,
    placeholder: String?,
    enabled: Boolean,
    mono: Boolean,
    secure: Boolean,
) {
    val c = HzTheme.colors
    val style = com.horizonloop.desktop.hzTextStyle(HzType.md, color = c.fg, mono = mono)
    val decorator: @Composable (@Composable () -> Unit) -> Unit = { inner ->
        Box {
            if (text.text.isEmpty() && placeholder != null) HzText(placeholder, step = HzType.md, color = c.fgSubtle, mono = mono)
            Box(Modifier.hzWebBaseline(style)) { inner() }
        }
    }
    if (secure) {
        BasicSecureTextField(
            text, Modifier.fillMaxWidth(), enabled = enabled, textStyle = style, interactionSource = source,
            cursorBrush = SolidColor(c.fg), decorator = { decorator(it) },
        )
    } else {
        BasicTextField(
            text, Modifier.fillMaxWidth(), enabled = enabled, textStyle = style, interactionSource = source,
            lineLimits = TextFieldLineLimits.MultiLine(minHeightInLines = 3), cursorBrush = SolidColor(c.fg),
            decorator = { decorator(it) },
        )
    }
}

@Composable
private fun A2uiComponentScope.CheckBoxView(p: HzProps, m: Modifier) {
    Field(null, p, m) {
        HzCheckbox(
            p.flag("value"), { p.write("value", it) },
            label = p.string("label"),
            description = p.string("description")?.takeIf { it.isNotEmpty() },
            enabled = !p.flag("disabled"),
        )
    }
}

@Composable
private fun A2uiComponentScope.ChoicePickerView(p: HzProps, m: Modifier) {
    val label = p.string("label")
    val value = p.stringList("value") ?: emptyList()
    val multiple = p.string("variant") == "multipleSelection"
    val filter = remember { TextFieldState() }
    val query = filter.text.toString()
    val options = p.list("options").mapNotNull { o ->
        val map = o as? Map<*, *> ?: return@mapNotNull null
        val optionValue = map["value"]?.toString() ?: return@mapNotNull null
        optionValue to (map["label"]?.toString() ?: optionValue)
    }.filter { query.isEmpty() || it.second.contains(query, ignoreCase = true) }
    val toggle = { v: String, on: Boolean ->
        p.write("value", if (multiple) (if (on) value.filter { it != v } + v else value.filter { it != v }) else if (on) listOf(v) else emptyList())
    }
    val enabled = !p.flag("disabled")
    Field(label, p, m.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(T.Space.s8)) {
            if (p.flag("filterable")) HzSearchField(filter, placeholder = "Filter", size = HzSize.Sm)
            when {
                p.string("displayStyle") == "chips" -> {
                    @OptIn(ExperimentalLayoutApi::class)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(T.Space.s8), verticalArrangement = Arrangement.spacedBy(T.Space.s8)) {
                        options.forEach { (v, l) -> HzToggleButton(l, v in value, { toggle(v, it) }, size = HzSize.Sm, enabled = enabled) }
                    }
                }
                multiple -> options.forEach { (v, l) -> HzCheckbox(v in value, { toggle(v, it) }, label = l, enabled = enabled) }
                else -> HzRadioGroup(
                    options.map { (v, l) -> HzRadioOption(v, l) },
                    value.firstOrNull(),
                    { toggle(it, true) },
                    enabled = enabled,
                    contentDescription = label,
                )
            }
        }
    }
}

@Composable
private fun A2uiComponentScope.SliderView(p: HzProps, m: Modifier) {
    val min = p.number("min") ?: 0.0
    val max = p.number("max") ?: 100.0
    val steps = p.number("steps")?.takeIf { it > 0 }
    val step = if (steps != null) (max - min) / steps else if (max - min > 10) 1.0 else (max - min) / 100
    val label = p.string("label")
    Field(label, p, m.fillMaxWidth()) {
        HzSlider(
            listOf((p.number("value") ?: min).toFloat()),
            { p.write("value", it.first().toDouble()) },
            Modifier.fillMaxWidth(),
            min = min.toFloat(),
            max = max.toFloat(),
            step = step.toFloat(),
            showValue = p.bool("showValue") ?: true,
            marks = p.list("marks").mapNotNull { (it as? Number)?.toFloat() },
            enabled = !p.flag("disabled"),
            tone = if (p.string("tone") == "ai") HzSliderTone.Ai else HzSliderTone.Accent,
            contentDescription = label,
        )
    }
}

/**
 * DateTimeInput: the web's browser date/time input, an HzTextField in the locale's short form (`24.12.2026`,
 * `12/24/2026, 02:30 PM`) with its picker glyph. The data model keeps ISO 8601: what parses is written as ISO, an
 * emptied field as "", anything else stays in the field marked invalid.
 */
@Composable
private fun A2uiComponentScope.DateTimeView(p: HzProps, m: Modifier) {
    val kind = MomentKind.of(p.flag("enableDate"), p.flag("enableTime"))
    val locale = remember { DateLocale.system() }
    val value = p.text("value")
    val shown = locale.format(kind, value) ?: value
    var invalid by remember { mutableStateOf(false) }
    val text = rememberBoundText(shown) { typed ->
        val iso = locale.parse(kind, typed)
        invalid = iso == null && typed.isNotBlank()
        when {
            iso != null -> p.write("value", iso)
            typed.isBlank() -> p.write("value", "")
        }
    }
    val error = p.error()
    val c = HzTheme.colors
    Field(p.string("label"), p, m.fillMaxWidth()) {
        HzTextField(
            text, Modifier.fillMaxWidth(),
            placeholder = locale.placeholder(kind),
            enabled = !p.flag("disabled"),
            validation = if (error != null || invalid) HzValidation.Error else null,
            trailing = { HzIcon(if (kind == MomentKind.Time) HzIcons.Clock else HzIcons.Calendar, color = c.fg) },
            contentDescription = p.string("label"),
        )
    }
}

/* ------------------------------------------------------------------------------------------------ stand-ins */

/** A component that has not arrived: a still placeholder line (progressive rendering). */
@Composable
private fun Pending(m: Modifier) {
    Box(m.fillMaxWidth(0.6f).height(12.dp).clip(RoundedCornerShape(HzTheme.radius.chip)).background(HzTheme.colors.well))
}

@Composable
private fun Unsupported(component: String, m: Modifier) {
    HzText("Unsupported component $component", m, step = HzType.sm, color = HzTheme.colors.fgSubtle)
}
