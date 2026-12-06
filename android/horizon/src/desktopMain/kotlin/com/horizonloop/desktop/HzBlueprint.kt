package com.horizonloop.desktop

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.key.utf16CodePoint
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.isCtrlPressed
import androidx.compose.ui.input.pointer.isMetaPressed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.horizonloop.core.HzBlueprintEdge
import com.horizonloop.core.HzBlueprintEdgeKind
import com.horizonloop.core.HzBlueprintFlow
import com.horizonloop.core.HzBlueprintGroup
import com.horizonloop.core.HzBlueprintKind
import com.horizonloop.core.HzBlueprintLayout
import com.horizonloop.core.HzBlueprintNode
import com.horizonloop.core.HzBlueprintView
import com.horizonloop.core.HzBox
import com.horizonloop.core.HzFlowEdgeState
import com.horizonloop.core.HzLaidEdge
import com.horizonloop.core.hzBlueprintFlowView
import com.horizonloop.core.hzBlueprintFocusables
import com.horizonloop.core.hzBlueprintNearest
import com.horizonloop.core.hzBlueprintSummary
import com.horizonloop.core.hzLayoutBlueprint
import com.horizonloop.core.hzRoundedPath
import com.horizonloop.core.hzRouteEnd
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzShadowLayer
import com.horizonloop.desktop.tokens.HzTextStep
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.roundToInt

/** Test tags of Blueprint. */
object HzBlueprintTags {
    const val Root = "hz-blueprint"
    const val Canvas = "hz-blueprint-canvas"
    const val Node = "hz-blueprint-node"
    const val Group = "hz-blueprint-group"
    const val Next = "hz-blueprint-next"
    const val Previous = "hz-blueprint-previous"
}

/** Narrow below this measured width: one level at a time, top to bottom. */
private val NARROW_BELOW = 560.dp

/** A node kind's chip fill, glyph colour and glyph. */
@Composable
private fun HzBlueprintKind.chip(): Triple<Color, Color, HzIcon> = with(HzTheme.colors) {
    when (this@chip) {
        HzBlueprintKind.Agent -> Triple(ai2.copy(alpha = 0.12f), ai2, HzIcons.Sparkles)
        HzBlueprintKind.Service -> Triple(infoTint, infoFg, HzIcons.Box)
        HzBlueprintKind.Stream -> Triple(warningTint, warningFg, HzIcons.Broadcast)
        HzBlueprintKind.Function -> Triple(hover2, fgMuted, HzIcons.Cpu)
        HzBlueprintKind.Store -> Triple(successTint, successFg, HzIcons.Database)
        HzBlueprintKind.Library -> Triple(accentTint, accentFg, HzIcons.Layers)
        HzBlueprintKind.External -> Triple(Color.Transparent, fgSubtle, HzIcons.Globe)
    }
}

/** The current step's ring: 2 `accent`, a 6 `accent` 18% halo, `shadow-hz-2`. */
@Composable
private fun currentShadow(): List<HzShadowLayer> = with(HzTheme.colors) {
    listOf(
        HzShadowLayer(0.dp, 0.dp, 0.dp, 2.dp, accent, false),
        HzShadowLayer(0.dp, 0.dp, 0.dp, 6.dp, accent.copy(alpha = 0.18f), false),
    ) + HzTheme.shadows.elevation2
}

/** A dashed 1px border on [shape]'s rounded rect ([radius]). */
private fun Modifier.dashedBorder(color: Color, radius: Dp, dash: Float = 3f, gap: Float = 3f): Modifier = drawBehind {
    val w = 1.dp.toPx()
    drawRoundRect(
        color, Offset(w / 2, w / 2), Size(size.width - w, size.height - w),
        androidx.compose.ui.geometry.CornerRadius(radius.toPx() - w / 2),
        style = Stroke(w, pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash * w, gap * w))),
    )
}

/** Places a child at a box of the diagram. */
private fun Modifier.at(b: HzBox): Modifier = offset(b.x.dp, b.y.dp).size(b.w.dp, b.h.dp)

/**
 * An architecture canvas (web `ai/Blueprint.tsx`, "Wells and keys"): groups sink as wells, typed nodes rise as cards,
 * labelled edges join them (solid data, dashed async, dotted dependency), laid out automatically (see
 * [hzLayoutBlueprint]). A flow walks the diagram step by step: the current edge animates (still under reduced motion),
 * past steps stay lit and the next ones are faint; the step bar under the canvas moves through it.
 *
 * Drag pans (a press that moves 4 or more; nodes included), Cmd/Ctrl+wheel and pinch zoom at the pointer (0.4–2, the
 * buttons by 1.2), fit scales down only, centred across and top aligned. Double-click a group or press its label to
 * open it, Escape goes back up; arrow keys move to the nearest node or group label; + − 0 zoom and fit. Wide: the
 * legend and the minimap; under 560 wide it shows one level at a time, top to bottom (the overview's top groups
 * closed), with a breadcrumb, a zoom pill and Back / Next.
 *
 * [flow], [step] and [level] ("" for the overview) are controlled when set, with their callbacks; [height] defaults
 * to 420 (narrow 380). [fullscreen] (with [onFullscreenChange]) is controlled when set; the card then fills the space
 * its host gives it, the canvas taking what the header and step bar leave.
 */
@Composable
fun HzBlueprint(
    title: String,
    nodes: List<HzBlueprintNode>,
    modifier: Modifier = Modifier,
    groups: List<HzBlueprintGroup> = emptyList(),
    edges: List<HzBlueprintEdge> = emptyList(),
    flows: List<HzBlueprintFlow> = emptyList(),
    flow: String? = null,
    defaultFlow: String? = null,
    onFlowChange: (String) -> Unit = {},
    step: Int? = null,
    defaultStep: Int = 0,
    onStepChange: (Int) -> Unit = {},
    level: String? = null,
    defaultLevel: String = "",
    onLevelChange: (String) -> Unit = {},
    onNodeClick: (String) -> Unit = {},
    height: Dp? = null,
    fullscreen: Boolean? = null,
    onFullscreenChange: (Boolean) -> Unit = {},
) {
    val c = HzTheme.colors
    var ownFlow by remember { mutableStateOf(defaultFlow ?: flows.firstOrNull()?.id ?: "") }
    var ownStep by remember { mutableStateOf(defaultStep) }
    var ownLevel by remember { mutableStateOf(defaultLevel) }
    var ownFull by remember { mutableStateOf(false) }
    val full = fullscreen ?: ownFull
    fun setFlow(id: String) { ownFlow = id; onFlowChange(id) }
    fun setStep(i: Int) { ownStep = i; onStepChange(i) }
    fun setLevel(id: String) { ownLevel = id; onLevelChange(id) }
    val groupById = remember(groups) { groups.associateBy { it.id } }
    val levelId = (level ?: ownLevel).takeIf { it in groupById } ?: ""

    BoxWithConstraints(modifier.fillMaxWidth()) {
        val narrow = maxWidth < NARROW_BELOW
        val layout = remember(nodes, groups, edges, levelId, narrow) { hzLayoutBlueprint(nodes, groups, edges, levelId, narrow) }
        val current = flows.firstOrNull { it.id == (flow ?: ownFlow) } ?: flows.firstOrNull()
        val steps = current?.steps.orEmpty()
        val index = if (steps.isEmpty()) 0 else (step ?: ownStep).coerceIn(0, steps.size - 1)
        val fv = hzBlueprintFlowView(layout, edges, steps, index)
        fun go(i: Int) = setStep(i.coerceIn(0, max(0, steps.size - 1)))
        val canvasHeight = height ?: if (narrow) 380.dp else 420.dp
        var view by remember { mutableStateOf(HzBlueprintView(1f, 0f, 0f)) }
        var touched by remember(layout) { mutableStateOf(false) }
        var canvas by remember { mutableStateOf(Size.Zero) }
        val viewW = if (canvas.width > 0) canvas.width else layout.width
        val viewH = if (canvas.height > 0) canvas.height else canvasHeight.value
        LaunchedEffect(layout, viewW, viewH) { if (!touched) view = HzBlueprintView.fit(layout, viewW, viewH) }
        fun zoomAt(f: Float, cx: Float = viewW / 2, cy: Float = viewH / 2) { touched = true; view = view.zoomAt(f, cx, cy) }
        fun fit() { touched = false; view = HzBlueprintView.fit(layout, viewW, viewH) }
        fun up() { if (levelId != "") setLevel(groupById[levelId]?.parent ?: "") }

        val crumbs = remember(levelId, groups) {
            generateSequence(groupById[levelId]) { g -> g.parent?.let { groupById[it] } }.take(64).toList().asReversed()
        }
        val percent = @Composable {
            HzText(
                "${(view.zoom * 100).roundToInt()}%", Modifier.widthIn(min = 32.dp), HzType.xs, c.fgMuted,
                mono = true, align = TextAlign.Center, maxLines = 1, tabular = true,
            )
        }
        val round = PaddingValues(0.dp)
        val fullscreenButton = @Composable {
            HzButton(
                null, { ownFull = !full; onFullscreenChange(!full) }, Modifier.width(HzTheme.sizes.controlSm),
                variant = HzButtonVariant.Secondary, size = HzSize.Sm, padding = round, selected = false,
                contentDescription = if (full) "Exit full screen" else "Full screen",
                leading = { HzIcon(if (full) HzIcons.Minimize else HzIcons.Maximize) },
            )
        }
        val flowMenu = @Composable {
            if (current != null) {
                HzDropdownMenu(
                    listOf(HzMenuItem.Radio("flows", current.id, flows.map { HzMenuOption(it.id, it.label) }) { id -> setFlow(id); setStep(0) }),
                    align = HzAlign.End,
                    trigger = { toggle ->
                        HzButton(
                            current.label, toggle, Modifier.widthIn(max = 224.dp), variant = HzButtonVariant.Secondary, size = HzSize.Sm,
                            contentDescription = "Flow: ${current.label}",
                            leading = { HzIcon(HzIcons.Play) }, trailing = { HzIcon(HzIcons.ChevronDown) },
                        )
                    },
                )
            }
        }

        Column(
            Modifier
                .fillMaxWidth()
                .then(if (full) Modifier.fillMaxHeight() else Modifier)
                .testTag(HzBlueprintTags.Root)
                .semantics { contentDescription = title }
                .hzAgentCard(shape = if (full) RoundedCornerShape(0.dp) else RoundedCornerShape(HzTheme.radius.card))
                .clip(if (full) RoundedCornerShape(0.dp) else RoundedCornerShape(HzTheme.radius.card)),
        ) {
            if (narrow) {
                Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        HzText(title, Modifier.weight(1f).semantics { heading() }, HzType.md, c.fg, HzType.semibold)
                        fullscreenButton()
                    }
                    if (levelId != "" || current != null) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Box(Modifier.weight(1f)) { if (levelId != "") Breadcrumb(crumbs, ::up) { setLevel(it) } }
                            flowMenu()
                        }
                    }
                }
            } else {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        HzText(title, Modifier.semantics { heading() }, HzType.md, c.fg, HzType.semibold, maxLines = 1)
                        if (levelId != "") {
                            Breadcrumb(crumbs, ::up) { setLevel(it) }
                        } else {
                            HzText(hzBlueprintSummary(groups.size, nodes.size), step = HzType.xs, color = c.fgMuted, maxLines = 1)
                        }
                    }
                    flowMenu()
                    Row(
                        Modifier.height(HzTheme.sizes.controlSm).hzWell(CircleShape).padding(horizontal = 2.dp),
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        val ghost = @Composable { icon: HzIcon, label: String, enabled: Boolean, onClick: () -> Unit ->
                            HzButton(
                                null, onClick, Modifier.width(HzTheme.sizes.controlSm), variant = HzButtonVariant.Ghost, size = HzSize.Sm,
                                padding = round, enabled = enabled, contentDescription = label, leading = { HzIcon(icon) },
                            )
                        }
                        ghost(HzIcons.Minus, "Zoom out", view.zoom > HzBlueprintView.MIN) { zoomAt(1 / HzBlueprintView.STEP) }
                        percent()
                        ghost(HzIcons.Plus, "Zoom in", view.zoom < HzBlueprintView.MAX) { zoomAt(HzBlueprintView.STEP) }
                        ghost(HzIcons.Scan, "Fit to view", true) { fit() }
                    }
                    fullscreenButton()
                }
            }

            BlueprintCanvas(
                layout, fv, narrow, view, { touched = true; view = it }, { canvas = it }, ::zoomAt, ::fit,
                levelId, groupById, onOpen = { setLevel(it) }, onUp = ::up, onNodeClick = onNodeClick,
                stepsShown = steps.isNotEmpty(),
                modifier = if (full) Modifier.weight(1f) else Modifier.height(canvasHeight),
            )

            if (steps.isNotEmpty()) {
                val s = steps[index]
                val dots = @Composable {
                    Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        steps.indices.forEach { i ->
                            Box(
                                Modifier.height(6.dp).width(if (i == index) 16.dp else 6.dp).background(
                                    when {
                                        i < index -> c.accent.copy(alpha = 0.5f)
                                        i == index -> c.accent
                                        else -> c.lineStrong
                                    },
                                    CircleShape,
                                ),
                            )
                        }
                    }
                }
                val count = @Composable { HzText("Step ${index + 1} of ${steps.size}", step = HzType.xs, color = c.accentFg, weight = HzType.semibold, maxLines = 1) }
                val chip = @Composable {
                    if (fv.chip != null) {
                        Box(Modifier.height(18.dp).background(c.accentTint, CircleShape).padding(horizontal = 7.dp), contentAlignment = Alignment.Center) {
                            HzText(fv.chip, step = HzType.xs, color = c.accentFg, weight = HzType.medium, mono = true, maxLines = 1)
                        }
                    }
                }
                if (narrow) {
                    Column(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 12.dp, bottom = 14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            dots(); count(); Spacer(Modifier.weight(1f)); chip()
                        }
                        HzText(s.text, step = HzType.sm, color = c.fg)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            HzButton(
                                "Back", { go(index - 1) }, Modifier.weight(1f).testTag(HzBlueprintTags.Previous), variant = HzButtonVariant.Secondary,
                                size = HzSize.Lg, enabled = index > 0, leading = { HzIcon(HzIcons.ChevronLeft) },
                            )
                            HzButton(
                                "Next", { go(index + 1) }, Modifier.weight(1f).testTag(HzBlueprintTags.Next), variant = HzButtonVariant.Primary,
                                size = HzSize.Lg, enabled = index < steps.size - 1, trailing = { HzIcon(HzIcons.ChevronRight) },
                            )
                        }
                    }
                } else {
                    Row(
                        Modifier.fillMaxWidth().hzHairlineTop(c.line).padding(horizontal = 14.dp, vertical = 10.dp),
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        HzButton(
                            null, { go(index - 1) }, Modifier.width(HzTheme.sizes.controlSm).testTag(HzBlueprintTags.Previous),
                            variant = HzButtonVariant.Secondary, size = HzSize.Sm, padding = round, enabled = index > 0,
                            contentDescription = "Previous step", leading = { HzIcon(HzIcons.ChevronLeft) },
                        )
                        HzButton(
                            null, { go(index + 1) }, Modifier.width(HzTheme.sizes.controlSm).testTag(HzBlueprintTags.Next),
                            variant = HzButtonVariant.Secondary, size = HzSize.Sm, padding = round, enabled = index < steps.size - 1,
                            contentDescription = "Next step", leading = { HzIcon(HzIcons.ChevronRight) },
                        )
                        dots()
                        count()
                        HzText(s.text, Modifier.weight(1f), HzType.sm, c.fg)
                        chip()
                    }
                }
            }
        }
    }
}

/** "‹ Overview / Client app": the back chevron, Overview, then the open group's ancestors (buttons) and itself. */
@Composable
private fun Breadcrumb(crumbs: List<HzBlueprintGroup>, onUp: () -> Unit, onLevel: (String) -> Unit) {
    val c = HzTheme.colors
    val link = @Composable { text: String, onClick: () -> Unit ->
        val source = remember { MutableInteractionSource() }
        val look = hzLook(source)
        HzText(
            text,
            Modifier.hzFocusRing(look.focused, RoundedCornerShape(HzTheme.radius.chip), c.focusRing)
                .hoverable(source).clickable(source, null, role = Role.Button, onClick = onClick),
            HzType.sm, if (look.hovered) c.fg else c.fgMuted, maxLines = 1,
        )
    }
    Row(
        Modifier.semantics { contentDescription = "Diagram level" },
        horizontalArrangement = Arrangement.spacedBy(5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.offset(x = (-4).dp)) {
            val source = remember { MutableInteractionSource() }
            val look = hzLook(source)
            Box(
                Modifier.size(20.dp).hzFocusRing(look.focused, CircleShape, c.focusRing)
                    .background(if (look.hovered) c.hover else Color.Transparent, CircleShape)
                    .hoverable(source).clickable(source, null, role = Role.Button, onClick = onUp)
                    .semantics { contentDescription = "Up one level" },
                contentAlignment = Alignment.Center,
            ) { HzIcon(HzIcons.ChevronLeft, size = 14.dp, color = if (look.hovered) c.fg else c.fgMuted) }
        }
        link("Overview") { onLevel("") }
        crumbs.forEachIndexed { i, g ->
            HzText("/", step = HzType.sm, color = c.fgSubtle, maxLines = 1)
            if (i == crumbs.size - 1) HzText(g.label, step = HzType.sm, color = c.fg, weight = HzType.medium, maxLines = 1)
            else link(g.label) { onLevel(g.id) }
        }
    }
}

/** The canvas: the dot grid, the diagram under the view's pan and zoom, and its overlays. */
@Composable
private fun BlueprintCanvas(
    layout: HzBlueprintLayout,
    fv: com.horizonloop.core.HzBlueprintFlowView,
    narrow: Boolean,
    view: HzBlueprintView,
    onView: (HzBlueprintView) -> Unit,
    onSize: (Size) -> Unit,
    zoomAt: (Float, Float, Float) -> Unit,
    fit: () -> Unit,
    level: String,
    groupById: Map<String, HzBlueprintGroup>,
    onOpen: (String) -> Unit,
    onUp: () -> Unit,
    onNodeClick: (String) -> Unit,
    stepsShown: Boolean,
    modifier: Modifier,
) {
    val c = HzTheme.colors
    val density = LocalDensity.current.density
    val stops = remember(layout) { hzBlueprintFocusables(layout) }
    val focus = remember(layout) { stops.associate { it.first to FocusRequester() } }
    var stop by remember(layout) { mutableStateOf<String?>(null) }
    val tabStop = stop?.takeIf { s -> stops.any { it.first == s } } ?: fv.lit.firstOrNull { l -> stops.any { it.first == l } } ?: stops.firstOrNull()?.first
    val currentView by androidx.compose.runtime.rememberUpdatedState(view)
    var size by remember { mutableStateOf(Size.Zero) }
    val grid = c.lineStrong.copy(alpha = c.lineStrong.alpha * 0.8f)

    // One tab stop (roving): only the current stop can take focus; arrow keys move it before requesting focus.
    fun focusProps(vid: String, box: HzBox): Modifier = Modifier
        .focusRequester(focus.getValue(vid))
        .focusProperties { canFocus = (stop?.takeIf { s -> stops.any { it.first == s } } ?: tabStop) == vid }
        .onFocusChanged { if (it.isFocused) { stop = vid; onView(currentView.reveal(box, size.width / density, size.height / density)) } }

    Box(
        modifier
            .fillMaxWidth()
            .testTag(HzBlueprintTags.Canvas)
            .semantics { contentDescription = if (level != "") "${groupById[level]?.label}, opened" else "Diagram" }
            .clip(RoundedCornerShape(0.dp))
            .background(c.panel)
            .drawBehind {
                // hz-grid-bg: a 1px-radius dot in `line-strong` at 80% every 16 (the dot centred in its tile).
                val step = 16.dp.toPx()
                val r = 1.dp.toPx()
                var y = step / 2
                while (y < size.height) {
                    var x = step / 2
                    while (x < size.width) { drawCircle(grid, r * 0.75f, Offset(x, y)); x += step }
                    y += step
                }
            }
            .onSizeChanged { size = Size(it.width.toFloat(), it.height.toFloat()); onSize(Size(size.width / density, size.height / density)) }
            .pointerInput(layout) {
                // Drag pans (a press that moves ≥ 4 is a drag: it eats the click); two pointers pinch; Cmd/Ctrl+wheel zooms.
                awaitEachGesture {
                    val first = awaitPointerEvent()
                    if (first.type == PointerEventType.Scroll) {
                        val change = first.changes.first()
                        if (first.keyboardModifiers.isMetaPressed || first.keyboardModifiers.isCtrlPressed) {
                            zoomAt(exp(-change.scrollDelta.y * 0.25f), change.position.x / density, change.position.y / density)
                            change.consume()
                        }
                        return@awaitEachGesture
                    }
                    if (first.type != PointerEventType.Press) return@awaitEachGesture
                    val down = first.changes.first()
                    var dragged = false
                    var last = down.position
                    var pinch: Float? = null
                    while (true) {
                        val e = awaitPointerEvent()
                        val pressed = e.changes.filter { it.pressed }
                        if (pressed.isEmpty()) break
                        if (pressed.size >= 2) {
                            val (a, b) = pressed
                            val d = hypot(a.position.x - b.position.x, a.position.y - b.position.y)
                            val p = pinch
                            if (p != null && p > 0f) {
                                zoomAt(d / p, (a.position.x + b.position.x) / 2 / density, (a.position.y + b.position.y) / 2 / density)
                            }
                            pinch = d
                            dragged = true
                            e.changes.forEach { it.consume() }
                            continue
                        }
                        val ch = pressed.first()
                        if (!dragged && (ch.position - down.position).getDistance() < 4 * density) continue
                        dragged = true
                        val delta = ch.position - last
                        last = ch.position
                        onView(currentView.copy(x = currentView.x + delta.x / density, y = currentView.y + delta.y / density))
                        ch.consume()
                    }
                }
            }
            .onPreviewKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown || e.isAltPressed || e.isCtrlPressed || e.isMetaPressed) return@onPreviewKeyEvent false
                val ch = e.utf16CodePoint.toChar()
                when {
                    ch == '+' || ch == '=' -> { zoomAt(HzBlueprintView.STEP, size.width / 2 / density, size.height / 2 / density); true }
                    ch == '-' -> { zoomAt(1 / HzBlueprintView.STEP, size.width / 2 / density, size.height / 2 / density); true }
                    ch == '0' -> { fit(); true }
                    e.key == Key.Escape && level != "" -> { onUp(); true }
                    else -> {
                        val (dx, dy) = when (e.key) {
                            Key.DirectionRight -> 1 to 0
                            Key.DirectionLeft -> -1 to 0
                            Key.DirectionDown -> 0 to 1
                            Key.DirectionUp -> 0 to -1
                            else -> return@onPreviewKeyEvent false
                        }
                        val from = stop ?: return@onPreviewKeyEvent false
                        val next = hzBlueprintNearest(stops, from, dx, dy) ?: return@onPreviewKeyEvent true
                        stop = next
                        runCatching { focus.getValue(next).requestFocus() }
                        true
                    }
                }
            },
    ) {
        Box(
            Modifier
                .wrapContentSize(Alignment.TopStart, unbounded = true)
                .requiredSize(layout.width.dp, layout.height.dp)
                .graphicsLayer {
                    transformOrigin = TransformOrigin(0f, 0f)
                    translationX = view.x * density
                    translationY = view.y * density
                    scaleX = view.zoom
                    scaleY = view.zoom
                },
        ) {
            Diagram(layout, fv, narrow, ::focusProps, onOpen, onNodeClick)
        }
        if (!narrow && layout.edges.isNotEmpty()) Legend(layout, stepsShown, Modifier.align(Alignment.BottomStart).padding(start = 14.dp, bottom = 10.dp))
        if (!narrow && layout.outline.isNotEmpty()) {
            Minimap(layout, view, size.width / density, size.height / density, Modifier.align(Alignment.BottomEnd).padding(end = 12.dp, bottom = 10.dp)) { x, y ->
                onView(view.copy(x = size.width / density / 2 - x * view.zoom, y = size.height / density / 2 - y * view.zoom))
            }
        }
        if (narrow) {
            Row(
                Modifier.align(Alignment.BottomEnd).padding(end = 10.dp, bottom = 10.dp).height(26.dp)
                    .hzAgentCard(c.line, CircleShape).padding(start = 8.dp, end = 2.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                HzText("${(view.zoom * 100).roundToInt()}%", step = HzType.xs, color = c.fgMuted, mono = true, maxLines = 1, tabular = true)
                HzRoundIconButton(HzIcons.Scan, "Fit to view", fit, Modifier.size(22.dp))
            }
        }
    }
}

/** The diagram's layers: open groups, edges, closed groups, nodes, ports, then the edge chips. */
@Composable
private fun Diagram(
    layout: HzBlueprintLayout,
    fv: com.horizonloop.core.HzBlueprintFlowView,
    narrow: Boolean,
    focusProps: (String, HzBox) -> Modifier,
    onOpen: (String) -> Unit,
    onNodeClick: (String) -> Unit,
) {
    val c = HzTheme.colors
    for (g in layout.groups.filter { !it.collapsed }) {
        val outer = g.depth <= 1
        val shape = RoundedCornerShape(if (outer) HzTheme.radius.tray else HzTheme.radius.card)
        Box(
            Modifier.at(g.box).testTag(HzBlueprintTags.Group)
                .then(if (outer) Modifier.hzWell(shape) else Modifier.background(c.surface.copy(alpha = c.surface.alpha * 0.45f), shape).dashedBorder(c.lineStrong, HzTheme.radius.card))
                .pointerInput(g.vid) { detectTapGestures(onDoubleTap = { onOpen(g.group.id) }) },
        ) {
            val source = remember { MutableInteractionSource() }
            val look = hzLook(source)
            Row(
                Modifier.align(if (narrow) Alignment.TopEnd else Alignment.TopStart).padding(top = 9.dp, start = 12.dp, end = 12.dp)
                    .hzFocusRing(look.focused, RoundedCornerShape(HzTheme.radius.chip), c.focusRing)
                    .then(focusProps(g.vid, HzBox(g.box.x, g.box.y, minOf(g.box.w, 160f), 28f)))
                    .clickable(source, null, role = Role.Button) { onOpen(g.group.id) }
                    .semantics(mergeDescendants = true) { contentDescription = "Open ${g.group.label}, ${g.nodes} ${if (g.nodes == 1) "node" else "nodes"}" },
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                val label = HzTextStep(10.sp, 12.sp)
                HzText(g.group.label.uppercase(), step = label, color = c.fgSubtle, weight = HzType.medium, mono = true, tracking = 0.1.em, maxLines = 1)
                HzText("${g.count}", Modifier.alpha(0.7f), label, c.fgSubtle, mono = true, tracking = 0.1.em, maxLines = 1)
            }
        }
    }
    Edges(layout, fv, Modifier.requiredSize(layout.width.dp, layout.height.dp))
    for (g in layout.groups.filter { it.collapsed }) {
        val shape = RoundedCornerShape(HzTheme.radius.card)
        val source = remember(g.vid) { MutableInteractionSource() }
        val look = hzLook(source)
        Row(
            Modifier.at(g.box).testTag(HzBlueprintTags.Group)
                .hzFocusRing(look.focused, shape, c.focusRing)
                .then(if (g.vid in fv.lit) Modifier.hzDepth(currentShadow(), shape, c.well) else Modifier.hzWell(shape))
                .background(if (look.hovered) c.hover else Color.Transparent, shape)
                .then(focusProps(g.vid, g.box))
                .hoverable(source)
                .clickable(source, null, role = Role.Button) { onOpen(g.group.id) }
                .semantics(mergeDescendants = true) { contentDescription = "Open ${g.group.label}, ${g.nodes} ${if (g.nodes == 1) "node" else "nodes"}" }
                .padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(9.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                HzText(g.group.label, step = HzType.base, color = c.fg, weight = HzType.medium, maxLines = 1)
                HzText("${g.nodes} ${if (g.nodes == 1) "node" else "nodes"}", step = HzType.xs, color = c.fgMuted, mono = true, maxLines = 1)
            }
            HzIcon(HzIcons.ChevronRight, size = 14.dp, color = c.fgSubtle)
        }
    }
    for (n in layout.nodes) {
        val shape = RoundedCornerShape(HzTheme.radius.card)
        val source = remember(n.vid) { MutableInteractionSource() }
        val look = hzLook(source)
        val external = n.node.kind == HzBlueprintKind.External
        val lit = n.vid in fv.lit
        val (chipBg, chipFg, icon) = n.node.kind.chip()
        val ring = listOf(HzShadowLayer(0.dp, 0.dp, 0.dp, 1.dp, c.line, false))
        Row(
            Modifier.at(n.box).testTag(HzBlueprintTags.Node)
                .hzFocusRing(look.focused, shape, c.focusRing)
                .then(
                    when {
                        lit -> Modifier.hzDepth(currentShadow(), shape, if (external) Color.Transparent else c.surface)
                        external -> Modifier.dashedBorder(c.lineStrong, HzTheme.radius.card)
                        else -> Modifier.hzDepth(ring + if (look.hovered) HzTheme.shadows.elevation2 else HzTheme.shadows.elevation1, shape, c.surface)
                    },
                )
                .then(focusProps(n.vid, n.box))
                .hoverable(source)
                .clickable(source, null, role = Role.Button) { onNodeClick(n.node.id) }
                .semantics(mergeDescendants = true) {
                    contentDescription = "${n.node.kind.text}: ${n.node.label}"
                    if (lit) selected = true
                }
                .padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(9.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Box(Modifier.size(28.dp).background(chipBg, RoundedCornerShape(HzTheme.radius.key)), contentAlignment = Alignment.Center) {
                HzIcon(icon, size = 16.dp, color = chipFg)
            }
            Column(Modifier.weight(1f)) {
                HzText(n.node.label, step = HzType.base, color = c.fg, weight = HzType.medium, maxLines = 1)
                if (n.node.detail != null) HzText(n.node.detail, step = HzType.xs, color = c.fgMuted, mono = true, maxLines = 1)
            }
        }
    }
    for (p in layout.ports) {
        Row(
            Modifier.at(p.box).background(c.surface, CircleShape).dashedBorder(c.lineStrong, (p.box.h / 2).dp).padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (p.incoming) HzIcon(HzIcons.CornerDownRight, size = 12.dp, color = c.fgMuted)
            HzText(p.label, step = HzType.xs, color = c.fgMuted, maxLines = 1)
        }
    }
    for (e in layout.edges) {
        val l = e.label ?: continue
        val st = fv.edgeState[e.key] ?: HzFlowEdgeState.Off
        val (bg, fg, ring) = when (st) {
            HzFlowEdgeState.Off -> Triple(c.surface, c.fgMuted, c.line)
            HzFlowEdgeState.Current -> Triple(c.accentTint, c.accentFg, c.accent.copy(alpha = 0.35f))
            else -> Triple(c.surface, c.accentFg, c.accent.copy(alpha = 0.35f))
        }
        Box(
            Modifier
                .offset(l.x.dp, l.y.dp)
                .layoutCentred()
                .alpha(if (st == HzFlowEdgeState.Next) 0.75f else 1f)
                .height(18.dp)
                .hzDepth(listOf(HzShadowLayer(0.dp, 0.dp, 0.dp, 1.dp, ring, false)), RoundedCornerShape(HzTheme.radius.chip), bg)
                .padding(horizontal = 6.dp),
            contentAlignment = Alignment.Center,
        ) {
            HzText(l.text, step = HzTextStep(11.sp, 18.sp), color = fg, maxLines = 1)
        }
    }
}

/** Shifts a child left and up by half its size (CSS `-translate-x-1/2 -translate-y-1/2`). */
private fun Modifier.layoutCentred(): Modifier = this.then(
    Modifier.layout { measurable, constraints ->
        val p = measurable.measure(constraints.copy(minWidth = 0, minHeight = 0))
        layout(p.width, p.height) { p.place(-p.width / 2, -p.height / 2) }
    },
)

/** The edges: 1.5 `line-strong` (async dashed, dependency dotted), the flow in accent, an 8 arrow at each end. */
@Composable
private fun Edges(layout: HzBlueprintLayout, fv: com.horizonloop.core.HzBlueprintFlowView, modifier: Modifier) {
    val c = HzTheme.colors
    val reduced = HzTheme.reducedMotion
    val phase = if (reduced) {
        0f
    } else {
        val t = rememberInfiniteTransition(label = "hz-flow")
        t.animateFloat(0f, 10f, infiniteRepeatable(tween(800, easing = LinearEasing), RepeatMode.Restart), label = "hz-flow").value
    }
    Canvas(modifier) {
        val d = density
        for (e in layout.edges) {
            val st = fv.edgeState[e.key] ?: HzFlowEdgeState.Off
            val path = hzRoundedPath(e.points, d)
            val color = when (st) {
                HzFlowEdgeState.Off -> c.lineStrong
                HzFlowEdgeState.Next -> c.accent.copy(alpha = c.accent.alpha * 0.45f)
                else -> c.accent
            }
            val width = (if (st == HzFlowEdgeState.Current) 2.25f else 1.5f) * d
            val dash = when (st) {
                HzFlowEdgeState.Current -> floatArrayOf(6f, 4f)
                HzFlowEdgeState.Next -> floatArrayOf(4f, 4f)
                else -> when (e.kind) {
                    HzBlueprintEdgeKind.Data -> null
                    HzBlueprintEdgeKind.Async -> floatArrayOf(5f, 5f)
                    HzBlueprintEdgeKind.Dependency -> floatArrayOf(1.5f, 4f)
                }
            }
            val effect = dash?.let { PathEffect.dashPathEffect(FloatArray(it.size) { i -> it[i] * d }, if (st == HzFlowEdgeState.Current) phase * d else 0f) }
            if (st == HzFlowEdgeState.Current) {
                // drop-shadow(0 0 4px accent 70%): two soft passes under the line.
                for ((w, a) in listOf(8f to 0.12f, 5f to 0.2f)) {
                    drawPath(path, c.accent.copy(alpha = a), style = Stroke(w * d, cap = StrokeCap.Round, join = StrokeJoin.Round, pathEffect = effect))
                }
            }
            drawPath(path, color, style = Stroke(width, cap = StrokeCap.Round, join = StrokeJoin.Round, pathEffect = effect))
            arrow(e, if (st == HzFlowEdgeState.Off) c.lineStrong else c.accent, d)
        }
    }
}

/** The 8 x 8 arrow head with its tip on the route's end, pointing along the last segment. */
private fun DrawScope.arrow(e: HzLaidEdge, color: Color, d: Float) {
    val (end, dir) = hzRouteEnd(e.points)
    val (ux, uy) = dir
    val tx = end.first * d
    val ty = end.second * d
    val back = 8f * d
    val half = 4f * d
    val p = Path().apply {
        moveTo(tx, ty)
        lineTo(tx - ux * back - uy * half, ty - uy * back + ux * half)
        lineTo(tx - ux * back + uy * half, ty - uy * back - ux * half)
        close()
    }
    drawPath(p, color)
}

/** The legend (wide): the edge kinds in use and, with a flow, the flow line; 11 `fg-muted`, 18 samples. */
@Composable
private fun Legend(layout: HzBlueprintLayout, flow: Boolean, modifier: Modifier) {
    val c = HzTheme.colors
    val kinds = layout.edges.map { it.kind }.toSet()
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        val item = @Composable { text: String, color: Color, width: Float, dash: FloatArray? ->
            Row(horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically) {
                Canvas(Modifier.size(18.dp, 2.dp)) {
                    drawLine(
                        color, Offset(0f, width * density / 2), Offset(size.width, width * density / 2), width * density,
                        pathEffect = dash?.let { PathEffect.dashPathEffect(FloatArray(it.size) { i -> it[i] * density }) },
                    )
                }
                HzText(text, step = HzType.xs, color = c.fgMuted, maxLines = 1)
            }
        }
        if (HzBlueprintEdgeKind.Data in kinds) item("data", c.lineStrong, 1.5f, null)
        if (HzBlueprintEdgeKind.Async in kinds) item("async", c.lineStrong, 1.5f, floatArrayOf(4.5f, 3f))
        if (HzBlueprintEdgeKind.Dependency in kinds) item("dependency", c.lineStrong, 2f, floatArrayOf(2f, 2f))
        if (flow) item("flow", c.accent, 2f, null)
    }
}

/** The minimap (wide): the open level's top items and the visible area as an accent frame; a press moves there. */
@Composable
private fun Minimap(layout: HzBlueprintLayout, view: HzBlueprintView, vw: Float, vh: Float, modifier: Modifier, onJump: (Float, Float) -> Unit) {
    val c = HzTheme.colors
    val w = 104f
    val h = 60f
    val pad = 3f
    val s = minOf((w - pad * 2) / layout.width, (h - pad * 2) / layout.height)
    val ox = (w - layout.width * s) / 2
    val oy = (h - layout.height * s) / 2
    Box(
        modifier.size(w.dp, h.dp)
            .hzAgentCard(c.line, RoundedCornerShape(HzTheme.radius.control))
            .pointerInput(layout, s) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    down.consume()
                    onJump((down.position.x / density - ox) / s, (down.position.y / density - oy) / s)
                }
            },
    ) {
        val strong = c.lineStrong
        val accent = c.accent
        val chipRadius = HzTheme.radius.chip
        Canvas(Modifier.fillMaxSize()) {
            val d = density
            for (b in layout.outline) {
                drawRect(strong.copy(alpha = strong.alpha * 0.7f), Offset((ox + b.x * s) * d, (oy + b.y * s) * d), Size(max(2f, b.w * s) * d, max(2f, b.h * s) * d))
            }
            val vx = max(0f, -view.x / view.zoom)
            val vy = max(0f, -view.y / view.zoom)
            val fw = minOf(layout.width - vx, vw / view.zoom)
            val fh = minOf(layout.height - vy, vh / view.zoom)
            val bw = 1.5f * d
            drawRoundRect(
                accent, Offset((ox + vx * s - 1) * d + bw / 2, (oy + vy * s - 1) * d + bw / 2),
                Size((max(6f, fw * s) + 2) * d - bw, (max(6f, fh * s) + 2) * d - bw),
                androidx.compose.ui.geometry.CornerRadius(chipRadius.toPx() - bw / 2), style = Stroke(bw),
            )
        }
    }
}
