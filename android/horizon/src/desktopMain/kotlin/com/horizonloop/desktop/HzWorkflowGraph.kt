package com.horizonloop.desktop

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.roundToInt

/** Web `FlowNode.kind`. */
enum class HzFlowKind(val text: String) { Trigger("Trigger"), Agent("Agent"), Tool("Tool"), Condition("Condition"), Output("Output") }

/** Web `FlowNode.status` (ruling R95 labels). */
enum class HzFlowStatus(val text: String) { Idle("Not started"), Running("Running"), Done("Done"), Error("Failed") }

/** One step of a workflow (web `FlowNode`). */
data class HzFlowNode(val id: String, val label: String, val kind: HzFlowKind = HzFlowKind.Tool, val status: HzFlowStatus = HzFlowStatus.Idle, val detail: String? = null)

/** A connection between two steps, with an optional [label] ("yes", "no"). */
data class HzFlowEdge(val from: String, val to: String, val label: String? = null)

/** Web `WorkflowGraph.direction`. */
enum class HzFlowDirection { Vertical, Horizontal }

/** Test tags of the workflow graph. */
object HzWorkflowTags {
    const val Node = "hz-flow-node"
}

private const val NODE_W = 212f
private const val NODE_H = 64f
private const val PAD = 28f
private const val CORNER = 10f
private const val LANE_GAP = 18f
private const val LANE_STEP = 10f
private const val LABEL_ROOM = 12f
private const val SIBLING_GAP = 28f

private class Placed(val id: String, val rank: Int, val index: Int, val u: Float, val v: Float, val x: Float, val y: Float)
private class LaidEdge(val edge: HzFlowEdge, val points: List<Offset>, val label: Offset?)

/** The layered layout (web `layoutFlow`). */
private class FlowLayout(
    val placed: Map<String, Placed>,
    val rows: List<List<String>>,
    val edges: List<LaidEdge>,
    val next: Map<String, List<String>>,
    val prev: Map<String, List<String>>,
    val width: Float,
    val height: Float,
)

/**
 * Cycles are broken by dropping DFS back edges; a node's rank is the longest path reaching it; each rank is centred on
 * a shared axis and ordered by the mean position of its predecessors. Edges are elbows between adjacent ranks; edges
 * that skip ranks (or run backwards) travel in a lane beside the graph.
 */
private fun layoutFlow(nodes: List<HzFlowNode>, edges: List<HzFlowEdge>, direction: HzFlowDirection): FlowLayout {
    val ids = nodes.map { it.id }.toSet()
    val valid = edges.filter { it.from in ids && it.to in ids && it.from != it.to }
    val out = nodes.associate { it.id to ArrayList<String>() }
    for (e in valid) out.getValue(e.from) += e.to
    val state = HashMap<String, Int>()
    val post = ArrayList<String>()
    val fwd = nodes.associate { it.id to ArrayList<String>() }
    fun visit(id: String) {
        state[id] = 1
        for (t in out.getValue(id)) {
            if (state[t] == 1) continue
            fwd.getValue(id) += t
            if (state[t] == null) visit(t)
        }
        state[id] = 2
        post += id
    }
    for (n in nodes) if (state[n.id] == null) visit(n.id)
    val rank = HashMap<String, Int>().apply { nodes.forEach { put(it.id, 0) } }
    for (id in post.asReversed()) for (t in fwd.getValue(id)) rank[t] = maxOf(rank.getValue(t), rank.getValue(id) + 1)
    val preds = nodes.associate { it.id to ArrayList<String>() }
    for ((id, ts) in fwd) for (t in ts) preds.getValue(t) += id
    val rankCount = if (nodes.isEmpty()) 0 else rank.values.max() + 1
    val rows = MutableList(rankCount) { ArrayList<String>() }
    for (n in nodes) rows[rank.getValue(n.id)] += n.id

    val vertical = direction == HzFlowDirection.Vertical
    val uSize = if (vertical) NODE_H else NODE_W
    val vSize = if (vertical) NODE_W else NODE_H
    val gap = if (vertical) 60f else 80f
    fun rowSpan(n: Int) = n * vSize + maxOf(0, n - 1) * SIBLING_GAP
    val laneCount = valid.count { rank.getValue(it.to) != rank.getValue(it.from) + 1 }
    val u0 = if (laneCount > 0) PAD + gap / 2 + LABEL_ROOM else PAD
    val widest = rows.maxOfOrNull { rowSpan(it.size) } ?: 0f
    fun centre(row: List<String>) = row.mapIndexed { i, id -> id to PAD + (widest - rowSpan(row.size)) / 2 + i * (vSize + SIBLING_GAP) }.toMap()
    val v = HashMap<String, Float>()
    rows.forEach { v.putAll(centre(it)) }
    for (r in 1 until rows.size) {
        fun bary(id: String): Float = preds.getValue(id).let { p -> if (p.isEmpty()) v.getValue(id) else p.map { v.getValue(it) }.average().toFloat() }
        val sorted = rows[r].withIndex().sortedWith(compareBy<IndexedValue<String>>({ bary(it.value) }, { it.index })).map { it.value }
        rows[r].clear(); rows[r].addAll(sorted)
        v.putAll(centre(rows[r]))
    }
    val placed = HashMap<String, Placed>()
    rows.forEachIndexed { r, row ->
        row.forEachIndexed { index, id ->
            val u = u0 + r * (uSize + gap)
            val cv = v.getValue(id)
            placed[id] = Placed(id, r, index, u, cv, if (vertical) cv else u, if (vertical) u else cv)
        }
    }
    fun xy(u: Float, cv: Float) = if (vertical) Offset(cv, u) else Offset(u, cv)
    val laneBase = PAD + widest + LANE_GAP
    var lane = 0
    val labelledInto = HashMap<String, Int>()
    for (e in valid) if (e.label != null) labelledInto[e.to] = (labelledInto[e.to] ?: 0) + 1
    val laid = valid.map { edge ->
        val a = placed.getValue(edge.from)
        val b = placed.getValue(edge.to)
        val s = a.u + uSize to a.v + vSize / 2
        val t = b.u to b.v + vSize / 2
        val adjacent = b.rank == a.rank + 1
        val mid = s.first + gap / 2
        val pre = t.first - gap / 2
        val pts: List<Pair<Float, Float>> = if (adjacent) {
            if (s.second == t.second) listOf(s, t) else listOf(s, mid to s.second, mid to t.second, t)
        } else {
            val lv = laneBase + lane++ * LANE_STEP
            listOf(s, mid to s.second, mid to lv, pre to lv, pre to t.second, t)
        }
        val crowded = (labelledInto[edge.to] ?: 0) > 1
        val labelAt = when {
            !crowded -> xy(t.first - gap / 4, t.second)
            adjacent -> xy(s.first + gap / 4, s.second)
            else -> xy((mid + pre) / 2, pts[2].second)
        }
        LaidEdge(edge, pts.map { xy(it.first, it.second) }, if (edge.label != null) labelAt else null)
    }
    val order = compareBy<String>({ placed.getValue(it).rank }, { placed.getValue(it).index })
    val next = nodes.associate { it.id to ArrayList<String>() }
    val prev = nodes.associate { it.id to ArrayList<String>() }
    for (e in valid) { next.getValue(e.from) += e.to; prev.getValue(e.to) += e.from }
    next.values.forEach { it.sortWith(order) }
    prev.values.forEach { it.sortWith(order) }
    val ranksSpan = rankCount * uSize + maxOf(0, rankCount - 1) * gap
    val lanes = if (laneCount > 0) LANE_GAP + laneCount * LANE_STEP else 0f
    val size = xy(u0 * 2 + ranksSpan, PAD * 2 + widest + lanes)
    return FlowLayout(placed, rows, laid, next, prev, size.x, size.y)
}

/** Web `roundedPath`: each interior corner becomes a quadratic curve that starts and ends [r] away (or half a segment). */
private fun roundedPath(points: List<Offset>, r: Float): Path {
    val pts = points.filterIndexed { i, p -> i == 0 || p != points[i - 1] }
    val path = Path()
    if (pts.size < 2) return path
    path.moveTo(pts[0].x, pts[0].y)
    for (i in 1 until pts.size - 1) {
        val a = pts[i - 1]
        val b = pts[i]
        val c = pts[i + 1]
        val la = hypot(a.x - b.x, a.y - b.y)
        val lc = hypot(c.x - b.x, c.y - b.y)
        val k = minOf(r, la / 2, lc / 2)
        path.lineTo(b.x + (a.x - b.x) / la * k, b.y + (a.y - b.y) / la * k)
        path.quadraticTo(b.x, b.y, b.x + (c.x - b.x) / lc * k, b.y + (c.y - b.y) / lc * k)
    }
    path.lineTo(pts.last().x, pts.last().y)
    return path
}

private fun HzFlowKind.icon(): HzIcon = when (this) {
    HzFlowKind.Trigger -> HzIcons.Zap
    HzFlowKind.Agent -> HzIcons.Sparkles
    HzFlowKind.Tool -> HzIcons.Tool
    HzFlowKind.Condition -> HzIcons.GitBranch
    HzFlowKind.Output -> HzIcons.Flag
}

/**
 * A flow diagram (web `ai/WorkflowGraph.tsx`): nodes ranked by the longest path through the edges (212 x 64 cards,
 * card radius, a 32 kind chip, the label in `base` medium, the detail `sm` muted, a status dot), joined by rounded
 * elbow connectors (1.5, `line-strong`, an 8 arrowhead); edges into a running node are dashed `ai-2` and flow. Labels
 * sit in small chips by their target. The canvas is the surface with a 16 dot grid, a hairline ring and card radius;
 * the graph is centred in it and scrolls sideways when wider. Arrow keys move along the graph (ahead, back, and
 * between siblings); click or Enter calls [onNodeClick].
 */
@Composable
fun HzWorkflowGraph(
    nodes: List<HzFlowNode>,
    edges: List<HzFlowEdge>,
    modifier: Modifier = Modifier,
    direction: HzFlowDirection = HzFlowDirection.Vertical,
    onNodeClick: (String) -> Unit = {},
) {
    val c = HzTheme.colors
    val layout = remember(nodes, edges, direction) { layoutFlow(nodes, edges, direction) }
    val byId = nodes.associateBy { it.id }
    val visual = layout.rows.flatten()
    val roving = remember { HzRoving() }
    val tabId = roving.focusId?.takeIf { it in visual } ?: visual.firstOrNull()
    HzRovingEffect(roving)
    val vertical = direction == HzFlowDirection.Vertical
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val dash = if (HzTheme.reducedMotion) {
        0f
    } else {
        val t = rememberInfiniteTransition("flow")
        val p by t.animateFloat(0f, -10f, infiniteRepeatable(tween(600, easing = LinearEasing), RepeatMode.Restart), "dash")
        p
    }
    val dots = c.lineStrong.copy(alpha = c.lineStrong.alpha * 0.8f)
    Box(
        modifier
            .clip(shape)
            .background(c.surface)
            .drawBehind {
                // `hz-grid-bg`: a 1px dot in the middle of every 16px tile.
                val step = 16.dp.toPx()
                val r = 1.dp.toPx()
                var y = step / 2
                while (y < size.height) {
                    var x = step / 2
                    while (x < size.width) { drawCircle(dots, r, Offset(x, y)); x += step }
                    y += step
                }
            }
            .border(1.dp, c.line, shape)
            .semantics { contentDescription = "Workflow" }
            .onPreviewKeyEvent { e ->
                if (!e.plainDown()) return@onPreviewKeyEvent false
                val ahead = if (vertical) Key.DirectionDown else Key.DirectionRight
                val back = if (vertical) Key.DirectionUp else Key.DirectionLeft
                val after = if (vertical) Key.DirectionRight else Key.DirectionDown
                val before = if (vertical) Key.DirectionLeft else Key.DirectionUp
                val here = layout.placed[roving.focusId ?: tabId] ?: return@onPreviewKeyEvent false
                val row = layout.rows[here.rank]
                fun nearest(r: Int) = layout.rows.getOrNull(r)?.minByOrNull { abs(layout.placed.getValue(it).v - here.v) }
                val target = when (e.key) {
                    ahead -> layout.next.getValue(here.id).firstOrNull() ?: nearest(here.rank + 1)
                    back -> layout.prev.getValue(here.id).firstOrNull() ?: nearest(here.rank - 1)
                    after -> row.getOrNull(here.index + 1)
                    before -> row.getOrNull(here.index - 1)
                    Key.MoveHome -> visual.firstOrNull()
                    Key.MoveEnd -> visual.lastOrNull()
                    else -> return@onPreviewKeyEvent false
                }
                if (target != null) roving.focus(target)
                true
            },
    ) {
        Box(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), contentAlignment = Alignment.Center) {
            Box(
                Modifier.layout { m, cons ->
                    // `mx-auto`: centred in the canvas while it fits, scrolling from its left edge once it does not.
                    val w = layout.width.dp.roundToPx()
                    val h = layout.height.dp.roundToPx()
                    val p = m.measure(androidx.compose.ui.unit.Constraints.fixed(w, h))
                    val box = if (cons.hasBoundedWidth) maxOf(w, cons.minWidth) else w
                    layout(box, h) { p.place((box - w) / 2, 0) }
                },
            ) {
                Canvas(Modifier.size(layout.width.dp, layout.height.dp)) {
                    val px = 1.dp.toPx()
                    for (e in layout.edges) {
                        val flowing = byId[e.edge.to]?.status == HzFlowStatus.Running
                        val color = if (flowing) c.ai2 else c.lineStrong
                        val pts = e.points.map { Offset(it.x * px, it.y * px) }
                        drawPath(
                            roundedPath(pts, CORNER * px), color,
                            style = Stroke(
                                1.5f * px, cap = StrokeCap.Round,
                                pathEffect = if (flowing) PathEffect.dashPathEffect(floatArrayOf(4 * px, 6 * px), dash * px) else null,
                            ),
                        )
                        val end = pts.last()
                        val from = pts[pts.size - 2]
                        val angle = Math.toDegrees(atan2((end.y - from.y).toDouble(), (end.x - from.x).toDouble())).toFloat()
                        rotate(angle, end) {
                            val head = Path().apply {
                                moveTo(end.x - 8 * px, end.y - 4 * px)
                                lineTo(end.x, end.y)
                                lineTo(end.x - 8 * px, end.y + 4 * px)
                                close()
                            }
                            drawPath(head, color)
                        }
                    }
                }
                for (e in layout.edges) {
                    val at = e.label ?: continue
                    Box(
                        Modifier
                            .layout { m, cons ->
                                val p = m.measure(cons.copy(minWidth = 0, minHeight = 0))
                                layout(0, 0) { p.place((at.x.dp.toPx() - p.width / 2f).roundToInt(), (at.y.dp.toPx() - p.height / 2f).roundToInt()) }
                            }
                            .background(c.surface, RoundedCornerShape(HzTheme.radius.chip))
                            .border(1.dp, c.line, RoundedCornerShape(HzTheme.radius.chip))
                            .padding(horizontal = 6.dp),
                    ) { HzText(e.edge.label.orEmpty(), step = HzType.xs, color = c.fgMuted, maxLines = 1) }
                }
                for (id in visual) androidx.compose.runtime.key(id) {
                    val node = byId.getValue(id)
                    val p = layout.placed.getValue(id)
                    FlowNodeCard(
                        node, Modifier.offset(p.x.dp, p.y.dp),
                        tabStop = id == tabId, roving = roving,
                        next = layout.next.getValue(id).map { t -> byId.getValue(t).label + (edges.firstOrNull { it.from == id && it.to == t }?.label?.let { " ($it)" } ?: "") },
                        onClick = { roving.focusId = id; onNodeClick(id) },
                    )
                }
            }
        }
    }
}

@Composable
private fun FlowNodeCard(node: HzFlowNode, modifier: Modifier, tabStop: Boolean, roving: HzRoving, next: List<String>, onClick: () -> Unit) {
    val c = HzTheme.colors
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val (chipBg, chipFg) = when (node.kind) {
        HzFlowKind.Trigger -> c.hover2 to c.fgMuted
        HzFlowKind.Agent -> c.ai2.copy(alpha = 0.1f) to c.ai2
        HzFlowKind.Tool -> c.infoTint to c.infoFg
        HzFlowKind.Condition -> c.warningTint to c.warningFg
        HzFlowKind.Output -> c.successTint to c.successFg
    }
    val ring = HzShadowLayerOf(spread = 1.dp, color = if (node.status == HzFlowStatus.Error) c.danger.copy(alpha = 0.25f) else c.line)
    val depth = when (node.status) {
        HzFlowStatus.Running -> HzTheme.shadows.aiGlow
        else -> listOf(ring) + if (look.hovered) HzTheme.shadows.elevation2 else HzTheme.shadows.elevation1
    }
    Row(
        modifier
            .testTag(HzWorkflowTags.Node)
            .size(NODE_W.dp, NODE_H.dp)
            .hzFocusRing(look.focused, shape, c.focusRing)
            .hzDepth(depth, shape, c.surface)
            .then(if (node.status == HzFlowStatus.Running) Modifier.hzAiRing(shape) else Modifier)
            .focusRequester(roving.requester(node.id))
            .focusProperties { canFocus = tabStop }
            .onFocusChanged { if (it.isFocused) roving.focusId = node.id }
            .clickable(source, indication = null, role = Role.Button, onClick = onClick)
            .semantics {
                contentDescription = "${node.kind.text}: ${node.label}"
                stateDescription = node.status.text + ". " + if (next.isEmpty()) "No next steps" else "Next: ${next.joinToString(", ")}"
            }
            .padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(Modifier.size(32.dp).background(chipBg, RoundedCornerShape(HzTheme.radius.key)), contentAlignment = Alignment.Center) {
            HzIcon(node.kind.icon(), size = 16.dp, color = chipFg)
        }
        Column(Modifier.weight(1f)) {
            HzText(node.label, step = HzType.base, color = c.fg, weight = HzType.medium, maxLines = 1)
            if (node.detail != null) HzText(node.detail, step = HzType.sm, color = c.fgMuted, maxLines = 1)
        }
        Box(Modifier.align(Alignment.Top).padding(top = 12.dp)) {
            HzStatusDot(
                when (node.status) {
                    HzFlowStatus.Idle -> HzStatus.Idle
                    HzFlowStatus.Running -> HzStatus.Ai
                    HzFlowStatus.Done -> HzStatus.Success
                    HzFlowStatus.Error -> HzStatus.Error
                },
                pulse = !HzTheme.reducedMotion,
            )
        }
    }
}
