package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/**
 * Test tags the padding audits read: containers tag themselves [Tray], their items [Key]; a control's content parts
 * (icon slot, label, spinner) are [Item].
 */
object HzTags {
    const val Tray = "hz-tray"
    const val Key = "hz-key"
    const val Item = "hz-item"
}

/** Web `Tray` padding: `sm` 6 (`p-1.5`), `md` the scale's tray padding (`p-hz-tray-pad`: 8; small 4). */
enum class HzTrayPadding {
    Sm, Md;

    val value: androidx.compose.ui.unit.Dp
        @Composable @ReadOnlyComposable get() = if (this == Sm) 6.dp else HzTheme.trayPad
}

/** Web `Tray` radius: `Key` card 12, `Tray` 16, `Full` a pill (one-row toolbars of round keys). */
enum class HzTrayRadius { Key, Tray, Full }

@Composable @ReadOnlyComposable
internal fun HzTrayRadius.shape(): Shape = when (this) {
    HzTrayRadius.Key -> RoundedCornerShape(HzTheme.radius.card)
    HzTrayRadius.Tray -> RoundedCornerShape(HzTheme.radius.tray)
    HzTrayRadius.Full -> CircleShape
}

/**
 * Raised tactile container for toolbars, action bars and palettes (web `Tray`, `hz-tray`): the tray gradient and
 * shadow, a row of items centred vertically with an 8 gap, padded evenly (P2).
 */
@Composable
fun HzTray(
    modifier: Modifier = Modifier,
    padding: HzTrayPadding = HzTrayPadding.Md,
    radius: HzTrayRadius = HzTrayRadius.Tray,
    gap: androidx.compose.ui.unit.Dp = 8.dp,
    content: @Composable RowScope.() -> Unit,
) {
    Row(
        modifier
            .testTag(HzTags.Tray)
            .hzDepth(HzTheme.shadows.tray, radius.shape(), HzTheme.gradients.tray)
            .padding(padding.value),
        horizontalArrangement = Arrangement.spacedBy(gap),
        verticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

/** Separator orientation (web `Groove`). */
enum class HzOrientation { Vertical, Horizontal }

/**
 * Separator between groups inside a tray (web `Groove`): one 1px groove line, vertical 1 x 18 (it never reaches the
 * tray's lit edge), horizontal full width.
 */
@Composable
fun HzGroove(modifier: Modifier = Modifier, orientation: HzOrientation = HzOrientation.Vertical) {
    val groove = HzTheme.gradients.groove.brush()
    Box(
        modifier
            .semantics { role = Role.Image }
            .then(
                if (orientation == HzOrientation.Vertical) {
                    Modifier.width(1.dp).height(18.dp).background(groove, CircleShape)
                } else {
                    Modifier.fillMaxWidth().height(1.dp).background(groove)
                },
            ),
    )
}

/** The `hz-well` look: the well colour and its inset shadow on [shape] (choice tracks, search pills, fields). */
@Composable
fun Modifier.hzWell(shape: Shape): Modifier = hzDepth(HzTheme.shadows.well, shape, HzTheme.colors.well)

/** A sunken well (web `hz-well`) holding [content]. */
@Composable
fun HzWell(modifier: Modifier = Modifier, shape: Shape = CircleShape, content: @Composable () -> Unit) {
    Box(modifier.hzWell(shape), contentAlignment = Alignment.Center) { content() }
}

/** Web `Kbd` sizes: `Sm` 18 high (chip radius, 4 padding), `Md` 26 (6 padding). */
enum class HzKbdSize { Sm, Md }

/** Keyboard shortcut as keycaps (web `Kbd`): one keycap per key, 2 apart, xs mono muted on the key gradient. */
@Composable
fun HzKbd(keys: List<String>, modifier: Modifier = Modifier, size: HzKbdSize = HzKbdSize.Sm) {
    val shape = RoundedCornerShape(HzTheme.radius.chip)
    val h = if (size == HzKbdSize.Sm) 18.dp else 26.dp
    val pad = if (size == HzKbdSize.Sm) 4.dp else 6.dp
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically) {
        for (k in keys) {
            Box(
                Modifier
                    .hzDepth(HzTheme.shadows.key, shape, HzTheme.gradients.key)
                    .height(h)
                    .defaultMinSize(minWidth = h)
                    .padding(horizontal = pad),
                contentAlignment = Alignment.Center,
            ) {
                HzText(k, step = HzType.xs, color = HzTheme.colors.fgMuted, mono = true, maxLines = 1)
            }
        }
    }
}
