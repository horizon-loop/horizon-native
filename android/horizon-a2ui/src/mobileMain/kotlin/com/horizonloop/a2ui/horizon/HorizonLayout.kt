package com.horizonloop.a2ui.horizon

import com.horizonloop.a2ui.A2uiComponentScope
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.HzChild
import com.horizonloop.a2ui.HzProps
import com.horizonloop.a2ui.NamedIcon
import com.horizonloop.mobile.HzSegmented
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.LocalHzContentColor
import com.horizonloop.mobile.hzClickable
import com.horizonloop.mobile.hzDepth
import com.horizonloop.mobile.tokens.HzTokens

// HorizonUI layout and action components on the phone: Tray, IconButton, ButtonGroup, SegmentedControl, Link,
// FormField.

/** `Tray`: the raised tray (the screen's one raised strip) holding controls. */
@Composable
internal fun A2uiComponentScope.Tray(p: HzProps, modifier: Modifier) {
    val small = p.string("padding") == "sm"
    val shape = if (p.string("radius") == "key") RoundedCornerShape(HzTheme.radius.card) else CircleShape
    Row(
        modifier.fillMaxWidth().hzDepth(HzTheme.depths.tray, shape).padding(if (small) 6.dp else 8.dp),
        horizontalArrangement = Arrangement.spacedBy(if (small) 4.dp else 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        p.children().forEach { HzChild(it) }
    }
}

/**
 * `IconButton`: the kit's 44 round icon button (ghost, raised when selected or `secondary`, AI fill) with a
 * HorizonUI icon name.
 */
@Composable
internal fun IconButton(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val variant = p.string("variant") ?: "ghost"
    val selected = p.bool("selected") == true
    val loading = p.bool("loading") == true
    val disabled = p.bool("disabled") == true || loading
    val iconSize = when (p.string("size")) {
        "sm" -> HzTheme.size.iconXSmall
        "lg" -> HzTheme.size.icon
        else -> HzTheme.size.iconSmall
    }
    val depth = when {
        variant == "ai" -> HzTheme.depths.ai
        variant == "secondary" || selected -> HzTheme.depths.raised
        else -> null
    }
    val label = p.string("label") ?: ""
    Box(
        modifier
            .size(HzTheme.size.iconButton)
            .alpha(if (disabled && !loading) 0.5f else 1f)
            .semantics {
                contentDescription = label
                this.selected = selected
            }
            .hzClickable(CircleShape, enabled = !disabled, role = Role.Button) { p.perform("onClick") }
            .then(if (depth != null) Modifier.hzDepth(depth, CircleShape) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        val tint = if (variant == "ai") c.accentFg else c.fg
        if (loading) MobileSpinner(iconSize, tint) else NamedIcon(p.string("icon") ?: "Help", size = iconSize, tint = tint)
    }
}

/** `ButtonGroup`: buttons side by side; `attached` sets them in one sunken pill well (the segmented recipe). */
@Composable
internal fun A2uiComponentScope.ButtonGroup(p: HzProps, modifier: Modifier) {
    val children = p.children()
    if (p.bool("attached") == true) {
        Row(
            modifier.hzDepth(HzTheme.depths.sunken, CircleShape).padding(HzTheme.size.segmentedPadding),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.size.segmentedGap),
            verticalAlignment = Alignment.CenterVertically,
        ) { children.forEach { HzChild(it) } }
    } else {
        Row(
            modifier,
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) { children.forEach { HzChild(it) } }
    }
}

/** `SegmentedControl`: `HzSegmented`; the choice writes the option's value to the bound path. */
@Composable
internal fun SegmentedControl(p: HzProps, modifier: Modifier) {
    val options = p.list("options").jsons()
    if (options.isEmpty()) return
    val values = options.map { it.str("value") ?: "" }
    val current = p.string("value")
    val choose = p.writer("value")
    val disabled = p.bool("disabled") == true
    HzSegmented(
        options = options.map { it.str("label") ?: it.str("value") ?: "" },
        selectedIndex = values.indexOf(current).coerceAtLeast(0),
        onSelect = { i -> if (!disabled && !options[i].flag("disabled")) choose(values[i]) },
        modifier = modifier.alpha(if (disabled) 0.5f else 1f),
        textStyle = if (p.string("size") == "lg") sans(15, 20, 500) else HzType.chip,
    )
}

/** `Link`: accent text (muted when `muted`) with a 44 tap target; external links show an arrow. */
@Composable
internal fun Link(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val muted = p.bool("muted") == true
    val href = p.string("href")
    val uri = LocalUriHandler.current
    val color = if (muted) c.muted else c.accentText
    Row(
        modifier
            .heightIn(min = HzTheme.size.minTarget)
            .hzClickable(null, role = Role.Button) { href?.let { runCatching { uri.openUri(it) } } },
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzText(
            p.string("label") ?: "",
            style = HzType.bodyStrong.copy(textDecoration = if (muted) null else TextDecoration.Underline),
            color = color,
        )
        if (p.bool("external") == true) NamedIcon("ArrowUpRight", size = 14.dp, tint = color)
    }
}

/**
 * `FormField`: label (footnote, muted; risk asterisk when required) over the input, then the hint or the
 * validation message in its tone. Horizontal: the label beside the input.
 */
@Composable
internal fun A2uiComponentScope.FormField(p: HzProps, modifier: Modifier) {
    val label = p.string("label")
    val required = p.bool("required") == true
    val child = p.child("child")
    val title: @Composable (Modifier) -> Unit = { m ->
        if (!label.isNullOrEmpty()) {
            Row(m, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                HzText(label, style = HzType.footnote, color = HzTheme.colors.muted)
                if (required) HzText("*", style = HzType.footnote, color = HzTheme.colors.riskFg)
            }
        }
    }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
        if (p.string("orientation") == "horizontal") {
            Row(
                Modifier.fillMaxWidth().heightIn(min = HzTheme.size.row),
                horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                title(Modifier.weight(1f))
                if (child != null) HzChild(child)
            }
        } else {
            title(Modifier)
            if (child != null) HzChild(child)
        }
        FormFooter(p)
    }
}

@Composable
private fun FormFooter(p: HzProps) {
    val validation = p.string("validation") ?: "none"
    val message = p.string("message")
    val hint = p.string("hint")
    if (!message.isNullOrEmpty() && validation != "none") {
        val tone = when (validation) {
            "error" -> MobileTone.Risk
            "warning" -> MobileTone.Warn
            else -> MobileTone.Ok
        }
        val icon = when (validation) {
            "error" -> "Error"
            "warning" -> "Warning"
            else -> "Check"
        }
        CompositionLocalProvider(LocalHzContentColor provides tone.fg()) {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                NamedIcon(icon, size = 14.dp)
                HzText(message, style = HzType.caption)
            }
        }
    } else if (!hint.isNullOrEmpty()) {
        MobileCaption(hint, style = HzType.caption)
    }
}
