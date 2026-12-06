package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusGroup
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.dialog
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Popup
import androidx.compose.ui.window.PopupProperties
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzTextStep

// ---------------------------------------------------------------------------------------------------------------
// Fuzzy matching (web `lib/fuzzy.ts`) and highlighted text (web `Highlight`)
// ---------------------------------------------------------------------------------------------------------------

/** A fuzzy match: its [score] and the matched character spans (`start until end`) for highlighting. */
data class HzFuzzyMatch(val score: Double, val ranges: List<IntRange>)

private fun isAlnum(c: Char) = c in 'a'..'z' || c in 'A'..'Z' || c in '0'..'9'
private fun isUpper(c: Char) = c != c.lowercaseChar()

/** A word start: the first character, one after a separator, a camel hump, a letter after a digit, an acronym's end. */
private fun wordStart(text: String, i: Int): Boolean {
    if (i == 0) return true
    val prev = text[i - 1]
    val c = text[i]
    if (!isAlnum(prev)) return true
    if (isUpper(c) && !isUpper(prev)) return true
    val next = text.getOrNull(i + 1)
    if (isUpper(c) && isUpper(prev) && i >= 2 && isUpper(text[i - 2]) && next != null && next != next.uppercaseChar()) return true
    return prev.isDigit() && c.isLetter()
}

private const val WORD_START = 5.0
private const val CONSECUTIVE = 4.0
private const val GAP = 0.05
private const val LEAD = 0.01

/**
 * Case-insensitive subsequence match of [query] in [text] (web `fuzzyMatch`): consecutive runs and word-start hits
 * score, gaps and late starts cost a little, the best alignment wins; after the first character a match may only move
 * into another word on that word's first character ("rate" matches RateTable, not "Reformat Code"). Null: no match.
 */
fun hzFuzzyMatch(query: String, text: String): HzFuzzyMatch? {
    val q = query.lowercase()
    val t = text.lowercase()
    val m = q.length
    val n = t.length
    if (m == 0) return HzFuzzyMatch(0.0, emptyList())
    if (m > n) return null
    val starts = BooleanArray(n) { wordStart(text, it) }
    val word = IntArray(n)
    for (j in 0 until n) word[j] = (if (j > 0) word[j - 1] else -1) + if (starts[j]) 1 else 0
    val best = Array(m) { DoubleArray(n) { Double.NEGATIVE_INFINITY } }
    val from = Array(m) { IntArray(n) { -1 } }
    for (i in 0 until m) {
        for (j in i until n) {
            if (t[j] != q[i]) continue
            val own = 1 + if (starts[j]) WORD_START else 0.0
            if (i == 0) { best[i][j] = own - LEAD * j; continue }
            for (k in i - 1 until j) {
                val prev = best[i - 1][k]
                if (prev == Double.NEGATIVE_INFINITY) continue
                if (word[k] != word[j] && !starts[j]) continue
                val s = prev + own + if (k == j - 1) CONSECUTIVE else -GAP * (j - k - 1)
                if (s > best[i][j]) { best[i][j] = s; from[i][j] = k }
            }
        }
    }
    var end = -1
    var score = Double.NEGATIVE_INFINITY
    for (j in 0 until n) if (best[m - 1][j] > score) { score = best[m - 1][j]; end = j }
    if (end < 0) return null
    val idx = IntArray(m)
    var j = end
    for (i in m - 1 downTo 0) { idx[i] = j; j = from[i][j] }
    val ranges = ArrayList<IntRange>()
    for (x in idx) {
        val last = ranges.lastOrNull()
        if (last != null && last.last + 1 == x) ranges[ranges.lastIndex] = last.first..x else ranges += x..x
    }
    return HzFuzzyMatch(score, ranges)
}

/**
 * Text with fuzzy-match [ranges] emphasised (web `Highlight`): matched letters semibold with a 2px `success`
 * underline 2 under the text. One line, ellipsised.
 */
@Composable
fun HzHighlightText(
    text: String,
    ranges: List<IntRange>,
    modifier: Modifier = Modifier,
    step: HzTextStep = HzType.base,
    color: Color = LocalHzContentColor.current,
) {
    val c = HzTheme.colors
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    val annotated = buildAnnotatedString {
        var at = 0
        for (r in ranges) {
            if (r.first > at) append(text.substring(at, r.first))
            withStyle(SpanStyle(fontWeight = FontWeight(600))) { append(text.substring(r.first, r.last + 1)) }
            at = r.last + 1
        }
        if (at < text.length) append(text.substring(at))
    }
    val style = hzTextStyle(step, color = color)
    BasicText(
        annotated,
        // The match underlines follow the glyphs.
        modifier.hzWebBaseline(style).drawBehind {
            val l = layout ?: return@drawBehind
            val w = 2.dp.toPx()
            for (r in ranges) {
                if (r.first >= l.layoutInput.text.length) continue
                val line = l.getLineForOffset(r.first)
                val y = l.getLineBaseline(line) + 2.dp.toPx()
                val x0 = l.getHorizontalPosition(r.first, true)
                val x1 = l.getHorizontalPosition((r.last + 1).coerceAtMost(l.layoutInput.text.length), true)
                drawRect(c.success, Offset(x0, y), Size(x1 - x0, w))
            }
        },
        style = style,
        maxLines = 1,
        softWrap = false,
        overflow = TextOverflow.Ellipsis,
        onTextLayout = { layout = it },
    )
}

// ---------------------------------------------------------------------------------------------------------------
// Command palette
// ---------------------------------------------------------------------------------------------------------------

/** One palette entry (web `CommandItem`): a [kind] file icon or an [icon], a right-aligned [detail] or [shortcut]. */
data class HzCommandItem(
    val id: String,
    val label: String,
    val group: String = "",
    val kind: HzFileKind? = null,
    val icon: HzIcon? = null,
    val detail: String? = null,
    val shortcut: List<String> = emptyList(),
    val onSelect: () -> Unit = {},
)

/** Web `DEFAULT_ITEMS`: twenty Files, Symbols and Actions. */
val HzDefaultCommandItems = listOf(
    HzCommandItem("f1", "InvoiceService.kt", "Files", HzFileKind.Kotlin, detail = "billing"),
    HzCommandItem("f2", "RateTable.kt", "Files", HzFileKind.Kotlin, detail = "billing"),
    HzCommandItem("f3", "ledger.ts", "Files", HzFileKind.Ts, detail = "core"),
    HzCommandItem("f4", "schema.sql", "Files", HzFileKind.Sql, detail = "db"),
    HzCommandItem("f5", "package.json", "Files", HzFileKind.Json, detail = "root"),
    HzCommandItem("f6", "README.md", "Files", HzFileKind.Md, detail = "root"),
    HzCommandItem("f7", "billing-rates", "Files", HzFileKind.Folder, detail = "4 files"),
    HzCommandItem("s1", "InvoiceService", "Symbols", icon = HzIcons.Box, detail = "class"),
    HzCommandItem("s2", "computeRate", "Symbols", icon = HzIcons.Hash, detail = "function"),
    HzCommandItem("s3", "RateTable", "Symbols", icon = HzIcons.Box, detail = "class"),
    HzCommandItem("s4", "parseLedger", "Symbols", icon = HzIcons.Hash, detail = "function"),
    HzCommandItem("s5", "LedgerEntry", "Symbols", icon = HzIcons.Type, detail = "type"),
    HzCommandItem("s6", "DEFAULT_CURRENCY", "Symbols", icon = HzIcons.Hash, detail = "constant"),
    HzCommandItem("a1", "New file", "Actions", icon = HzIcons.Plus, shortcut = listOf("⌘", "N")),
    HzCommandItem("a2", "Open settings", "Actions", icon = HzIcons.Settings, shortcut = listOf("⌘", ",")),
    HzCommandItem("a3", "Toggle sidebar", "Actions", icon = HzIcons.PanelLeft),
    HzCommandItem("a4", "Ask Apollo", "Actions", icon = HzIcons.Sparkles, shortcut = listOf("⌘", "J")),
    HzCommandItem("a5", "Duplicate", "Actions", icon = HzIcons.CopyPlus, shortcut = listOf("⌘", "D")),
    HzCommandItem("a6", "Pin to sidebar", "Actions", icon = HzIcons.Pin, shortcut = listOf("⌥", "P")),
    HzCommandItem("a7", "Export…", "Actions", icon = HzIcons.Share, shortcut = listOf("⇧", "⌘", "E")),
)

/** Web `DEFAULT_TABS`. */
val HzDefaultCommandTabs = listOf("All", "Files", "Symbols", "Actions")

/** Test tags of the palette. */
object HzCommandPaletteTags {
    const val Panel = "hz-palette"
    const val Input = "hz-palette-input"
    const val Row = "hz-palette-row"
    const val Tab = "hz-palette-tab"
}

/** One shown row: the item, its matched spans and its place in the flat list. */
class HzPaletteRow(val item: HzCommandItem, val ranges: List<IntRange>, val index: Int)

/**
 * The palette's sections (web `CommandPalette` `sections`): the [tab]'s items (all on the first tab) that fuzzy-match
 * [query], best first while there is a query, grouped in the order the groups first appear.
 */
fun hzPaletteSections(items: List<HzCommandItem>, tabs: List<String>, tab: String, query: String): List<Pair<String, List<HzPaletteRow>>> {
    val filtered = if (tab.isNotEmpty() && tab != tabs.firstOrNull()) items.filter { it.group == tab } else items
    val scored = filtered.mapIndexedNotNull { order, item -> hzFuzzyMatch(query, item.label)?.let { Triple(item, it, order) } }
        .let { if (query.isNotEmpty()) it.sortedWith(compareByDescending<Triple<HzCommandItem, HzFuzzyMatch, Int>> { t -> t.second.score }.thenBy { t -> t.third }) else it }
    var index = 0
    return filtered.map { it.group }.distinct().mapNotNull { g ->
        val rows = scored.filter { it.first.group == g }.map { HzPaletteRow(it.first, it.second.ranges, index++) }
        if (rows.isEmpty()) null else g to rows
    }
}

/** Whether a key event is the palette hotkey (⌘K or Ctrl+K, nothing else held). */
private fun isHotkey(e: java.awt.event.KeyEvent) =
    e.id == java.awt.event.KeyEvent.KEY_PRESSED && e.keyCode == java.awt.event.KeyEvent.VK_K &&
        (e.isMetaDown || e.isControlDown) && !e.isAltDown && !e.isShiftDown

/**
 * Command palette (web `overlays/CommandPalette.tsx`): over the scrim, a 560 wide tray (tray radius, 8 padding) 18%
 * down: a 48 high search field (`lg`, a 17 magnifier, the ⌘K keycap while [hotkey]), the result-type [tabs] as raised
 * pills, then the matches grouped under caps labels with their counts: 40 high rows (`hz-key` raised while active)
 * with the item's icon, its label with the matched letters highlighted, and the ↵ keycap (active), its shortcut or its
 * detail; "No results" when nothing matches; the footer hint.
 *
 * The field keeps focus: Up/Down move the active row (wrapping), Enter selects it ([HzCommandItem.onSelect]) and
 * closes, Tab / Shift+Tab cycle the tabs, Escape or a press on the scrim closes. With [hotkey], ⌘K / Ctrl+K toggles it
 * from anywhere in the app. The [query] is kept when it closes. Inside an [HzDialogStage] it is contained in the stage.
 */
@Composable
fun HzCommandPalette(
    open: Boolean,
    onOpenChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    items: List<HzCommandItem> = HzDefaultCommandItems,
    tabs: List<String> = HzDefaultCommandTabs,
    query: TextFieldState = rememberTextFieldState(),
    placeholder: String = "Search files, symbols and actions",
    hotkey: Boolean = true,
    footer: String? = "↵ open · esc close",
) {
    val toggle by rememberUpdatedState { onOpenChange(!open) }
    if (hotkey) {
        DisposableEffect(Unit) {
            val dispatcher = java.awt.KeyEventDispatcher { e ->
                if (isHotkey(e)) { toggle(); true } else false
            }
            val manager = java.awt.KeyboardFocusManager.getCurrentKeyboardFocusManager()
            manager.addKeyEventDispatcher(dispatcher)
            onDispose { manager.removeKeyEventDispatcher(dispatcher) }
        }
    }
    val host = LocalHzDialogHost.current
    val overlay: @Composable () -> Unit = { PaletteOverlay(onOpenChange, modifier, items, tabs, query, placeholder, hotkey, footer) }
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
private fun PaletteOverlay(
    onOpenChange: (Boolean) -> Unit,
    modifier: Modifier,
    items: List<HzCommandItem>,
    tabs: List<String>,
    query: TextFieldState,
    placeholder: String,
    hotkey: Boolean,
    footer: String?,
) {
    val c = HzTheme.colors
    var tab by remember { mutableStateOf(tabs.firstOrNull().orEmpty()) }
    val q = query.text.toString()
    val sections = remember(items, tabs, tab, q) { hzPaletteSections(items, tabs, tab, q) }
    val flat = sections.flatMap { it.second }
    var active by remember { mutableStateOf(0) }
    LaunchedEffect(q, tab, flat.size) { active = if (flat.isEmpty()) -1 else 0 }
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) {
        withFrameNanos { }
        runCatching { focus.requestFocus() }
    }
    fun select(row: HzPaletteRow?) {
        row ?: return
        row.item.onSelect()
        onOpenChange(false)
    }
    fun cycle(dir: Int) {
        if (tabs.size < 2) return
        val i = maxOf(0, tabs.indexOf(tab))
        tab = tabs[(i + dir + tabs.size) % tabs.size]
    }
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val trayShape = RoundedCornerShape(HzTheme.radius.tray)
    val key = RoundedCornerShape(HzTheme.radius.key)
    BoxWithConstraints(
        Modifier
            .fillMaxSize()
            .background(c.scrim)
            .pointerInput(Unit) { detectTapGestures { onOpenChange(false) } }
            .onPreviewKeyEvent { e ->
                if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                when {
                    e.key == Key.Escape -> onOpenChange(false)
                    e.key == Key.K && (e.isMetaPressed || e.isCtrlPressed) -> onOpenChange(false)
                    e.key == Key.DirectionDown -> if (flat.isNotEmpty()) active = (active + 1).mod(flat.size)
                    e.key == Key.DirectionUp -> if (flat.isNotEmpty()) active = (active - 1).mod(flat.size)
                    e.key == Key.Enter || e.key == Key.NumPadEnter -> select(flat.getOrNull(active))
                    e.key == Key.Tab && tabs.size >= 2 -> cycle(if (e.isShiftPressed) -1 else 1)
                    else -> return@onPreviewKeyEvent false
                }
                true
            },
        contentAlignment = Alignment.TopCenter,
    ) {
        Column(
            modifier
                .testTag(HzCommandPaletteTags.Panel)
                .padding(top = maxHeight * 0.18f)
                .width(minOf(560.dp, maxWidth - 32.dp))
                .hzOverlayPopIn()
                .hzDepth(HzTheme.shadows.tray, trayShape, HzTheme.gradients.tray)
                .pointerInput(Unit) { awaitEachGesture { awaitFirstDown(requireUnconsumed = false).consume() } }
                .semantics { dialog(); paneTitle = "Command palette" }
                .focusGroup()
                .padding(HzTheme.trayPad),
        ) {
            Row(
                Modifier.fillMaxWidth().height(48.dp)
                    .hzFieldLook(look, HzValidation.None, true, RoundedCornerShape(HzTheme.radius.card))
                    .padding(start = 16.dp, end = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                HzIcon(HzIcons.Search, size = 17.dp, color = c.fgSubtle)
                val style = hzTextStyle(HzType.lg, color = c.fg)
                BasicTextField(
                    state = query,
                    modifier = Modifier.weight(1f).testTag(HzCommandPaletteTags.Input).focusRequester(focus).semantics { contentDescription = "Search" },
                    textStyle = style,
                    lineLimits = TextFieldLineLimits.SingleLine,
                    interactionSource = source,
                    cursorBrush = SolidColor(c.fg),
                    decorator = { inner ->
                        Box(contentAlignment = Alignment.CenterStart) {
                            if (q.isEmpty()) HzText(placeholder, step = HzType.lg, color = c.fgSubtle, maxLines = 1)
                            HzSingleLineInput(style, inner)
                        }
                    },
                )
                if (hotkey) HzKbd(listOf("⌘K"), size = HzKbdSize.Md)
            }
            if (tabs.isNotEmpty()) {
                Row(Modifier.padding(start = 4.dp, end = 4.dp, top = 8.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    for (t in tabs) {
                        val on = t == tab
                        val hover = remember { MutableInteractionSource() }
                        val hovered by hover.collectIsHoveredAsState()
                        Box(
                            Modifier.testTag(HzCommandPaletteTags.Tab).height(28.dp)
                                .then(if (on) Modifier.hzDepth(HzTheme.shadows.key, CircleShape, HzTheme.gradients.key) else Modifier)
                                .hoverable(hover)
                                .clickable(hover, indication = null) { tab = t }
                                .semantics { selected = on }
                                .padding(horizontal = 12.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            HzText(t, step = HzType.base, color = if (on || hovered) c.fg else c.fgMuted, maxLines = 1)
                        }
                    }
                }
            }
            Column(Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()).semantics { contentDescription = "Results" }) {
                for ((group, rows) in sections) {
                    if (group.isNotEmpty()) {
                        Row(Modifier.fillMaxWidth().padding(start = 12.dp, end = 12.dp, top = 12.dp, bottom = 4.dp)) {
                            HzCaps(group, Modifier.weight(1f))
                            HzCaps(rows.size.toString())
                        }
                    }
                    for (r in rows) androidx.compose.runtime.key(r.item.id) {
                        val on = r.index == active
                        val hover = remember { MutableInteractionSource() }
                        val hovered by hover.collectIsHoveredAsState()
                        LaunchedEffect(hovered) { if (hovered) active = r.index }
                        Row(
                            Modifier.testTag(HzCommandPaletteTags.Row).fillMaxWidth().height(HzTheme.sizes.paletteRow)
                                .then(if (on) Modifier.hzDepth(HzTheme.shadows.key, key, HzTheme.gradients.key) else Modifier)
                                .hoverable(hover)
                                .clickable(hover, indication = null) { select(r) }
                                .semantics { selected = on }
                                .padding(horizontal = 12.dp),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            when {
                                r.item.icon != null -> HzIcon(r.item.icon, Modifier.testTag(HzTags.Item), 16.dp, if (r.item.icon == HzIcons.Sparkles) c.ai2 else c.fgMuted)
                                r.item.kind != null -> HzFileIcon(r.item.kind, Modifier.testTag(HzTags.Item))
                            }
                            HzHighlightText(r.item.label, r.ranges, Modifier.weight(1f).testTag(HzTags.Item), PaletteText, c.fg)
                            when {
                                on -> HzKbd(listOf("↵"), Modifier.testTag(HzTags.Item), HzKbdSize.Md)
                                r.item.shortcut.isNotEmpty() -> HzText(r.item.shortcut.joinToString(""), Modifier.testTag(HzTags.Item), HzType.sm, c.fgSubtle, mono = true, maxLines = 1)
                                r.item.detail != null -> HzCaps(r.item.detail, Modifier.testTag(HzTags.Item))
                            }
                        }
                    }
                }
            }
            if (flat.isEmpty()) {
                Box(Modifier.fillMaxWidth().padding(vertical = 16.dp), contentAlignment = Alignment.Center) {
                    HzEmptyStateSmall("No results for “$q”", HzIcons.Search)
                }
            }
            if (footer != null) HzText(footer, Modifier.padding(start = 12.dp, end = 12.dp, top = 8.dp, bottom = 4.dp), HzType.sm, c.fgSubtle)
        }
    }
}

/** The palette row text: 14.5px on the `md` line. */
private val PaletteText: HzTextStep
    @Composable @ReadOnlyComposable get() = HzTextStep(14.5.sp, HzType.md.lineHeight)
