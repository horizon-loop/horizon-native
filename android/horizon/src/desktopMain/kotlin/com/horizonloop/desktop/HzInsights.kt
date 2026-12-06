package com.horizonloop.desktop

import androidx.compose.foundation.Canvas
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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import java.text.NumberFormat
import java.util.Currency
import java.util.Locale
import kotlin.math.abs

// ---------------------------------------------------------------------------------------------------------------
// Sparkline, delta pill, stat
// ---------------------------------------------------------------------------------------------------------------

/**
 * Minimal trend line (web `data/Sparkline.tsx`, fluid width): [data] drawn across the box 3 in from every edge, a 1.5
 * round line in the [tone]'s hue over an area fading from 28% to nothing, and a 5 dot on the last point. With [width]
 * null it fills its parent's width (the web's `width="100%"`: a 160 wide drawing stretched, so the side inset grows to
 * 3 / 160 of the width).
 */
@Composable
fun HzSparkline(
    data: List<Float>,
    modifier: Modifier = Modifier,
    tone: HzTone = HzTone.Accent,
    width: Dp? = null,
    height: Dp = 32.dp,
    area: Boolean = true,
    label: String = "Trend",
) {
    val c = HzTheme.colors
    val color = tone.hue(c)
    Canvas(
        modifier.then(if (width != null) Modifier.width(width) else Modifier.fillMaxWidth()).height(height)
            .semantics { contentDescription = label },
    ) {
        if (data.isEmpty()) return@Canvas
        val pad = 3.dp.toPx()
        val padX = if (width == null) pad * size.width / 160.dp.toPx() else pad
        val min = data.min()
        val max = data.max()
        val span = (max - min).takeIf { it != 0f } ?: 1f
        val step = if (data.size > 1) (size.width - padX * 2) / (data.size - 1) else 0f
        val pts = data.mapIndexed { i, v -> Offset(padX + i * step, pad + (1f - (v - min) / span) * (size.height - pad * 2)) }
        val line = Path().apply { pts.forEachIndexed { i, p -> if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) } }
        if (area && pts.size > 1) {
            val fill = Path().apply {
                addPath(line)
                lineTo(pts.last().x, size.height)
                lineTo(pts.first().x, size.height)
                close()
            }
            drawPath(fill, Brush.verticalGradient(listOf(color.copy(alpha = 0.28f), color.copy(alpha = 0f)), 0f, size.height))
        }
        drawPath(line, color, style = Stroke(1.5.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        drawCircle(color, 2.5.dp.toPx(), pts.last())
    }
}

/**
 * A metric's change (web `data/DeltaPill.tsx`): a 20 high `hover` pill, 8 padding, 6 gap, `xs`: the optional mono
 * [value], then an arrow (12) and the percentage in the tone's colour (by the sign unless [tone] is set; zero is
 * neutral without an arrow).
 */
@Composable
fun HzDeltaPill(delta: Float, modifier: Modifier = Modifier, value: String? = null, tone: HzTone? = null) {
    val c = HzTheme.colors
    val flat = delta == 0f
    val up = delta > 0f
    val t = tone ?: if (flat) HzTone.Neutral else if (up) HzTone.Success else HzTone.Danger
    val fg = t.fg(c)
    Row(
        modifier.height(20.dp).background(c.hover, CircleShape).padding(horizontal = 8.dp)
            .semantics { contentDescription = (if (flat) "" else if (up) "up " else "down ") + "${fixed(abs(delta).toDouble(), 1)}%" },
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (!value.isNullOrEmpty()) HzText(value, step = HzType.xs, color = c.fg, mono = true, tabular = true, maxLines = 1)
        Row(horizontalArrangement = Arrangement.spacedBy(2.dp), verticalAlignment = Alignment.CenterVertically) {
            if (!flat) HzIcon(if (up) HzIcons.ArrowUp else HzIcons.ArrowDown, size = 12.dp, color = if (t == HzTone.Ai) c.ai2 else fg)
            HzText("${fixed(abs(delta).toDouble(), 1)}%", step = HzType.xs, color = fg, weight = HzType.medium, tabular = true, maxLines = 1)
        }
    }
}

/**
 * A headline metric (web `data/Stat.tsx`): a caps label, the value (`2xl` semibold, tabular) with its [unit] and a
 * [HzDeltaPill] at the end of the row, then a fluid [HzSparkline] of [spark], 8 apart. [tone] colours the line and the
 * delta (by default the delta's sign).
 */
@Composable
fun HzStat(
    label: String,
    value: String,
    modifier: Modifier = Modifier,
    delta: Float? = null,
    unit: String? = null,
    spark: List<Float> = emptyList(),
    tone: HzTone? = null,
    icon: HzIcon? = null,
) {
    val c = HzTheme.colors
    Column(modifier, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
            if (icon != null) HzIcon(icon, size = 14.dp, color = c.fgSubtle)
            HzCaps(label)
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            HzText(value, Modifier.alignBy(FirstBaseline), HzType.xxl, c.fg, HzType.semibold, tabular = true, maxLines = 1)
            if (unit != null) HzText(unit, Modifier.alignBy(FirstBaseline), HzType.sm, c.fgMuted, maxLines = 1)
            Spacer(Modifier.weight(1f))
            if (delta != null) HzDeltaPill(delta, Modifier.alignBy(FirstBaseline), tone = tone)
        }
        if (spark.size > 1) HzSparkline(spark, tone = tone ?: if ((delta ?: 0f) >= 0f) HzTone.Success else HzTone.Danger)
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Insight carousel
// ---------------------------------------------------------------------------------------------------------------

/** One metric card of an [HzInsightCarousel] (web `Insight`). */
data class HzInsight(
    val id: String,
    val title: String,
    val value: String? = null,
    val delta: Float? = null,
    val body: String? = null,
    val series: List<Float> = emptyList(),
    val tone: HzTone? = null,
)

/**
 * Metric cards a page at a time (web `ai/InsightCarousel.tsx`): [pageSize] [HzCard]s per row, 12 apart, each an
 * [HzStat] and its body text; with more than one page a pager under them (previous, a dot per page, next, "Page N of
 * M"). [page] controls the page, else [defaultPage].
 */
@Composable
fun HzInsightCarousel(
    insights: List<HzInsight>,
    modifier: Modifier = Modifier,
    pageSize: Int = 3,
    page: Int? = null,
    defaultPage: Int = 0,
    onPageChange: (Int) -> Unit = {},
) {
    val c = HzTheme.colors
    var own by remember { mutableStateOf(defaultPage) }
    val size = maxOf(1, pageSize)
    val pages = maxOf(1, (insights.size + size - 1) / size)
    val at = (page ?: own).coerceIn(0, pages - 1)
    val go = { n: Int -> val to = n.coerceIn(0, pages - 1); if (to != at) { if (page == null) own = to; onPageChange(to) } }
    Column(modifier.semantics { contentDescription = "Insights" }, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            val visible = insights.drop(at * size).take(size)
            for (i in 0 until size) {
                val ins = visible.getOrNull(i)
                if (ins == null) {
                    Spacer(Modifier.weight(1f))
                } else {
                    HzCard(Modifier.weight(1f).semantics { contentDescription = ins.title }) {
                        HzStat(ins.title, ins.value ?: "n/a", delta = ins.delta, tone = ins.tone, spark = ins.series)
                        if (ins.body != null) HzText(ins.body, step = HzType.sm, color = c.fgMuted)
                    }
                }
            }
        }
        if (pages > 1) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally), verticalAlignment = Alignment.CenterVertically) {
                HzIconButton(HzIcons.ChevronLeft, "Previous page", { go(at - 1) }, size = HzSize.Sm, enabled = at > 0, tooltip = false)
                Row {
                    for (n in 0 until pages) {
                        Box(
                            Modifier.size(HzTheme.sizes.controlSm).clickable { go(n) }.semantics { contentDescription = "Go to page ${n + 1}"; selected = n == at },
                            contentAlignment = Alignment.Center,
                        ) {
                            Box(
                                Modifier.width(if (n == at) 16.dp else 6.dp).height(6.dp)
                                    .then(if (n == at) Modifier.background(HzTheme.gradients.ink.brush(), CircleShape) else Modifier.background(c.lineStrong, CircleShape)),
                            )
                        }
                    }
                }
                HzIconButton(HzIcons.ChevronRight, "Next page", { go(at + 1) }, size = HzSize.Sm, enabled = at < pages - 1, tooltip = false)
                HzText("Page ${at + 1} of $pages", Modifier.padding(start = 8.dp), HzType.sm, c.fgMuted, tabular = true, maxLines = 1)
            }
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Token usage
// ---------------------------------------------------------------------------------------------------------------

/** `Intl.NumberFormat("en-US", { style: "currency" })`, or "CODE 0.00" for an unknown code. */
fun hzMoney(value: Double, currency: String): String = runCatching {
    NumberFormat.getCurrencyInstance(Locale.US).apply { this.currency = Currency.getInstance(currency) }.format(value)
}.getOrElse { "$currency ${fixed(value, 2)}" }

/**
 * Spend and token totals for a period (web `ai/TokenUsage.tsx`): an [HzCard] at most 384 wide (`max-w-sm`, even when
 * [modifier] fills its parent) titled "Token usage" with the [period]: the caps "Cost" over the cost (`2xl`
 * semibold), a budget bar when [budget] is set (warning from 80%), Input / Output / Cached in three columns (caps over
 * `md` medium), and the [history] trend.
 */
@Composable
fun HzTokenUsage(
    modifier: Modifier = Modifier,
    input: Long? = null,
    output: Long? = null,
    cached: Long? = null,
    cost: Double? = null,
    currency: String = "USD",
    period: String? = null,
    history: List<Float> = emptyList(),
    budget: Double = 0.0,
) {
    val c = HzTheme.colors
    HzCard(Modifier.widthIn(max = 384.dp).then(modifier), title = "Token usage", description = period) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            HzCaps("Cost")
            HzText(if (cost == null) "—" else hzMoney(cost, currency), step = HzType.xxl, color = c.fg, weight = HzType.semibold, tabular = true, maxLines = 1)
        }
        if (budget > 0) {
            val ratio = (cost ?: 0.0) / budget
            HzProgressBar(
                value = ((cost ?: 0.0) / budget * 100).toFloat(),
                tone = if (ratio >= 0.8) HzProgressTone.Warning else HzProgressTone.Ink,
                label = "Budget ${hzMoney(budget, currency)}",
            )
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for ((label, n) in listOf("Input" to input, "Output" to output, "Cached" to cached)) {
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    HzCaps(label)
                    HzText(n?.let { hzFormatTokens(it) } ?: "—", step = HzType.md, color = c.fg, weight = HzType.medium, tabular = true, maxLines = 1)
                }
            }
        }
        if (history.size > 1) HzSparkline(history, tone = HzTone.Neutral, height = 36.dp, label = "Token usage over the last ${history.size} days")
    }
}

// ---------------------------------------------------------------------------------------------------------------
// Session list
// ---------------------------------------------------------------------------------------------------------------

/** One agent session (web `SessionItem`). */
data class HzSessionItem(
    val id: String,
    val title: String,
    val status: HzAgentState,
    val updated: String,
    val branch: String? = null,
    val added: Int? = null,
    val removed: Int? = null,
    val unread: Boolean = false,
)

/** Test tags of the session list. */
object HzSessionListTags {
    const val Row = "hz-session"
}

private fun HzAgentState.dot(): HzStatus = when (this) {
    HzAgentState.Idle -> HzStatus.Idle
    HzAgentState.Thinking, HzAgentState.Acting -> HzStatus.Ai
    HzAgentState.Waiting -> HzStatus.Warning
    HzAgentState.Error -> HzStatus.Error
    HzAgentState.Done -> HzStatus.Success
}

/**
 * Sessions of an agent (web `ai/SessionList.tsx`): a 36 high header ("Sessions", `base` medium, and a small keycap New
 * session button), then rows with one raised highlight gliding between them (key radius, 10 / 8 padding): a status dot,
 * the title (semibold while unread), a warning dot while it waits for you, the time; below, 18 in, the branch chip
 * (`xs` mono on `hover-2`) and the line changes (+added in success, −removed in danger). The selected row is
 * `selected`. Roving focus: Up/Down/Home/End move, Enter or Space selects; click selects.
 */
@Composable
fun HzSessionList(
    sessions: List<HzSessionItem>,
    modifier: Modifier = Modifier,
    value: String? = null,
    defaultValue: String? = null,
    onValueChange: (String) -> Unit = {},
    onNew: () -> Unit = {},
) {
    val c = HzTheme.colors
    var own by remember { mutableStateOf(defaultValue) }
    val sel = value ?: own
    val setSel = { id: String -> if (value == null) own = id; onValueChange(id) }
    val ids = sessions.map { it.id }
    val roving = remember { HzRoving() }
    val glide = remember { HzGlide() }
    val tabId = listOf(roving.focusId, sel).firstOrNull { it != null && it in ids } ?: ids.firstOrNull()
    HzRovingEffect(roving)
    val key = RoundedCornerShape(HzTheme.radius.key)
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(Modifier.fillMaxWidth().height(36.dp).padding(start = 10.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            HzText("Sessions", Modifier.weight(1f), HzType.base, c.fg, HzType.medium, maxLines = 1)
            HzIconButton(HzIcons.Plus, "New session", onNew, variant = HzButtonVariant.Secondary, size = HzSize.Sm)
        }
        Box(
            Modifier
                .semantics { contentDescription = "Sessions" }
                .onPreviewKeyEvent { e ->
                    if (!e.plainDown()) return@onPreviewKeyEvent false
                    val cur = ids.indexOf(roving.focusId ?: tabId)
                    if (cur < 0) return@onPreviewKeyEvent false
                    when (e.key) {
                        Key.DirectionDown -> roving.focus(ids[minOf(ids.lastIndex, cur + 1)])
                        Key.DirectionUp -> roving.focus(ids[maxOf(0, cur - 1)])
                        Key.MoveHome -> roving.focus(ids.first())
                        Key.MoveEnd -> roving.focus(ids.last())
                        Key.Enter, Key.NumPadEnter, Key.Spacebar -> setSel(ids[cur])
                        else -> return@onPreviewKeyEvent false
                    }
                    true
                }
                .hzGlideContainer(glide),
        ) {
            HzGlideHighlight(glide, key)
            Column(Modifier.fillMaxWidth()) {
                for (s in sessions) androidx.compose.runtime.key(s.id) {
                    HzGlideRowLifecycle(glide, s.id)
                    val source = remember { MutableInteractionSource() }
                    val focused by source.collectIsFocusedAsState()
                    Column(
                        Modifier
                            .testTag(HzSessionListTags.Row)
                            .fillMaxWidth()
                            .hzFocusRing(focused, key, c.focusRing)
                            .then(if (sel == s.id) Modifier.background(c.selected, key) else Modifier)
                            .hzGlideRow(glide, s.id, true)
                            .focusRequester(roving.requester(s.id))
                            .focusProperties { canFocus = s.id == tabId }
                            .onFocusChanged { if (it.isFocused) roving.focusId = s.id }
                            .clickable(source, indication = null) { roving.focusId = s.id; setSel(s.id) }
                            .semantics {
                                selected = sel == s.id
                                stateDescription = s.status.text + if (s.unread) ", unread" else ""
                            }
                            .padding(horizontal = 10.dp, vertical = 8.dp),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
                            HzStatusDot(s.status.dot(), pulse = !HzTheme.reducedMotion)
                            HzText(s.title, Modifier.weight(1f), HzType.base, c.fg, if (s.unread) HzType.semibold else HzType.regular, maxLines = 1)
                            if (s.status == HzAgentState.Waiting) {
                                Box(Modifier.size(12.dp).background(c.surface, CircleShape).padding(2.dp).background(c.warning, CircleShape))
                            }
                            HzText(s.updated, step = HzType.xs, color = c.fgSubtle, tabular = true, maxLines = 1)
                        }
                        if (s.branch != null || s.added != null) {
                            Row(Modifier.fillMaxWidth().padding(start = 18.dp), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                                if (s.branch != null) {
                                    Row(
                                        Modifier.weight(1f, fill = false).height(18.dp).background(c.hover2, RoundedCornerShape(HzTheme.radius.chip)).padding(horizontal = 6.dp),
                                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        HzIcon(HzIcons.GitBranch, size = 12.dp, color = c.fgMuted)
                                        HzText(s.branch, step = HzType.xs, color = c.fgMuted, mono = true, maxLines = 1)
                                    }
                                }
                                Spacer(Modifier.weight(1f))
                                if (s.added != null && s.removed != null) {
                                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                        HzText("+${s.added}", step = HzType.xs, color = c.successFg, mono = true, tabular = true, maxLines = 1)
                                        HzText("−${s.removed}", step = HzType.xs, color = c.dangerFg, mono = true, tabular = true, maxLines = 1)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
