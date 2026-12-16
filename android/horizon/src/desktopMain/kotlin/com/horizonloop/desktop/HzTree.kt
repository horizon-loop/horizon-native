package com.horizonloop.desktop

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.key.utf16CodePoint
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

// ---------------------------------------------------------------------------------------------------------------
// Glide highlight (web `useGlide`), shared by the tree and the sidebar.
// ---------------------------------------------------------------------------------------------------------------

/**
 * One highlight that glides to the hovered or focused row of a container (web `useGlide`): rows report their boxes,
 * the pointer and focus pick the [target]; it hides when the pointer leaves the container or focus leaves it.
 */
internal class HzGlide {
    var target by mutableStateOf<String?>(null)
    var origin by mutableStateOf(Offset.Zero)
    val rows = mutableStateMapOf<String, Rect>()
}

/** The container the highlight lives in: its content origin, pointer exit and focus loss hide the highlight. */
internal fun Modifier.hzGlideContainer(glide: HzGlide): Modifier = this
    .onGloballyPositioned { glide.origin = it.positionInRoot() }
    .pointerInput(glide) {
        awaitPointerEventScope {
            while (true) {
                if (awaitPointerEvent().type == PointerEventType.Exit) glide.target = null
            }
        }
    }
    .onFocusChanged { if (!it.hasFocus) glide.target = null }

/** A row the highlight can land on (place before the row's focus target so focus is observed). */
internal fun Modifier.hzGlideRow(glide: HzGlide, id: String, enabled: Boolean): Modifier = this
    .onGloballyPositioned { glide.rows[id] = Rect(it.positionInRoot(), it.size.toSize()) }
    .then(
        if (!enabled) {
            Modifier
        } else {
            Modifier
                .pointerInput(glide, id) {
                    awaitPointerEventScope {
                        while (true) {
                            val type = awaitPointerEvent().type
                            if (type == PointerEventType.Enter || type == PointerEventType.Move) glide.target = id
                        }
                    }
                }
                .onFocusChanged { if (it.isFocused) glide.target = id }
        },
    )

/** Forgets [id]'s box when its row leaves the composition (a collapsed group): the highlight then hides. */
@Composable
internal fun HzGlideRowLifecycle(glide: HzGlide, id: String) {
    DisposableEffect(glide, id) { onDispose { glide.rows.remove(id) } }
}

/**
 * The highlight itself (`bg-hz-key shadow-hz-key` on [shape]): placed first in the container so rows paint over it.
 * A hidden highlight appears in place; a visible one glides (`transform` and `height`, dur-2, ease-out). [pinned]
 * holds it on a row while nothing is hovered or focused (mocks and screenshots, the playground's `Hovered`).
 */
@Composable
internal fun HzGlideHighlight(glide: HzGlide, shape: Shape, pinned: String? = null) {
    val id = glide.target ?: pinned
    val box = id?.let { glide.rows[it] }?.translate(-glide.origin)
    val reduced = HzTheme.reducedMotion
    val top = remember { Animatable(0f) }
    val height = remember { Animatable(0f) }
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(box) {
        if (box == null) {
            shown = false
            return@LaunchedEffect
        }
        if (shown && !reduced) {
            val spec = tween<Float>(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)
            launch { top.animateTo(box.top, spec) }
            launch { height.animateTo(box.height, spec) }
        } else {
            top.snapTo(box.top)
            height.snapTo(box.height)
        }
        shown = true
    }
    if (!shown || box == null) return
    val d = LocalDensity.current
    Box(
        Modifier
            .offset { IntOffset(box.left.roundToInt(), top.value.roundToInt()) }
            .size(with(d) { box.width.toDp() }, with(d) { height.value.toDp() })
            .hzDepth(HzTheme.shadows.key, shape, HzTheme.gradients.key),
    )
}

/** Roving focus: moves keyboard focus to a row once it has become the tab stop (after the next composition). */
internal class HzRoving {
    var focusId by mutableStateOf<String?>(null)
    var pending by mutableStateOf<Pair<String, Int>?>(null)
    private var nonce = 0
    val requesters = HashMap<String, FocusRequester>()

    fun requester(id: String) = requesters.getOrPut(id) { FocusRequester() }

    /** Makes [id] the tab stop and focuses it. */
    fun focus(id: String) {
        focusId = id
        pending = id to nonce++
    }
}

@Composable
internal fun HzRovingEffect(roving: HzRoving) {
    val p = roving.pending
    LaunchedEffect(p) {
        if (p != null) runCatching { roving.requesters[p.first]?.requestFocus() }
    }
}

/** Plain key-down without modifiers. */
internal fun KeyEvent.plainDown(): Boolean =
    type == KeyEventType.KeyDown && !isAltPressed && !isCtrlPressed && !isMetaPressed

// ---------------------------------------------------------------------------------------------------------------
// Tree
// ---------------------------------------------------------------------------------------------------------------

/** Web `TreeNode.status`: the VCS colour of the whole row (`Deleted` also struck through, `Ignored` subtle). */
enum class HzTreeStatus { None, Modified, Added, Deleted, Conflict, Ignored }

/**
 * One node of an [HzTree] (web `TreeNode`): [kind] picks the [HzFileIcon] (a `Folder` shows open while expanded)
 * unless [icon] is given ([noIcon] drops the slot: settings pages); [meta] is trailing xs subtle text (VCS letters);
 * [badge] a trailing slot. [highlight] emphasises fuzzy-matched letters of the label (a search, [HzHighlightText]).
 */
data class HzTreeNode(
    val id: String,
    val label: String,
    val kind: HzFileKind = HzFileKind.File,
    val icon: HzIcon? = null,
    val children: List<HzTreeNode> = emptyList(),
    val status: HzTreeStatus = HzTreeStatus.None,
    val meta: String? = null,
    val badge: (@Composable () -> Unit)? = null,
    val disabled: Boolean = false,
    val noIcon: Boolean = false,
    val highlight: List<IntRange> = emptyList(),
)

private class HzTreeFlat(val node: HzTreeNode, val depth: Int, val parent: String?)

/**
 * Web `childPad`: a row's start padding, one 16 step past its parent row's [parentPad] (a root row: 12). A row
 * without an icon under a parent with one goes 6 further (a 16 icon and its 6 gap, less the step), so its label
 * starts on the parent's label.
 */
private fun childPad(parentPad: Dp, parentIcon: Boolean, node: HzTreeNode): Dp =
    parentPad + 16.dp + if (parentIcon && node.noIcon) (16 + 6 - 16).dp else 0.dp

/** The parent padding of the root rows: they start 12 in. */
private val RootParentPad = (12 - 16).dp

/**
 * File and project tree (web `data/Tree.tsx`): rows `h-hz-row` (26) with a 16 chevron slot, the file icon and the
 * label, `12 + 16 × depth` from the left (a row without an icon under a row with one: its label on the parent's);
 * VCS status colours; 1px `line-soft` indent guides under open groups; one raised highlight gliding to the hovered
 * or focused row. Selection is `selected` (or `selected-inactive` when not [focused]).
 *
 * Expansion and selection are controlled ([expanded], [selected]) or uncontrolled ([defaultExpanded],
 * [defaultSelected]). Keys (one tab stop, selection follows focus): Up/Down/Home/End move (disabled rows skipped,
 * clamped), Right expands or moves to the first child, Left collapses or moves to the parent, Enter activates
 * ([onActivate]), Space selects, letters jump (typeahead: a repeated letter cycles, a longer prefix searches, 700 ms).
 * Click selects, double click toggles and activates, the chevron toggles. [highlighted] pins the glide highlight
 * while nothing is hovered (mocks, screenshots).
 */
@Composable
fun HzTree(
    nodes: List<HzTreeNode>,
    modifier: Modifier = Modifier,
    expanded: Set<String>? = null,
    defaultExpanded: Set<String> = emptySet(),
    onExpandedChange: (Set<String>) -> Unit = {},
    selected: String? = null,
    defaultSelected: String? = null,
    onSelectedChange: (String) -> Unit = {},
    onActivate: (HzTreeNode) -> Unit = {},
    focused: Boolean = true,
    indentGuides: Boolean = true,
    highlighted: String? = null,
    label: String = "Tree",
) {
    var ownOpen by remember { mutableStateOf(defaultExpanded) }
    var ownSel by remember { mutableStateOf(defaultSelected) }
    val open = expanded ?: ownOpen
    val sel = selected ?: ownSel
    val setOpen = { v: Set<String> -> if (expanded == null) ownOpen = v; onExpandedChange(v) }
    val setSel = { id: String -> if (selected == null) ownSel = id; onSelectedChange(id) }
    val toggle = { id: String, want: Boolean -> setOpen(if (want) open + id else open - id) }

    val visible = remember(nodes, open) {
        buildList {
            fun walk(list: List<HzTreeNode>, depth: Int, parent: String?) {
                for (n in list) {
                    add(HzTreeFlat(n, depth, parent))
                    if (n.children.isNotEmpty() && !n.disabled && n.id in open) walk(n.children, depth + 1, n.id)
                }
            }
            walk(nodes, 0, null)
        }
    }
    val enabled = visible.filter { !it.node.disabled }
    val enabledIds = enabled.map { it.node.id }
    val roving = remember { HzRoving() }
    val glide = remember { HzGlide() }
    val tabId = listOf(roving.focusId, sel).firstOrNull { it != null && it in enabledIds } ?: enabledIds.firstOrNull()
    val typed = remember { object { var text = ""; var at = 0L } }
    HzRovingEffect(roving)

    fun focusNode(id: String) {
        setSel(id)
        roving.focus(id)
    }

    fun onKey(e: KeyEvent): Boolean {
        if (!e.plainDown()) return false
        val curId = roving.focusId?.takeIf { it in enabledIds } ?: tabId ?: return false
        val cur = enabledIds.indexOf(curId)
        if (cur < 0) return false
        val f = enabled[cur]
        val hasKids = f.node.children.isNotEmpty()
        val isOpen = f.node.id in open
        when (e.key) {
            Key.DirectionDown, Key.DirectionUp, Key.MoveHome, Key.MoveEnd -> {
                val last = enabledIds.lastIndex
                val to = when (e.key) {
                    Key.MoveHome -> 0
                    Key.MoveEnd -> last
                    Key.DirectionDown -> minOf(last, cur + 1)
                    else -> maxOf(0, cur - 1)
                }
                focusNode(enabledIds[to])
            }
            Key.DirectionRight -> {
                if (hasKids && !isOpen) {
                    toggle(f.node.id, true)
                } else if (hasKids) {
                    val child = visible.getOrNull(visible.indexOfFirst { it.node.id == f.node.id } + 1)
                    if (child != null && !child.node.disabled) focusNode(child.node.id)
                }
            }
            Key.DirectionLeft -> {
                if (hasKids && isOpen) toggle(f.node.id, false) else f.parent?.let { focusNode(it) }
            }
            Key.Enter, Key.NumPadEnter -> {
                setSel(f.node.id)
                onActivate(f.node)
            }
            Key.Spacebar -> setSel(f.node.id)
            else -> {
                val ch = e.utf16CodePoint
                if (ch <= 32 || Character.isISOControl(ch)) return false
                val now = System.currentTimeMillis()
                val k = Char(ch).lowercase()
                typed.text = if (now - typed.at > 700) k else typed.text + k
                typed.at = now
                val from = cur + if (typed.text.length == 1) 1 else 0
                val order = enabled.drop(from) + enabled.take(from)
                order.firstOrNull { it.node.label.lowercase().startsWith(typed.text) }?.let { focusNode(it.node.id) } ?: return false
            }
        }
        return true
    }

    val c = HzTheme.colors
    val chip = RoundedCornerShape(HzTheme.radius.chip)
    val ctx = TreeContext(open, sel, tabId, focused, indentGuides, roving, glide, setSel, toggle, onActivate)
    Box(
        modifier
            .semantics { contentDescription = label }
            .onPreviewKeyEvent { onKey(it) }
            .padding(6.dp)
            .hzGlideContainer(glide),
    ) {
        HzGlideHighlight(glide, chip, highlighted)
        Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(1.dp)) {
            for (n in nodes) TreeNodeView(ctx, n, childPad(RootParentPad, false, n), c.lineSoft)
        }
    }
}

private class TreeContext(
    val open: Set<String>,
    val sel: String?,
    val tabId: String?,
    val focused: Boolean,
    val guides: Boolean,
    val roving: HzRoving,
    val glide: HzGlide,
    val setSel: (String) -> Unit,
    val toggle: (String, Boolean) -> Unit,
    val onActivate: (HzTreeNode) -> Unit,
)

@Composable
private fun TreeNodeView(ctx: TreeContext, node: HzTreeNode, pad: Dp, guide: Color) {
    val kids = node.children.isNotEmpty()
    val isOpen = kids && !node.disabled && node.id in ctx.open
    Column(Modifier.fillMaxWidth()) {
        TreeRow(ctx, node, pad, kids, isOpen)
        if (kids) {
            val reduced = HzTheme.reducedMotion
            AnimatedVisibility(
                visible = isOpen,
                enter = if (reduced) fadeIn(tween(0)) else expandVertically(tween(HzDesktopTokens.Motion.d3Ms, easing = HzDesktopTokens.Motion.out)) +
                    fadeIn(tween(HzDesktopTokens.Motion.d3Ms, easing = HzDesktopTokens.Motion.out)),
                exit = if (reduced) fadeOut(tween(0)) else shrinkVertically(tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)) +
                    fadeOut(tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)),
            ) {
                val x = pad + 8.dp
                Column(
                    Modifier.fillMaxWidth().then(
                        if (ctx.guides) {
                            Modifier.drawBehind { drawRect(guide, Offset(x.toPx(), 0f), androidx.compose.ui.geometry.Size(1.dp.toPx(), size.height)) }
                        } else {
                            Modifier
                        },
                    ),
                ) {
                    for (child in node.children) TreeNodeView(ctx, child, childPad(pad, !node.noIcon, child), guide)
                }
            }
        }
    }
}

@Composable
private fun TreeRow(ctx: TreeContext, node: HzTreeNode, pad: Dp, kids: Boolean, isOpen: Boolean) {
    val c = HzTheme.colors
    val chip = RoundedCornerShape(HzTheme.radius.chip)
    val source = remember { MutableInteractionSource() }
    val keyboardFocused by source.collectIsFocusedAsState()
    val isSel = ctx.sel == node.id
    val enabled = !node.disabled
    val fg = when (node.status) {
        HzTreeStatus.None -> c.fg
        HzTreeStatus.Modified -> c.vcsModified
        HzTreeStatus.Added -> c.vcsAdded
        HzTreeStatus.Deleted -> c.vcsDeleted
        HzTreeStatus.Conflict -> c.vcsConflict
        HzTreeStatus.Ignored -> c.fgSubtle
    }
    val struck = node.status == HzTreeStatus.Deleted
    val lastClick = remember { longArrayOf(0L) }
    HzGlideRowLifecycle(ctx.glide, node.id)
    Row(
        Modifier
            .testTag(HzTags.Key)
            .fillMaxWidth()
            .height(HzTheme.sizes.row)
            .hzOpacity(if (enabled) 1f else 0.45f)
            .hzFocusRing(keyboardFocused, chip, c.focusRing)
            .then(if (isSel) Modifier.background(if (ctx.focused) c.selected else c.selectedInactive, chip) else Modifier)
            .hzGlideRow(ctx.glide, node.id, enabled)
            .focusRequester(ctx.roving.requester(node.id))
            .focusProperties { canFocus = enabled && node.id == ctx.tabId }
            .onFocusChanged { if (it.isFocused) ctx.roving.focusId = node.id }
            .hzCursor(if (enabled) HzCursor.Default else HzCursor.NotAllowed)
            .clickable(source, indication = null, enabled = enabled) {
                val now = System.currentTimeMillis()
                val double = now - lastClick[0] < 500
                lastClick[0] = if (double) 0L else now
                ctx.roving.focusId = node.id
                ctx.setSel(node.id)
                if (double) {
                    if (kids) ctx.toggle(node.id, !isOpen)
                    ctx.onActivate(node)
                }
            }
            .semantics {
                selected = isSel
                if (!enabled) disabled()
                if (kids) stateDescription = if (isOpen) "expanded" else "collapsed"
            }
            .padding(start = pad, end = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (kids) {
            val turn by animateFloatAsState(
                if (isOpen) 90f else 0f,
                tween(if (HzTheme.reducedMotion) 0 else HzDesktopTokens.Motion.d1Ms, easing = HzDesktopTokens.Motion.out),
                label = "chevron",
            )
            Box(
                Modifier.testTag(HzTags.Item).size(16.dp).focusProperties { canFocus = false }.clickable(remember { MutableInteractionSource() }, null, enabled = enabled) {
                    ctx.toggle(node.id, !isOpen)
                },
                contentAlignment = Alignment.Center,
            ) {
                HzIcon(HzIcons.ChevronRight, Modifier.rotate(turn), 12.dp, c.fgSubtle)
            }
        } else {
            Spacer(Modifier.testTag(HzTags.Item).size(16.dp))
        }
        when {
            node.noIcon -> Unit // no icon slot at all (web `icon: <></>`)
            node.icon != null -> HzIcon(node.icon, Modifier.testTag(HzTags.Item), size = 16.dp, color = fg)
            else -> {
                val kind = if (isOpen && node.kind == HzFileKind.Folder) HzFileKind.FolderOpen else node.kind
                HzFileIcon(kind, Modifier.testTag(HzTags.Item), 16.dp, if (struck) fg else null)
            }
        }
        val deco = if (struck) TextDecoration.LineThrough else null
        CompositionLocalProvider(LocalHzContentColor provides fg) {
            if (node.highlight.isNotEmpty()) {
                HzHighlightText(node.label, node.highlight, Modifier.weight(1f).testTag(HzTags.Item), HzType.base, fg)
            } else {
                val style = hzTextStyle(HzType.base, color = fg).copy(textDecoration = deco)
                androidx.compose.foundation.text.BasicText(
                    node.label,
                    Modifier.weight(1f).testTag(HzTags.Item).hzWebBaseline(style),
                    style = style,
                    maxLines = 1,
                    softWrap = false,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                )
            }
            if (node.meta != null) {
                val line = remember { arrayOfNulls<androidx.compose.ui.text.TextLayoutResult>(1) }
                val style = hzTextStyle(HzType.xs, color = c.fgSubtle)
                androidx.compose.foundation.text.BasicText(
                    node.meta,
                    Modifier.hzWebBaseline(style).hzStrike(if (struck) fg else null, line),
                    style = style,
                    maxLines = 1,
                    softWrap = false,
                    onTextLayout = { line[0] = it },
                )
            }
            node.badge?.invoke()
        }
    }
}

/**
 * CSS `line-through` in [color] over a text laid out in [layout] (the decorating row's colour, which Compose's own
 * decoration can't take): the font's strikeout position (0.3em above the baseline for Inter), at least 1px thick.
 */
internal fun Modifier.hzStrike(color: Color?, layout: Array<androidx.compose.ui.text.TextLayoutResult?>): Modifier =
    if (color == null) this else drawWithContent {
        drawContent()
        val l = layout[0] ?: return@drawWithContent
        val em = l.layoutInput.style.fontSize.toPx()
        val y = l.firstBaseline - em * 0.3f
        val w = maxOf(1f, em * 0.06f)
        drawRect(color, androidx.compose.ui.geometry.Offset(0f, y - w / 2f), androidx.compose.ui.geometry.Size(l.size.width.toFloat(), w))
    }
