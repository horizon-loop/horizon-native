package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEvent
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onKeyEvent
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlinx.coroutines.launch

/** Web `Column.align`. */
enum class HzColumnAlign { Start, Center, End }

/**
 * One column of an [HzDataGrid] (web `Column<Row>`): a fixed [width] or a flexible share of at least [minWidth] (60
 * by default); [value] is what it sorts by (numbers numerically, text naturally) and shows when there is no
 * [render]. [mono] cells are `sm` JetBrains Mono; mono and right-aligned cells use tabular figures.
 */
class HzColumn<R>(
    val key: String,
    val header: String,
    val width: Dp? = null,
    val minWidth: Dp? = null,
    val align: HzColumnAlign = HzColumnAlign.Start,
    val sortable: Boolean = false,
    val mono: Boolean = false,
    val value: (R) -> Any? = { null },
    val render: (@Composable (R) -> Unit)? = null,
)

/** Web `SortState`: the sorted column and its direction. */
data class HzSort(val key: String, val descending: Boolean = false)

/** Web `DataGrid.density`: comfortable rows are list rows (36), compact rows are dense rows (26). */
enum class HzGridDensity { Comfortable, Compact }

/** Test tags of the grid's parts. */
object HzDataGridTags {
    const val Root = "hz-grid"
    const val Header = "hz-grid-header"
    const val Row = "hz-grid-row"
    const val Cell = "hz-grid-cell"
    const val Sort = "hz-grid-sort"
    const val Resize = "hz-grid-resize"
}

/**
 * What an [HzDataGrid] remembers: the [sort], the [selected] row ids and the [widths] columns were resized to. Hoist it
 * to read or set them; the grid's own default lives in [rememberHzDataGridState].
 */
@Stable
class HzDataGridState(sort: HzSort? = null, selected: Set<String> = emptySet()) {
    var sort by mutableStateOf(sort)
    var selected by mutableStateOf(selected)
    val widths = mutableStateMapOf<String, Dp>()

    /** The focused row and, while moving by cell, its focused column (null: the whole row). */
    var focusRow by mutableStateOf<String?>(null)
        internal set
    var focusCol by mutableStateOf<Int?>(null)
        internal set

    /** Web `toggleSort`: none → ascending → descending → none. */
    fun toggleSort(key: String) {
        val s = sort
        sort = when {
            s?.key != key -> HzSort(key)
            !s.descending -> HzSort(key, descending = true)
            else -> null
        }
    }
}

@Composable
fun rememberHzDataGridState(defaultSort: HzSort? = null, defaultSelected: Set<String> = emptySet()): HzDataGridState =
    remember { HzDataGridState(defaultSort, defaultSelected) }

private const val MIN_RESIZE = 60f
private const val KEY_STEP = 8f
private val SELECT_COL = 40.dp

/** Natural order: numbers numerically, everything else as text with digit runs compared by value. */
internal fun hzCompare(a: Any?, b: Any?): Int {
    if (a is Number && b is Number) return a.toDouble().compareTo(b.toDouble())
    val x = a?.toString().orEmpty()
    val y = b?.toString().orEmpty()
    var i = 0
    var j = 0
    while (i < x.length && j < y.length) {
        val cx = x[i]
        val cy = y[j]
        if (cx.isDigit() && cy.isDigit()) {
            var ei = i
            while (ei < x.length && x[ei].isDigit()) ei++
            var ej = j
            while (ej < y.length && y[ej].isDigit()) ej++
            val nx = x.substring(i, ei).trimStart('0')
            val ny = y.substring(j, ej).trimStart('0')
            val d = if (nx.length != ny.length) nx.length - ny.length else nx.compareTo(ny)
            if (d != 0) return d
            i = ei
            j = ej
        } else {
            val d = cx.lowercaseChar().compareTo(cy.lowercaseChar())
            if (d != 0) return d
            i++
            j++
        }
    }
    return (x.length - i) - (y.length - j)
}

/** [rows] in [sort] order (stable: ties keep their order), or as given. */
fun <R> hzSortRows(rows: List<R>, columns: List<HzColumn<R>>, sort: HzSort?): List<R> {
    val col = sort?.let { s -> columns.firstOrNull { it.key == s.key } } ?: return rows
    val sign = if (sort.descending) -1 else 1
    return rows.withIndex().sortedWith { a, b -> sign * hzCompare(col.value(a.value), col.value(b.value)) }.map { it.value }
}

/**
 * CSS grid track sizing for the grid's template: fixed tracks keep their width, `minmax(min, 1fr)` tracks share what
 * is left equally but never go under their minimum. Returns the widths in dp, in column order.
 */
internal fun hzTrackWidths(available: Float, fixed: List<Float?>, mins: List<Float>): List<Float> {
    val out = FloatArray(fixed.size)
    var free = available
    val flex = ArrayList<Int>()
    for (i in fixed.indices) {
        val f = fixed[i]
        if (f != null) { out[i] = f; free -= f } else flex += i
    }
    val frozen = HashSet<Int>()
    while (true) {
        val open = flex.filter { it !in frozen }
        if (open.isEmpty()) break
        val share = (free - frozen.sumOf { mins[it].toDouble() }.toFloat()) / open.size
        val under = open.filter { mins[it] > share }
        if (under.isEmpty()) { open.forEach { out[it] = share }; break }
        frozen += under
    }
    frozen.forEach { out[it] = mins[it] }
    return out.toList()
}

/**
 * Data grid (web `data/DataGrid.tsx`): a card-radius box with a hairline border on the surface, `text-base`; a 32 high
 * header (`panel` at 90%, bottom hairline, caps labels) and rows of the [density]'s height, each with a bottom
 * hairline, `selected` while selected and `hover` under the pointer. Rows are virtualised (only the visible ones are
 * composed); past [maxHeight] the body scrolls under the header, and when the columns' minimum widths exceed the box
 * it scrolls sideways with the header.
 *
 * Sortable headers cycle ascending, descending, none (an arrow shows the direction). [selectable] adds a 40 wide
 * checkbox column with a select-all box (checked, mixed or empty). [resizableColumns] adds a drag handle on each
 * header's right edge (also Left/Right while focused, 8 a step, never under 60 or the column's minimum).
 *
 * Keyboard (one tab stop, roving): Up/Down, Home/End and Page Up/Down move between rows (scrolling them into view),
 * Left/Right move a focused cell within the row (Left from the first cell returns to the row), Enter activates the row
 * ([onRowActivate]), Space toggles its selection. [loading] shows six skeleton rows; with no rows the [emptyText] (or a
 * "No results" empty state) is centred under the header.
 */
@Composable
fun <R> HzDataGrid(
    rows: List<R>,
    columns: List<HzColumn<R>>,
    rowId: (R) -> String,
    modifier: Modifier = Modifier,
    state: HzDataGridState = rememberHzDataGridState(),
    onSortChange: (HzSort?) -> Unit = {},
    selectable: Boolean = false,
    onSelectedChange: (Set<String>) -> Unit = {},
    resizableColumns: Boolean = false,
    density: HzGridDensity = HzGridDensity.Comfortable,
    maxHeight: Dp? = null,
    loading: Boolean = false,
    emptyText: String? = null,
    onRowActivate: (R) -> Unit = {},
    label: String = "Data grid",
) {
    val c = HzTheme.colors
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val sorted = remember(rows, columns, state.sort) { hzSortRows(rows, columns, state.sort) }
    val ids = sorted.map(rowId)
    val rowH = if (density == HzGridDensity.Comfortable) HzTheme.sizes.listRow else HzTheme.sizes.row
    val list = rememberLazyListState()
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    val requesters = remember { HashMap<String, FocusRequester>() }
    var pending by remember { mutableStateOf<Pair<String, Int>?>(null) }
    var nonce by remember { mutableStateOf(0) }
    var keyboard by remember { mutableStateOf(false) }
    val density_ = LocalDensity.current
    val setSelected = { v: Set<String> -> state.selected = v; onSelectedChange(v) }
    val toggleRow = { id: String -> setSelected(if (id in state.selected) state.selected - id else state.selected + id) }
    val tabId = state.focusRow?.takeIf { it in ids } ?: ids.firstOrNull()

    LaunchedEffect(pending) {
        val p = pending ?: return@LaunchedEffect
        val i = ids.indexOf(p.first)
        if (i >= 0) {
            list.revealRow(i, with(density_) { rowH.toPx() })
            withFrameNanos { }
            runCatching { requesters[p.first]?.requestFocus() }
        }
    }

    fun focusRow(i: Int) {
        val id = ids.getOrNull(i.coerceIn(0, ids.lastIndex)) ?: return
        state.focusRow = id
        pending = id to nonce++
    }

    fun onRowKey(e: KeyEvent, i: Int, row: R): Boolean {
        if (!e.plainDown()) return false
        keyboard = true
        val page = with(density_) { (list.layoutInfo.viewportSize.height / rowH.toPx()).toInt().coerceAtLeast(1) }
        when (e.key) {
            Key.DirectionDown -> focusRow(i + 1)
            Key.DirectionUp -> focusRow(i - 1)
            Key.MoveHome -> focusRow(0)
            Key.MoveEnd -> focusRow(ids.lastIndex)
            Key.PageDown -> focusRow(i + page)
            Key.PageUp -> focusRow(i - page)
            Key.DirectionRight -> state.focusCol = ((state.focusCol ?: -1) + 1).coerceAtMost(columns.lastIndex)
            Key.DirectionLeft -> state.focusCol = state.focusCol?.let { if (it == 0) null else it - 1 }
            Key.Enter, Key.NumPadEnter -> onRowActivate(row)
            Key.Spacebar -> if (selectable) toggleRow(rowId(row)) else return false
            else -> return false
        }
        return true
    }

    BoxWithConstraints(
        modifier
            .testTag(HzDataGridTags.Root)
            .semantics { contentDescription = label }
            .then(if (maxHeight != null) Modifier.heightIn(max = maxHeight) else Modifier)
            .clip(shape)
            .background(c.surface)
            .border(1.dp, c.line, shape)
            .padding(1.dp),
    ) {
        val viewport = maxWidth
        val fixed = columns.map { (state.widths[it.key] ?: it.width)?.value }
        val mins = columns.map { maxOf(MIN_RESIZE, it.minWidth?.value ?: MIN_RESIZE) }
        val select = if (selectable) SELECT_COL.value else 0f
        val minTotal = select + columns.indices.sumOf { (fixed[it] ?: mins[it]).toDouble() }.toFloat()
        val widths = hzTrackWidths(maxOf(viewport.value, minTotal) - select, fixed, mins).map { it.dp }
        val rowWidth = maxOf(viewport.value, minTotal).dp
        val hairline = Modifier.drawBehind {
            val w = 1.dp.toPx()
            drawRect(c.line, Offset(0f, size.height - w), androidx.compose.ui.geometry.Size(size.width, w))
        }
        Box(Modifier.horizontalScroll(rememberScrollState())) {
            Column(Modifier.width(rowWidth)) {
                // Header
                val picked = ids.count { it in state.selected }
                Row(
                    Modifier.testTag(HzDataGridTags.Header).fillMaxWidth().height(32.dp)
                        .background(c.panel.copy(alpha = c.panel.alpha * 0.9f)).then(hairline),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (selectable) {
                        Box(Modifier.width(SELECT_COL).fillMaxHeight(), contentAlignment = Alignment.Center) {
                            HzCheckbox(
                                checked = picked > 0 && picked == ids.size,
                                indeterminate = picked in 1 until ids.size,
                                onCheckedChange = { setSelected(if (picked == ids.size) emptySet() else ids.toSet()) },
                                enabled = !loading && ids.isNotEmpty(),
                                label = null,
                            )
                        }
                    }
                    columns.forEachIndexed { i, col ->
                        HeaderCell(col, widths[i], state, onSortChange, resizableColumns, minOf = maxOf(MIN_RESIZE, col.minWidth?.value ?: 0f))
                    }
                }
                when {
                    loading -> Column {
                        repeat(6) { r ->
                            Row(Modifier.fillMaxWidth().height(rowH).then(hairline), verticalAlignment = Alignment.CenterVertically) {
                                if (selectable) Box(Modifier.width(SELECT_COL))
                                columns.forEachIndexed { j, col ->
                                    Box(Modifier.width(widths[j]).padding(horizontal = 12.dp), contentAlignment = col.align.alignment()) {
                                        val frac = listOf(0.66f, 0.5f, 0.75f, 0.33f, 0.5f)[(r + j) % 5]
                                        Box(Modifier.fillMaxWidth(frac).height(10.dp).background(c.hover2, RoundedCornerShape(HzTheme.radius.chip)))
                                    }
                                }
                            }
                        }
                    }
                    sorted.isEmpty() -> Box(
                        Modifier.width(viewport).heightIn(min = HzTheme.sizes.listRow).padding(horizontal = 12.dp, vertical = 24.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (emptyText != null) {
                            HzText(emptyText, step = HzType.sm, color = c.fgMuted)
                        } else {
                            HzEmptyStateSmall("No results", HzIcons.Search)
                        }
                    }
                    else -> LazyColumn(Modifier.fillMaxWidth().heightIn(max = rowH * sorted.size), state = list) {
                        itemsIndexed(sorted, key = { _, r -> rowId(r) }) { i, row ->
                            val id = rowId(row)
                            GridRow(
                                row, id, columns, widths, rowH, selectable, id in state.selected,
                                tabStop = id == tabId,
                                requester = requesters.getOrPut(id) { FocusRequester() },
                                focusCol = state.focusCol.takeIf { state.focusRow == id && keyboard },
                                showRing = keyboard,
                                hairline = hairline,
                                onFocus = { state.focusRow = id },
                                onClick = {
                                    keyboard = false
                                    state.focusRow = id
                                    state.focusCol = null
                                    runCatching { requesters[id]?.requestFocus() }
                                    onRowActivate(row)
                                },
                                onToggle = { state.focusRow = id; toggleRow(id) },
                                onKey = { onRowKey(it, i, row) },
                            )
                        }
                    }
                }
            }
        }
    }
    // Keep the scroll position sane when rows disappear under it.
    LaunchedEffect(sorted.size) { if (list.firstVisibleItemIndex > sorted.size) scope.launch { list.scrollToItem(0) } }
}

/** Scrolls the least distance that shows the whole row [i] (rows of equal [rowPx] height). */
private suspend fun LazyListState.revealRow(i: Int, rowPx: Float) {
    val view = layoutInfo.viewportSize.height.toFloat()
    if (view <= 0f) return
    val cur = firstVisibleItemIndex * rowPx + firstVisibleItemScrollOffset
    val top = i * rowPx
    when {
        top < cur -> scrollBy(top - cur)
        top + rowPx > cur + view -> scrollBy(top + rowPx - cur - view)
    }
}

private fun HzColumnAlign.alignment() = when (this) {
    HzColumnAlign.Start -> Alignment.CenterStart
    HzColumnAlign.Center -> Alignment.Center
    HzColumnAlign.End -> Alignment.CenterEnd
}

/** CSS negative horizontal margins: the box reports [bleed] less on each side and draws where it would without them. */
internal fun Modifier.hzBleed(bleed: Dp): Modifier = layout { m, constraints ->
    val b = bleed.roundToPx()
    val max = if (constraints.hasBoundedWidth) constraints.maxWidth + 2 * b else constraints.maxWidth
    val p = m.measure(constraints.copy(maxWidth = max, minWidth = 0))
    layout((p.width - 2 * b).coerceAtLeast(0), p.height) { p.place(-b, 0) }
}

@Composable
private fun <R> HeaderCell(
    col: HzColumn<R>,
    width: Dp,
    state: HzDataGridState,
    onSortChange: (HzSort?) -> Unit,
    resizable: Boolean,
    minOf: Float,
) {
    val c = HzTheme.colors
    Box(Modifier.width(width).fillMaxHeight()) {
        Box(Modifier.fillMaxWidth().fillMaxHeight().padding(horizontal = 12.dp), contentAlignment = col.align.alignment()) {
            if (col.sortable) {
                val source = remember { MutableInteractionSource() }
                val look = hzLook(source)
                val active = state.sort?.key == col.key
                val desc = active && state.sort?.descending == true
                val fg = if (active || look.hovered) c.fg else c.fgSubtle
                val chip = RoundedCornerShape(HzTheme.radius.chip)
                Row(
                    Modifier
                        .testTag(HzDataGridTags.Sort)
                        .hzBleed(6.dp)
                        .hzFocusRing(look.focused, chip, c.focusRing)
                        .clickable(source, indication = null, role = Role.Button) {
                            state.toggleSort(col.key)
                            onSortChange(state.sort)
                        }
                        .semantics {
                            contentDescription = col.header
                            stateDescription = when {
                                !active -> "none"
                                desc -> "descending"
                                else -> "ascending"
                            }
                        }
                        .padding(horizontal = 6.dp, vertical = 2.dp),
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    HzCaps(col.header, color = fg)
                    val alpha = when {
                        active -> 1f
                        look.hovered -> 0.6f
                        else -> 0f
                    }
                    HzIcon(HzIcons.ArrowUp, Modifier.alpha(alpha).rotate(if (desc) 180f else 0f), 12.dp, fg)
                }
            } else {
                HzCaps(col.header)
            }
        }
        if (resizable) ResizeHandle(col, width, state, minOf, Modifier.align(Alignment.CenterEnd))
    }
}

/**
 * The column's resize separator (web `role="separator"`): 8 wide on the header's right edge, 4 in from top and bottom,
 * a 1px `line-strong` rule down its middle, `hover` under the pointer; dragging or Left/Right (8 a step) sets the
 * column's width from its laid-out [width], never under [min].
 */
@Composable
private fun <R> ResizeHandle(col: HzColumn<R>, width: Dp, state: HzDataGridState, min: Float, modifier: Modifier) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val chip = RoundedCornerShape(HzTheme.radius.chip)
    val laidOut by androidx.compose.runtime.rememberUpdatedState(width.value)
    val d = LocalDensity.current
    fun now() = state.widths[col.key]?.value ?: laidOut
    fun set(w: Float) { state.widths[col.key] = maxOf(min, w).dp }
    Box(
        modifier
            .testTag(HzDataGridTags.Resize)
            .padding(vertical = 4.dp)
            .width(8.dp)
            .fillMaxHeight()
            .hzFocusRing(look.focused, chip, c.focusRing)
            .background(if (look.hovered) c.hover else androidx.compose.ui.graphics.Color.Transparent, chip)
            .hoverable(source)
            .focusable(interactionSource = source)
            .hzCursor(androidx.compose.ui.input.pointer.PointerIcon(java.awt.Cursor(java.awt.Cursor.E_RESIZE_CURSOR)))
            .pointerInput(col.key) {
                detectHorizontalDragGestures { change, dx ->
                    change.consume()
                    set(now() + dx / d.density)
                }
            }
            .onKeyEvent {
                if (!it.plainDown()) return@onKeyEvent false
                when (it.key) {
                    Key.DirectionRight -> { set(now() + KEY_STEP); true }
                    Key.DirectionLeft -> { set(now() - KEY_STEP); true }
                    else -> false
                }
            }
            .semantics { contentDescription = "Resize ${col.header}" },
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.width(1.dp).fillMaxHeight().background(c.lineStrong))
    }
}

@Composable
private fun <R> GridRow(
    row: R,
    id: String,
    columns: List<HzColumn<R>>,
    widths: List<Dp>,
    height: Dp,
    selectable: Boolean,
    on: Boolean,
    tabStop: Boolean,
    requester: FocusRequester,
    focusCol: Int?,
    showRing: Boolean,
    hairline: Modifier,
    onFocus: () -> Unit,
    onClick: () -> Unit,
    onToggle: () -> Unit,
    onKey: (KeyEvent) -> Boolean,
) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val hovered by source.collectIsHoveredAsState()
    var focused by remember { mutableStateOf(false) }
    val square = RoundedCornerShape(0.dp)
    Row(
        Modifier
            .testTag(HzDataGridTags.Row)
            .fillMaxWidth()
            .height(height)
            .background(if (on) c.selected else if (hovered) c.hover else androidx.compose.ui.graphics.Color.Transparent)
            .then(hairline)
            .hzFocusRing(focused && showRing && focusCol == null, square, c.focusRing, offset = (-2).dp)
            .hoverable(source)
            .focusRequester(requester)
            .focusProperties { canFocus = tabStop }
            .onFocusChanged {
                focused = it.isFocused
                if (it.isFocused) onFocus()
            }
            .focusable(interactionSource = source)
            .onKeyEvent { if (focused) onKey(it) else false }
            .clickable(source, indication = null, onClick = onClick)
            .semantics { if (selectable) selected = on; role = Role.Button },
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (selectable) {
            Box(Modifier.width(SELECT_COL).fillMaxHeight().focusProperties { canFocus = false }, contentAlignment = Alignment.Center) {
                HzCheckbox(checked = on, onCheckedChange = { onToggle() }, label = null)
            }
        }
        columns.forEachIndexed { j, col ->
            val tabular = col.mono || col.align == HzColumnAlign.End
            Box(
                Modifier
                    .testTag(HzDataGridTags.Cell)
                    .width(widths[j])
                    .fillMaxHeight()
                    .hzFocusRing(focused && focusCol == j, RoundedCornerShape(HzTheme.radius.chip), c.focusRing, offset = (-2).dp)
                    .padding(horizontal = 12.dp),
                contentAlignment = col.align.alignment(),
            ) {
                CompositionLocalProvider(LocalHzContentColor provides c.fg) {
                    val render = col.render
                    if (render != null) {
                        render(row)
                    } else {
                        HzText(
                            col.value(row)?.toString().orEmpty(),
                            step = if (col.mono) HzType.sm else HzType.base,
                            mono = col.mono, tabular = tabular, maxLines = 1,
                        )
                    }
                }
            }
        }
    }
}

/** Web `EmptyState size="sm"` with only an icon and a title: a 40 tile (`hover-2`, card radius, 20px muted icon) over `md` semibold text. */
@Composable
internal fun HzEmptyStateSmall(title: String, icon: HzIcon) {
    val c = HzTheme.colors
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(40.dp).background(c.hover2, RoundedCornerShape(HzTheme.radius.card)), contentAlignment = Alignment.Center) {
            HzIcon(icon, size = 20.dp, color = c.fgMuted)
        }
        HzText(title, step = HzType.md, color = c.fg, weight = HzType.semibold)
    }
}
