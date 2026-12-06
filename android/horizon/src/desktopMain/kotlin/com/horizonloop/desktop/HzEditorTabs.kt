package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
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
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/**
 * One open file of [HzEditorTabs] (web `EditorTab`): [kind] picks the file icon (from the label's extension when
 * null); [dirty] shows a 6px dot that turns into the close button on hover; [pinned] tabs show a pin and cannot be
 * closed; [preview] tabs (opened by a single click) are italic.
 */
data class HzEditorTab(
    val id: String,
    val label: String,
    val kind: HzFileKind? = null,
    val dirty: Boolean = false,
    val pinned: Boolean = false,
    val preview: Boolean = false,
)

/** Test tags of the editor tab strip. */
object HzEditorTabsTags {
    const val Strip = "hz-editor-tabs"
    const val Tab = "hz-editor-tab"
    const val Close = "hz-editor-tab-close"
}

private val FADE = 20.dp

/**
 * The open-files strip above the editor (web `shell/EditorTabs.tsx`): 40 high, 6 side padding; the tabs (30 high,
 * `rounded-hz-control`, 12 left and 28 right padding, icon and label 7 apart, `base`) sit 2 apart in a horizontal
 * scroller that fades its clipped ends over 20px, and [actions] follow it. The active tab is the raised keycap, the
 * others `fg-muted` (hover `hover-2` and `fg`). A 16px slot 6 from a tab's end holds the pin, the dirty dot or the
 * close button (shown on hover and focus, and on the active tab unless it is dirty).
 *
 * [active] is controlled when not null, else it starts at [defaultActive] (the first tab). Activating a tab scrolls
 * it into view. Keys (one tab stop, roving): Left and Right move focus (wrapping), Home and End jump, Enter or Space
 * activate, Delete, Backspace or Ctrl/Cmd+W close the focused tab ([onClose]; pinned tabs stay) and focus moves to
 * the next tab (the previous one when the last closed).
 */
@Composable
fun HzEditorTabs(
    tabs: List<HzEditorTab>,
    modifier: Modifier = Modifier,
    active: String? = null,
    defaultActive: String? = null,
    onActiveChange: (String) -> Unit = {},
    onClose: ((String) -> Unit)? = null,
    actions: (@Composable RowScope.() -> Unit)? = null,
) {
    var own by remember { mutableStateOf(defaultActive ?: tabs.firstOrNull()?.id.orEmpty()) }
    val current = active ?: own
    val select = { id: String ->
        if (active == null) own = id
        if (id != current) onActiveChange(id)
    }
    val ids = tabs.map { it.id }
    val roving = remember { HzRoving() }
    HzRovingEffect(roving)
    val tabStop = listOf(roving.focusId, current).firstOrNull { it != null && it in ids } ?: ids.firstOrNull()

    fun close(id: String) {
        val tab = tabs.firstOrNull { it.id == id } ?: return
        if (tab.pinned || onClose == null) return
        val i = ids.indexOf(id)
        val next = ids.getOrNull(i + 1) ?: ids.getOrNull(i - 1)
        onClose(id)
        if (next != null) roving.focus(next)
    }

    val keys = Modifier.onPreviewKeyEvent { e ->
        if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
        val at = roving.focusId?.takeIf { it in ids } ?: return@onPreviewKeyEvent false
        val i = ids.indexOf(at)
        if (e.key == Key.W && (e.isCtrlPressed || e.isMetaPressed)) {
            close(at)
            return@onPreviewKeyEvent true
        }
        if (!e.plainDown()) return@onPreviewKeyEvent false
        when (e.key) {
            Key.DirectionRight -> roving.focus(ids[(i + 1) % ids.size])
            Key.DirectionLeft -> roving.focus(ids[(i - 1 + ids.size) % ids.size])
            Key.MoveHome -> roving.focus(ids.first())
            Key.MoveEnd -> roving.focus(ids.last())
            Key.Delete, Key.Backspace -> close(at)
            else -> return@onPreviewKeyEvent false
        }
        true
    }

    val scroll = rememberScrollState()
    val c = HzTheme.colors
    Row(
        modifier.testTag(HzEditorTabsTags.Strip).fillMaxWidth().height(40.dp).padding(horizontal = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.weight(1f)
                .graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)
                .drawWithContent {
                    drawContent()
                    val l = if (scroll.value > 1) FADE.toPx() else 0f
                    val r = if (scroll.value < scroll.maxValue - 1) FADE.toPx() else 0f
                    if (l == 0f && r == 0f) return@drawWithContent
                    val w = size.width
                    val stops = buildList {
                        add(0f to if (l > 0f) Color.Transparent else Color.Black)
                        if (l > 0f) add(l / w to Color.Black)
                        if (r > 0f) add((w - r) / w to Color.Black)
                        add(1f to if (r > 0f) Color.Transparent else Color.Black)
                    }
                    drawRect(Brush.horizontalGradient(*stops.toTypedArray()), blendMode = BlendMode.DstIn)
                },
        ) {
            Row(
                Modifier.horizontalScroll(scroll).then(keys).semantics { contentDescription = "Open files" },
                horizontalArrangement = Arrangement.spacedBy(2.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                for (tab in tabs) {
                    HzEditorTabView(
                        tab, tab.id == current, tab.id == tabStop, roving,
                        onSelect = { select(tab.id) },
                        onClose = if (onClose != null && !tab.pinned) ({ close(tab.id) }) else null,
                    )
                }
            }
        }
        if (actions != null) {
            Row(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically) { actions() }
        }
    }
}

@Composable
private fun HzEditorTabView(
    tab: HzEditorTab,
    selected: Boolean,
    tabStop: Boolean,
    roving: HzRoving,
    onSelect: () -> Unit,
    onClose: (() -> Unit)?,
) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    var focused by remember { mutableStateOf(false) }
    val group = look.hovered || focused
    val shape = RoundedCornerShape(HzTheme.radius.control)
    val reveal = remember { BringIntoViewRequester() }
    LaunchedEffect(selected) { if (selected) runCatching { reveal.bringIntoView() } }
    val fg = if (selected || look.hovered) c.fg else c.fgMuted
    Box(contentAlignment = Alignment.CenterEnd) {
        Row(
            Modifier
                .testTag(HzEditorTabsTags.Tab)
                .bringIntoViewRequester(reveal)
                .height(30.dp)
                .hzFocusRing(look.focused, shape, c.focusRing)
                .hzDepth(
                    if (selected) HzTheme.shadows.key else emptyList(), shape,
                    when {
                        selected -> HzTheme.gradients.key.brush()
                        look.hovered -> SolidColor(c.hover2)
                        else -> null
                    },
                )
                .focusRequester(roving.requester(tab.id))
                .focusProperties { canFocus = tabStop }
                .onFocusChanged {
                    focused = it.isFocused
                    if (it.isFocused) roving.focusId = tab.id
                }
                .clickable(source, indication = null, role = Role.Tab) {
                    roving.focusId = tab.id
                    onSelect()
                }
                .semantics {
                    this.selected = selected
                    if (tab.dirty) stateDescription = "unsaved changes"
                }
                .padding(start = 12.dp, end = 28.dp),
            horizontalArrangement = Arrangement.spacedBy(7.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzFileIcon(tab.kind ?: hzFileKindFromName(tab.label), Modifier.testTag(HzTags.Item), size = 14.dp)
            val style = hzTextStyle(HzType.base, color = fg).copy(fontStyle = if (tab.preview) FontStyle.Italic else FontStyle.Normal)
            BasicText(
                tab.label,
                Modifier.testTag(HzTags.Item).hzWebBaseline(style),
                style = style,
                maxLines = 1,
                softWrap = false,
                overflow = TextOverflow.Ellipsis,
            )
        }
        val slot = Modifier.padding(end = 6.dp).size(16.dp)
        when {
            tab.pinned -> Box(slot, contentAlignment = Alignment.Center) {
                HzIcon(HzIcons.Pin, size = 12.dp, color = c.fgSubtle)
            }
            tab.dirty && !group -> Box(slot, contentAlignment = Alignment.Center) {
                Box(Modifier.size(6.dp).background(c.fgSubtle, CircleShape))
            }
        }
        if (onClose != null) {
            val closeSource = remember { MutableInteractionSource() }
            val closeHovered by closeSource.collectIsHoveredAsState()
            val visible = group || (selected && !tab.dirty)
            Box(
                slot
                    .testTag(HzEditorTabsTags.Close)
                    .alpha(if (visible) 1f else 0f)
                    .background(if (closeHovered) c.hover2 else Color.Transparent, RoundedCornerShape(HzTheme.radius.chip))
                    .hoverable(source)
                    .focusProperties { canFocus = false }
                    .clickable(closeSource, indication = null, onClick = onClose)
                    .semantics { contentDescription = "Close ${tab.label}" },
                contentAlignment = Alignment.Center,
            ) {
                HzIcon(HzIcons.Close, size = 12.dp, color = if (closeHovered) c.fg else c.fgSubtle)
            }
        }
    }
}
