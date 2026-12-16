package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

// ---------------------------------------------------------------------------------------------------------------
// Search field
// ---------------------------------------------------------------------------------------------------------------

/**
 * Search input (web `inputs/SearchField.tsx`): an [HzTextField] with a magnifier, a clear button while it has text, and
 * the [shortcut] keycaps while it is empty. [shape] replaces the field's well shape (null: `radius.field`), border and
 * focus ring included: `CircleShape` is the web's `className="rounded-full"` pill. [size] sets the height (sm 26, md
 * 34, lg 40 at comfortable density).
 */
@Composable
fun HzSearchField(
    text: TextFieldState,
    modifier: Modifier = Modifier,
    placeholder: String = "Search",
    size: HzSize = HzSize.Md,
    shortcut: List<String> = emptyList(),
    enabled: Boolean = true,
    readOnly: Boolean = false,
    state: HzControlState? = null,
    contentDescription: String? = placeholder,
    shape: Shape? = null,
    onClear: () -> Unit = {},
) {
    HzTextField(
        text, modifier, size = size, placeholder = placeholder, enabled = enabled, readOnly = readOnly, state = state, shape = shape,
        leading = { HzIcon(HzIcons.Search) },
        emptyTrailing = if (shortcut.isEmpty()) null else ({ HzKbd(shortcut) }),
        clearable = true, onClear = onClear, contentDescription = contentDescription,
    )
}

// ---------------------------------------------------------------------------------------------------------------
// Settings layout
// ---------------------------------------------------------------------------------------------------------------

/**
 * One page or group of an [HzSettingsLayout] (web `SettingsNode`). [icon] is drawn before the label like an [HzTree]
 * row's icon (16, 6 from the label, the row's text colour); a node without one keeps no icon slot.
 */
data class HzSettingsNode(
    val id: String,
    val label: String,
    val children: List<HzSettingsNode> = emptyList(),
    val badge: (@Composable () -> Unit)? = null,
    val icon: HzIcon? = null,
)

/** Test tags of the settings layout. */
object HzSettingsTags {
    const val Aside = "hz-settings-aside"
    const val Header = "hz-settings-header"
    const val Footer = "hz-settings-footer"
}

private fun groupIds(nodes: List<HzSettingsNode>): List<String> =
    nodes.flatMap { if (it.children.isNotEmpty()) listOf(it.id) + groupIds(it.children) else emptyList() }

private fun pathTo(nodes: List<HzSettingsNode>, id: String, trail: List<String> = emptyList()): List<String>? {
    for (n in nodes) {
        if (n.id == id) return trail + n.label
        pathTo(n.children, id, trail + n.label)?.let { return it }
    }
    return null
}

private fun treeGroups(nodes: List<HzTreeNode>): Set<String> =
    nodes.flatMap { if (it.children.isNotEmpty()) listOf(it.id) + treeGroups(it.children) else emptyList() }.toSet()

/** Keeps nodes that match, have a matching descendant or sit under a matching node; matched letters are highlighted. */
private fun filterTree(nodes: List<HzSettingsNode>, query: String, underMatch: Boolean = false): List<HzTreeNode> = nodes.flatMap { n ->
    val m = if (query.isNotEmpty()) hzFuzzyMatch(query, n.label) else null
    val kids = filterTree(n.children, query, underMatch || m != null)
    if (query.isNotEmpty() && !underMatch && m == null && kids.isEmpty()) {
        emptyList()
    } else {
        listOf(HzTreeNode(n.id, n.label, icon = n.icon, children = kids, badge = n.badge, noIcon = n.icon == null, highlight = m?.ranges.orEmpty()))
    }
}

/**
 * Settings window body (web `shell/SettingsLayout.tsx`): card radius, surface, `shadow-hz-1`. On the left a 240
 * `panel` column: a small [HzSearchField] (10 padding) that filters the page tree (fuzzy; Down moves into the tree)
 * and the [tree] (icons only where a node has one, no guides, every group open). On the right: a 48 high header (24
 * padding) with the page's path in `lg` semibold (parents muted, " › " subtle) and a warning "Modified" badge while
 * [modified]; the scrolling page [content] (24 padding, 8 on top); the 56 high footer under a hairline with Cancel,
 * Apply (enabled while modified) and OK, or [footer]. [autoFocusSearch] puts focus in the search field on first
 * composition.
 */
@Composable
fun HzSettingsLayout(
    tree: List<HzSettingsNode>,
    modifier: Modifier = Modifier,
    selected: String? = null,
    defaultSelected: String? = null,
    onSelectedChange: (String) -> Unit = {},
    modified: Boolean = false,
    search: TextFieldState = rememberTextFieldState(),
    autoFocusSearch: Boolean = false,
    onCancel: () -> Unit = {},
    onApply: () -> Unit = {},
    onOk: () -> Unit = {},
    footer: (@Composable RowScope.() -> Unit)? = null,
    content: @Composable ColumnScope.() -> Unit,
) {
    val c = HzTheme.colors
    var ownSel by remember { mutableStateOf(defaultSelected ?: tree.firstOrNull()?.id.orEmpty()) }
    val sel = selected ?: ownSel
    val setSel = { id: String -> if (selected == null) ownSel = id; onSelectedChange(id) }
    var open by remember { mutableStateOf(groupIds(tree).toSet()) }
    val q = search.text.toString().trim()
    val nodes = remember(tree, q) { filterTree(tree, q) }
    // While searching every surviving group shows open; otherwise the groups the user left open.
    val shownGroups = if (q.isNotEmpty()) treeGroups(nodes) else open
    val path = pathTo(tree, sel).orEmpty()
    val focus = remember { FocusRequester() }
    LaunchedEffect(Unit) {
        if (autoFocusSearch) {
            withFrameNanos { }
            runCatching { focus.requestFocus() }
        }
    }
    val shape = RoundedCornerShape(HzTheme.radius.card)
    Row(modifier.hzDepth(HzTheme.shadows.elevation1, shape, c.surface).clip(shape)) {
        Column(Modifier.testTag(HzSettingsTags.Aside).width(240.dp).fillMaxHeight().background(c.panel)) {
            Box(Modifier.padding(10.dp).focusRequester(focus)) {
                HzSearchField(search, Modifier.fillMaxWidth(), placeholder = "Search settings", size = HzSize.Sm, contentDescription = "Search settings")
            }
            Box(Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState())) {
                if (nodes.isNotEmpty()) {
                    HzTree(
                        nodes, Modifier.fillMaxWidth(), expanded = shownGroups, onExpandedChange = { if (q.isEmpty()) open = it },
                        selected = sel, onSelectedChange = setSel, indentGuides = false, label = "Settings pages",
                    )
                } else if (q.isNotEmpty()) {
                    HzText("No settings match \"$q\"", Modifier.padding(horizontal = 16.dp, vertical = 12.dp), HzType.sm, c.fgSubtle)
                }
            }
        }
        Column(Modifier.weight(1f).fillMaxHeight()) {
            Row(
                Modifier.testTag(HzSettingsTags.Header).fillMaxWidth().height(48.dp).padding(horizontal = 24.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                HzText(settingsTitle(path, c.fgMuted, c.fgSubtle), step = HzType.lg, color = c.fg, weight = HzType.semibold, maxLines = 1)
                if (modified) HzBadge("Modified", tone = HzTone.Warning, size = HzBadgeSize.Sm)
            }
            Column(
                Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(start = 24.dp, end = 24.dp, top = 8.dp, bottom = 24.dp),
                content = content,
            )
            Row(
                Modifier.testTag(HzSettingsTags.Footer).fillMaxWidth().height(56.dp)
                    .drawBehind { drawRect(c.line, Offset.Zero, Size(size.width, 1.dp.toPx())) }
                    .padding(horizontal = 24.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (footer != null) {
                    footer()
                } else {
                    HzButton("Cancel", onCancel, variant = HzButtonVariant.Ghost)
                    HzButton("Apply", onApply, enabled = modified)
                    HzButton("OK", onOk, variant = HzButtonVariant.Primary)
                }
            }
        }
    }
}

private fun settingsTitle(path: List<String>, muted: androidx.compose.ui.graphics.Color, subtle: androidx.compose.ui.graphics.Color): AnnotatedString =
    buildAnnotatedString {
        path.forEachIndexed { i, part ->
            if (i > 0) withStyle(SpanStyle(brush = hzTextBrush(subtle))) { append(" › ") }
            if (i < path.lastIndex) withStyle(SpanStyle(brush = hzTextBrush(muted))) { append(part) } else append(part)
        }
    }

// ---------------------------------------------------------------------------------------------------------------
// Parameter panel
// ---------------------------------------------------------------------------------------------------------------

/** One slider of an [HzParameterPanel] (web `ParameterField`). */
data class HzParameterField(
    val id: String,
    val label: String,
    val min: Float,
    val max: Float,
    val step: Float,
    val value: Float,
    val hint: String? = null,
    val format: (Float) -> String = ::hzSliderFormat,
)

/** One switch of an [HzParameterPanel]. */
data class HzParameterOption(val id: String, val label: String, val checked: Boolean)

/**
 * Generation settings (web `ai/ParameterPanel.tsx`): an [HzCard] whose title row has a sliders icon and [title] and a
 * ghost Reset; a slider per field (the label `base` medium with its hint `sm` muted at the end, the slider and its 80
 * wide value below, 6 apart; fields 16 apart), then the [options] as small switches 10 apart under a hairline (14
 * above them). Edits show at once and go to [onChange]; Reset returns every value to the props.
 */
@Composable
fun HzParameterPanel(
    fields: List<HzParameterField>,
    modifier: Modifier = Modifier,
    options: List<HzParameterOption> = emptyList(),
    title: String = "Generation",
    onChange: (String, Any) -> Unit = { _, _ -> },
    onReset: () -> Unit = {},
) {
    val c = HzTheme.colors
    val numbers = remember { mutableStateMapOf<String, Float>() }
    val flags = remember { mutableStateMapOf<String, Boolean>() }
    HzCard(
        modifier,
        header = {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.Top) {
                Row(Modifier.weight(1f), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                    HzIcon(HzIcons.Sliders, size = 16.dp, color = c.fgMuted)
                    HzText(title, step = HzType.md, color = c.fg, weight = HzType.semibold, maxLines = 1)
                }
                HzButton("Reset", { numbers.clear(); flags.clear(); onReset() }, variant = HzButtonVariant.Ghost, size = HzSize.Sm, leading = { HzIcon(HzIcons.Undo) })
            }
        },
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
            for (f in fields) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        HzText(f.label, Modifier.alignBy(FirstBaseline), HzType.base, c.fg, HzType.medium, maxLines = 1)
                        Spacer(Modifier.weight(1f))
                        if (f.hint != null) HzText(f.hint, Modifier.alignBy(FirstBaseline), HzType.sm, c.fgMuted, maxLines = 1)
                    }
                    HzSlider(
                        listOf(numbers[f.id] ?: f.value),
                        { numbers[f.id] = it.first(); onChange(f.id, it.first()) },
                        Modifier.fillMaxWidth(), min = f.min, max = f.max, step = f.step, format = f.format, valueWidth = 80.dp,
                        contentDescription = f.label,
                    )
                }
            }
            if (options.isNotEmpty()) {
                Column(
                    Modifier.fillMaxWidth().drawBehind { drawRect(c.line, Offset.Zero, Size(size.width, 1.dp.toPx())) }.padding(top = 14.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    for (o in options) {
                        HzSwitch(flags[o.id] ?: o.checked, { flags[o.id] = it; onChange(o.id, it) }, label = o.label, size = HzSwitchSize.Sm)
                    }
                }
            }
        }
    }
}
