package com.horizonloop.mobile

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.horizonloop.mobile.tokens.HzTokens

/**
 * The 44 nav bar: optional back button, a centred title (with an optional subtitle under it), trailing actions.
 * Lay it out below the status bar inset.
 */
@Composable
fun HzNavBar(
    modifier: Modifier = Modifier,
    title: String? = null,
    subtitle: String? = null,
    onBack: (() -> Unit)? = null,
    actions: @Composable RowScope.() -> Unit = {},
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(HzTheme.size.navBar)
            .padding(horizontal = HzTheme.space.sm),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (onBack != null) HzIconButton(HzIcons.ChevronLeft, "Back", onBack)
        Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
            if (title != null) {
                if (subtitle == null) {
                    HzText(title, style = HzType.navTitle, textAlign = TextAlign.Center, maxLines = 1)
                } else {
                    HzText(title, style = HzType.navTitleStacked, textAlign = TextAlign.Center, maxLines = 1)
                    HzText(subtitle, style = HzType.navSubtitle, color = HzTheme.colors.muted, maxLines = 1)
                }
            }
        }
        actions()
    }
}

data class HzTabItem(val label: String, val icon: ImageVector, val badge: String? = null)

/**
 * The floating tab bar, the one raised tray of a tab screen: a 64 pill, 6 inset, 4 between tabs; the selected tab
 * is the raised thumb (radius 32 − 6 = 26, half its height). Place it 16 from the sides, 4 above the bottom inset.
 */
@Composable
fun HzTabBar(items: List<HzTabItem>, selectedIndex: Int, onSelect: (Int) -> Unit, modifier: Modifier = Modifier) {
    val colors = HzTheme.colors
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(HzTheme.size.tabBar)
            .testTag(HzTags.Tray)
            .hzDepth(HzTheme.depths.tray, CircleShape)
            .padding(HzTheme.size.tabBarPadding),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.size.tabBarGap),
    ) {
        items.forEachIndexed { i, item ->
            val selected = i == selectedIndex
            Box(
                Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .testTag(HzTags.Key)
                    .hzSelectable(selected, CircleShape, Role.Tab) { if (!selected) hzSelectionHaptic(); onSelect(i) }
                    .then(if (selected) Modifier.hzDepth(HzTheme.depths.raised, CircleShape) else Modifier),
                contentAlignment = Alignment.Center,
            ) {
                CompositionLocalProvider(LocalHzContentColor provides if (selected) colors.fg else colors.muted) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        HzIcon(item.icon)
                        HzText(item.label, style = HzType.tab, maxLines = 1)
                    }
                }
                if (item.badge != null) {
                    // Centre 11 right of and 9 above the tab's centre (the design's badge sits on the icon's corner).
                    HzBadge(item.badge, Modifier.offset(x = 11.dp, y = (-9).dp))
                }
            }
        }
    }
}

/** An 18 risk-red count badge. */
@Composable
fun HzBadge(text: String, modifier: Modifier = Modifier) {
    Box(
        modifier
            .sizeIn(minWidth = HzTheme.size.badge, minHeight = HzTheme.size.badge)
            .background(HzTheme.colors.risk, CircleShape)
            .padding(horizontal = 5.dp),
        contentAlignment = Alignment.Center,
    ) {
        HzText(text, style = HzType.badge, color = HzTheme.colors.accentFg, textAlign = TextAlign.Center, maxLines = 1)
    }
}

/**
 * A pill toast on the tray surface: optional icon, one line of text, optional ghost action. Place it 16 from the
 * sides, above the tab bar.
 */
@Composable
fun HzToast(
    text: String,
    modifier: Modifier = Modifier,
    icon: ImageVector? = null,
    iconTint: Color = HzTheme.colors.fg,
    actionLabel: String? = null,
    onAction: () -> Unit = {},
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = HzTheme.size.toast)
            .testTag(HzTags.Tray)
            .hzDepth(HzTheme.depths.tray, CircleShape)
            .padding(start = HzTheme.space.lg, top = HzTheme.space.sm, end = HzTheme.space.sm, bottom = HzTheme.space.sm),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) HzIcon(icon, size = HzTheme.size.iconSmall, tint = iconTint)
        HzText(text, Modifier.weight(1f), style = HzType.subheadStrong, maxLines = 1)
        if (actionLabel != null) {
            HzButton(actionLabel, onAction, variant = HzButtonVariant.Ghost, size = HzButtonSize.Small)
        }
    }
}

/**
 * The bottom composer tray of a conversation: attach, a sunken pill field, send. A 60 pill, 8 inset, 4 between:
 * the 44 controls have radius 30 − 8 = 22. Attach and send are ghost keys: the field is the tray's one sunken
 * element and nothing inside it is raised. Place it 12 from the sides, 4 above the bottom inset.
 */
@Composable
fun HzComposer(
    state: TextFieldState,
    placeholder: String,
    onAttach: () -> Unit,
    onSend: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(HzTheme.size.composer)
            .testTag(HzTags.Tray)
            .hzDepth(HzTheme.depths.tray, CircleShape)
            .padding(HzTheme.size.composerPadding),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzIconButton(HzIcons.Paperclip, "Attach", onAttach, Modifier.testTag(HzTags.Key))
        HzField(state, placeholder, Modifier.weight(1f).testTag(HzTags.Key), pill = true)
        HzIconButton(HzIcons.ArrowUp, "Send", onSend, Modifier.testTag(HzTags.Key), iconSize = HzTheme.size.iconSmall)
    }
}

/**
 * The bottom action tray of a pushed screen: a 68 pill, 8 inset, 8 between its buttons (radius 34 − 8 = 26 = half of
 * a 52 button). Give the buttons `Modifier.weight(1f)`. Place it 16 from the sides, 4 above the bottom inset.
 */
@Composable
fun HzActionBar(modifier: Modifier = Modifier, content: @Composable RowScope.() -> Unit) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(HzTheme.size.actionBar)
            .testTag(HzTags.Tray)
            .hzDepth(HzTheme.depths.tray, CircleShape)
            .padding(HzTheme.size.actionBarPadding),
        horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}
