package com.horizonloop.desktop

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.draganddrop.dragAndDropTarget
import androidx.compose.foundation.hoverable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsFocusedAsState
import androidx.compose.foundation.interaction.collectIsHoveredAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.foundation.text.input.clearText
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.ExperimentalComposeUiApi
import androidx.compose.ui.Modifier
import androidx.compose.ui.draganddrop.DragAndDropEvent
import androidx.compose.ui.draganddrop.DragAndDropTarget
import androidx.compose.ui.draganddrop.DragData
import androidx.compose.ui.draganddrop.dragData
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isAltPressed
import androidx.compose.ui.input.key.isCtrlPressed
import androidx.compose.ui.input.key.isMetaPressed
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens

/** A slash command offered when a line starts with "/" (web `SlashCommand`). */
data class HzSlashCommand(val name: String, val description: String, val icon: HzIcon? = null)

/** A file or symbol offered after "@" (web `MentionItem`). */
data class HzMention(val id: String, val label: String, val kind: HzFileKind? = null, val detail: String? = null)

/** Web `DEMO_COMMANDS`. */
val HzDefaultCommands = listOf(
    HzSlashCommand("explain", "Explain the selected code"),
    HzSlashCommand("fix", "Fix the failing test or error"),
    HzSlashCommand("test", "Write tests for this file"),
    HzSlashCommand("refactor", "Restructure without changing behaviour"),
    HzSlashCommand("doc", "Document the public API"),
)

/** Web `DEMO_MENTIONS`. */
val HzDefaultMentions = listOf(
    HzMention("m-invoice", "InvoiceService.kt", HzFileKind.Kotlin, "billing/"),
    HzMention("m-invoice-test", "InvoiceServiceTest.kt", HzFileKind.Kotlin, "billing/test/"),
    HzMention("m-rate", "RateTable.kt", HzFileKind.Kotlin, "billing/"),
    HzMention("m-ledger", "LedgerRepository.kt", HzFileKind.Kotlin, "ledger/"),
    HzMention("m-missing", "MissingRateException.kt", HzFileKind.Kotlin, "billing/"),
    HzMention("m-config", "build.config", HzFileKind.Config, "billing/"),
    HzMention("m-readme", "README.md", HzFileKind.Md),
    HzMention("m-lookup", "RateTable.lookup", HzFileKind.Kotlin, "function"),
)

/** What the caret is completing: a "/command" at the start of a line, or an "@mention" after whitespace. */
data class HzComposerTrigger(val slash: Boolean, val query: String, val start: Int, val end: Int)

/** Web `detect`. */
fun hzDetectTrigger(text: String, caret: Int): HzComposerTrigger? {
    val before = text.substring(0, caret.coerceIn(0, text.length))
    val lineStart = before.lastIndexOf('\n') + 1
    Regex("""^/([\w-]*)$""").matchEntire(before.substring(lineStart))?.let { return HzComposerTrigger(true, it.groupValues[1], lineStart, caret) }
    Regex("""(?:^|\s)@([\w./-]*)$""").find(before)?.let {
        val q = it.groupValues[1]
        return HzComposerTrigger(false, q, caret - q.length - 1, caret)
    }
    return null
}

/** Test tags of the composer. */
object HzComposerTags {
    const val Tray = "hz-composer"
    const val Input = "hz-composer-input"
    const val Menu = "hz-composer-menu"
    const val Option = "hz-composer-option"
}

/** Web `PromptComposer.variant`. */
enum class HzComposerVariant { Rounded, Pill }

/** What Send hands over. */
data class HzComposerSubmit(val text: String, val attachments: List<HzAttachment>, val model: String?)

/**
 * The message box (web `ai/PromptComposer.tsx`): a tray (`hz-tray`, tray radius, 1 + 12 padding, 10 gap) holding the
 * attachment chips, a sunken well (card radius, 12 / 10 padding) with the auto-growing [text] (`md`, 20 lines, 1 to 10
 * of them) and a toolbar 4 apart: Attach (a file dialog), Mention (inserts "@"), the compact [HzModelPicker], the
 * [contextMeter], the "↵ send · ⇧↵ new line" hint (right-aligned, hidden under 416 of room) and Send (the AI icon
 * button, dimmed while there is nothing to send). Focus puts the AI ring and glow on the tray ([state] Focused shows
 * it statically). [busy]: Send becomes Stop, the ring and glow stay, the hint reads "Apollo is working…" and Enter does
 * not send. [HzComposerVariant.Pill] is one compact row (chips above it).
 *
 * Files picked with Attach or dropped on the tray (which lights the ring while they hover) become attachments carrying
 * their [HzAttachment.file]; they reach [onAttachmentsChange] and [HzComposerSubmit.attachments].
 *
 * Keys: Enter sends ([onSubmit], then the box empties), Shift+Enter adds a line. "/" at the start of a line opens the
 * [commands] and "@" after a space the [mentions], 8 above the tray and as wide as it: Up/Down move, Enter or Tab
 * inserts ("/name " or "@Label ", the mention also becoming an attachment), Escape closes it.
 */
@OptIn(ExperimentalLayoutApi::class, ExperimentalComposeUiApi::class)
@Composable
fun HzPromptComposer(
    modifier: Modifier = Modifier,
    text: TextFieldState = rememberTextFieldState(),
    onSubmit: (HzComposerSubmit) -> Unit = {},
    onStop: () -> Unit = {},
    busy: Boolean = false,
    attachments: List<HzAttachment>? = null,
    defaultAttachments: List<HzAttachment> = emptyList(),
    onAttachmentsChange: (List<HzAttachment>) -> Unit = {},
    commands: List<HzSlashCommand> = HzDefaultCommands,
    mentions: List<HzMention> = HzDefaultMentions,
    models: List<HzModelOption> = HzDefaultModels,
    model: String? = null,
    defaultModel: String = "apollo-deep",
    onModelChange: (String) -> Unit = {},
    assistantName: String = "Apollo",
    placeholder: String = "Ask $assistantName to change code, explain, or run a task…",
    variant: HzComposerVariant = HzComposerVariant.Rounded,
    contextMeter: (@Composable () -> Unit)? = null,
    enabled: Boolean = true,
    state: HzControlState? = null,
) {
    val c = HzTheme.colors
    var ownAtts by remember { mutableStateOf(defaultAttachments) }
    val atts = attachments ?: ownAtts
    val setAtts = { v: List<HzAttachment> -> if (attachments == null) ownAtts = v; onAttachmentsChange(v) }
    var ownModel by remember { mutableStateOf(defaultModel) }
    val modelId = model ?: ownModel
    var dismissed by remember { mutableStateOf<String?>(null) }
    var active by remember { mutableStateOf(0) }
    val source = remember { MutableInteractionSource() }
    val focused by source.collectIsFocusedAsState()
    val inputFocus = remember { FocusRequester() }

    val value = text.text.toString()
    val caret = text.selection.end
    val trigger = hzDetectTrigger(value, caret)
    val q = trigger?.query?.lowercase().orEmpty()
    val slashItems = if (trigger?.slash == true) commands.filter { it.name.lowercase().startsWith(q) } else emptyList()
    val mentionItems = if (trigger?.slash == false) mentions.filter { it.label.lowercase().contains(q) } else emptyList()
    val count = if (trigger?.slash == true) slashItems.size else mentionItems.size
    val key = "$value|$caret"
    val open = enabled && trigger != null && count > 0 && dismissed != key
    LaunchedEffect(open, trigger?.slash, trigger?.query) { if (open) active = 0 }

    fun replaceRange(start: Int, end: Int, insert: String) {
        text.edit {
            replace(start, end, insert)
            selection = TextRange(start + insert.length)
        }
    }
    fun choose(i: Int) {
        val t = trigger ?: return
        if (t.slash) {
            slashItems.getOrNull(i)?.let { replaceRange(t.start, t.end, "/${it.name} ") }
        } else {
            val m = mentionItems.getOrNull(i) ?: return
            replaceRange(t.start, t.end, "@${m.label} ")
            if (atts.none { it.id == m.id }) setAtts(atts + HzAttachment(m.id, m.label, m.kind))
        }
    }
    val canSend = enabled && (value.isNotBlank() || atts.isNotEmpty())
    fun submit() {
        if (busy || !canSend) return
        onSubmit(HzComposerSubmit(value.trim(), atts, modelId))
        text.clearText()
        setAtts(emptyList())
    }
    fun insertAt() {
        val needsSpace = caret > 0 && !value[caret - 1].isWhitespace()
        replaceRange(caret, caret, "${if (needsSpace) " " else ""}@")
        runCatching { inputFocus.requestFocus() }
    }

    fun addFiles(picked: List<HzAttachment>) {
        val fresh = picked.filter { p -> atts.none { it.id == p.id } }
        if (fresh.isNotEmpty()) setAtts(atts + fresh)
    }
    var dragging by remember { mutableStateOf(false) }
    val onDropFiles by rememberUpdatedState { files: List<HzAttachment> -> if (enabled) addFiles(files) }
    val dropTarget = remember {
        object : DragAndDropTarget {
            override fun onEntered(event: DragAndDropEvent) { dragging = true }
            override fun onExited(event: DragAndDropEvent) { dragging = false }
            override fun onEnded(event: DragAndDropEvent) { dragging = false }
            override fun onDrop(event: DragAndDropEvent): Boolean {
                dragging = false
                val files = (event.dragData() as? DragData.FilesList)?.let { hzDroppedFiles(it.readFiles()) }.orEmpty()
                onDropFiles(files)
                return files.isNotEmpty()
            }
        }
    }

    val pill = variant == HzComposerVariant.Pill
    val lit = busy || focused || dragging || state == HzControlState.Focused
    val trayShape = if (pill) CircleShape else RoundedCornerShape(HzTheme.radius.tray)
    val ringShape = if (pill) CircleShape else RoundedCornerShape(HzTheme.radius.tray - 1.dp)
    var trayWidth by remember { mutableStateOf(0) }
    val density = LocalDensity.current

    val chips: @Composable () -> Unit = {
        if (atts.isNotEmpty()) {
            FlowRow(
                Modifier.semantics { contentDescription = "Attachments" }.then(if (pill) Modifier.padding(horizontal = 8.dp) else Modifier),
                horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                for (a in atts) androidx.compose.runtime.key(a.id) {
                    HzAttachmentChip(a, onRemove = { setAtts(atts.filter { it.id != a.id }); runCatching { inputFocus.requestFocus() } }, enabled = enabled)
                }
            }
        }
    }
    val style = hzTextStyle(HzType.md, color = c.fg)
    val input: @Composable (Modifier) -> Unit = { m ->
        BasicTextField(
            state = text,
            modifier = m
                .testTag(HzComposerTags.Input)
                .focusRequester(inputFocus)
                .hzCursor(if (enabled) HzCursor.Text else HzCursor.NotAllowed)
                .semantics { contentDescription = "Message $assistantName" }
                .onPreviewKeyEvent { e ->
                    if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                    val enter = e.key == Key.Enter || e.key == Key.NumPadEnter
                    if (open) {
                        when {
                            (enter && !e.isShiftPressed) || e.key == Key.Tab -> { choose(active); return@onPreviewKeyEvent true }
                            e.key == Key.DirectionDown -> { active = (active + 1) % count; return@onPreviewKeyEvent true }
                            e.key == Key.DirectionUp -> { active = (active - 1 + count) % count; return@onPreviewKeyEvent true }
                            e.key == Key.Escape -> { dismissed = key; return@onPreviewKeyEvent true }
                        }
                    }
                    if (enter && !e.isShiftPressed && !e.isAltPressed && !e.isCtrlPressed && !e.isMetaPressed) {
                        submit()
                        return@onPreviewKeyEvent true
                    }
                    false
                },
            enabled = enabled,
            textStyle = style,
            lineLimits = TextFieldLineLimits.MultiLine(1, 10),
            interactionSource = source,
            cursorBrush = SolidColor(c.fg),
            decorator = { inner ->
                Box(contentAlignment = Alignment.CenterStart) {
                    if (value.isEmpty()) HzText(placeholder, step = HzType.md, color = c.fgSubtle, maxLines = 1)
                    Box(Modifier.hzWebBaseline(style)) { inner() }
                }
            },
        )
    }
    val attach: @Composable () -> Unit = {
        HzIconButton(HzIcons.Paperclip, "Attach file", { hzPickFiles()?.let { addFiles(it) } }, size = HzSize.Sm, enabled = enabled)
        HzIconButton(HzIcons.At, "Mention file", { insertAt() }, size = HzSize.Sm, enabled = enabled)
    }
    val picker: @Composable () -> Unit = {
        if (models.isNotEmpty()) {
            HzModelPicker(models = models, value = modelId, onValueChange = { ownModel = it; onModelChange(it) }, compact = true, enabled = enabled)
        }
    }
    val send: @Composable () -> Unit = {
        if (busy) {
            HzIconButton(HzIcons.Stop, "Stop", onStop, variant = HzButtonVariant.Ai, size = HzSize.Sm, enabled = enabled)
        } else {
            HzIconButton(HzIcons.ArrowUp, "Send", { submit() }, variant = HzButtonVariant.Ai, size = HzSize.Sm, enabled = canSend)
        }
    }

    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (pill) chips()
        Box {
            Column(
                Modifier
                    .testTag(HzComposerTags.Tray)
                    .fillMaxWidth()
                    .onSizeChanged { trayWidth = it.width }
                    .dragAndDropTarget(shouldStartDragAndDrop = { enabled && it.dragData() is DragData.FilesList }, target = dropTarget)
                    .hzOpacity(if (enabled) 1f else 0.45f)
                    .hzDepth(if (lit) HzTheme.shadows.aiGlow else HzTheme.shadows.tray, trayShape, HzTheme.gradients.tray)
                    .then(if (busy && !HzTheme.reducedMotion) Modifier.hzRingPulse(c.ai2, trayShape) else Modifier)
                    .padding(1.dp)
                    .then(if (lit) Modifier.hzAiRing(ringShape) else Modifier)
                    .semantics { if (busy) stateDescription = "$assistantName is working" }
                    .padding(if (pill) androidx.compose.foundation.layout.PaddingValues(horizontal = 8.dp, vertical = 6.dp) else androidx.compose.foundation.layout.PaddingValues(12.dp)),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                if (pill) {
                    Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) { attach() }
                        Box(Modifier.weight(1f).align(Alignment.CenterVertically).padding(horizontal = 4.dp)) { input(Modifier.fillMaxWidth()) }
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                            picker(); contextMeter?.invoke(); send()
                        }
                    }
                } else {
                    chips()
                    Box(
                        Modifier.fillMaxWidth().hzWell(RoundedCornerShape(HzTheme.radius.card)).padding(horizontal = 12.dp, vertical = 10.dp),
                    ) { input(Modifier.fillMaxWidth()) }
                    BoxWithConstraints(Modifier.fillMaxWidth()) {
                        val room = maxWidth
                        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
                            attach()
                            picker()
                            contextMeter?.invoke()
                            Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
                                if (busy) {
                                    HzAiShimmerText("$assistantName is working…", step = HzType.sm)
                                } else if (room >= 416.dp) {
                                    HzText("↵ send · ⇧↵ new line", step = HzType.xs, color = c.fgSubtle, align = TextAlign.End, maxLines = 1)
                                }
                            }
                            send()
                        }
                    }
                }
            }
            if (open) {
                HzAnchoredPopup(onDismiss = { dismissed = key }, side = HzSide.Top, align = HzAlign.Start, sideOffset = 8.dp, focusable = false) {
                    ComposerMenu(
                        Modifier.width(with(density) { trayWidth.toDp() }),
                        slash = trigger?.slash == true, slashItems, mentionItems, active,
                        onHover = { active = it }, onChoose = { choose(it) },
                    )
                }
            }
        }
    }
}

/** The command / mention list: a tray (tray radius, 8 padding) at most 256 high, 36 rows raised while active. */
@Composable
private fun ComposerMenu(
    modifier: Modifier,
    slash: Boolean,
    commands: List<HzSlashCommand>,
    mentions: List<HzMention>,
    active: Int,
    onHover: (Int) -> Unit,
    onChoose: (Int) -> Unit,
) {
    val c = HzTheme.colors
    val key = RoundedCornerShape(HzTheme.radius.key)
    Column(
        modifier
            .testTag(HzComposerTags.Menu)
            .hzOverlayPopIn()
            .hzDepth(HzTheme.shadows.tray, RoundedCornerShape(HzTheme.radius.tray), HzTheme.gradients.tray)
            .heightIn(max = 256.dp)
            .verticalScroll(rememberScrollState())
            .semantics { contentDescription = if (slash) "Commands" else "Files and symbols" }
            .padding(HzTheme.trayPad),
    ) {
        val n = if (slash) commands.size else mentions.size
        for (i in 0 until n) {
            val hover = remember { MutableInteractionSource() }
            val hovered by hover.collectIsHoveredAsState()
            LaunchedEffect(hovered) { if (hovered) onHover(i) }
            Row(
                Modifier
                    .testTag(HzComposerTags.Option)
                    .fillMaxWidth()
                    .height(HzTheme.sizes.listRow)
                    .then(if (i == active) Modifier.hzDepth(HzTheme.shadows.key, key, HzTheme.gradients.key) else Modifier)
                    .hoverable(hover)
                    .clickable(hover, indication = null) { onChoose(i) }
                    .semantics { selected = i == active }
                    .padding(horizontal = 10.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (slash) {
                    val cmd = commands[i]
                    HzIcon(cmd.icon ?: HzIcons.Slash, size = 16.dp, color = c.fgSubtle)
                    HzText("/${cmd.name}", step = HzType.base, color = c.fg, mono = true, maxLines = 1)
                    HzText(cmd.description, step = HzType.sm, color = c.fgMuted, maxLines = 1)
                } else {
                    val m = mentions[i]
                    HzFileIcon(m.kind ?: hzFileKindFromName(m.label))
                    HzText(m.label, Modifier.weight(1f, fill = false), HzType.md, c.fg, maxLines = 1)
                    Spacer(Modifier.weight(1f))
                    if (m.detail != null) HzText(m.detail, step = HzType.sm, color = c.fgSubtle, maxLines = 1)
                }
            }
        }
    }
}

/** A native multi-file dialog; null when cancelled or when there is no display. */
internal fun hzPickFiles(): List<HzAttachment>? {
    if (java.awt.GraphicsEnvironment.isHeadless()) return null
    val dialog = java.awt.FileDialog(null as java.awt.Frame?, "Attach files", java.awt.FileDialog.LOAD).apply { isMultipleMode = true }
    dialog.isVisible = true
    val files = dialog.files?.toList().orEmpty()
    if (files.isEmpty()) return null
    return files.map(::hzFileAttachment)
}

/** Attachments for dropped [uris] (`file:` URIs from [DragData.FilesList]); folders and other URIs are skipped. */
internal fun hzDroppedFiles(uris: List<String>): List<HzAttachment> = uris.mapNotNull { uri ->
    runCatching { java.io.File(java.net.URI(uri)) }.getOrNull()?.takeIf { it.isFile }?.let(::hzFileAttachment)
}

/** [file] as an attachment: its name, kind and size, and the file itself. */
internal fun hzFileAttachment(file: java.io.File): HzAttachment {
    val bytes = file.length()
    val size = if (bytes >= 1_048_576) "${fixed(bytes / 1_048_576.0, 1)} MB" else "${maxOf(1L, (bytes + 512) / 1024)} KB"
    return HzAttachment("${file.name}-$bytes-${file.lastModified()}", file.name, hzFileKindFromName(file.name), size = size, file = file)
}

// ---------------------------------------------------------------------------------------------------------------
// Context meter
// ---------------------------------------------------------------------------------------------------------------

/** What context tokens are spent on: a [label], its [tokens] and a categorical colour 1–6. */
data class HzContextPart(val label: String, val tokens: Long, val cat: Int)

/** Web `DEFAULT_BREAKDOWN`. */
val HzDefaultContext = listOf(
    HzContextPart("System", 6_000, 1),
    HzContextPart("Files", 52_000, 2),
    HzContextPart("Chat", 22_000, 3),
    HzContextPart("Tools", 4_200, 4),
)

/** A [size] progress ring of [stroke] on the `hover-2` track, its arc in [color] with round caps, from 12 o'clock. */
@Composable
fun HzProgressRing(value: Float, modifier: Modifier = Modifier, size: Dp = 32.dp, stroke: Dp = 3.dp, color: androidx.compose.ui.graphics.Color = HzTheme.colors.ink) {
    val track = HzTheme.colors.hover2
    Canvas(modifier.size(size).semantics { stateDescription = "${value.toInt()}%" }) {
        val s = stroke.toPx()
        val r = (this.size.minDimension - s) / 2f
        val tl = Offset(center.x - r, center.y - r)
        drawCircle(track, r, style = Stroke(s))
        drawArc(color, -90f, 360f * (value / 100f).coerceIn(0f, 1f), false, tl, Size(2 * r, 2 * r), style = Stroke(s, cap = StrokeCap.Round))
    }
}

/**
 * Context window usage (web `ai/ContextMeter.tsx`): "Context" and "used / limit tokens" (`sm`, warning from 80%,
 * danger from 95%), an 8 high segmented bar by category on `hover-2`, and the legend (`xs`, 8 dots). [compact] is a 24
 * high pill with a 16 ring and the percentage; hovering or focusing it opens the full meter above it.
 */
@Composable
fun HzContextMeter(
    modifier: Modifier = Modifier,
    used: Long = 84_200,
    limit: Long = 200_000,
    breakdown: List<HzContextPart> = HzDefaultContext,
    compact: Boolean = false,
) {
    val c = HzTheme.colors
    val pct = if (limit > 0) used * 100f / limit else 0f
    val level = when {
        pct >= 95f -> c.dangerFg
        pct >= 80f -> c.warningFg
        else -> c.fgMuted
    }
    val label = if (limit > 0) "${hzFormatTokens(used)} / ${hzFormatTokens(limit)} tokens" else "${hzFormatTokens(used)} tokens"
    val cats = hzCatColors()
    val full: @Composable (Modifier) -> Unit = { m ->
        Column(m, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                HzText("Context", step = HzType.sm, color = c.fgMuted, maxLines = 1)
                HzText(label, step = HzType.sm, color = level, tabular = true, maxLines = 1)
            }
            BoxWithConstraints(
                Modifier.fillMaxWidth().height(8.dp).clip(CircleShape).background(c.hover2)
                    .semantics { contentDescription = "Context window"; stateDescription = label },
            ) {
                // Each segment is its share of the limit (web `width: n%`), 1 apart.
                val total = if (limit > 0) limit else maxOf(used, 1L)
                val track = maxWidth
                Row(horizontalArrangement = Arrangement.spacedBy(1.dp)) {
                    for (p in breakdown) {
                        Box(Modifier.width(track * (p.tokens.toFloat() / total).coerceIn(0f, 1f)).height(8.dp).background(cats[(p.cat - 1).coerceIn(0, 7)]))
                    }
                }
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                for (p in breakdown) {
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                        Box(Modifier.size(8.dp).background(cats[(p.cat - 1).coerceIn(0, 7)], CircleShape))
                        HzText(p.label, step = HzType.xs, color = c.fgMuted, maxLines = 1)
                        HzText(hzFormatTokens(p.tokens), step = HzType.xs, color = c.fgSubtle, tabular = true, maxLines = 1)
                    }
                }
            }
        }
    }
    if (!compact) {
        full(modifier.fillMaxWidth())
        return
    }
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    Box {
        Row(
            modifier
                .height(24.dp)
                .hzFocusRing(look.focused, CircleShape, c.focusRing)
                .hoverable(source)
                .clickable(source, indication = null) {}
                .semantics { contentDescription = "Context ${pct.toInt()}% used, ${hzFormatTokens(used)} of ${hzFormatTokens(limit)} tokens" }
                .padding(horizontal = 6.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzProgressRing(pct, size = 16.dp, stroke = 2.dp, color = if (pct >= 95f) c.danger else if (pct >= 80f) c.warning else c.ink)
            HzText("${Math.round(pct)}%", step = HzType.sm, color = level, tabular = true, maxLines = 1)
        }
        if (look.hovered || look.focused) {
            HzAnchoredPopup(onDismiss = {}, side = HzSide.Top, align = HzAlign.Center, sideOffset = 8.dp, focusable = false) {
                Box(
                    Modifier.width(280.dp).hzOverlayPopIn()
                        .hzDepth(HzTheme.shadows.elevation3, RoundedCornerShape(HzTheme.radius.card), c.overlay)
                        .padding(16.dp),
                ) { full(Modifier.fillMaxWidth()) }
            }
        }
    }
}

