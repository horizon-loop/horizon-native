package com.horizonloop.desktop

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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.focusProperties
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/**
 * One row of an [HzTrackList] (web `TrackItem`): a 16px [icon] (a subtle folder by default), the [label], a muted
 * [description] after it and a [trailing] hint at the end.
 */
data class HzTrackItem(
    val id: String,
    val label: String,
    val description: String? = null,
    val trailing: String? = null,
    val icon: HzIcon? = null,
    val disabled: Boolean = false,
)

/**
 * Selectable list whose hover and focus highlight is one raised keycap gliding between rows (web `data/TrackList.tsx`):
 * rows `h-hz-list-row` (`h-hz-row` when [dense]), key radius, 10 padding and gap, `text-md`; the description `sm`
 * subtle, the trailing hint `xs` subtle at the end; the selected row is `selected`; disabled rows fade to 45%.
 *
 * Selection is controlled ([value]) or not ([defaultValue]). Roving focus (one tab stop on the selected row):
 * Up/Down/Home/End move over enabled rows, Space selects, Enter selects and activates ([onActivate]); click selects,
 * double click activates. [highlighted] pins the glide highlight while nothing is hovered (mocks, screenshots).
 */
@Composable
fun HzTrackList(
    items: List<HzTrackItem>,
    modifier: Modifier = Modifier,
    value: String? = null,
    defaultValue: String? = null,
    onValueChange: (String) -> Unit = {},
    onActivate: (String) -> Unit = {},
    dense: Boolean = false,
    highlighted: String? = null,
    label: String = "List",
) {
    var own by remember { mutableStateOf(defaultValue) }
    val sel = value ?: own
    val setSel = { id: String -> if (value == null) own = id; onValueChange(id) }
    val enabledIds = items.filter { !it.disabled }.map { it.id }
    val roving = remember { HzRoving() }
    val glide = remember { HzGlide() }
    val tabId = listOf(roving.focusId, sel).firstOrNull { it != null && it in enabledIds } ?: enabledIds.firstOrNull()
    HzRovingEffect(roving)
    val key = RoundedCornerShape(HzTheme.radius.key)
    val c = HzTheme.colors
    Box(
        modifier
            .semantics { contentDescription = label }
            .onPreviewKeyEvent { e ->
                if (!e.plainDown()) return@onPreviewKeyEvent false
                val cur = enabledIds.indexOf(roving.focusId ?: tabId)
                if (cur < 0) return@onPreviewKeyEvent false
                when (e.key) {
                    Key.DirectionDown -> roving.focus(enabledIds[minOf(enabledIds.lastIndex, cur + 1)])
                    Key.DirectionUp -> roving.focus(enabledIds[maxOf(0, cur - 1)])
                    Key.MoveHome -> roving.focus(enabledIds.first())
                    Key.MoveEnd -> roving.focus(enabledIds.last())
                    Key.Spacebar -> setSel(enabledIds[cur])
                    Key.Enter, Key.NumPadEnter -> { setSel(enabledIds[cur]); onActivate(enabledIds[cur]) }
                    else -> return@onPreviewKeyEvent false
                }
                true
            }
            .hzGlideContainer(glide),
    ) {
        HzGlideHighlight(glide, key, highlighted)
        Column(Modifier.fillMaxWidth()) {
            for (it in items) androidx.compose.runtime.key(it.id) {
                HzGlideRowLifecycle(glide, it.id)
                val source = remember { MutableInteractionSource() }
                val focused by source.collectIsFocusedAsState()
                val lastClick = remember { longArrayOf(0L) }
                val on = sel == it.id
                Row(
                    Modifier
                        .testTag(HzTags.Key)
                        .fillMaxWidth()
                        .height(if (dense) HzTheme.sizes.row else HzTheme.sizes.listRow)
                        .hzOpacity(if (it.disabled) 0.45f else 1f)
                        .hzFocusRing(focused, key, c.focusRing)
                        .then(if (on) Modifier.background(c.selected, key) else Modifier)
                        .hzGlideRow(glide, it.id, !it.disabled)
                        .focusRequester(roving.requester(it.id))
                        .focusProperties { canFocus = !it.disabled && it.id == tabId }
                        .onFocusChanged { f -> if (f.isFocused) roving.focusId = it.id }
                        .hzCursor(if (it.disabled) HzCursor.NotAllowed else HzCursor.Default)
                        .clickable(source, indication = null, enabled = !it.disabled) {
                            val now = System.currentTimeMillis()
                            val double = now - lastClick[0] < 500
                            lastClick[0] = if (double) 0L else now
                            roving.focusId = it.id
                            setSel(it.id)
                            if (double) onActivate(it.id)
                        }
                        .semantics {
                            selected = on
                            if (it.disabled) disabled()
                        }
                        .padding(horizontal = 10.dp),
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    HzIcon(it.icon ?: HzIcons.Folder, Modifier.testTag(HzTags.Item), 16.dp, c.fgSubtle)
                    HzText(it.label, Modifier.testTag(HzTags.Item), HzType.md, c.fg, maxLines = 1)
                    if (it.description != null) {
                        HzText(it.description, Modifier.weight(1f).testTag(HzTags.Item), HzType.sm, c.fgSubtle, maxLines = 1)
                    } else {
                        Spacer(Modifier.weight(1f))
                    }
                    if (it.trailing != null) HzText(it.trailing, Modifier.testTag(HzTags.Item), HzType.xs, c.fgSubtle, maxLines = 1)
                }
            }
        }
    }
}
