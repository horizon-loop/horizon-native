package com.horizonloop.mobile

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.rememberTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.dismiss
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.navigationevent.NavigationEventInfo
import androidx.navigationevent.NavigationEventTransitionState
import androidx.navigationevent.compose.LocalNavigationEventDispatcherOwner
import androidx.navigationevent.compose.NavigationBackHandler
import androidx.navigationevent.compose.rememberNavigationEventState
import com.horizonloop.mobile.tokens.HzTokens
import kotlinx.coroutines.launch

/**
 * The sheet surface on its own: grab handle, radius 28 (top corners by default), 20 sides, 8 top. Use [HzSheet] to
 * present it; use this directly to show a sheet inline (component galleries).
 */
@Composable
fun HzSheetSurface(
    modifier: Modifier = Modifier,
    shape: Shape = RoundedCornerShape(topStart = HzTheme.radius.sheet, topEnd = HzTheme.radius.sheet),
    contentPadding: PaddingValues = PaddingValues(
        start = HzTheme.space.sheetMargin,
        top = HzTheme.space.sm,
        end = HzTheme.space.sheetMargin,
        bottom = HzTheme.space.xl,
    ),
    content: @Composable ColumnScope.() -> Unit,
) {
    Column(
        modifier
            .fillMaxWidth()
            .hzDepth(HzTheme.depths.sheet, shape)
            .padding(contentPadding),
    ) {
        Box(
            Modifier
                .align(Alignment.CenterHorizontally)
                .padding(bottom = HzTheme.space.lg)
                .size(HzTheme.size.grabWidth, HzTheme.size.grabHeight)
                .background(HzTheme.colors.grab, CircleShape),
        )
        content()
    }
}

/**
 * A modal bottom sheet over the screen it is placed in (place it last, filling the screen): a scrim that dismisses
 * on tap, the sheet sliding up from the bottom edge, drag down to dismiss, and back to dismiss: Android's system back
 * (predictive: the sheet shrinks toward its bottom edge with the gesture), iOS's edge swipe (the sheet slides down
 * with the finger). Its bottom padding is 16 above [windowInsets].
 */
@Composable
fun HzSheet(
    visible: Boolean,
    onDismiss: () -> Unit,
    modifier: Modifier = Modifier,
    title: String? = null,
    windowInsets: WindowInsets = WindowInsets.navigationBars,
    content: @Composable ColumnScope.() -> Unit,
) {
    val state = remember { MutableTransitionState(visible) }
    state.targetState = visible
    if (!state.currentState && !state.targetState && state.isIdle) return

    val transition = rememberTransition(state, label = "sheet")
    val shown by transition.animateFloat(
        transitionSpec = { if (targetState) spring(dampingRatio = 0.86f, stiffness = 380f) else tween(HzTokens.Motion.baseMs) },
        label = "shown",
    ) { if (it) 1f else 0f }
    var height by remember { mutableIntStateOf(0) }
    val drag = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    LaunchedEffect(visible) { if (visible) drag.snapTo(0f) }

    val back = rememberNavigationEventState(currentInfo = NavigationEventInfo.None)
    val backProgress = (back.transitionState as? NavigationEventTransitionState.InProgress)?.latestEvent?.progress ?: 0f
    // Android's system back and iOS's edge swipe both arrive through the host's navigation event dispatcher. Hosts
    // without one (previews, bare ComposeViews) still get scrim and drag dismissal.
    if (LocalNavigationEventDispatcherOwner.current != null) {
        NavigationBackHandler(state = back, isBackEnabled = visible, onBackCompleted = onDismiss)
    }

    val insets = windowInsets.asPaddingValues()
    Box(modifier.fillMaxSize()) {
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer { alpha = shown }
                .background(HzTheme.colors.scrim)
                .semantics { dismiss { onDismiss(); true } }
                .pointerInput(visible) { if (visible) detectTapGestures { onDismiss() } },
        )
        HzSheetSurface(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .testTag("hz-sheet")
                .semantics { if (title != null) paneTitle = title }
                .onSizeChanged { height = it.height }
                .graphicsLayer {
                    translationY = (1f - shown) * height + drag.value
                    hzSheetBackFeedback(backProgress)
                }
                .draggable(
                    state = rememberDraggableState { delta -> scope.launch { drag.snapTo((drag.value + delta).coerceAtLeast(0f)) } },
                    orientation = Orientation.Vertical,
                    onDragStopped = { velocity ->
                        if (drag.value > height * 0.25f || velocity > 1200f) onDismiss() else drag.animateTo(0f)
                    },
                ),
            contentPadding = PaddingValues(
                start = HzTheme.space.sheetMargin,
                top = HzTheme.space.sm,
                end = HzTheme.space.sheetMargin,
                bottom = insets.calculateBottomPadding() + HzTheme.space.lg,
            ),
            content = content,
        )
    }
}
