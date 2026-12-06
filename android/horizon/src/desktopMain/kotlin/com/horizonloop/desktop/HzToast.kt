package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlinx.coroutines.delay

/** One notification (web `ToastOptions`): [durationMs] null stays until dismissed. */
data class HzToastData(
    val id: String,
    val title: String,
    val description: String? = null,
    val tone: HzTone = HzTone.Neutral,
    val durationMs: Long? = 5000,
    val icon: HzIcon? = null,
    val actionLabel: String? = null,
    val onAction: () -> Unit = {},
)

/** Where a [HzToaster] stacks its toasts, 16 from the window's edges. */
enum class HzToastPosition { BottomRight, TopRight, BottomLeft, TopCenter }

/** The live toasts (web `toast()` store): [show] adds or replaces one by id, [dismiss] removes it. */
@Stable
class HzToasterState {
    val toasts = mutableStateListOf<HzToastData>()

    fun show(toast: HzToastData): String {
        val i = toasts.indexOfFirst { it.id == toast.id }
        if (i >= 0) toasts[i] = toast else toasts += toast
        return toast.id
    }

    fun dismiss(id: String) {
        toasts.removeAll { it.id == id }
    }
}

@Composable
fun rememberHzToasterState(): HzToasterState = remember { HzToasterState() }

/** Test tags of toasts. */
object HzToastTags {
    const val Toast = "hz-toast"
}

private fun HzTone.icon(): HzIcon = when (this) {
    HzTone.Success -> HzIcons.Success
    HzTone.Warning -> HzIcons.Warning
    HzTone.Danger -> HzIcons.Error
    HzTone.Ai -> HzIcons.Sparkles
    else -> HzIcons.Info
}

/**
 * One toast card (web `ToastCard`): 360 wide, card radius on `raised`, `shadow-hz-3`, 12 padding, 12 gap: the tone's
 * 16 icon, the title (`md` medium) with its description (`base` muted) and an optional ghost action, then a small close
 * button. The `ai` tone adds a 2px AI-gradient bar down the left edge.
 */
@Composable
fun HzToast(toast: HzToastData, onDismiss: () -> Unit, modifier: Modifier = Modifier) {
    val c = HzTheme.colors
    val shape = RoundedCornerShape(HzTheme.radius.card)
    Box(
        modifier
            .testTag(HzToastTags.Toast)
            .width(360.dp)
            .hzDepth(HzTheme.shadows.elevation3, shape, c.raised)
            .clip(shape)
            .then(
                if (toast.tone == HzTone.Ai) {
                    val bar = hzAiBrush()
                    Modifier.drawWithContent {
                        drawContent()
                        drawRect(bar, androidx.compose.ui.geometry.Offset.Zero, androidx.compose.ui.geometry.Size(2.dp.toPx(), size.height))
                    }
                } else {
                    Modifier
                },
            )
            .semantics { if (toast.tone == HzTone.Danger) liveRegion = LiveRegionMode.Assertive },
    ) {
        Row(Modifier.padding(12.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            HzIcon(toast.icon ?: toast.tone.icon(), Modifier.padding(top = 2.dp), 16.dp, if (toast.tone == HzTone.Ai) c.ai2 else toast.tone.fg(c))
            Column(Modifier.weight(1f)) {
                HzText(toast.title, step = HzType.md, color = c.fg, weight = HzType.medium)
                if (toast.description != null) HzText(toast.description, Modifier.padding(top = 2.dp), HzType.base, c.fgMuted)
                if (toast.actionLabel != null) {
                    HzButton(toast.actionLabel, toast.onAction, Modifier.padding(top = 6.dp).offset(x = (-10).dp), variant = HzButtonVariant.Ghost, size = HzSize.Sm)
                }
            }
            HzIconButton(HzIcons.Close, "Dismiss notification", onDismiss, Modifier.offset(4.dp, (-4).dp), size = HzSize.Sm, tooltip = false)
        }
    }
}

/**
 * Renders the toast stack (web `Toaster`), newest at the bottom, 8 apart, 16 from the window edge at [position], at
 * most [max] of them. Each toast closes itself after its duration; hovering or focusing it pauses the timer.
 */
@Composable
fun HzToaster(state: HzToasterState, modifier: Modifier = Modifier, position: HzToastPosition = HzToastPosition.BottomRight, max: Int = 5) {
    val align = when (position) {
        HzToastPosition.BottomRight -> Alignment.BottomEnd
        HzToastPosition.TopRight -> Alignment.TopEnd
        HzToastPosition.BottomLeft -> Alignment.BottomStart
        HzToastPosition.TopCenter -> Alignment.TopCenter
    }
    Box(modifier.fillMaxSize().padding(16.dp).semantics { liveRegion = LiveRegionMode.Polite }, contentAlignment = align) {
        Column(verticalArrangement = Arrangement.spacedBy(8.dp), horizontalAlignment = Alignment.Start) {
            for (t in state.toasts.takeLast(max)) androidx.compose.runtime.key(t.id) {
                val hover = remember { MutableInteractionSource() }
                val hovered by hover.collectIsHoveredAsState()
                var focused by remember { androidx.compose.runtime.mutableStateOf(false) }
                // The timer restarts whenever the pointer and focus have both left (web: pause, then resume).
                LaunchedEffect(t, hovered, focused) {
                    val ms = t.durationMs ?: return@LaunchedEffect
                    if (hovered || focused) return@LaunchedEffect
                    delay(ms)
                    state.dismiss(t.id)
                }
                HzToast(t, { state.dismiss(t.id) }, Modifier.hoverable(hover).onFocusChanged { focused = it.hasFocus }.widthIn(max = 360.dp))
            }
        }
    }
}
