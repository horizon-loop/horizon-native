package com.horizonloop.a2ui.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.a2ui.A2uiComponentScope
import com.horizonloop.a2ui.A2uiView
import com.horizonloop.a2ui.HzChild
import com.horizonloop.a2ui.HzProps
import com.horizonloop.desktop.HzBadge
import com.horizonloop.desktop.HzBadgeSize
import com.horizonloop.desktop.HzButton
import com.horizonloop.desktop.HzButtonVariant
import com.horizonloop.desktop.HzCaps
import com.horizonloop.desktop.HzCard
import com.horizonloop.desktop.HzCardPadding
import com.horizonloop.desktop.HzColumn
import com.horizonloop.desktop.HzColumnAlign
import com.horizonloop.desktop.HzDataGrid
import com.horizonloop.desktop.HzDeltaPill
import com.horizonloop.desktop.HzFileKind
import com.horizonloop.desktop.HzGridDensity
import com.horizonloop.desktop.HzIcon
import com.horizonloop.desktop.HzIconButton
import com.horizonloop.desktop.HzIcons
import com.horizonloop.desktop.HzInlineAlert
import com.horizonloop.desktop.HzProgressBar
import com.horizonloop.desktop.HzProgressSize
import com.horizonloop.desktop.HzProgressTone
import com.horizonloop.desktop.HzSize
import com.horizonloop.desktop.HzSort
import com.horizonloop.desktop.HzSparkline
import com.horizonloop.desktop.HzSpinner
import com.horizonloop.desktop.HzStat
import com.horizonloop.desktop.HzStatus
import com.horizonloop.desktop.HzStatusDot
import com.horizonloop.desktop.HzText
import com.horizonloop.desktop.HzTheme
import com.horizonloop.desktop.HzTone
import com.horizonloop.desktop.HzTree
import com.horizonloop.desktop.HzTreeNode
import com.horizonloop.desktop.HzTreeStatus
import com.horizonloop.desktop.HzType
import com.horizonloop.desktop.LocalHzContentColor
import com.horizonloop.desktop.hzFileKindFromName
import com.horizonloop.desktop.rememberHzDataGridState
import com.horizonloop.desktop.softTint
import com.horizonloop.desktop.tokens.HzDesktopTokens as T

// HorizonUI metrics, data, feedback and disclosure components drawn with Horizon Desktop: DeltaPill, Stat, Sparkline,
// ProgressBar, InlineAlert, Banner, EmptyState, ErrorCard, PropertyGrid, Timeline, Tree, ResourceTable, DataGrid,
// ProgressSteps, Accordion, Stepper. Props, defaults, two-way bindings and item metadata as the web renderer
// (packages/a2ui/src/views.tsx).

private fun view(v: A2uiView): A2uiView = v

internal object DesktopData {
    val views: Map<String, A2uiView> = mapOf(
        "DeltaPill" to view { p, m -> DeltaPillView(p, m) },
        "Stat" to view { p, m -> StatView(p, m) },
        "Sparkline" to view { p, m -> SparklineView(p, m) },
        "ProgressBar" to view { p, m -> ProgressBarView(p, m) },
        "InlineAlert" to view { p, m -> InlineAlertView(p, m) },
        "Banner" to view { p, m -> BannerView(p, m) },
        "EmptyState" to view { p, m -> EmptyStateView(p, m) },
        "ErrorCard" to view { p, m -> ErrorCardView(p, m) },
        "PropertyGrid" to view { p, m -> PropertyGridView(p, m) },
        "Timeline" to view { p, m -> TimelineView(p, m) },
        "Tree" to view { p, m -> TreeView(p, m) },
        "ResourceTable" to view { p, m -> ResourceTableView(p, m) },
        "DataGrid" to view { p, m -> DataGridView(p, m) },
        "ProgressSteps" to view { p, m -> ProgressStepsView(p, m) },
        "Accordion" to view { p, m -> AccordionView(p, m) },
        "Stepper" to view { p, m -> StepperView(p, m) },
    )

    val substitutes: Map<String, String> = mapOf(
        "PropertyGrid" to "key / value rows on the list-row metric under HzCaps group headers (collapsible), composed from tokens",
        "Timeline" to "status marks on a 1px line-token rail with title, mono time and description, composed from tokens",
        "ResourceTable" to "HzDataGrid (compact) with an HzStatusDot status column",
        "Banner" to "a tone-tinted, ringed strip with the action and an HzIconButton dismiss",
        "ProgressSteps" to "numbered nodes and success-filled connectors composed from tokens (HzSpinner on the active step)",
        "EmptyState" to "a centred hover-2 icon tile, title, description and the actions",
        "ErrorCard" to "HzCard with a danger title, a collapsible stack trace well and small HzButtons",
        "Accordion" to "disclosure rows composed from tokens (plain: a hairline under each; card: an HzCard per item)",
        "Stepper" to "ProgressSteps-style nodes, a hover-2 step panel and Back (ghost) / Next / Finish HzButtons",
    )
}

/* ------------------------------------------------------------------------------------------------ helpers */

private typealias Obj = Map<String, Any?>

@Suppress("UNCHECKED_CAST")
private fun Any?.objs(): List<Obj> = (this as? List<*>)?.mapNotNull { it as? Obj }.orEmpty()

private fun Obj.objs(key: String): List<Obj> = this[key].objs()

/** Display text of a plain value (numbers in their shortest form). */
private fun show(v: Any?): String? = when (v) {
    null -> null
    is String -> v
    is Double -> if (v % 1.0 == 0.0 && kotlin.math.abs(v) < 1e15) v.toLong().toString() else v.toString()
    else -> v.toString()
}

private fun Obj.str(key: String): String? = show(this[key])

private fun Obj.flag(key: String): Boolean = this[key] == true

private fun Obj.num(key: String): Double? = (this[key] as? Number)?.toDouble()

private fun floats(list: List<Any?>): List<Float> = list.mapNotNull { (it as? Number)?.toFloat() }

/** The HorizonUI tone names (`accent`, `danger`, `ai`, `warning`, `success`, `neutral`, `info`). */
private fun tone(name: String?): HzTone? = when (name) {
    "accent" -> HzTone.Accent
    "danger" -> HzTone.Danger
    "ai" -> HzTone.Ai
    "warning" -> HzTone.Warning
    "success" -> HzTone.Success
    "neutral" -> HzTone.Neutral
    "info" -> HzTone.Info
    else -> null
}

/** A named icon ([a2uiHzIcon]); nothing when the icon table does not know the name. */
@Composable
private fun NamedIcon(name: String?, size: Dp, color: Color = LocalHzContentColor.current, modifier: Modifier = Modifier) {
    a2uiHzIcon(name)?.let { HzIcon(it, modifier, size, color) }
}

private fun toneIcon(tone: HzTone): HzIcon = when (tone) {
    HzTone.Success -> HzIcons.Success
    HzTone.Warning -> HzIcons.Warning
    HzTone.Danger -> HzIcons.Error
    HzTone.Ai -> HzIcons.Sparkles
    else -> HzIcons.Info
}

/** A step / event status mark: check (done), spinner (active), cross (error), warning, or an empty ring. */
@Composable
private fun StatusMark(status: String?, size: Dp = 16.dp) {
    val c = HzTheme.colors
    when (status) {
        "done", "ok", "success" -> HzIcon(HzIcons.Success, size = size, color = c.success)
        "active", "running", "syncing" -> HzSpinner(Modifier.size(size), size = size, color = c.accent)
        "error", "failed" -> HzIcon(HzIcons.Error, size = size, color = c.danger)
        "warning" -> HzIcon(HzIcons.Warning, size = size, color = c.warning)
        else -> Box(Modifier.size(size), contentAlignment = Alignment.Center) {
            Box(Modifier.size(size - 4.dp).border(1.5.dp, c.lineStrong, CircleShape))
        }
    }
}

/* ------------------------------------------------------------------------------------------------ metrics */

@Composable
private fun DeltaPillView(p: HzProps, modifier: Modifier) {
    HzDeltaPill((p.number("delta") ?: 0.0).toFloat(), modifier, value = p.string("value") ?: "", tone = tone(p.string("tone")))
}

@Composable
private fun StatView(p: HzProps, modifier: Modifier) {
    HzStat(
        label = p.string("label") ?: "",
        value = p.string("value") ?: "",
        modifier = modifier,
        delta = p.number("delta")?.toFloat(),
        unit = p.string("unit"),
        spark = floats(p.list("spark")),
        tone = tone(p.string("tone")),
        icon = a2uiHzIcon(p.string("icon")),
    )
}

@Composable
private fun SparklineView(p: HzProps, modifier: Modifier) {
    HzSparkline(
        floats(p.list("data")),
        modifier,
        tone = tone(p.string("tone")) ?: HzTone.Accent,
        height = (p.number("height") ?: 32.0).dp,
        area = p.bool("area") ?: true,
    )
}

/* ------------------------------------------------------------------------------------------------ feedback */

@Composable
private fun ProgressBarView(p: HzProps, modifier: Modifier) {
    val tone = when (p.string("tone")) {
        "ink" -> HzProgressTone.Ink
        "accent" -> HzProgressTone.Accent
        "success" -> HzProgressTone.Success
        "warning" -> HzProgressTone.Warning
        "danger" -> HzProgressTone.Danger
        "ai" -> HzProgressTone.Ai
        else -> null
    }
    val size = when (p.string("size")) {
        "xs" -> HzProgressSize.Xs
        "md" -> HzProgressSize.Md
        else -> HzProgressSize.Sm
    }
    val label = p.string("label")
    HzProgressBar(
        value = if (p.bool("indeterminate") == true) null else (p.number("value") ?: 0.0).toFloat(),
        modifier = modifier.fillMaxWidth(),
        max = (p.number("max") ?: 100.0).toFloat(),
        tone = tone,
        size = size,
        label = label,
        showValue = p.bool("showValue") ?: true,
        contentDescription = label ?: "Progress",
    )
}

/** Title (semibold) over the text, in the tone's text colour; the text muted under a title. */
@Composable
private fun AlertText(title: String?, text: String?, fg: Color, modifier: Modifier = Modifier) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(2.dp)) {
        title?.let { HzText(it, step = HzType.base, color = fg, weight = HzType.semibold) }
        text?.let { HzText(it, step = HzType.sm, color = if (title == null) fg else HzTheme.colors.fgMuted) }
    }
}

/** InlineAlert: HzInlineAlert; the text in the alert's `base` size and tone colour, as the web's (`text-hz-base`). */
@Composable
private fun InlineAlertView(p: HzProps, modifier: Modifier) {
    val text = p.string("text")
    HzInlineAlert(tone(p.string("tone")) ?: HzTone.Info, p.string("title"), modifier, icon = a2uiHzIcon(p.string("icon"))) {
        text?.let { HzText(it, step = HzType.base, color = LocalHzContentColor.current) }
    }
}

@Composable
private fun A2uiComponentScope.BannerView(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val t = tone(p.string("tone")) ?: HzTone.Info
    val shape = RoundedCornerShape(HzTheme.radius.card)
    val ring = if (t == HzTone.Neutral) c.line else t.hue(c).copy(alpha = 0.25f)
    val fg = t.onTint(c)
    Row(
        modifier
            .fillMaxWidth()
            .background(t.softTint(c), shape)
            .border(1.dp, ring, shape)
            .padding(start = 14.dp, end = if (p.hasAction("onDismiss")) 6.dp else 14.dp, top = 8.dp, bottom = 8.dp)
            .heightIn(min = 28.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzIcon(toneIcon(t), size = 16.dp, color = if (t == HzTone.Ai) c.ai2 else fg)
        AlertText(p.string("title"), p.string("text"), fg, Modifier.weight(1f))
        p.child("action")?.let { HzChild(it) }
        if (p.hasAction("onDismiss")) {
            HzIconButton(HzIcons.Close, "Dismiss", onClick = { p.perform("onDismiss") }, size = HzSize.Sm)
        }
    }
}

@Composable
private fun A2uiComponentScope.EmptyStateView(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val small = p.string("size") == "sm"
    Column(
        modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = if (small) 24.dp else 48.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(
            Modifier.size(if (small) 40.dp else 48.dp).background(c.hover2, RoundedCornerShape(HzTheme.radius.card)),
            contentAlignment = Alignment.Center,
        ) {
            NamedIcon(p.string("icon") ?: "Inbox", 20.dp, c.fgMuted)
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
            HzText(p.string("title") ?: "", step = if (small) HzType.md else HzType.lg, color = c.fg, weight = HzType.semibold, align = TextAlign.Center)
            p.string("description")?.let { HzText(it, step = HzType.sm, color = c.fgMuted, align = TextAlign.Center) }
        }
        p.child("actions")?.let { HzChild(it, Modifier.padding(top = 4.dp)) }
    }
}

@Composable
private fun ErrorCardView(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val stack = p.string("stack")?.takeIf { it.isNotEmpty() }
    val message = p.string("message")
    var showsStack by remember { mutableStateOf(false) }
    @Suppress("DEPRECATION")
    val clipboard = LocalClipboardManager.current
    HzCard(modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                HzIcon(HzIcons.Error, Modifier.padding(top = 2.dp), 16.dp, c.danger)
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    HzText(p.string("title") ?: "Something went wrong", step = HzType.md, color = c.dangerFg, weight = HzType.semibold)
                    message?.let { HzText(it, step = HzType.sm, color = c.fgMuted) }
                }
            }
            if (stack != null) {
                HzButton(
                    if (showsStack) "Hide details" else "Show details",
                    onClick = { showsStack = !showsStack },
                    variant = HzButtonVariant.Ghost,
                    size = HzSize.Sm,
                    leading = { HzIcon(if (showsStack) HzIcons.ChevronDown else HzIcons.ChevronRight, size = 14.dp) },
                )
                if (showsStack) {
                    HzText(
                        stack,
                        Modifier.fillMaxWidth().background(c.well, RoundedCornerShape(HzTheme.radius.field)).padding(12.dp),
                        step = HzType.sm,
                        color = c.fg,
                        mono = true,
                        maxLines = 12,
                    )
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (p.hasAction("onRetry")) {
                    HzButton(
                        "Retry",
                        onClick = { p.perform("onRetry") },
                        size = HzSize.Sm,
                        leading = { HzIcon(HzIcons.Refresh, size = 14.dp) },
                    )
                }
                if (p.hasAction("onReport")) {
                    HzButton("Report", onClick = { p.perform("onReport") }, variant = HzButtonVariant.Ghost, size = HzSize.Sm)
                }
                if (stack != null) {
                    HzButton(
                        "Copy",
                        onClick = { clipboard.setText(AnnotatedString(listOfNotNull(message, stack).joinToString("\n"))) },
                        variant = HzButtonVariant.Ghost,
                        size = HzSize.Sm,
                        leading = { HzIcon(HzIcons.Copy, size = 14.dp) },
                    )
                }
            }
        }
    }
}

/* ------------------------------------------------------------------------------------------------ data */

@Composable
private fun PropertyGridView(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val groups = p.list("rows").objs().groupBy { it.str("group") ?: "" }
    val collapsible = p.bool("collapsibleGroups") == true
    var folded by remember { mutableStateOf(emptySet<String>()) }
    Column(modifier.fillMaxWidth()) {
        for ((name, rows) in groups) {
            if (name.isNotEmpty()) {
                val isFolded = name in folded
                Row(
                    Modifier
                        .fillMaxWidth()
                        .height(HzTheme.sizes.row)
                        .then(
                            if (collapsible) {
                                Modifier
                                    .semantics { contentDescription = name + if (isFolded) ", collapsed" else ", expanded" }
                                    .clickable(role = Role.Button) { folded = if (isFolded) folded - name else folded + name }
                            } else {
                                Modifier
                            },
                        ),
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (collapsible) HzIcon(if (isFolded) HzIcons.ChevronRight else HzIcons.ChevronDown, size = 12.dp, color = c.fgSubtle)
                    HzCaps(name)
                }
            }
            if (name !in folded) {
                rows.forEachIndexed { i, row ->
                    if (i > 0) Box(Modifier.fillMaxWidth().height(1.dp).background(c.lineSoft))
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = HzTheme.sizes.listRow).padding(vertical = 6.dp),
                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        HzText(row.str("key") ?: "", Modifier.width(140.dp), step = HzType.sm, color = c.fgMuted, maxLines = 1)
                        HzText(row.str("value") ?: "", Modifier.weight(1f), step = HzType.sm, color = c.fg, mono = row.flag("mono"))
                    }
                }
            }
        }
    }
}

@Composable
private fun TimelineView(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val items = p.list("items").objs()
    Column(modifier.fillMaxWidth()) {
        items.forEachIndexed { index, item ->
            val last = index == items.lastIndex
            Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(Modifier.fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Box(Modifier.size(20.dp), contentAlignment = Alignment.Center) {
                        val icon = item.str("icon")
                        if (icon != null) {
                            Box(Modifier.size(20.dp).background(c.hover2, CircleShape), contentAlignment = Alignment.Center) {
                                NamedIcon(icon, 12.dp, c.fgMuted)
                            }
                        } else {
                            StatusMark(item.str("status"))
                        }
                    }
                    if (!last) Box(Modifier.width(1.dp).weight(1f).background(c.line))
                }
                Column(Modifier.weight(1f).padding(bottom = if (last) 0.dp else 16.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                        HzText(item.str("title") ?: "", Modifier.weight(1f), step = HzType.base, color = c.fg, weight = HzType.medium)
                        item.str("time")?.let { HzText(it, step = HzType.xs, color = c.fgSubtle, mono = true, maxLines = 1) }
                    }
                    item.str("description")?.let { HzText(it, step = HzType.sm, color = c.fgMuted) }
                }
            }
        }
    }
}

private val treeStatuses = mapOf(
    "modified" to HzTreeStatus.Modified, "added" to HzTreeStatus.Added, "deleted" to HzTreeStatus.Deleted,
    "conflict" to HzTreeStatus.Conflict, "ignored" to HzTreeStatus.Ignored,
)

/** A node's `kind` (`folder`, `ts`, `source-folder`, ...) as an [HzFileKind]; from the label when absent. */
private fun fileKind(kind: String?, label: String, folder: Boolean): HzFileKind {
    val k = kind?.replace("-", "")
    return HzFileKind.entries.firstOrNull { it.name.equals(k, ignoreCase = true) }
        ?: if (folder) HzFileKind.Folder else hzFileKindFromName(label)
}

private fun treeNodes(items: List<Obj>): List<HzTreeNode> = items.map { n ->
    val id = n.str("id") ?: ""
    val label = n.str("label") ?: id
    val children = treeNodes(n.objs("children"))
    val badge = n.str("badge")
    HzTreeNode(
        id = id,
        label = label,
        kind = fileKind(n.str("kind"), label, children.isNotEmpty()),
        icon = a2uiHzIcon(n.str("icon")),
        children = children,
        status = treeStatuses[n.str("status")] ?: HzTreeStatus.None,
        meta = n.str("meta"),
        badge = badge?.let { { HzBadge(it, tone = HzTone.Neutral, size = HzBadgeSize.Sm) } },
        disabled = n.flag("disabled"),
    )
}

@Composable
private fun TreeView(p: HzProps, modifier: Modifier) {
    val select = p.writer("selected")
    val activates = p.hasAction("onActivate")
    HzTree(
        nodes = treeNodes(p.list("nodes").objs()),
        modifier = modifier.fillMaxWidth(),
        defaultExpanded = p.stringList("expanded").orEmpty().toSet(),
        selected = p.string("selected") ?: "",
        onSelectedChange = { select(it) },
        onActivate = { node -> if (activates) p.perform("onActivate", mapOf("nodeId" to node.id)) },
        indentGuides = p.bool("indentGuides") ?: true,
    )
}

private fun cellValue(v: Any?): Any? = if (v is Double && v % 1.0 == 0.0 && kotlin.math.abs(v) < 1e15) v.toLong() else v

private fun resourceStatus(status: String?): HzStatus = when (status) {
    "syncing" -> HzStatus.Syncing
    "warning" -> HzStatus.Warning
    "error" -> HzStatus.Error
    else -> HzStatus.Success
}

private val resourceLabels = mapOf("ok" to "OK", "syncing" to "Syncing", "warning" to "Warning", "error" to "Error")

@Composable
private fun ResourceTableView(p: HzProps, modifier: Modifier) {
    val rows = p.list("rows").objs()
    val columns = remember {
        listOf(
            HzColumn<Obj>("name", "Name", sortable = true, value = { it.str("name") }),
            HzColumn("type", "Type", sortable = true, mono = true, value = { it.str("type") }),
            HzColumn(
                "status", "Status", sortable = true, value = { it.str("status") },
                render = { row ->
                    val status = row.str("status") ?: "ok"
                    HzStatusDot(resourceStatus(status), label = resourceLabels[status] ?: status)
                },
            ),
            HzColumn("updated", "Updated", value = { it.str("updated") }),
            HzColumn("size", "Size", align = HzColumnAlign.End, mono = true, value = { it.str("size") }),
        )
    }
    HzDataGrid(
        rows = rows,
        columns = columns,
        rowId = { row -> row.str("id") ?: row.str("name") ?: rows.indexOf(row).toString() },
        modifier = modifier.fillMaxWidth(),
        density = HzGridDensity.Compact,
        label = "Resources",
    )
}

@Composable
private fun DataGridView(p: HzProps, modifier: Modifier) {
    val rows = p.list("rows").objs()
    val columns = p.list("columns").objs().map { col ->
        val key = col.str("key") ?: ""
        HzColumn<Obj>(
            key = key,
            header = col.str("header") ?: key,
            width = col.num("width")?.dp,
            minWidth = col.num("minWidth")?.dp,
            align = when (col.str("align")) {
                "right" -> HzColumnAlign.End
                "center" -> HzColumnAlign.Center
                else -> HzColumnAlign.Start
            },
            sortable = col.flag("sortable"),
            mono = col.flag("mono"),
            value = { cellValue(it[key]) },
        )
    }
    val initialSort = p.map("sort")?.let { s -> s.str("key")?.let { HzSort(it, descending = s.str("dir") == "desc") } }
    val selected = p.stringList("selected").orEmpty().toSet()
    val state = rememberHzDataGridState(initialSort, selected)
    // The bound selection follows the data model (the agent's or another view's change).
    SideEffect { if (state.selected != selected) state.selected = selected }
    val setSelected = p.writer("selected")
    val activates = p.hasAction("onRowActivate")
    HzDataGrid(
        rows = rows,
        columns = columns,
        rowId = { row -> row.str("id") ?: rows.indexOf(row).toString() },
        modifier = modifier.fillMaxWidth(),
        state = state,
        selectable = p.bool("selectable") == true,
        onSelectedChange = { ids -> setSelected(rows.mapNotNull { it.str("id") }.filter { it in ids }) },
        resizableColumns = p.bool("resizableColumns") == true,
        density = if (p.string("density") == "compact") HzGridDensity.Compact else HzGridDensity.Comfortable,
        maxHeight = p.number("maxHeight")?.dp,
        loading = p.bool("loading") == true,
        onRowActivate = { row -> if (activates) p.perform("onRowActivate", mapOf("rowId" to (row.str("id") ?: ""))) },
    )
}

/* ------------------------------------------------------------------------------------------------ steps */

/** A numbered step node: success with a check (done), accent ring with the spinner (active), danger cross, or number. */
@Composable
private fun StepNode(index: Int, status: String?, size: Dp = 24.dp) {
    val c = HzTheme.colors
    val desc = "Step ${index + 1}" + when (status) {
        "done" -> ", done"
        "active" -> ", current"
        "error" -> ", failed"
        else -> ""
    }
    val m = Modifier.size(size).semantics { contentDescription = desc }
    when (status) {
        "done" -> Box(m.background(c.success, CircleShape), contentAlignment = Alignment.Center) {
            HzIcon(HzIcons.Check, size = 14.dp, color = c.onFill)
        }
        "error" -> Box(m.background(c.danger, CircleShape), contentAlignment = Alignment.Center) {
            HzIcon(HzIcons.Close, size = 14.dp, color = c.onFill)
        }
        "active" -> Box(m.border(1.5.dp, c.accent, CircleShape), contentAlignment = Alignment.Center) {
            HzSpinner(size = 14.dp, color = c.accent)
        }
        "current" -> Box(m.background(c.ink, CircleShape), contentAlignment = Alignment.Center) {
            HzText("${index + 1}", step = HzType.xs, color = c.onInk, weight = HzType.semibold, mono = true, maxLines = 1)
        }
        else -> Box(m.background(c.hover2, CircleShape), contentAlignment = Alignment.Center) {
            HzText("${index + 1}", step = HzType.xs, color = c.fgMuted, weight = HzType.semibold, mono = true, maxLines = 1)
        }
    }
}

@Composable
private fun Connector(modifier: Modifier, done: Boolean) {
    val c = HzTheme.colors
    Box(modifier.background(if (done) c.success else c.line))
}

/** Step nodes joined by connectors with the labels under them (ProgressSteps horizontal, the Stepper header). */
@Composable
private fun HorizontalSteps(steps: List<Obj>, status: (Int) -> String?, modifier: Modifier) {
    val c = HzTheme.colors
    Row(modifier.fillMaxWidth()) {
        steps.forEachIndexed { index, step ->
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    Box(Modifier.weight(1f).height(1.5.dp)) { if (index > 0) Connector(Modifier.fillMaxWidth().height(1.5.dp), status(index - 1) == "done") }
                    StepNode(index, status(index))
                    Box(Modifier.weight(1f).height(1.5.dp)) { if (index < steps.lastIndex) Connector(Modifier.fillMaxWidth().height(1.5.dp), status(index) == "done") }
                }
                HzText(
                    step.str("label") ?: "",
                    Modifier.padding(horizontal = 2.dp),
                    step = HzType.sm,
                    color = if (status(index) == "pending" || status(index) == null) c.fgMuted else c.fg,
                    align = TextAlign.Center,
                )
            }
        }
    }
}

@Composable
private fun ProgressStepsView(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val steps = p.list("steps").objs()
    val status = { i: Int -> steps.getOrNull(i)?.str("status") }
    if (p.string("orientation") == "horizontal") {
        HorizontalSteps(steps, status, modifier)
        return
    }
    Column(modifier.fillMaxWidth()) {
        steps.forEachIndexed { index, step ->
            val last = index == steps.lastIndex
            Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Column(Modifier.fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    StepNode(index, status(index))
                    if (!last) Connector(Modifier.width(1.5.dp).weight(1f), status(index) == "done")
                }
                Column(Modifier.weight(1f).padding(top = 2.dp, bottom = if (last) 0.dp else 16.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    HzText(
                        step.str("label") ?: "",
                        step = HzType.base,
                        weight = HzType.medium,
                        color = if (status(index) == "pending") c.fgMuted else c.fg,
                    )
                    step.str("description")?.let { HzText(it, step = HzType.sm, color = c.fgMuted) }
                }
            }
        }
    }
}

/**
 * Accordion, as the web's (`overlays/Accordion.tsx`): `value` is the items open at first (the web's `defaultValue`;
 * opening and closing is view state, never written back); `type` multiple (default) or single (at most one open);
 * `variant` plain (default: rows with a hairline under each) or card (each item its own surface card, 8 apart). A
 * row is 40 high (12 / 8 padding): icon (16, `fg-muted`), title (base medium, one line), meta (sm `fg-subtle`) and a
 * chevron that turns over when open; hovered rows take `hover-2`. The content sits 12 in, 12 above the bottom, in
 * `md` `fg-muted`.
 */
@Composable
private fun A2uiComponentScope.AccordionView(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val items = p.list("items").objs()
    val card = p.string("variant") == "card"
    val single = p.string("type") == "single"
    var open by remember { mutableStateOf(p.stringList("value").orEmpty()) }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(if (card) 8.dp else 0.dp)) {
        items.forEachIndexed { index, item ->
            val value = item.str("value") ?: "$index"
            val isOpen = value in open
            val disabled = item.flag("disabled")
            val source = remember { MutableInteractionSource() }
            val hovered by source.collectIsHoveredAsState()
            val section: @Composable () -> Unit = {
                Column(Modifier.fillMaxWidth()) {
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .heightIn(min = 40.dp)
                            .background(if (hovered && !disabled) c.hover2 else Color.Transparent)
                            .semantics { contentDescription = (item.str("title") ?: "") + if (isOpen) ", expanded" else ", collapsed" }
                            .hoverable(source, enabled = !disabled)
                            .clickable(source, null, enabled = !disabled, role = Role.Button) {
                                open = if (isOpen) open - value else if (single) listOf(value) else open + value
                            }
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        item.str("icon")?.let { NamedIcon(it, 16.dp, c.fgMuted) }
                        HzText(
                            item.str("title") ?: "", Modifier.weight(1f), step = HzType.base, weight = HzType.medium,
                            color = if (disabled) c.fgDisabled else c.fg, maxLines = 1,
                        )
                        item.str("meta")?.let { HzText(it, step = HzType.sm, color = c.fgSubtle, maxLines = 1) }
                        HzIcon(HzIcons.ChevronDown, Modifier.rotate(if (isOpen) 180f else 0f), 16.dp, c.fgSubtle)
                    }
                    val content = item.str("content")
                    if (isOpen && content != null) {
                        CompositionLocalProvider(LocalHzContentColor provides c.fgMuted) {
                            HzChild(content, Modifier.padding(start = 12.dp, end = 12.dp, bottom = 12.dp))
                        }
                    }
                }
            }
            if (card) {
                HzCard(Modifier.fillMaxWidth(), padding = HzCardPadding.None) { section() }
            } else {
                Box(Modifier.fillMaxWidth().drawBehind { drawRect(c.line, Offset(0f, size.height - 1.dp.toPx()), Size(size.width, 1.dp.toPx())) }) {
                    section()
                }
            }
        }
    }
}

/**
 * Stepper, as the web's (`overlays/Stepper.tsx`): the step nodes, the current step's child (else its description, else
 * "Step n of m", `md` `fg-muted`) in a `hover-2` panel, then Back (ghost) and Next, or Finish on the last step: Finish
 * is always there and fires `onFinish` when the agent gave one (the web's button with no handler otherwise). The
 * current index writes back to a bound `current`.
 */
@Composable
private fun A2uiComponentScope.StepperView(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val steps = p.list("steps").objs()
    val children = p.children()
    val set = p.writer("current")
    val current = (p.number("current") ?: 0.0).toInt().coerceIn(0, (steps.size - 1).coerceAtLeast(0))
    fun move(index: Int) {
        if (index in steps.indices) set(index.toDouble())
    }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        HorizontalSteps(steps, { i -> if (i < current) "done" else if (i == current) "current" else "pending" }, Modifier)
        Box(Modifier.fillMaxWidth().background(c.hover2, RoundedCornerShape(HzTheme.radius.card)).padding(16.dp)) {
            val child = children.getOrNull(current)
            if (child != null) {
                HzChild(child)
            } else {
                HzText(steps.getOrNull(current)?.str("description") ?: "Step ${current + 1} of ${steps.size}", step = HzType.md, color = c.fgMuted)
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            HzButton("Back", onClick = { move(current - 1) }, variant = HzButtonVariant.Ghost, enabled = current > 0)
            Spacer(Modifier.weight(1f))
            if (current < steps.size - 1) {
                HzButton("Next", onClick = { move(current + 1) }, variant = HzButtonVariant.Primary)
            } else {
                HzButton("Finish", onClick = { p.perform("onFinish") }, variant = HzButtonVariant.Primary)
            }
        }
    }
}

