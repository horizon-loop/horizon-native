package com.horizonloop.mobile

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import com.horizonloop.core.hzSwitchGrip
import com.horizonloop.mobile.tokens.HzTokens

/**
 * A sunken pill track with a raised thumb on the selected option (44 tall, 3 inset, 2 between segments: the thumb
 * radius is 22 − 3 = 19, half its height).
 */
@Composable
fun HzSegmented(
    options: List<String>,
    selectedIndex: Int,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier,
    textStyle: TextStyle = HzType.chip,
) {
    val pad = HzTheme.size.segmentedPadding
    val gap = HzTheme.size.segmentedGap
    BoxWithConstraints(
        modifier
            .fillMaxWidth()
            .height(HzTheme.size.segmented)
            .testTag(HzTags.Tray)
            .hzDepth(HzTheme.depths.sunken, CircleShape)
            .padding(pad),
    ) {
        val n = options.size
        val segment = (maxWidth - gap * (n - 1)) / n
        val thumbX by animateDpAsState((segment + gap) * selectedIndex, tween(HzTokens.Motion.baseMs), label = "thumb")
        Box(
            Modifier
                .offset { IntOffset(thumbX.roundToPx(), 0) }
                .width(segment)
                .fillMaxHeight()
                .hzDepth(HzTheme.depths.raised, CircleShape),
        )
        Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(gap)) {
            options.forEachIndexed { i, label ->
                val selected = i == selectedIndex
                Box(
                    Modifier
                        .weight(1f)
                        .fillMaxHeight()
                        .testTag(HzTags.Key)
                        .hzSelectable(selected, CircleShape, Role.Tab) { if (!selected) hzSelectionHaptic(); onSelect(i) },
                    contentAlignment = Alignment.Center,
                ) {
                    HzText(
                        label,
                        style = textStyle,
                        color = if (selected) HzTheme.colors.fg else HzTheme.colors.muted,
                        maxLines = 1,
                    )
                }
            }
        }
    }
}

/** A 36 filter chip: flat tint, raised when [selected]. [trailing] holds a count or similar. */
@Composable
fun HzChip(
    text: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    trailing: (@Composable RowScope.() -> Unit)? = null,
) {
    Row(
        modifier = modifier
            .height(HzTheme.size.chip)
            .hzSelectable(selected, CircleShape, Role.Checkbox, onClick)
            .then(
                if (selected) Modifier.hzDepth(HzTheme.depths.raised, CircleShape)
                else Modifier.background(HzTheme.colors.hover, CircleShape),
            )
            .padding(horizontal = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        HzText(text, Modifier.testTag(HzTags.Label), style = HzType.chip, color = HzTheme.colors.fg, maxLines = 1)
        trailing?.invoke(this)
    }
}

enum class HzTone { Neutral, Ok, Risk, Warn, Accent }

/** A 24 status tag tinted by [tone], with an optional leading dot. */
@Composable
fun HzTag(text: String, modifier: Modifier = Modifier, tone: HzTone = HzTone.Neutral, dot: Boolean = false) {
    val c = HzTheme.colors
    val (bg, fg) = when (tone) {
        HzTone.Neutral -> c.hover to c.fg
        HzTone.Ok -> c.okTint to c.okFg
        HzTone.Risk -> c.riskTint to c.riskFg
        HzTone.Warn -> c.warnTint to c.warnFg
        HzTone.Accent -> c.accentTint to c.accentText
    }
    Row(
        modifier = modifier
            .height(HzTheme.size.tag)
            .background(bg, CircleShape)
            .padding(horizontal = 10.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (dot) Box(Modifier.size(HzTheme.size.dot).background(fg, CircleShape))
        HzText(text, Modifier.testTag(HzTags.Label), style = HzType.caption, color = fg, maxLines = 1)
    }
}

/**
 * A 38x22 switch, E2 "grip key, oval": a round sunken track padded 3 around a 20x16 pill key with two grip ridges
 * (concentric: 11 − 3 = 8); the track takes the raised accent fill when on.
 * Pass [onCheckedChange] = null when the surrounding row is the tap target (see [HzSwitchRow]).
 */
@Composable
fun HzSwitch(checked: Boolean, onCheckedChange: ((Boolean) -> Unit)?, modifier: Modifier = Modifier) {
    val track = RoundedCornerShape(HzTheme.radius.switchTrack)
    val knob = RoundedCornerShape(HzTheme.radius.switchKnob)
    val depths = HzTheme.depths
    val travel = HzTheme.size.switchWidth - HzTheme.size.switchPadding * 2 - HzTheme.size.switchKnobWidth
    val x by animateDpAsState(if (checked) travel else 0.dp, tween(HzTokens.Motion.baseMs), label = "knob")
    Box(
        modifier
            .size(HzTheme.size.switchWidth, HzTheme.size.switchHeight)
            .then(
                if (onCheckedChange != null) {
                    Modifier.hzToggleable(checked, track) { hzSelectionHaptic(); onCheckedChange(it) }
                } else {
                    Modifier
                },
            )
            .testTag(HzTags.Tray)
            .hzDepth(if (checked) depths.accent else depths.sunken, track)
            .padding(HzTheme.size.switchPadding),
    ) {
        Box(
            Modifier
                .offset { IntOffset(x.roundToPx(), 0) }
                .size(HzTheme.size.switchKnobWidth, HzTheme.size.switchKnob)
                .testTag(HzTags.Key)
                .hzDepth(depths.raised.copy(fill = listOf(HzTheme.colors.knob), stops = listOf(0f)), knob)
                .hzSwitchGrip(),
        )
    }
}

/**
 * A sunken input: rounded 14 × 52, or a 44 pill. Shows [placeholder] in muted while [state] is empty.
 */
@Composable
fun HzField(
    state: TextFieldState,
    placeholder: String,
    modifier: Modifier = Modifier,
    leadingIcon: ImageVector? = null,
    pill: Boolean = false,
    textStyle: TextStyle = HzType.body,
    lineLimits: TextFieldLineLimits = TextFieldLineLimits.SingleLine,
) {
    val shape = if (pill) CircleShape else RoundedCornerShape(HzTheme.radius.field)
    val colors = HzTheme.colors
    BasicTextField(
        state = state,
        modifier = modifier
            .height(if (pill) HzTheme.size.fieldPill else HzTheme.size.field)
            .hzDepth(HzTheme.depths.sunken, shape),
        lineLimits = lineLimits,
        textStyle = textStyle.merge(color = colors.fg),
        cursorBrush = SolidColor(colors.accent),
        decorator = { inner ->
            Row(
                Modifier.fillMaxSize().padding(horizontal = HzTheme.space.lg),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                CompositionLocalProvider(LocalHzContentColor provides colors.muted) {
                    if (leadingIcon != null) HzIcon(leadingIcon, size = HzTheme.size.iconSmall)
                    Box(Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                        if (state.text.isEmpty()) HzText(placeholder, style = textStyle, maxLines = 1)
                        inner()
                    }
                }
            }
        },
    )
}
