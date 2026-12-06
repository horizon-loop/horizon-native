package com.horizonloop.desktop

import androidx.compose.animation.core.animateFloat
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzShadowLayer

/** Web `Key` size: `Sm` 30 (15px icon), `Md` 40 (18px icon). */
enum class HzKeySize { Sm, Md }

/** Web `Key` shape: `Square` (key radius 8) or `Round`. */
enum class HzKeyShape { Square, Round }

/** Web `Key` look: `Raised` keycap, or `Ghost` (no surface at rest; a toggled-on ghost key is raised). */
enum class HzKeyLook { Raised, Ghost }

/** Web `Key` tone: the icon colour. */
enum class HzKeyTone { Default, Ai, Danger }

/** Web `Key` live dot: `Default` (live green) or `Ai`. */
enum class HzLive { Default, Ai }

/** What a [HzToolbar] gives its keys (web `ToolbarContext`): size, round ghost keys, roving focus. */
@Immutable
internal class HzToolbarScope(val size: HzKeySize, val roving: HzRovingFocus)

internal val LocalHzToolbar = staticCompositionLocalOf<HzToolbarScope?> { null }

/**
 * The tactile toolbar key (web `Key`): a square icon key with an accessible [label], a keycap outside a toolbar and a
 * round ghost key inside one. It is a toggle key when [pressed] is not null: a toggled-on keycap sinks, a toggled-on
 * ghost key is raised (the one raised key in the tray). [live] adds the pulsing dot, top right.
 */
@Composable
fun HzKey(
    icon: HzIcon,
    label: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit = {},
    pressed: Boolean? = null,
    onPressedChange: ((Boolean) -> Unit)? = null,
    live: HzLive? = null,
    size: HzKeySize? = null,
    shape: HzKeyShape? = null,
    look: HzKeyLook? = null,
    tone: HzKeyTone = HzKeyTone.Default,
    enabled: Boolean = true,
    state: HzControlState? = null,
    tooltip: Boolean = true,
    interactionSource: MutableInteractionSource? = null,
) {
    val toolbar = LocalHzToolbar.current
    val keySize = size ?: toolbar?.size ?: HzKeySize.Md
    val keyShape = shape ?: if (toolbar != null) HzKeyShape.Round else HzKeyShape.Square
    val keyLook = look ?: if (toolbar != null) HzKeyLook.Ghost else HzKeyLook.Raised
    val source = interactionSource ?: remember { MutableInteractionSource() }
    val l = hzLook(source, state, enabled)
    val c = HzTheme.colors
    val d = HzTheme.shadows
    val g = HzTheme.gradients
    val on = pressed == true
    // Static `state="pressed"` is the web's data-pressed: the press look, not toggled on.
    val down = l.pressed
    val outline = if (keyShape == HzKeyShape.Round) CircleShape else RoundedCornerShape(HzTheme.radius.key)
    val keyPaint: Triple<List<HzShadowLayer>, androidx.compose.ui.graphics.Brush?, Color?>
    var sink = 0.dp
    if (keyLook == HzKeyLook.Raised) {
        if (on || down) {
            keyPaint = Triple(d.keyDown, SolidColor(c.keyDown), null)
            sink = 1.dp
        } else {
            keyPaint = Triple(d.key, g.key.brush(), if (l.hovered) c.hover else null)
        }
    } else {
        keyPaint = when {
            on -> Triple(d.key, g.key.brush(), if (l.hovered) c.hover else null)
            down -> Triple(emptyList(), SolidColor(c.pressed), null)
            l.hovered -> Triple(emptyList(), SolidColor(c.hover), null)
            else -> Triple(emptyList(), null, null)
        }
    }
    val dim = if (keySize == HzKeySize.Sm) HzTheme.sizes.keySm else HzTheme.sizes.key
    val fg = when (tone) {
        HzKeyTone.Default -> c.fg
        HzKeyTone.Ai -> c.ai2
        HzKeyTone.Danger -> c.danger
    }
    val toggle = pressed != null
    val key = @Composable { m: Modifier ->
    Box(
        m
            .testTag(HzTags.Key)
            .hzOpacity(if (enabled) 1f else 0.45f)
            .hzTranslate(sink)
            .hzFocusRing(l.focused, outline, c.focusRing)
            .hzDepth(keyPaint.first, outline, keyPaint.second, keyPaint.third)
            .size(dim)
            .hzCursor(if (enabled) HzCursor.Default else HzCursor.NotAllowed)
            .hzRovingItem(toolbar?.roving, enabled)
            .clickable(
                interactionSource = source,
                indication = null,
                enabled = enabled,
                role = if (toggle) Role.Switch else Role.Button,
                onClick = {
                    if (toggle) onPressedChange?.invoke(!on)
                    onClick()
                },
            )
            .semantics {
                contentDescription = label
                if (toggle) selected = on
            },
        contentAlignment = Alignment.Center,
    ) {
        HzIcon(icon, size = if (keySize == HzKeySize.Sm) 15.dp else 18.dp, color = fg)
        if (live != null) HzLiveDot(live, Modifier.align(Alignment.TopEnd).offset((-4).dp, 4.dp))
    }
    }
    // web: every Key is its label's tooltip trigger (side bottom).
    if (tooltip) HzTooltip(label, side = HzSide.Bottom) { key(modifier) } else key(modifier)
}

/**
 * The pulsing live dot (web `hz-live-dot` / `hz-live-dot-ai`): 7px, a 2px ring at 25% and an 8px glow at 60% of its
 * colour; the pulse rests under reduced motion.
 */
@Composable
fun HzLiveDot(live: HzLive = HzLive.Default, modifier: Modifier = Modifier) {
    val color = if (live == HzLive.Ai) HzTheme.colors.ai2 else HzTheme.colors.live
    val glow = listOf(
        HzShadowLayer(0.dp, 0.dp, 0.dp, 2.dp, color.copy(alpha = color.alpha * 0.25f), false),
        HzShadowLayer(0.dp, 0.dp, 8.dp, 0.dp, color.copy(alpha = color.alpha * 0.6f), false),
    )
    val pulse = if (HzTheme.reducedMotion) {
        1f to 1f
    } else {
        val t = androidx.compose.animation.core.rememberInfiniteTransition("hz-live")
        val p = t.animateFloat(
            0f, 1f,
            androidx.compose.animation.core.infiniteRepeatable(
                androidx.compose.animation.core.tween(1000, easing = androidx.compose.animation.core.FastOutSlowInEasing),
                androidx.compose.animation.core.RepeatMode.Reverse,
            ),
            "pulse",
        ).value
        (1f - 0.5f * p) to (1f - 0.2f * p)
    }
    Box(
        modifier
            .size(7.dp)
            .hzOpacity(pulse.first)
            .hzScale(pulse.second)
            .hzDepth(glow, CircleShape, color),
    )
}

/**
 * Toolbar on a raised pill tray (web `Toolbar`): keys 4 apart, padding 6 (`Sm`) or 8 (`Md`) on every side, round
 * ghost keys by default (only a toggled-on key is raised, so the tray spends its depth once). Arrow keys move between
 * its keys; the toolbar is one Tab stop.
 */
@Composable
fun HzToolbar(
    modifier: Modifier = Modifier,
    size: HzKeySize = HzKeySize.Md,
    gap: Dp = 4.dp,
    content: @Composable RowScope.() -> Unit,
) {
    val roving = remember { HzRovingFocus() }
    val scope = remember(size, roving) { HzToolbarScope(size, roving) }
    CompositionLocalProvider(LocalHzToolbar provides scope) {
        HzTray(
            modifier,
            padding = if (size == HzKeySize.Sm) HzTrayPadding.Sm else HzTrayPadding.Md,
            radius = HzTrayRadius.Full,
            gap = gap,
            content = content,
        )
    }
}

/** One-line divider between key groups (web `ToolbarSeparator`): a vertical groove, 4 clear on each side. */
@Composable
fun HzToolbarSeparator(modifier: Modifier = Modifier) {
    HzGroove(modifier.padding(horizontal = 4.dp))
}

/**
 * Search well pill with a shortcut keycap (web `ToolbarSearch`): the key height of its toolbar, [width] wide, search
 * icon, subtle placeholder, the shortcut at the end. Clicking (or Enter/Space) calls [onOpen] (a command palette).
 */
@Composable
fun HzToolbarSearch(
    modifier: Modifier = Modifier,
    placeholder: String = "Search",
    shortcut: List<String> = emptyList(),
    width: Dp = 230.dp,
    onOpen: () -> Unit = {},
    enabled: Boolean = true,
    state: HzControlState? = null,
    interactionSource: MutableInteractionSource? = null,
) {
    val toolbar = LocalHzToolbar.current
    val source = interactionSource ?: remember { MutableInteractionSource() }
    val l = hzLook(source, state, enabled)
    val c = HzTheme.colors
    val h = if (toolbar?.size == HzKeySize.Sm) HzTheme.sizes.keySm else HzTheme.sizes.key
    Row(
        modifier
            .testTag(HzTags.Key)
            .hzOpacity(if (enabled) 1f else 0.45f)
            .hzFocusRing(l.focused, CircleShape, c.focusRing)
            .hzWell(CircleShape)
            .width(width)
            .height(h)
            .hzCursor(if (enabled) HzCursor.Default else HzCursor.NotAllowed)
            .hzRovingItem(toolbar?.roving, enabled)
            .clickable(source, indication = null, enabled = enabled, role = Role.Button, onClick = onOpen)
            .padding(start = 14.dp, end = 6.dp), // web: pl-3.5 pr-1.5 (the keycaps sit in the pill's end)
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzIcon(HzIcons.Search, size = 16.dp, color = c.fgSubtle)
        HzText(placeholder, Modifier.weight(1f), HzType.md, c.fgSubtle, maxLines = 1)
        if (shortcut.isNotEmpty()) HzKbd(shortcut)
    }
}
