package com.horizonloop.a2ui.horizon

import androidx.compose.foundation.Image
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import com.horizonloop.a2ui.A2uiImages
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.a2ui.CheckMark
import com.horizonloop.a2ui.HzProps
import com.horizonloop.a2ui.NamedIcon
import com.horizonloop.mobile.HzChip
import com.horizonloop.mobile.HzIcon
import com.horizonloop.mobile.HzIcons
import com.horizonloop.mobile.HzRow
import com.horizonloop.mobile.HzSectionLabel
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.hzClickable
import com.horizonloop.mobile.tokens.HzDepth
import com.horizonloop.mobile.tokens.HzTokens

// HorizonUI labels, people, metrics and data views on the phone: Badge, Tag, ResourceChip, Avatar, AvatarStack,
// StatusPill, DeltaPill, Stat, Sparkline, PropertyGrid, Timeline, Tree, ResourceTable, DataGrid.

/** `Badge`: an `HzTag`-style tinted pill (soft), or solid / outline, with an optional icon. */
@Composable
internal fun Badge(p: HzProps, modifier: Modifier) {
    MobilePill(
        p.string("label") ?: "",
        modifier,
        tone = MobileTone.of(p.string("tone")),
        variant = p.string("variant") ?: "soft",
        icon = p.string("icon"),
    )
}

/** `Tag`: a neutral chip with a categorical dot or an icon, removable when `onRemove` is set. */
@Composable
internal fun Tag(p: HzProps, modifier: Modifier) {
    val label = p.string("label") ?: ""
    val color = p.string("color")?.let { categoryColor(it) }
    if (p.action("onRemove") != null) {
        Box(modifier) { MobileRemovableChip(label, dot = color, icon = p.string("icon")) { p.perform("onRemove") } }
    } else {
        MobilePill(label, modifier, icon = p.string("icon"), dot = color)
    }
}

/** The initials of a name ("Ada Lovelace" → "AL"). */
internal fun initials(name: String): String {
    val words = name.split(' ', '-', '_', '.').filter { it.isNotEmpty() }
    val letters = words.take(2).map { it.first() }
    return (if (letters.isEmpty()) name.take(1) else letters.joinToString("")).uppercase()
}

/** `ResourceChip`: a 36 chip with a categorical monogram tile and the name; a button when `onClick` is set. */
@Composable
internal fun ResourceChip(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val name = p.string("name") ?: ""
    val color = categoryColor(p.string("color"))
    val clickable = p.action("onClick") != null
    val disabled = p.bool("disabled") == true
    Row(
        modifier
            .then(if (clickable) Modifier.heightIn(min = HzTheme.size.minTarget).alpha(if (disabled) 0.5f else 1f) else Modifier)
            .then(
                if (clickable) Modifier.hzClickable(CircleShape, enabled = !disabled) { p.perform("onClick") } else Modifier,
            ),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            Modifier.height(HzTheme.size.chip).background(c.hover, CircleShape).padding(start = 7.dp, end = 14.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            val photo = A2uiImages.load(safeUrl(p.string("avatarUrl")))
            Box(
                Modifier.size(22.dp).clip(RoundedCornerShape(6.dp)).background(color.copy(alpha = 0.22f)),
                contentAlignment = Alignment.Center,
            ) {
                if (photo != null) {
                    Image(photo, null, Modifier.matchParentSize(), contentScale = ContentScale.Crop)
                } else {
                    HzText(p.string("monogram") ?: initials(name), style = sans(11, 13, 600), color = color, maxLines = 1)
                }
            }
            HzText(name, style = HzType.chip, color = c.fg, maxLines = 1)
        }
    }
}

/** The fill of a depth recipe alone (no rings, edges or shadows). */
internal fun HzDepth.fillBrush(): Brush {
    if (fill.size == 1) return SolidColor(fill[0])
    val pairs = stops.zip(fill).toTypedArray()
    return if (horizontal) Brush.horizontalGradient(*pairs) else Brush.verticalGradient(*pairs)
}

/**
 * A round avatar: the [src] photo, or (while it loads or when it fails) initials on the AI gradient; `bot` draws the
 * Bot glyph. Optional status dot and ring.
 */
@Composable
internal fun MobileAvatarCircle(
    name: String,
    size: Dp = 32.dp,
    bot: Boolean = false,
    status: String? = null,
    ring: Color? = null,
    src: String? = null,
) {
    val photo = A2uiImages.load(safeUrl(src))
    val c = HzTheme.colors
    Box(
        Modifier
            .size(size)
            .semantics { contentDescription = status?.let { "$name, $it" } ?: name }
            .then(if (ring != null) Modifier.border(2.dp, ring, CircleShape) else Modifier),
    ) {
        Box(
            Modifier.matchParentSize().background(HzTheme.depths.ai.fillBrush(), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (photo != null) {
                Image(photo, null, Modifier.matchParentSize().clip(CircleShape), contentScale = ContentScale.Crop)
            } else if (bot) {
                HzIcon(HzIcons.Bot, size = size * 0.55f, tint = c.accentFg)
            } else {
                val font = maxOf(size.value * 0.38f, 7f)
                HzText(
                    initials(name),
                    style = HzType.body.copy(fontSize = font.sp, lineHeight = (size.value * 0.5f).sp, fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold),
                    color = c.accentFg,
                    maxLines = 1,
                )
            }
        }
        if (status != null) {
            val dot = maxOf(size * 0.28f, 6.dp)
            val color = when (status) {
                "online" -> c.ok
                "busy" -> c.risk
                "away" -> c.warn
                else -> c.muted
            }
            Box(
                Modifier
                    .align(Alignment.BottomEnd)
                    .size(dot)
                    .background(color, CircleShape)
                    .border(1.5.dp, c.bg, CircleShape),
            )
        }
    }
}

@Composable
internal fun Avatar(p: HzProps, modifier: Modifier) {
    Box(modifier) {
        MobileAvatarCircle(
            name = p.string("name") ?: "",
            size = (p.number("size") ?: 32.0).dp,
            bot = p.bool("bot") == true,
            status = p.string("status"),
            src = p.string("src"),
        )
    }
}

/** `AvatarStack`: overlapping avatars ringed in the background colour, then a "+N" chip. */
@Composable
internal fun AvatarStack(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val people = p.list("people").jsons()
    val limit = (p.number("max")?.toInt() ?: 4).coerceAtLeast(1)
    val size = (p.number("size") ?: 32.0).dp
    val overlap = size * 0.3f
    Layout(
        modifier = modifier.semantics { contentDescription = people.mapNotNull { it.str("name") }.joinToString(", ") },
        content = {
            people.take(limit).forEach { person ->
                MobileAvatarCircle(person.str("name") ?: "", size = size, ring = c.bg, src = person.str("src"))
            }
            if (people.size > limit) {
                Box(
                    Modifier
                        .sizeIn(minWidth = size, minHeight = size)
                        .background(c.bg, CircleShape)
                        .background(c.hover, CircleShape)
                        .border(2.dp, c.bg, CircleShape)
                        .padding(horizontal = 4.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    HzText(
                        "+${people.size - limit}",
                        style = sans(maxOf(size.value * 0.36f, 9f).toInt(), (size.value * 0.5f).toInt(), 600),
                        color = c.fg,
                        maxLines = 1,
                    )
                }
            }
        },
    ) { measurables, constraints ->
        val placeables = measurables.map { it.measure(constraints.copy(minWidth = 0, minHeight = 0)) }
        val step = overlap.roundToPx()
        val width = placeables.sumOf { it.width } - step * (placeables.size - 1).coerceAtLeast(0)
        val height = placeables.maxOfOrNull { it.height } ?: 0
        layout(width.coerceAtLeast(0), height) {
            var x = 0
            for (placeable in placeables) {
                placeable.place(x, (height - placeable.height) / 2)
                x += placeable.width - step
            }
        }
    }
}

/** The web's `safeUrl`: `http:`, `https:`, `mailto:` and `data:image/` URLs only (null for anything else). */
private fun safeUrl(url: String?): String? = url?.trim()?.takeIf { u ->
    listOf("https:", "http:", "mailto:", "data:image/").any { u.startsWith(it, ignoreCase = true) }
}

private val statusLabels = mapOf("ok" to "OK", "syncing" to "Syncing", "error" to "Error", "warning" to "Warning", "idle" to "Idle", "ai" to "AI")

/** `StatusPill`: an `HzTag` with the status dot (the busy arc while syncing), the label and the detail. */
@Composable
internal fun StatusPill(p: HzProps, modifier: Modifier) {
    val status = p.string("status") ?: "idle"
    val tone = MobileTone.status(status)
    val (tint, fg) = tone.colors()
    Row(
        modifier.height(HzTheme.size.tag).background(tint, CircleShape).padding(horizontal = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (status == "syncing") {
            MobileSpinner(12.dp, fg)
        } else {
            Box(Modifier.size(HzTheme.size.dot).background(fg, CircleShape))
        }
        HzText(p.string("label") ?: statusLabels[status] ?: status, style = HzType.caption, color = fg, maxLines = 1)
        p.string("detail")?.takeIf { it.isNotEmpty() }?.let {
            HzText(it, Modifier.alpha(0.8f), style = mono(12, 16, 500), color = fg, maxLines = 1)
        }
    }
}

/** `DeltaPill`: the value (mono) and its change as a tinted tag (up ok, down risk, unless a tone is given). */
@Composable
internal fun DeltaPill(p: HzProps, modifier: Modifier) {
    val change = p.number("delta") ?: 0.0
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        HzText(p.string("value") ?: "", style = HzType.codeLarge, color = HzTheme.colors.fg, maxLines = 1)
        MobilePill(
            delta(change),
            tone = MobileTone.of(p.string("tone"), if (change < 0) MobileTone.Risk else MobileTone.Ok),
            mono = true,
        )
    }
}

/**
 * `Stat`: label (with icon) over the value (title type) and unit, the change, and the trend line. Flat: it sits in
 * a card or a row of stats.
 */
@Composable
internal fun Stat(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val tone = MobileTone.of(p.string("tone"), MobileTone.Accent)
    val spark = p.list("spark").doubles()
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.xs)) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            p.string("icon")?.let { NamedIcon(it, size = 14.dp, tint = c.muted) }
            HzText(p.string("label") ?: "", style = HzType.footnote, color = c.muted, maxLines = 2)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            HzText(p.string("value") ?: "", Modifier.alignByBaseline(), style = HzType.title, color = c.fg, maxLines = 1)
            p.string("unit")?.let { HzText(it, Modifier.alignByBaseline(), style = HzType.footnote, color = c.muted) }
        }
        p.number("delta")?.let { change ->
            HzText(
                delta(change),
                style = HzType.caption,
                color = MobileTone.of(p.string("tone"), if (change < 0) MobileTone.Risk else MobileTone.Ok).fg(),
            )
        }
        if (spark.size > 1) {
            MobileSparkline(spark, tone.solid(), Modifier.padding(top = HzTheme.space.xs), area = true, height = 28.dp)
        }
    }
}

/** `Sparkline`: the trend line in the tone's colour. */
@Composable
internal fun Sparkline(p: HzProps, modifier: Modifier) {
    MobileSparkline(
        p.list("data").doubles(),
        MobileTone.of(p.string("tone"), MobileTone.Accent).solid(),
        modifier,
        area = p.bool("area") == true,
        height = (p.number("height") ?: 32.0).dp,
    )
}

/**
 * `PropertyGrid`: key/value rows (key muted, value right, mono when asked) in a row group per `group`, each under a
 * section label that folds it when `collapsibleGroups`.
 */
@Composable
internal fun PropertyGrid(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val rows = p.list("rows").jsons()
    val groups = rows.groupBy { it.str("group") ?: "" }
    val collapsible = p.bool("collapsibleGroups") == true
    var folded by remember { mutableStateOf(emptySet<String>()) }
    Column(modifier.fillMaxWidth()) {
        for ((name, items) in groups) {
            if (name.isNotEmpty()) {
                Row(
                    Modifier
                        .heightIn(min = HzTheme.size.minTarget)
                        .then(
                            if (collapsible) {
                                Modifier.hzClickable(null) { folded = if (name in folded) folded - name else folded + name }
                            } else {
                                Modifier
                            },
                        ),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    HzSectionLabel(name, top = HzTheme.space.md)
                    if (collapsible) {
                        HzIcon(
                            if (name in folded) HzIcons.ChevronRight else HzIcons.ChevronDown,
                            Modifier.padding(top = HzTheme.space.xs),
                            size = HzTheme.size.iconXSmall,
                            tint = c.muted,
                        )
                    }
                }
            }
            if (name !in folded) {
                MobileRowGroup {
                    for (row in items) {
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .heightIn(min = HzTheme.size.minTarget + 4.dp)
                                .padding(horizontal = HzTheme.space.lg, vertical = HzTheme.space.md),
                            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md),
                        ) {
                            HzText(row.str("key") ?: "", Modifier.alignByBaseline(), style = HzType.body, color = c.muted, maxLines = 1)
                            HzText(
                                row.str("value") ?: "",
                                Modifier.weight(1f).alignByBaseline(),
                                style = if (row.flag("mono")) mono(15, 22) else HzType.body,
                                color = c.fg,
                                textAlign = TextAlign.End,
                            )
                        }
                    }
                }
            }
        }
    }
}

/** `Timeline`: events on a 1pt rail, each with a status mark (or its icon), title, time and description. */
@Composable
internal fun Timeline(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val items = p.list("items").jsons()
    Column(modifier.fillMaxWidth()) {
        items.forEachIndexed { index, item ->
            val last = index == items.lastIndex
            Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
                Column(Modifier.fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Box(Modifier.size(24.dp), contentAlignment = Alignment.Center) {
                        val status = item.str("status")
                        val icon = item.str("icon")
                        if (icon != null) {
                            val (tint, fg) = MobileTone.status(status).colors()
                            Box(Modifier.size(24.dp).background(tint, CircleShape), contentAlignment = Alignment.Center) {
                                NamedIcon(icon, size = 14.dp, tint = fg)
                            }
                        } else {
                            MobileStatusMark(status, 20.dp)
                        }
                    }
                    if (!last) Box(Modifier.width(1.dp).weight(1f).background(c.hair))
                }
                Column(
                    Modifier.weight(1f).padding(top = 1.dp, bottom = if (last) 0.dp else HzTheme.space.lg),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    Row(horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm)) {
                        HzText(item.str("title") ?: "", Modifier.weight(1f).alignByBaseline(), style = HzType.bodyStrong, color = c.fg)
                        item.str("time")?.let { HzText(it, Modifier.alignByBaseline(), style = mono(12, 16, 500), color = c.muted, maxLines = 1) }
                    }
                    item.str("description")?.let { MobileCaption(it) }
                }
            }
        }
    }
}

private class TreeLine(val item: Json, val depth: Int) {
    val id: String = item.str("id") ?: ""
    val isFolder: Boolean = item.jsons("children").isNotEmpty() || (item.str("kind") ?: "").startsWith("folder")
}

private val treeLetters = mapOf("modified" to "M", "added" to "A", "deleted" to "D", "conflict" to "!")

private fun treeIcon(line: TreeLine, open: Boolean): String = when (line.item.str("kind") ?: if (line.isFolder) "folder" else "file") {
    "folder", "module", "source-folder", "test-folder", "resources" -> if (open) "FolderOpen" else "Folder"
    "folder-open" -> "FolderOpen"
    "md" -> "FileText"
    "image" -> "Image"
    "git" -> "GitBranch"
    "lock" -> "Lock"
    "config", "env", "toml", "yaml" -> "Settings"
    "shell" -> "Terminal"
    "file" -> "File"
    else -> "FileCode"
}

/**
 * `Tree`: 44 rows indented 16 per level; folders open and close, a leaf selects (writing `selected`) and fires
 * `onActivate` with its `nodeId`. Git status letters and badges trail.
 */
@Composable
internal fun Tree(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    var open by remember { mutableStateOf<Set<String>?>(null) }
    val expanded = open ?: p.stringList("expanded").orEmpty().toSet()
    val selected = p.string("selected")
    val select = p.writer("selected")
    val guides = p.bool("indentGuides") == true
    fun flatten(items: List<Json>, depth: Int): List<TreeLine> = items.flatMap { item ->
        val line = TreeLine(item, depth)
        if (line.id in expanded) listOf(line) + flatten(item.jsons("children"), depth + 1) else listOf(line)
    }
    val lines = flatten(p.list("nodes").jsons(), 0)
    val shape = RoundedCornerShape(HzTheme.radius.field)
    MobileCardIfNeeded(modifier) {
        for (line in lines) {
            val isOpen = line.id in expanded
            val status = line.item.str("status") ?: "none"
            val disabled = line.item.flag("disabled")
            Row(
                Modifier
                    .fillMaxWidth()
                    .height(HzTheme.size.minTarget)
                    .alpha(if (disabled) 0.5f else 1f)
                    .then(if (line.id == selected) Modifier.background(c.hover, shape) else Modifier)
                    .hzClickable(shape, enabled = !disabled, role = Role.Button) {
                        if (line.isFolder) {
                            open = if (isOpen) expanded - line.id else expanded + line.id
                        } else {
                            select(line.id)
                            p.perform("onActivate", mapOf("nodeId" to line.id))
                        }
                    }
                    .padding(horizontal = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                repeat(line.depth) {
                    Box(Modifier.width(16.dp).fillMaxHeight(), contentAlignment = Alignment.Center) {
                        if (guides) Box(Modifier.width(1.dp).fillMaxHeight().background(c.hair))
                    }
                }
                Box(Modifier.width(16.dp), contentAlignment = Alignment.Center) {
                    if (line.isFolder) {
                        HzIcon(if (isOpen) HzIcons.ChevronDown else HzIcons.ChevronRight, size = HzTheme.size.iconXSmall, tint = c.muted)
                    }
                }
                NamedIcon(
                    line.item.str("icon") ?: treeIcon(line, isOpen),
                    size = HzTheme.size.iconXSmall,
                    tint = if (line.isFolder) c.accentText else c.muted,
                )
                HzText(
                    line.item.str("label") ?: line.id,
                    Modifier.weight(1f),
                    style = (if (line.isFolder) HzType.bodyStrong else mono(14, 20))
                        .copy(textDecoration = if (status == "deleted") TextDecoration.LineThrough else null),
                    color = if (status == "deleted" || status == "ignored") c.muted else c.fg,
                    maxLines = 1,
                )
                line.item.str("meta")?.let { HzText(it, style = mono(12, 16, 500), color = c.muted, maxLines = 1) }
                line.item.str("badge")?.let { MobilePill(it) }
                treeLetters[status]?.let {
                    HzText(
                        it,
                        Modifier.width(14.dp),
                        style = mono(12, 16, 600),
                        color = MobileTone.status(if (status == "added") "ok" else status).fg(),
                        maxLines = 1,
                    )
                }
            }
        }
    }
}

private val resourceLabels = mapOf("ok" to "OK", "syncing" to "Syncing", "warning" to "Warning", "error" to "Error")

private fun resourceIcon(type: String?): String {
    val t = type.orEmpty().lowercase()
    return when {
        "bucket" in t || "storage" in t -> "Box"
        "db" in t || "database" in t || "sql" in t -> "Database"
        "job" in t || "cron" in t || "queue" in t -> "Clock"
        "function" in t || "lambda" in t -> "Zap"
        else -> "Server"
    }
}

/** `ResourceTable`: one row per resource: status-tinted lead tile, name, mono type · updated · size, status tag. */
@Composable
internal fun ResourceTable(p: HzProps, modifier: Modifier) {
    MobileRowGroup(modifier, separatorInset = 60.dp) {
        for (row in p.list("rows").jsons()) {
            val status = row.str("status") ?: "ok"
            val tone = MobileTone.status(status)
            HzRow(
                title = row.str("name") ?: "",
                subtitle = listOfNotNull(row.str("type"), row.str("updated"), row.str("size")).joinToString(" · "),
                subtitleStyle = mono(13, 20),
                lead = { MobileLead(resourceIcon(row.str("type")), tone = tone) },
                trailing = { MobilePill(resourceLabels[status] ?: status, tone = tone) },
            )
        }
    }
}

/**
 * `DataGrid` on the phone: each row is a list row: the first column as the title, the other columns as a muted
 * line, the first right-aligned column trailing. Sortable columns become sort chips; selectable grids add a check
 * box per row (writing `selected`); a row tap fires `onRowActivate` with its `rowId`.
 */
@Composable
internal fun DataGrid(p: HzProps, modifier: Modifier) {
    val c = HzTheme.colors
    val columns = p.list("columns").jsons()
    val initial = p.map("sort")?.let { s -> s.str("key")?.let { it to (s.str("dir") != "desc") } }
    var sort by remember { mutableStateOf<Pair<String, Boolean>?>(null) }
    val active = sort ?: initial
    val rows = sorted(p.list("rows").jsons(), active)
    val sortable = columns.filter { it.flag("sortable") }
    val selectable = p.bool("selectable") == true
    val selection = p.stringList("selected").orEmpty()
    val setSelection = p.writer("selected")
    val compactRows = p.string("density") == "compact"
    val activates = p.action("onRowActivate") != null
    fun toggle(id: String) = setSelection(if (id in selection) selection - id else selection + id)
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(HzTheme.space.md)) {
        if (sortable.isNotEmpty()) {
            FlowRow(
                horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
                verticalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            ) {
                for (column in sortable) {
                    val key = column.str("key") ?: ""
                    val on = active?.first == key
                    val arrow = if (on) (if (active.second) " ↑" else " ↓") else ""
                    HzChip((column.str("header") ?: key) + arrow, selected = on, onClick = {
                        sort = key to (if (on) !active.second else true)
                    })
                }
            }
        }
        if (p.bool("loading") == true) {
            MobileRowGroup {
                repeat(3) {
                    Column(
                        Modifier.fillMaxWidth().heightIn(min = HzTheme.size.row).padding(horizontal = 16.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically),
                    ) {
                        Box(Modifier.size(160.dp, 12.dp).background(c.hover, CircleShape))
                        Box(Modifier.size(100.dp, 10.dp).background(c.hover, CircleShape))
                    }
                }
            }
            return@Column
        }
        val first = columns.firstOrNull()
        val trailing = columns.drop(1).firstOrNull { it.str("align") == "right" }
        val rest = columns.drop(1).filter { it.str("key") != trailing?.str("key") }
        MobileRowGroup(separatorInset = if (selectable) 50.dp else 16.dp) {
            for (row in rows) {
                val id = row.str("id") ?: ""
                val isSelected = id in selection
                val subtitle = rest.mapNotNull { col -> col.str("key")?.let { row.str(it) } }.filter { it.isNotEmpty() }.joinToString(" · ")
                Row(
                    Modifier
                        .fillMaxWidth()
                        .heightIn(min = if (compactRows) HzTheme.size.minTarget else HzTheme.size.row)
                        .then(if (isSelected) Modifier.background(c.hover) else Modifier)
                        .hzClickable(null, enabled = activates || selectable) {
                            if (activates) p.perform("onRowActivate", mapOf("rowId" to id)) else if (selectable) toggle(id)
                        }
                        .padding(horizontal = 16.dp, vertical = if (compactRows) 0.dp else 8.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (selectable) {
                        Box(
                            Modifier
                                .size(HzTheme.size.minTarget - 18.dp, HzTheme.size.minTarget)
                                .semantics { contentDescription = if (isSelected) "Deselect" else "Select" }
                                .hzClickable(null) { toggle(id) },
                            contentAlignment = Alignment.Center,
                        ) { CheckMark(isSelected) }
                    }
                    Column(Modifier.weight(1f)) {
                        HzText(
                            first?.str("key")?.let { row.str(it) } ?: id,
                            style = if (first?.flag("mono") == true) mono(15, 22, 500) else HzType.bodyStrong,
                            color = c.fg,
                            maxLines = 1,
                        )
                        if (subtitle.isNotEmpty() && !compactRows) {
                            HzText(subtitle, style = HzType.footnote, color = c.muted, maxLines = 1)
                        }
                    }
                    trailing?.str("key")?.let { row.str(it) }?.let {
                        HzText(it, style = mono(14, 20, 500), color = c.fg, maxLines = 1)
                    }
                    if (activates) HzIcon(HzIcons.ChevronRight, size = HzTheme.size.iconSmall, tint = c.muted)
                }
            }
        }
    }
}

private fun sorted(rows: List<Json>, sort: Pair<String, Boolean>?): List<Json> {
    sort ?: return rows
    val (key, ascending) = sort
    val comparator = Comparator<Json> { a, b ->
        val x = a[key] as? Number
        val y = b[key] as? Number
        if (x != null && y != null) {
            x.toDouble().compareTo(y.toDouble())
        } else {
            a.str(key).orEmpty().compareTo(b.str(key).orEmpty(), ignoreCase = true)
        }
    }
    return if (ascending) rows.sortedWith(comparator) else rows.sortedWith(comparator.reversed())
}
