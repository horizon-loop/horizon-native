package com.horizonloop.desktop.gallery

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.FlowRowScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.horizonloop.desktop.HzText
import com.horizonloop.desktop.HzTheme
import com.horizonloop.desktop.LocalHzWindowControls
import androidx.compose.runtime.CompositionLocalProvider
import com.horizonloop.desktop.HzType
import com.horizonloop.desktop.hzDepth
import com.horizonloop.desktop.tokens.HzDesktopColors
import com.horizonloop.desktop.tokens.HzDesktopTokens
import kotlin.math.roundToInt

/**
 * One web playground story rebuilt natively: [id] names the shot (`<id>-<theme>.png`) and the reference it is scored
 * against (`docs/desktop/reference/manifest.json`); [width] x [height] is the reference's CSS size (the shot is 2x).
 * [content] fills that box: a [SpecimenFrame], a [ThemeBlockFrame] or a [PickFrame], exactly as the reference crop.
 * A story without a web reference yet ([referenced] false) shows in the gallery only and is not shot.
 */
class Story(val id: String, val width: Int, val height: Int, val referenced: Boolean = true, val content: @Composable () -> Unit)

/**
 * True while a story is shot (the web playground's single-section mode): menus, popovers, select lists, tooltips and
 * dialogs render open, as in the references. In the gallery app they start closed with working triggers.
 */
val LocalStoryShot = staticCompositionLocalOf { false }

/**
 * The playground's Specimen card (`playground/src/Section.tsx`): surface, `shadow-hz-1`, card radius, padding 20, the
 * label (xs, subtle, uppercase, wide tracking) 16 above the content. The reference crop is the card itself, so the
 * card fills the story box; the page canvas shows only in its corners.
 */
@Composable
fun SpecimenFrame(label: String, content: @Composable ColumnScope.() -> Unit) {
    val c = HzTheme.colors
    Box(Modifier.fillMaxSize().background(c.canvas)) {
        Column(
            Modifier.fillMaxSize()
                .hzDepth(HzTheme.shadows.elevation1, RoundedCornerShape(HzDesktopTokens.Radius.card), c.surface)
                .padding(20.dp),
        ) {
            HzText(
                label.uppercase(), step = HzType.xs, color = c.fgSubtle,
                tracking = HzDesktopTokens.Type.Tracking.wide,
            )
            Spacer(Modifier.height(16.dp))
            content()
        }
    }
}

/**
 * A themed block inside a Specimen card (the sections' `both()` helper: `HorizonProvider` with `rounded-hz-card p-4`,
 * canvas unless the section sets [background]). The crop is the block; the card's surface shows in its corners.
 */
@Composable
fun ThemeBlockFrame(
    background: (HzDesktopColors) -> Color = { it.canvas },
    content: @Composable BoxScope.() -> Unit,
) {
    val c = HzTheme.colors
    Box(Modifier.fillMaxSize().background(c.surface)) {
        Box(
            Modifier.fillMaxSize().background(background(c), RoundedCornerShape(HzDesktopTokens.Radius.card)).padding(16.dp),
            content = content,
        )
    }
}

/**
 * A pick: part of a frame, [pad] around it, on the [background] behind it. [content] is laid out unconstrained and
 * shifted so that the element tagged with [PickScope.target] sits at ([pad], [pad]); everything else it draws stays
 * where the frame would put it (the reference hides the frame's other children but keeps their ancestors).
 */
@Composable
fun PickFrame(
    pad: Dp = 8.dp,
    background: (HzDesktopColors) -> Color = { it.surface },
    content: @Composable PickScope.() -> Unit,
) {
    var origin by remember { mutableStateOf<Offset?>(null) }
    var box by remember { mutableStateOf(Offset.Zero) }
    val scope = remember { PickScope { origin = it } }
    Box(
        Modifier.fillMaxSize().background(background(HzTheme.colors)).onGloballyPositioned { box = it.boundsInRoot().topLeft },
    ) {
        Layout({ scope.content() }) { measurables, constraints ->
            val placeables = measurables.map { it.measure(Constraints()) }
            layout(constraints.maxWidth, constraints.maxHeight) {
                val o = origin
                val shift = if (o == null) Offset.Zero else Offset(pad.toPx() - (o.x - box.x), pad.toPx() - (o.y - box.y))
                placeables.forEach { it.place(shift.x.roundToInt(), shift.y.roundToInt()) }
            }
        }
    }
}

/** Marks the picked element of a [PickFrame]. */
class PickScope(private val onTarget: (Offset) -> Unit) {
    private var current: Offset? = null

    /** The pick: its top left (before the shift) goes to the frame's padding corner. */
    fun Modifier.target(): Modifier = onGloballyPositioned {
        val p = it.boundsInRoot().topLeft
        if (current == null) {
            current = p
            onTarget(p)
        }
    }
}

/** Web `Stack`: a column with a fixed gap (`gap={n}` is n × 4 px). */
@Composable
fun Stack(gap: Dp, modifier: Modifier = Modifier, alignment: Alignment.Horizontal = Alignment.Start, content: @Composable ColumnScope.() -> Unit) {
    Column(modifier, verticalArrangement = Arrangement.spacedBy(gap), horizontalAlignment = alignment, content = content)
}

/** Web `Inline wrap`: a row with a fixed gap (`gap={n}` is n × 4 px) that wraps, items centred vertically. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun Inline(gap: Dp, modifier: Modifier = Modifier, content: @Composable FlowRowScope.() -> Unit) {
    FlowRow(
        modifier,
        horizontalArrangement = Arrangement.spacedBy(gap),
        verticalArrangement = Arrangement.spacedBy(gap),
        itemVerticalAlignment = Alignment.CenterVertically,
        content = content,
    )
}

/** A gallery page of stories: each at its reference size with its id above. */
@Composable
fun StoriesPage(title: String, description: String, stories: List<Story>) {
    Page(title, description) {
        for (story in stories) {
            Column(verticalArrangement = Arrangement.spacedBy(HzDesktopTokens.Space.s8)) {
                Caps(story.id)
                // A story is a specimen at its reference size (wider ones run past a narrow page), never the window's
                // chrome (its title bars draw their own mock lights).
                Box(Modifier.wrapContentWidth(Alignment.Start, unbounded = true).size(story.width.dp, story.height.dp)) {
                    CompositionLocalProvider(LocalHzWindowControls provides null) { story.content() }
                }
            }
        }
    }
}

/** Every story the gallery shoots, by family. */
val allStories: List<Story>
    get() = GalleryPage.entries.flatMap { it.stories() }.filter { it.referenced }
