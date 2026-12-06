package com.horizonloop.desktop

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.nativeKeyCode
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.key.utf16CodePoint
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerEventType
import androidx.compose.ui.input.pointer.isSecondaryPressed
import androidx.compose.ui.input.pointer.onPointerEvent
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.toggleableState
import androidx.compose.ui.state.ToggleableState
import androidx.compose.ui.unit.DpOffset
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

/** One entry of a menu (web `MenuItem`, `overlays/Menu.tsx`), drawn by [HzMenu], [HzDropdownMenu] and [HzContextMenu]. */
sealed class HzMenuItem(val id: String) {
    /** An action row: optional leading [icon], [shortcut] in mono at the end; [danger] tints it, never fills it. */
    class Item(
        id: String,
        val label: String,
        val icon: HzIcon? = null,
        val shortcut: String? = null,
        val enabled: Boolean = true,
        val danger: Boolean = false,
        val onSelect: () -> Unit = {},
    ) : HzMenuItem(id)

    /** A row with a check in the leading slot while [checked]; selecting it reports the toggled value. */
    class Checkbox(
        id: String,
        val label: String,
        val checked: Boolean,
        val shortcut: String? = null,
        val onCheckedChange: (Boolean) -> Unit = {},
    ) : HzMenuItem(id)

    /** A radio group: one row per option, a dot in the leading slot of the one matching [value]. */
    class Radio(
        id: String,
        val value: String,
        val options: List<HzMenuOption>,
        val onValueChange: (String) -> Unit = {},
    ) : HzMenuItem(id)

    /**
     * A row that opens [items] beside it (chevron at the end). [initiallyOpen] opens it whenever its parent menu
     * opens (web `defaultOpen`, a specimen aid).
     */
    class Submenu(
        id: String,
        val label: String,
        val icon: HzIcon? = null,
        val items: List<HzMenuItem>,
        val initiallyOpen: Boolean = false,
    ) : HzMenuItem(id)

    /** A groove line centred in an 18px block. */
    class Separator(id: String) : HzMenuItem(id)

    /** A group label in `hz-caps`. */
    class Label(id: String, val label: String) : HzMenuItem(id)
}

/** One option of an [HzMenuItem.Radio] group. */
class HzMenuOption(val value: String, val label: String)

/** Test tags of menu parts: every selectable row is tagged [Row] in addition to the audit tags. */
object HzMenuTags {
    const val Row = "hz-menu-row"
}

/** A selectable row of one menu level: an item, a checkbox, one radio option or a submenu trigger. */
internal class MenuRow(
    val label: String,
    val enabled: Boolean,
    val submenu: HzMenuItem.Submenu?,
    val activate: () -> Unit,
)

private fun rowsOf(items: List<HzMenuItem>): List<MenuRow> = items.flatMap { item ->
    when (item) {
        is HzMenuItem.Item -> listOf(MenuRow(item.label, item.enabled, null, item.onSelect))
        is HzMenuItem.Checkbox -> listOf(MenuRow(item.label, true, null) { item.onCheckedChange(!item.checked) })
        is HzMenuItem.Radio -> item.options.map { o -> MenuRow(o.label, true, null) { item.onValueChange(o.value) } }
        is HzMenuItem.Submenu -> listOf(MenuRow(item.label, true, item) {})
        is HzMenuItem.Separator, is HzMenuItem.Label -> emptyList()
    }
}

/** One open level of a menu (the root or a submenu): its rows, highlight and open submenu. */
@Stable
internal class HzMenuLevel(items: List<HzMenuItem>, val parent: HzMenuLevel?) {
    /** The latest items of this level (callers rebuild their lists on recomposition; the state stays). */
    var items by mutableStateOf(items)
    val rows: List<MenuRow> by derivedStateOf { rowsOf(this.items) }
    var highlighted by mutableStateOf<Int?>(null)
    var openSub by mutableStateOf<Int?>(null)
    var child by mutableStateOf<HzMenuLevel?>(null)

    /** Row tops inside the panel's column, for the gliding highlight. */
    val tops = mutableStateMapOf<Int, Float>()
    var typeahead = ""
    var typedAt = 0L

    fun enabled(i: Int) = rows[i].enabled
    fun first(): Int? = rows.indices.firstOrNull(::enabled)
    fun last(): Int? = rows.indices.lastOrNull(::enabled)
}

/**
 * The menu tree's behaviour (web Radix Menu, GPUI `infra/menu.rs`): keys go to the [active] level (the one last
 * hovered or opened from the keyboard): Up/Down (no wrap, skipping disabled rows, as Radix's default `loop={false}`),
 * Home/End, Enter/Space select, Right opens a submenu and highlights its first row, Left closes one, letters jump
 * (typeahead), Escape closes the whole menu, Tab stays in it. Hovering a submenu row opens it after 100 ms.
 */
@Stable
internal class HzMenuController(items: List<HzMenuItem>, private val scope: CoroutineScope, private val dismiss: () -> Unit) {
    val root = HzMenuLevel(items, null).also(::openInitial)
    var active by mutableStateOf(root)
    private var hoverOpen: Job? = null

    private fun openInitial(level: HzMenuLevel) {
        val i = level.rows.indexOfFirst { it.submenu?.initiallyOpen == true }
        if (i >= 0) openSub(level, i, keyboard = false)
    }

    fun openSub(level: HzMenuLevel, i: Int, keyboard: Boolean) {
        val sub = level.rows[i].submenu ?: return
        if (level.openSub != i) {
            level.openSub = i
            level.child = HzMenuLevel(sub.items, level).also(::openInitial)
        }
        // The highlight rests on an open submenu's row.
        level.highlighted = i
        if (keyboard) {
            val child = level.child!!
            child.highlighted = child.first()
            active = child
        }
    }

    fun closeSub(level: HzMenuLevel) {
        level.openSub = null
        level.child = null
        var l: HzMenuLevel? = active
        while (l != null && l !== level) l = l.parent
        if (l != null) active = level
    }

    fun activate(level: HzMenuLevel, i: Int, keyboard: Boolean) {
        val row = level.rows[i]
        if (!row.enabled) return
        if (row.submenu != null) {
            openSub(level, i, keyboard)
        } else {
            dismiss()
            row.activate()
        }
    }

    fun hover(level: HzMenuLevel, i: Int) {
        active = level
        hoverOpen?.cancel()
        val open = level.openSub
        if (open != null && open != i && level.enabled(i)) closeSub(level)
        if (level.openSub != null) return
        if (!level.enabled(i)) {
            level.highlighted = null
            return
        }
        level.highlighted = i
        if (level.rows[i].submenu != null) {
            hoverOpen = scope.launch {
                delay(SUBMENU_OPEN_DELAY_MS)
                openSub(level, i, keyboard = false)
            }
        }
    }

    /** The pointer left a level: its highlight rests on an open submenu's row, otherwise hides. */
    fun leave(level: HzMenuLevel) {
        hoverOpen?.cancel()
        level.highlighted = level.openSub
    }

    private fun move(level: HzMenuLevel, to: Int?) {
        if (to == null) return
        if (level.openSub != null && level.openSub != to) closeSub(level)
        level.highlighted = to
    }

    fun onKey(e: KeyEvent): Boolean {
        if (e.type != KeyEventType.KeyDown) return false
        val l = active
        val h = l.highlighted
        val typing = l.typeahead.isNotEmpty() && System.currentTimeMillis() - l.typedAt < TYPEAHEAD_RESET_MS
        when (e.key) {
            Key.DirectionDown -> move(l, if (h == null) l.first() else (h + 1 until l.rows.size).firstOrNull(l::enabled))
            Key.DirectionUp -> move(l, if (h == null) l.last() else (h - 1 downTo 0).firstOrNull(l::enabled))
            Key.MoveHome -> move(l, l.first())
            Key.MoveEnd -> move(l, l.last())
            Key.Enter, Key.NumPadEnter -> if (h != null) activate(l, h, keyboard = true)
            Key.Spacebar -> if (typing) typeahead(l, ' ') else if (h != null) activate(l, h, keyboard = true)
            Key.DirectionRight -> if (h != null && l.rows[h].submenu != null && l.enabled(h)) openSub(l, h, keyboard = true)
            Key.DirectionLeft -> l.parent?.let(::closeSub)
            Key.Escape -> dismiss()
            Key.Tab -> Unit
            else -> {
                val cp = e.utf16CodePoint
                if (e.isCtrlPressed || e.isMetaPressed || e.isAltPressed || cp <= ' '.code || Character.isISOControl(cp)) return false
                typeahead(l, cp.toChar())
            }
        }
        return true
    }

    /** Radix / GPUI typeahead: typed text within a second matches row labels; repeating one letter cycles. */
    private fun typeahead(l: HzMenuLevel, ch: Char) {
        val now = System.currentTimeMillis()
        if (now - l.typedAt > TYPEAHEAD_RESET_MS) l.typeahead = ""
        l.typedAt = now
        l.typeahead += ch.lowercaseChar()
        val q = l.typeahead
        val repeated = q.all { it == q[0] }
        val needle = if (repeated) q.take(1) else q
        val current = l.highlighted
        val start = current?.let { if (repeated || needle.length == 1) it + 1 else it } ?: 0
        val n = l.rows.size
        val found = (0 until n).map { (start + it) % n }.firstOrNull { i ->
            l.enabled(i) && l.rows[i].label.lowercase().startsWith(needle)
        }
        move(l, found)
    }

    private companion object {
        const val SUBMENU_OPEN_DELAY_MS = 100L
        const val TYPEAHEAD_RESET_MS = 1_000L
    }
}

/**
 * The tray menu (web `MenuPanel`, the content of DropdownMenu and ContextMenu): `hz-tray rounded-hz-tray p-2`,
 * at least 240 wide, 36px rows (`h-hz-list-row px-2.5 gap-2 text-hz-md`) under one raised key highlight that glides
 * to the hovered or keyboard row, 18px groove separators, `hz-caps` group labels, a 16px leading slot when any row
 * has an icon, check or radio dot, shortcuts in mono `sm` subtle, submenus opening to the right (4 away, -8 so their
 * first row lines up with the trigger row). Disabled rows fade to 45% and show the not-allowed cursor.
 *
 * Inline it renders the panel only (docs, audits); [HzDropdownMenu] and [HzContextMenu] float it. Keyboard, while
 * the panel has focus: Up/Down (no wrap, disabled rows skipped), Home/End, Enter/Space select, Right opens a
 * submenu at its first row, Left closes it, letters jump (typeahead), Escape dismisses. Hovering a submenu row opens
 * it after 100 ms. [onDismiss] runs on Escape and after a row is selected. [autoFocus] takes keyboard focus on first
 * composition; [highlightFirst] also highlights the first row (menus opened from the keyboard).
 */
@Composable
fun HzMenu(
    items: List<HzMenuItem>,
    modifier: Modifier = Modifier,
    onDismiss: () -> Unit = {},
    autoFocus: Boolean = false,
    highlightFirst: Boolean = false,
) {
    val scope = rememberCoroutineScope()
    val dismiss by rememberUpdatedState(onDismiss)
    val controller = remember { HzMenuController(items, scope) { dismiss() } }
    val focus = remember { FocusRequester() }
    LaunchedEffect(controller) {
        if (highlightFirst && controller.root.highlighted == null) controller.root.highlighted = controller.root.first()
        if (autoFocus) focus.requestFocus()
    }
    HzMenuPanel(
        items, controller.root, controller,
        modifier.focusRequester(focus).onPreviewKeyEvent(controller::onKey).focusable(),
    )
}

@OptIn(ExperimentalComposeUiApi::class)
@Composable
private fun HzMenuPanel(items: List<HzMenuItem>, level: HzMenuLevel, controller: HzMenuController, modifier: Modifier = Modifier) {
    val c = HzTheme.colors
    SideEffect { level.items = items }
    val lead = items.any {
        it is HzMenuItem.Checkbox || it is HzMenuItem.Radio ||
            (it is HzMenuItem.Item && it.icon != null) || (it is HzMenuItem.Submenu && it.icon != null)
    }
    Box(
        modifier
            .testTag(HzTags.Tray)
            .hzDepth(HzTheme.shadows.tray, RoundedCornerShape(HzTheme.radius.tray), HzTheme.gradients.tray)
            .onPointerEvent(PointerEventType.Exit) { controller.leave(level) }
            .widthIn(min = 240.dp)
            .padding(HzTheme.trayPad),
        // The column of rows takes the panel's minimum width (240 less padding) or its widest row.
        propagateMinConstraints = true,
    ) {
        GlideHighlight(level, Modifier.matchParentSize())
        Column(Modifier.width(IntrinsicSize.Max)) {
            var row = 0
            CompositionLocalProvider(LocalHzContentColor provides c.fg, LocalHzIconSize provides 16.dp) {
                for (item in items) {
                    when (item) {
                        is HzMenuItem.Separator -> Box(
                            Modifier
                                .testTag(HzTags.Key)
                                .fillMaxWidth()
                                .padding(horizontal = 10.dp, vertical = 8.5.dp) // web: mx-2.5 my-[8.5px]
                                .height(1.dp)
                                .background(HzTheme.gradients.groove.brush()),
                        )
                        is HzMenuItem.Label -> HzCaps(
                            item.label,
                            Modifier.testTag(HzTags.Key).fillMaxWidth().padding(start = 10.dp, end = 10.dp, top = 8.dp, bottom = 4.dp),
                        )
                        is HzMenuItem.Item -> MenuRowView(level, controller, row++, item.label, lead, item.enabled, item.danger, item.shortcut) {
                            item.icon?.let { HzIcon(it, color = if (item.danger) c.dangerFg else c.fgMuted) }
                        }
                        is HzMenuItem.Checkbox -> MenuRowView(level, controller, row++, item.label, true, checked = item.checked, shortcut = item.shortcut) {
                            if (item.checked) HzIcon(HzIcons.Check, color = c.fg)
                        }
                        is HzMenuItem.Radio -> for (o in item.options) {
                            val on = o.value == item.value
                            MenuRowView(level, controller, row++, o.label, true, selected = on) {
                                if (on) Box(Modifier.size(6.dp).background(LocalHzContentColor.current, CircleShape))
                            }
                        }
                        is HzMenuItem.Submenu -> {
                            val i = row++
                            MenuRowView(level, controller, i, item.label, lead, submenu = true) {
                                item.icon?.let { HzIcon(it, color = c.fgMuted) }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** The one raised highlight of a level (web `useGlide`): appears in place, then glides between rows over dur-2. */
@Composable
private fun GlideHighlight(level: HzMenuLevel, modifier: Modifier) {
    val target = level.highlighted?.let { level.tops[it] }
    val reduced = HzTheme.reducedMotion
    val top = remember { Animatable(0f) }
    var shown by remember { mutableStateOf(false) }
    LaunchedEffect(target) {
        if (target == null) {
            shown = false
        } else if (!shown || reduced) {
            top.snapTo(target)
            shown = true
        } else {
            top.animateTo(target, tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out))
        }
    }
    if (target == null || !shown) return
    val rowHeight = HzTheme.sizes.listRow
    Box(modifier) {
        Box(
            Modifier
                .offset { IntOffset(0, top.value.roundToInt()) }
                .fillMaxWidth()
                .height(rowHeight)
                .hzDepth(HzTheme.shadows.key, RoundedCornerShape(HzTheme.radius.key), HzTheme.gradients.key),
        )
    }
}

@OptIn(ExperimentalComposeUiApi::class)
@Composable
private fun MenuRowView(
    level: HzMenuLevel,
    controller: HzMenuController,
    index: Int,
    label: String,
    lead: Boolean,
    enabled: Boolean = true,
    danger: Boolean = false,
    shortcut: String? = null,
    checked: Boolean? = null,
    selected: Boolean = false,
    submenu: Boolean = false,
    leading: @Composable () -> Unit,
) {
    val c = HzTheme.colors
    val fg = if (danger) c.dangerFg else c.fg
    Box(
        Modifier
            .testTag(HzTags.Key)
            .fillMaxWidth()
            .height(HzTheme.sizes.listRow)
            .onPlaced { level.tops[index] = it.positionInParent().y }
            .hzOpacity(if (enabled) 1f else 0.45f)
            .hzCursor(if (enabled) HzCursor.Default else HzCursor.NotAllowed)
            .onPointerEvent(PointerEventType.Move) { controller.hover(level, index) }
            .onPointerEvent(PointerEventType.Enter) { controller.hover(level, index) }
            .pointerInput(level, index) { detectTapGestures { controller.activate(level, index, keyboard = false) } }
            .semantics(mergeDescendants = true) {
                role = if (checked != null) Role.Checkbox else if (submenu) Role.DropdownList else Role.Button
                if (checked != null) toggleableState = ToggleableState(checked)
                if (selected) this.selected = true
                if (!enabled) disabled()
                onClick { controller.activate(level, index, keyboard = true); true }
            },
    ) {
        Row(
            Modifier.testTag(HzMenuTags.Row).fillMaxSize().padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            CompositionLocalProvider(LocalHzContentColor provides fg) {
                if (lead) Box(Modifier.testTag(HzTags.Item).size(16.dp), contentAlignment = Alignment.Center) { leading() }
                HzText(label, Modifier.testTag(HzTags.Item).weight(1f), HzType.md, fg, maxLines = 1)
                if (shortcut != null) {
                    HzText(shortcut, Modifier.testTag(HzTags.Item).padding(start = 24.dp), HzType.sm, c.fgSubtle, mono = true, maxLines = 1)
                }
                if (submenu) HzIcon(HzIcons.ChevronRight, Modifier.testTag(HzTags.Item), color = c.fgSubtle)
            }
        }
        val child = level.child
        if (submenu && level.openSub == index && child != null) {
            val sub = level.rows[index].submenu!!
            HzAnchoredPopup(
                onDismiss = {},
                side = HzSide.Right,
                align = HzAlign.Start,
                sideOffset = 4.dp,
                alignOffset = (-8).dp,
                collisionPadding = 0.dp,
                focusable = false,
            ) {
                HzOverlayMotion(HzSide.Right) { HzMenuPanel(sub.items, child, controller) }
            }
        }
    }
}

/**
 * Web `hz-overlay-motion` entry: fades in from 96% scale and 2px up over dur-2 (at rest under reduced motion),
 * scaling from the edge that faces the anchor on [side].
 */
@Composable
internal fun HzOverlayMotion(side: HzSide, content: @Composable () -> Unit) {
    val reduced = HzTheme.reducedMotion
    val p = remember { Animatable(if (reduced) 1f else 0f) }
    LaunchedEffect(Unit) { p.animateTo(1f, tween(HzDesktopTokens.Motion.d2Ms, easing = HzDesktopTokens.Motion.out)) }
    val density = LocalDensity.current
    Box(
        Modifier.graphicsLayer {
            val v = p.value
            alpha = v
            scaleX = 0.96f + 0.04f * v
            scaleY = scaleX
            translationY = with(density) { (-2).dp.toPx() } * (1f - v)
            transformOrigin = when (side) {
                HzSide.Bottom -> androidx.compose.ui.graphics.TransformOrigin(0f, 0f)
                HzSide.Top -> androidx.compose.ui.graphics.TransformOrigin(0.5f, 1f)
                HzSide.Right -> androidx.compose.ui.graphics.TransformOrigin(0f, 0f)
                HzSide.Left -> androidx.compose.ui.graphics.TransformOrigin(1f, 0f)
            }
        },
    ) { content() }
}

/**
 * Tray menu opened from a trigger (web `DropdownMenu`): [items] in an [HzMenu] [sideOffset] 6 below the trigger
 * (flipping and clamped 8 inside the window), aligned [align]. Clicking the trigger toggles it; Enter, Space or Down on
 * the focused trigger opens it with the first row highlighted. [open] controls it (with [onOpenChange]); otherwise
 * it starts [initiallyOpen]. The default trigger is a ghost "More actions" icon button with its tooltip, which never
 * shows while the menu is open; a custom [trigger] receives the toggle to call on click.
 */
@Composable
fun HzDropdownMenu(
    items: List<HzMenuItem>,
    modifier: Modifier = Modifier,
    open: Boolean? = null,
    initiallyOpen: Boolean = false,
    onOpenChange: (Boolean) -> Unit = {},
    side: HzSide = HzSide.Bottom,
    align: HzAlign = HzAlign.Start,
    trigger: (@Composable (toggle: () -> Unit) -> Unit)? = null,
) {
    var own by remember { mutableStateOf(initiallyOpen) }
    var byKeyboard by remember { mutableStateOf(false) }
    val isOpen = open ?: own
    val scope = rememberCoroutineScope()
    var returning by remember { mutableStateOf(false) }
    fun set(value: Boolean, keyboard: Boolean = false) {
        if (value == isOpen) return
        byKeyboard = keyboard
        own = value
        if (!value) {
            // Closing returns focus to the trigger, which must not pop its tooltip up.
            returning = true
            scope.launch { delay(100); returning = false }
        }
        onOpenChange(value)
    }
    Box(
        modifier.onPreviewKeyEvent { e ->
            if (e.type == KeyEventType.KeyDown && !isOpen && e.key in setOf(Key.Enter, Key.NumPadEnter, Key.Spacebar, Key.DirectionDown)) {
                set(true, keyboard = true)
                true
            } else {
                false
            }
        },
    ) {
        if (trigger != null) {
            trigger { set(!isOpen) }
        } else {
            var tip by remember { mutableStateOf(false) }
            LaunchedEffect(isOpen) { if (isOpen) tip = false }
            HzTooltip(
                "More actions",
                side = HzSide.Top,
                open = tip && !isOpen,
                onOpenChange = { tip = it && !returning },
            ) {
                HzIconButton(HzIcons.MoreVertical, "More actions", { set(!isOpen) }, tooltip = false)
            }
        }
        if (isOpen) {
            HzAnchoredPopup(onDismiss = { set(false) }, side = side, align = align, sideOffset = 6.dp, collisionPadding = 8.dp) {
                HzOverlayMotion(side) {
                    HzMenu(items, onDismiss = { set(false) }, autoFocus = true, highlightFirst = byKeyboard)
                }
            }
        }
    }
}

/**
 * The same tray menu opened at the pointer (web `ContextMenu`): a secondary click inside [content] opens [items] 2
 * right of the pointer (flipping and clamped 8 inside the window); the context-menu key or Shift+F10 on focused
 * content opens it at the content's centre with the first row highlighted. [initialPosition] opens it there on first
 * composition (stories, docs). [onOpenChange] reports opening and closing.
 */
@OptIn(ExperimentalComposeUiApi::class)
@Composable
fun HzContextMenu(
    items: List<HzMenuItem>,
    modifier: Modifier = Modifier,
    onOpenChange: (Boolean) -> Unit = {},
    initialPosition: DpOffset? = null,
    content: @Composable () -> Unit,
) {
    var at by remember { mutableStateOf(initialPosition) }
    var byKeyboard by remember { mutableStateOf(false) }
    var size by remember { mutableStateOf(IntSize.Zero) }
    val density = LocalDensity.current
    val report by rememberUpdatedState(onOpenChange)
    fun openAt(p: DpOffset, keyboard: Boolean) {
        val was = at != null
        byKeyboard = keyboard
        at = p
        if (!was) report(true)
    }
    Box(
        modifier
            .onSizeChanged { size = it }
            .onPointerEvent(PointerEventType.Press, PointerEventPass.Initial) { e ->
                if (e.buttons.isSecondaryPressed) {
                    val p = e.changes.first().position
                    with(density) { openAt(DpOffset(p.x.toDp(), p.y.toDp()), keyboard = false) }
                    e.changes.forEach { it.consume() }
                }
            }
            .onPreviewKeyEvent { e ->
                val menuKey = e.key.nativeKeyCode == java.awt.event.KeyEvent.VK_CONTEXT_MENU ||
                    (e.key == Key.F10 && e.isShiftPressed)
                if (e.type == KeyEventType.KeyDown && menuKey) {
                    with(density) { openAt(DpOffset((size.width / 2).toDp(), (size.height / 2).toDp()), keyboard = true) }
                    true
                } else {
                    false
                }
            },
    ) {
        content()
        val p = at
        if (p != null) {
            val close = {
                at = null
                report(false)
            }
            Box(Modifier.offset(p.x, p.y).size(0.dp)) {
                HzAnchoredPopup(onDismiss = close, side = HzSide.Right, align = HzAlign.Start, sideOffset = 2.dp, collisionPadding = 8.dp) {
                    HzOverlayMotion(HzSide.Right) {
                        HzMenu(items, onDismiss = close, autoFocus = true, highlightFirst = byKeyboard)
                    }
                }
            }
        }
    }
}
