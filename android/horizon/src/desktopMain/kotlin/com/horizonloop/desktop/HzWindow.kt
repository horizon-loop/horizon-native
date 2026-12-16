package com.horizonloop.desktop

import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerIcon
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntRect
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.FrameWindowScope
import androidx.compose.ui.window.Window
import androidx.compose.ui.window.WindowPlacement
import androidx.compose.ui.window.WindowState
import androidx.compose.ui.window.rememberWindowState
import java.awt.Cursor
import java.awt.Dimension
import java.awt.MouseInfo
import java.awt.Rectangle
import java.awt.event.ComponentAdapter
import java.awt.event.ComponentEvent
import java.awt.event.WindowStateListener
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.unit.Dp
import com.jetbrains.JBR
import com.jetbrains.WindowDecorations
import kotlinx.coroutines.delay

/**
 * How an [HzWindow] gets its title bar (the approved "Mac native, others drawn"):
 * - [MacNative]: a titled macOS window with full-size content. The system traffic lights stay (with their hover
 *   glyphs, full screen and window snapping); [HzTitleBar] draws everything else in the row and leaves their room
 *   free. On JetBrains Runtime the window gets a custom title bar ([HzNativeTitleBar], 44pt unless [HzWindow]'s
 *   `titleBarHeight` says otherwise): the lights sit centred in the bar and the system drags and zooms from its free
 *   space. On other JDKs the title bar is transparent and the lights stay in AppKit's standard 28pt band at the top of
 *   the row, whatever its height.
 * - [Drawn]: an undecorated window (Windows, Linux). [HzTitleBar] draws the window buttons, the drag area
 *   (double-click maximises) and [HzWindow] adds the resize edges.
 */
enum class HzWindowChrome { MacNative, Drawn }

/**
 * The chrome for this platform: [HzWindowChrome.MacNative] on macOS, [HzWindowChrome.Drawn] elsewhere. The system
 * property `hz.chrome` (`drawn` or `mac`) forces one, e.g. to try the drawn title bar on a Mac.
 */
fun hzDefaultWindowChrome(): HzWindowChrome = when (System.getProperty("hz.chrome")?.lowercase()) {
    "drawn" -> HzWindowChrome.Drawn
    "mac", "native" -> HzWindowChrome.MacNative
    else -> if (System.getProperty("os.name").orEmpty().lowercase().startsWith("mac")) HzWindowChrome.MacNative else HzWindowChrome.Drawn
}

/** An edge or corner of a window being resized. */
enum class HzWindowEdge(internal val cursor: Int, internal val dx: Int, internal val dy: Int) {
    Left(Cursor.W_RESIZE_CURSOR, -1, 0),
    Right(Cursor.E_RESIZE_CURSOR, 1, 0),
    Top(Cursor.N_RESIZE_CURSOR, 0, -1),
    Bottom(Cursor.S_RESIZE_CURSOR, 0, 1),
    TopLeft(Cursor.NW_RESIZE_CURSOR, -1, -1),
    TopRight(Cursor.NE_RESIZE_CURSOR, 1, -1),
    BottomLeft(Cursor.SW_RESIZE_CURSOR, -1, 1),
    BottomRight(Cursor.SE_RESIZE_CURSOR, 1, 1),
}

/**
 * The bounds of a window dragged by its title bar ([edge] null: moved by ([dx], [dy])) or resized by [edge]: the
 * dragged sides follow the pointer, the opposite sides stay, and the size never drops below [minimum] (a side stops
 * where the minimum is reached rather than pushing the window).
 */
fun hzDraggedBounds(start: IntRect, edge: HzWindowEdge?, dx: Int, dy: Int, minimum: IntSize): IntRect {
    if (edge == null) return start.translate(IntOffset(dx, dy))
    var (l, t, r, b) = listOf(start.left, start.top, start.right, start.bottom)
    when (edge.dx) {
        -1 -> l = minOf(start.left + dx, r - minimum.width)
        1 -> r = maxOf(start.right + dx, l + minimum.width)
    }
    when (edge.dy) {
        -1 -> t = minOf(start.top + dy, b - minimum.height)
        1 -> b = maxOf(start.bottom + dy, t + minimum.height)
    }
    return IntRect(l, t, r, b)
}

/**
 * A title bar the system draws under ours (JetBrains Runtime's `WindowDecorations.CustomTitleBar` on macOS): its
 * [height], the room its window buttons take from each side, and the hit test. For every pointer event over the bar,
 * [HzTitleBar] reports whether one of its controls takes it ([hitTest] true: a click for us) or the bar's free space
 * does (false: the system drags the window, a double click zooms it).
 */
interface HzNativeTitleBar {
    val height: Dp
    val leftInset: Dp
    val rightInset: Dp

    /** The last hit test reported: true client, false title bar, null before any pointer event. */
    val lastHitClient: Boolean?

    fun hitTest(client: Boolean)
}

/**
 * The window under an [HzTitleBar]: its chrome, maximised state and the actions the drawn title bar and resize edges
 * call. [HzWindow] provides one for its AWT window ([LocalHzWindowControls]); tests can provide their own.
 */
interface HzWindowControls {
    val chrome: HzWindowChrome
    val maximized: Boolean

    /** The system title bar under ours, when there is one (macOS on JetBrains Runtime). */
    val nativeTitleBar: HzNativeTitleBar? get() = null

    /** The height of the window's title bar row: [HzTitleBar] takes it, and a [nativeTitleBar] is as high. */
    val titleBarHeight: Dp get() = HzTitleBarHeight.dp

    fun minimize()
    fun toggleMaximize()
    fun close()

    /** A pointer drag starts on the title bar ([edge] null: move the window) or on a resize [edge]. */
    fun startDrag(edge: HzWindowEdge?)

    /** The pointer moved during the drag (implementations read the pointer's screen position). */
    fun drag()

    fun endDrag()
}

/** The default 44pt row of [HzTitleBar] (web `h-11`) and of an [HzWindow]'s title bar (its `titleBarHeight`). */
const val HzTitleBarHeight = 44f

/** [HzNativeTitleBar] over JBR's custom title bar; [refresh] re-reads the insets JBR computes once the window shows. */
private class JbrTitleBar(private val bar: WindowDecorations.CustomTitleBar) : HzNativeTitleBar {
    private var left by mutableStateOf(0f)
    private var right by mutableStateOf(0f)

    override val height: Dp get() = bar.height.dp
    override val leftInset: Dp get() = left.dp
    override val rightInset: Dp get() = right.dp

    @Volatile
    override var lastHitClient: Boolean? = null
        private set

    override fun hitTest(client: Boolean) {
        lastHitClient = client
        bar.forceHitTest(client)
    }

    fun refresh() {
        left = bar.leftInset
        right = bar.rightInset
    }
}

/** Gives [window] a custom title bar [height] high when the app runs on JetBrains Runtime; null elsewhere. */
private fun jbrTitleBar(window: java.awt.Frame, height: Dp): JbrTitleBar? {
    val supported = runCatching { JBR.isAvailable() && JBR.isWindowDecorationsSupported() }.getOrDefault(false)
    if (!supported) return null
    val decorations = JBR.getWindowDecorations()
    val bar = decorations.createCustomTitleBar()
    bar.height = height.value
    decorations.setCustomTitleBar(window, bar)
    return JbrTitleBar(bar)
}

/** The window controls of the enclosing [HzWindow]; null outside one (stories, docs, tests). */
val LocalHzWindowControls = staticCompositionLocalOf<HzWindowControls?> { null }

/** [HzWindowControls] for a Compose window: placement through its [WindowState], drags on the AWT window. */
private class AwtWindowControls(
    private val window: java.awt.Window,
    private val state: WindowState,
    override val chrome: HzWindowChrome,
    override val nativeTitleBar: HzNativeTitleBar?,
    override val titleBarHeight: Dp,
    private val onClose: () -> Unit,
) : HzWindowControls {
    private var start: IntRect? = null
    private var pointer = java.awt.Point()
    private var edge: HzWindowEdge? = null

    override val maximized: Boolean get() = state.placement == WindowPlacement.Maximized

    override fun minimize() {
        state.isMinimized = true
    }

    override fun toggleMaximize() {
        state.placement = if (maximized) WindowPlacement.Floating else WindowPlacement.Maximized
    }

    override fun close() = onClose()

    override fun startDrag(edge: HzWindowEdge?) {
        if (maximized) return
        val b = window.bounds
        start = IntRect(b.x, b.y, b.x + b.width, b.y + b.height)
        pointer = MouseInfo.getPointerInfo()?.location ?: return
        this.edge = edge
    }

    override fun drag() {
        val s = start ?: return
        val p = MouseInfo.getPointerInfo()?.location ?: return
        val min = window.minimumSize
        val r = hzDraggedBounds(s, edge, p.x - pointer.x, p.y - pointer.y, IntSize(min.width, min.height))
        if (edge == null) window.setLocation(r.left, r.top) else window.bounds = Rectangle(r.left, r.top, r.width, r.height)
    }

    override fun endDrag() {
        start = null
    }
}

/**
 * A top-level window with HorizonUI chrome ([chrome], default [hzDefaultWindowChrome]): put an [HzTitleBar] (or an
 * [HzAppFrame], which has one) at the top of [content]. macOS keeps its traffic lights over full-size content
 * (centred in a [titleBarHeight] custom title bar on JetBrains Runtime, see [HzWindowChrome]); elsewhere the window
 * is undecorated and resizable from 6px edges (8px corners) while it is not maximised. The window never gets smaller
 * than [minimumSize] (the app frame's 480 minimum height by default). [titleBarHeight] (default 44, the web's `h-11`)
 * is the height of the [HzTitleBar] row inside and of the JetBrains Runtime bar under it, so the system lights stay
 * centred on the row.
 */
@Composable
fun HzWindow(
    onCloseRequest: () -> Unit,
    state: WindowState = rememberWindowState(),
    title: String = "",
    chrome: HzWindowChrome = remember { hzDefaultWindowChrome() },
    minimumSize: DpSize = DpSize(640.dp, 480.dp),
    onPreviewKeyEvent: (androidx.compose.ui.input.key.KeyEvent) -> Boolean = { false },
    titleBarHeight: Dp = HzTitleBarHeight.dp,
    content: @Composable FrameWindowScope.() -> Unit,
) {
    Window(
        onCloseRequest = onCloseRequest,
        state = state,
        title = title,
        undecorated = chrome == HzWindowChrome.Drawn,
        onPreviewKeyEvent = onPreviewKeyEvent,
    ) {
        val native = remember(window, titleBarHeight) {
            if (chrome != HzWindowChrome.MacNative) return@remember null
            jbrTitleBar(window, titleBarHeight) ?: run {
                // Stock JDK: CPlatformWindow applies these client properties to the NSWindow: full-size content view,
                // a transparent title bar without its title; the standard window buttons stay.
                window.rootPane.putClientProperty("apple.awt.fullWindowContent", true)
                window.rootPane.putClientProperty("apple.awt.transparentTitleBar", true)
                window.rootPane.putClientProperty("apple.awt.windowTitleVisible", false)
                null
            }
        }
        if (native != null) {
            // JBR lays the buttons out once the window is on screen, and again on resize and full screen.
            DisposableEffect(window, native) {
                val listener = object : ComponentAdapter() {
                    override fun componentShown(e: ComponentEvent) = native.refresh()
                    override fun componentResized(e: ComponentEvent) = native.refresh()
                }
                val states = WindowStateListener { native.refresh() }
                window.addComponentListener(listener)
                window.addWindowStateListener(states)
                onDispose {
                    window.removeComponentListener(listener)
                    window.removeWindowStateListener(states)
                }
            }
            LaunchedEffect(window, native) {
                // Up to 5 s for the first layout; the listeners above take over from there.
                repeat(300) {
                    native.refresh()
                    if (native.leftInset > 0.dp) return@LaunchedEffect
                    delay(16)
                }
            }
        }
        LaunchedEffect(window, minimumSize) {
            window.minimumSize = Dimension(minimumSize.width.value.toInt(), minimumSize.height.value.toInt())
        }
        val controls = remember(window, state, chrome, native, titleBarHeight) {
            AwtWindowControls(window, state, chrome, native, titleBarHeight, onCloseRequest)
        }
        HzWindowFrame(controls) { content() }
    }
}

/**
 * The inside of an [HzWindow]: provides [controls] to the title bar and, for [HzWindowChrome.Drawn] windows that are
 * not maximised, lays the resize edges over [content].
 */
@Composable
fun HzWindowFrame(controls: HzWindowControls, content: @Composable BoxScope.() -> Unit) {
    CompositionLocalProvider(LocalHzWindowControls provides controls) {
        Box(Modifier.fillMaxSize()) {
            content()
            if (controls.chrome == HzWindowChrome.Drawn && !controls.maximized) HzWindowResizeEdges(controls)
        }
    }
}

/** Test tag prefix of the resize edges: `hz-resize-<Edge>`. */
const val HzResizeTag = "hz-resize-"

@Composable
private fun BoxScope.HzWindowResizeEdges(controls: HzWindowControls) {
    val edge = 6.dp
    val corner = 8.dp
    for (e in HzWindowEdge.entries) {
        val (sizing, align) = when (e) {
            HzWindowEdge.Left -> Modifier.width(edge).fillMaxHeight() to Alignment.CenterStart
            HzWindowEdge.Right -> Modifier.width(edge).fillMaxHeight() to Alignment.CenterEnd
            HzWindowEdge.Top -> Modifier.height(edge).fillMaxWidth() to Alignment.TopCenter
            HzWindowEdge.Bottom -> Modifier.height(edge).fillMaxWidth() to Alignment.BottomCenter
            HzWindowEdge.TopLeft -> Modifier.size(corner) to Alignment.TopStart
            HzWindowEdge.TopRight -> Modifier.size(corner) to Alignment.TopEnd
            HzWindowEdge.BottomLeft -> Modifier.size(corner) to Alignment.BottomStart
            HzWindowEdge.BottomRight -> Modifier.size(corner) to Alignment.BottomEnd
        }
        val cursor = remember(e) { PointerIcon(Cursor(e.cursor)) }
        Box(
            sizing.align(align)
                .testTag(HzResizeTag + e.name)
                .hzCursor(cursor)
                .pointerInput(controls, e) {
                    detectDragGestures(
                        onDragStart = { controls.startDrag(e) },
                        onDragEnd = { controls.endDrag() },
                        onDragCancel = { controls.endDrag() },
                    ) { change, _ ->
                        change.consume()
                        controls.drag()
                    }
                },
        )
    }
}

/**
 * The title bar's drag area: dragging moves the window, a double click maximises or restores it. Does nothing outside
 * an [HzWindow].
 */
fun Modifier.hzWindowDragArea(controls: HzWindowControls?): Modifier =
    if (controls == null) {
        this
    } else {
        this
            .pointerInput(controls) {
                detectDragGestures(
                    onDragStart = { controls.startDrag(null) },
                    onDragEnd = { controls.endDrag() },
                    onDragCancel = { controls.endDrag() },
                ) { change, _ ->
                    change.consume()
                    controls.drag()
                }
            }
            .pointerInput(controls) { detectTapGestures(onDoubleTap = { controls.toggleMaximize() }) }
    }

/**
 * The title bar's hit test over an [HzNativeTitleBar]: for every pointer event, after the bar's controls have seen it
 * (the main pass reaches the bar after its children), an event a control consumed is client, any other title bar. A
 * press that lands on a control keeps the hit test client until its release, so a drag that leaves the control never
 * turns into a window drag halfway.
 */
fun Modifier.hzNativeTitleBarHitTest(titleBar: HzNativeTitleBar): Modifier =
    pointerInput(titleBar) {
        awaitPointerEventScope {
            var inControl = false
            while (true) {
                val event = awaitPointerEvent(PointerEventPass.Main)
                val consumed = event.changes.any { it.isConsumed }
                if (event.type == PointerEventType.Press && consumed) inControl = true
                titleBar.hitTest(consumed || inControl)
                if (event.type == PointerEventType.Release) inControl = false
            }
        }
    }
