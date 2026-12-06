package com.horizonloop.desktop

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.dialog
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** Test tags of the sheet. */
object HzSheetTags {
    const val Panel = "hz-sheet-panel"
}

/**
 * Modal panel that slides in from the right edge (web `overlays/Sheet.tsx`, side right): the scrim, then a panel
 * [width] wide (at most the container), full height, the dialog colour with the window radius on its left corners,
 * `shadow-hz-4`: a header (20 padding) with the `lg` semibold [title], the `md` muted [description] and a close button,
 * then the scrolling body (20 padding). Inside an [HzDialogStage] it is contained in the stage's box, elsewhere it
 * covers the window. Escape, the close button and a press on the scrim close it ([onOpenChange] false). It slides in
 * over d3 (at rest under reduced motion) and takes focus when the user opens it.
 */
@Composable
fun HzSheet(
    open: Boolean,
    onOpenChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    title: String? = null,
    description: String? = null,
    width: Dp = 640.dp,
    content: @Composable ColumnScope.() -> Unit,
) {
    val host = LocalHzDialogHost.current
    val startedOpen = remember { open }
    val overlay: @Composable () -> Unit = { SheetOverlay(onOpenChange, modifier, title, description, width, !startedOpen, content) }
    if (host != null) {
        val layer = remember { HzDialogLayer() }
        SideEffect { layer.content = overlay }
        DisposableEffect(host, open) {
            if (open) host.layers += layer
            onDispose { host.layers -= layer }
        }
    } else if (open) {
        Popup(
            popupPositionProvider = HzFullWindow,
            onDismissRequest = { onOpenChange(false) },
            properties = PopupProperties(focusable = true, dismissOnClickOutside = false),
            content = overlay,
        )
    }
}

@Composable
private fun SheetOverlay(
    onOpenChange: (Boolean) -> Unit,
    modifier: Modifier,
    title: String?,
    description: String?,
    width: Dp,
    takeFocus: Boolean,
    content: @Composable ColumnScope.() -> Unit,
) {
    val c = HzTheme.colors
    val reduced = HzTheme.reducedMotion
    val t = remember { Animatable(if (reduced) 1f else 0f) }
    LaunchedEffect(Unit) { t.animateTo(1f, tween(HzDesktopTokens.Motion.d3Ms, easing = HzDesktopTokens.Motion.out)) }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) {
        if (!takeFocus) return@LaunchedEffect
        withFrameNanos { }
        runCatching { focus.requestFocus() }
    }
    val r = HzTheme.radius.window
    val shape = RoundedCornerShape(topStart = r, bottomStart = r)
    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .drawBehind { drawRect(c.scrim.copy(alpha = c.scrim.alpha * t.value)) }
            .pointerInput(Unit) { detectTapGestures { onOpenChange(false) } }
            .onPreviewKeyEvent { e ->
                if (e.type == KeyEventType.KeyDown && e.key == Key.Escape) { onOpenChange(false); true } else false
            },
        contentAlignment = Alignment.CenterEnd,
    ) {
        Column(
            modifier
                .testTag(HzSheetTags.Panel)
                .width(minOf(width, maxWidth))
                .fillMaxHeight()
                .graphicsLayer { translationX = size.width * (1f - t.value) }
                .hzDepth(HzTheme.shadows.elevation4, shape, c.dialog)
                .clip(shape)
                .pointerInput(Unit) { awaitEachGesture { awaitFirstDown(requireUnconsumed = false).consume() } }
                .semantics { dialog(); paneTitle = title ?: "Sheet" }
                .focusRequester(focus)
                .focusable()
                .focusGroup(),
        ) {
            Row(Modifier.fillMaxWidth().padding(20.dp), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
                Column(Modifier.weight(1f)) {
                    if (title != null) HzText(title, step = HzType.lg, color = c.fg, weight = HzType.semibold)
                    if (description != null) HzText(description, Modifier.padding(top = 4.dp), HzType.md, c.fgMuted)
                }
                HzIconButton(HzIcons.Close, "Close", { onOpenChange(false) }, size = HzSize.Sm)
            }
            Column(
                Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(start = 20.dp, end = 20.dp, bottom = 20.dp),
                content = content,
            )
        }
    }
}
