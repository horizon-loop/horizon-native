package com.horizonloop.desktop

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.BlurredEdgeTreatment
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusDirection
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.dialog
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupPositionProvider
import androidx.compose.ui.window.PopupProperties
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** Web `Dialog` sizes: the panel width. */
enum class HzDialogSize(val width: Dp) { Sm(400.dp), Md(520.dp), Lg(680.dp), Xl(880.dp) }

/** Test tags of the dialog's parts (padding audits). */
internal object HzDialogTags {
    const val Panel = "hz-dialog-panel"
    const val Header = "hz-dialog-header"
    const val Body = "hz-dialog-body"
    const val Footer = "hz-dialog-footer"
}

/** The dialogs open inside one [HzDialogStage]. */
internal class HzDialogHost {
    val layers = mutableStateListOf<HzDialogLayer>()
}

internal class HzDialogLayer {
    var content: @Composable () -> Unit by mutableStateOf({})
}

internal val LocalHzDialogHost = staticCompositionLocalOf<HzDialogHost?> { null }

/**
 * The box dialogs are contained in (the web `container` prop, the playground's `Stage`): an [HzDialog] composed
 * anywhere inside [content] opens over this box only (its scrim covers the box, its panel is centred in it, its
 * width and height limits come from it) instead of over the window, and [content] blurs under the scrim (the web's
 * `backdrop-blur-[2px]`). The box clips to its bounds; give [modifier] a clip for rounded corners. Wrap a window's
 * content in a stage to get the blurred backdrop for window-wide dialogs too.
 *
 * Contained dialogs are composed by the stage, so they see the stage's composition locals (theme), not those
 * between the stage and the [HzDialog] call.
 */
@Composable
fun HzDialogStage(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val host = remember { HzDialogHost() }
    Box(modifier.clipToBounds(), propagateMinConstraints = true) {
        // CSS blur(2px) is a Gaussian of sigma 2; Skia's blur radius r has sigma 0.57735 r + 0.5.
        val blur = if (host.layers.isEmpty()) Modifier else Modifier.blur(2.6.dp, BlurredEdgeTreatment.Rectangle)
        Box(blur) { CompositionLocalProvider(LocalHzDialogHost provides host) { content() } }
        for (layer in host.layers) Box(Modifier.matchParentSize()) { StageLayer(layer) }
    }
}

@Composable
private fun StageLayer(layer: HzDialogLayer) = layer.content()

/** Places a window-wide layer at the window's origin. */
internal object HzFullWindow : PopupPositionProvider {
    override fun calculatePosition(
        anchorBounds: IntRect,
        windowSize: IntSize,
        layoutDirection: LayoutDirection,
        popupContentSize: IntSize,
    ): IntOffset = IntOffset.Zero
}

/**
 * Modal dialog (web `Dialog`): a scrim (`scrim`, fading in), and centred on it a panel [size] wide (at most the
 * container less 32, at most 85% of its height), the dialog colour, window radius, `shadow-hz-4`: a header (20
 * padding, 12 below) with the `text-lg` semibold [title], the `text-md` muted [description] 4 under it and, when
 * [dismissible], a small ghost close button; the scrolling body ([content], 20 padding, none on top); and the
 * [footer] band (panel colour, top hairline, 16 padding, actions right-aligned 8 apart).
 *
 * Inside an [HzDialogStage] it is contained in the stage's box; elsewhere it covers the window. Escape, the close
 * button and a press on the scrim close it ([onOpenChange] false) only when [dismissible]. Tab and Shift+Tab cycle
 * inside the panel. Opened by the user it focuses the first focusable element of the body, else the panel; a dialog
 * open from its first composition (docs, mocks) leaves focus where it is.
 */
@Composable
fun HzDialog(
    open: Boolean,
    onOpenChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    title: String? = null,
    description: String? = null,
    size: HzDialogSize = HzDialogSize.Md,
    dismissible: Boolean = true,
    footer: (@Composable RowScope.() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val host = LocalHzDialogHost.current
    val startedOpen = remember { open }
    val overlay: @Composable () -> Unit = {
        DialogOverlay(onOpenChange, modifier, title, description, size, dismissible, !startedOpen, footer, content)
    }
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
            onDismissRequest = { if (dismissible) onOpenChange(false) },
            properties = PopupProperties(focusable = true, dismissOnBackPress = dismissible, dismissOnClickOutside = false),
            content = overlay,
        )
    }
}

@Composable
private fun DialogOverlay(
    onOpenChange: (Boolean) -> Unit,
    modifier: Modifier,
    title: String?,
    description: String?,
    size: HzDialogSize,
    dismissible: Boolean,
    takeFocus: Boolean,
    footer: (@Composable RowScope.() -> Unit)?,
    content: @Composable ColumnScope.() -> Unit,
) {
    val c = HzTheme.colors
    val reduced = HzTheme.reducedMotion
    val fade = remember { Animatable(if (reduced) 1f else 0f) }
    LaunchedEffect(Unit) { fade.animateTo(1f, tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)) }
    val panelFocus = remember { FocusRequester() }
    val bodyFocus = remember { FocusRequester() }
    val firstFocus = remember { FocusRequester() }
    val focusManager = LocalFocusManager.current
    LaunchedEffect(Unit) {
        if (!takeFocus) return@LaunchedEffect
        withFrameNanos { } // focus targets attach with the first frame's layout
        if (!bodyFocus.requestFocus()) panelFocus.requestFocus()
    }
    val shape = RoundedCornerShape(HzTheme.radius.window)
    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .drawBehind { drawRect(c.scrim.copy(alpha = c.scrim.alpha * fade.value)) }
            .pointerInput(dismissible) { detectTapGestures { if (dismissible) onOpenChange(false) } }
            .onPreviewKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                when (e.key) {
                    Key.Escape -> {
                        if (dismissible) onOpenChange(false)
                        true
                    }
                    Key.Tab -> {
                        // Focus trap: the panel refuses to let focus out (onExit); at either end, wrap to the other:
                        // into the first element, and on from there to the last for Shift+Tab.
                        val back = e.isShiftPressed
                        if (!focusManager.moveFocus(if (back) FocusDirection.Previous else FocusDirection.Next)) {
                            firstFocus.requestFocus(FocusDirection.Enter)
                            if (back) {
                                var steps = 0
                                while (steps++ < 256 && focusManager.moveFocus(FocusDirection.Next)) continue
                            }
                        }
                        true
                    }
                    else -> false
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier
                .testTag(HzDialogTags.Panel)
                .widthIn(max = (maxWidth - 32.dp).coerceAtLeast(0.dp))
                .width(size.width)
                .heightIn(max = maxHeight * 0.85f)
                .hzOverlayPopIn()
                .hzDepth(HzTheme.shadows.elevation4, shape, c.dialog)
                .clip(shape)
                // Presses on the panel are not scrim presses.
                .pointerInput(Unit) { awaitEachGesture { awaitFirstDown(requireUnconsumed = false).consume() } }
                .semantics {
                    dialog()
                    paneTitle = title ?: "Dialog"
                }
                .focusRequester(panelFocus)
                .focusProperties { onExit = { cancelFocusChange() } }
                .focusable()
                .focusRequester(firstFocus)
                .focusGroup(),
        ) {
            CompositionLocalProvider(LocalHzContentColor provides c.fg) {
                Row(
                    Modifier.fillMaxWidth().testTag(HzDialogTags.Header).padding(start = 20.dp, end = 20.dp, top = 20.dp, bottom = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.Top,
                ) {
                    Column(Modifier.weight(1f)) {
                        if (title != null) HzText(title, step = HzType.lg, color = c.fg, weight = HzType.semibold)
                        if (description != null) {
                            HzText(description, Modifier.padding(top = 4.dp), step = HzType.md, color = c.fgMuted)
                        }
                    }
                    if (dismissible) {
                        HzIconButton(HzIcons.Close, "Close", { onOpenChange(false) }, size = HzSize.Sm)
                    }
                }
                Column(
                    Modifier
                        .weight(1f, fill = false)
                        .testTag(HzDialogTags.Body)
                        .verticalScroll(rememberScrollState())
                        .focusRequester(bodyFocus)
                        .focusGroup()
                        .padding(start = 20.dp, end = 20.dp, bottom = 20.dp),
                    content = content,
                )
                if (footer != null) {
                    val line = c.line
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .testTag(HzDialogTags.Footer)
                            .background(c.panel)
                            // hz-hairline-t: inset 0 1px 0 line.
                            .drawBehind { drawRect(line, size = Size(this.size.width, 1.dp.toPx())) }
                            .padding(16.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
                        verticalAlignment = Alignment.CenterVertically,
                        content = footer,
                    )
                }
            }
        }
    }
}
