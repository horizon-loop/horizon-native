package com.horizonloop.desktop

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.onPointerEvent
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameMillis

/**
 * One tooltip provider (web `HorizonProvider`'s `Tooltip.Provider delayDuration={400} skipDelayDuration={200}`): a
 * tooltip opens after its delay, or at once while another one shows or less than 200 ms after one hid. [HzTheme]
 * provides one per theme root ([LocalHzTooltipProvider]); times are frame-clock milliseconds (`withFrameMillis`), so
 * the skip window follows the composition's clock (a test's virtual clock in UI tests).
 */
internal class HzTooltipProvider {
    private var showing = 0
    private var lastHidden: Long? = null

    /** The delay for a tooltip asking at frame time [now]. */
    fun delayFor(own: Long?, now: Long): Long {
        val hid = lastHidden
        return if (showing > 0 || (hid != null && now - hid < SKIP_MS)) 0L else own ?: DELAY_MS
    }

    fun shown() { showing++ }

    fun hidden() { showing-- }

    /** Records the frame time a tooltip finished hiding at. */
    fun hiddenAt(now: Long) { lastHidden = now }

    companion object {
        const val DELAY_MS = 400L
        const val SKIP_MS = 200L
    }
}

/** The tooltip provider of the nearest [HzTheme] (one shared provider outside any theme). */
internal val LocalHzTooltipProvider = staticCompositionLocalOf { HzTooltipProvider() }

/** Test tag of the tooltip bubble. */
const val HzTooltipTag = "hz-tooltip"

/**
 * Hover and focus label for any [trigger] (web `Tooltip`): `rounded-hz-control bg-hz-tooltip px-2.5 py-1.5 text-hz-sm
 * text-hz-tooltip-fg shadow-hz-3`, [shortcut] keys after the text in mono at 60%, 6 from the trigger on [side]
 * (flipping when it does not fit), centred on it.
 *
 * Opens when the pointer rests on the trigger for the provider delay (400 ms, or [delayMs]; at once while another
 * tooltip shows or within 200 ms of one hiding) and at once when the trigger takes keyboard focus; closes when the
 * pointer leaves or presses, focus leaves, or on Escape. Never focusable. [open] controls it (with [onOpenChange]);
 * otherwise it starts [initiallyOpen].
 */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun HzTooltip(
    text: String,
    modifier: Modifier = Modifier,
    shortcut: List<String> = emptyList(),
    side: HzSide = HzSide.Top,
    open: Boolean? = null,
    initiallyOpen: Boolean = false,
    delayMs: Long? = null,
    onOpenChange: (Boolean) -> Unit = {},
    trigger: @Composable () -> Unit,
) {
    var own by remember { mutableStateOf(initiallyOpen) }
    val shown = open ?: own
    val report by rememberUpdatedState(onOpenChange)
    val scope = rememberCoroutineScope()
    val provider = LocalHzTooltipProvider.current
    var pending by remember { mutableStateOf<Job?>(null) }
    var pressed by remember { mutableStateOf(false) }
    var focused by remember { mutableStateOf(false) }
    fun request(value: Boolean) {
        pending?.cancel()
        pending = null
        if (value == shown) return
        own = value
        report(value)
    }
    Box(
        modifier
            .onPointerEvent(PointerEventType.Enter, PointerEventPass.Initial) { pressed = false }
            .onPointerEvent(PointerEventType.Move, PointerEventPass.Initial) {
                if (!shown && !pressed && pending == null) {
                    pending = scope.launch {
                        delay(provider.delayFor(delayMs, withFrameMillis { it }))
                        pending = null
                        request(true)
                    }
                }
            }
            .onPointerEvent(PointerEventType.Exit, PointerEventPass.Initial) { request(false) }
            .onPointerEvent(PointerEventType.Press, PointerEventPass.Initial) {
                pressed = true
                request(false)
            }
            .onFocusChanged {
                // Only changes count: the first report (unfocused) must not close an initially open tooltip.
                if (it.hasFocus == focused) return@onFocusChanged
                focused = it.hasFocus
                if (focused && !pressed) request(true) else if (!focused) request(false)
            }
            .onPreviewKeyEvent { e ->
                if (e.type == KeyEventType.KeyDown && e.key == Key.Escape && shown) {
                    request(false)
                    true
                } else {
                    false
                }
            },
    ) {
        trigger()
        if (shown) {
            DisposableEffect(provider) {
                provider.shown()
                onDispose {
                    provider.hidden()
                    // The skip window starts at the frame the tooltip hid on.
                    scope.launch { provider.hiddenAt(withFrameMillis { it }) }
                }
            }
            HzAnchoredPopup(
                onDismiss = { request(false) },
                side = side,
                align = HzAlign.Center,
                sideOffset = 6.dp,
                collisionPadding = 0.dp,
                focusable = false,
            ) {
                HzOverlayMotion(side) { HzTooltipBubble(text, shortcut) }
            }
        }
    }
}

/** The bubble alone (web `Tooltip.Content`). */
@Composable
internal fun HzTooltipBubble(text: String, shortcut: List<String>, modifier: Modifier = Modifier) {
    val c = HzTheme.colors
    Row(
        modifier
            .testTag(HzTooltipTag)
            .hzDepth(HzTheme.shadows.elevation3, RoundedCornerShape(HzTheme.radius.control), c.tooltip)
            .padding(horizontal = 10.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzText(text, Modifier.testTag(HzTags.Item), HzType.sm, c.tooltipFg, maxLines = 1)
        if (shortcut.isNotEmpty()) {
            Row(Modifier.testTag(HzTags.Item), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                for (k in shortcut) HzText(k, step = HzType.sm, color = c.tooltipFg.copy(alpha = 0.6f), mono = true, maxLines = 1)
            }
        }
    }
}
