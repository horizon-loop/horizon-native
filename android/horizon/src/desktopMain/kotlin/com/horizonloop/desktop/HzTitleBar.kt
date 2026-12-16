package com.horizonloop.desktop

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.colorspace.ColorSpaces
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzTextStep
import kotlin.math.cos
import kotlin.math.sin

/** Web `TitleBar` `platform`: macOS has traffic lights at the start; Windows and Linux window buttons at the end. */
enum class HzTitleBarPlatform { Mac, Windows, Linux }

/** Test tags of the title bar's parts. */
object HzTitleBarTags {
    const val Bar = "hz-titlebar"
    const val Lights = "hz-titlebar-lights"
    const val WindowButtons = "hz-titlebar-window-buttons"
}

/** OKLCH (lightness 0..1, chroma, hue in degrees) as sRGB. */
internal fun hzOklch(l: Float, c: Float, h: Float): Color {
    val r = Math.toRadians(h.toDouble())
    return Color(l, c * cos(r).toFloat(), c * sin(r).toFloat(), 1f, ColorSpaces.Oklab).convert(ColorSpaces.Srgb)
}

/** The traffic-light hues of the mock (web `LIGHTS`: fixed on purpose, no theme token represents them). */
private val LIGHTS = listOf(hzOklch(0.68f, 0.2f, 25f), hzOklch(0.80f, 0.16f, 80f), hzOklch(0.72f, 0.17f, 150f))

/** The traffic lights' row: three 12px lights 8 apart (52 wide); the bar keeps it free for the native ones. */
private val LIGHTS_WIDTH = 52.dp

/**
 * The window title bar on the canvas (web `shell/TitleBar.tsx`): 44 high (an [HzWindow]'s `titleBarHeight` inside
 * one), 12 side padding, items 6 apart and centred on the row, `base`
 * text. On [HzTitleBarPlatform.Mac] the traffic lights come first (12 after them); then the [project] chip (an 18px
 * categorical tile with its initials, the name, an up-down chevron) and the [branch] chip (`fg-muted`, branch icon);
 * then, at the end, [runWidget] (an [HzRunControl]) and the window actions as bare ghost keys (HorizonUI 1.1: docked
 * in chrome, so no tray): [onStop] adds the danger Stop key and a groove first, then Ask Apollo, Search and
 * Settings ([actions] replaces them). [aiActive] makes the Apollo key glow with the AI glow, show the AI live dot and
 * sit pressed. On Windows and Linux the small minimise, maximise and close buttons end the row.
 *
 * In an [HzWindow] the bar is the window's: [platform] follows its chrome, a native macOS window keeps its own
 * lights (the bar leaves their room: the web's 12 + 52 + 12, or the system's inset when wider), a drawn window's
 * buttons act on it, and the bar's free space drags the window (double click maximises). Over a JetBrains Runtime
 * custom title bar the system drags and zooms: the bar reports each pointer event's hit test instead (its controls
 * take what they consume, the rest is title bar). Outside a window the lights and buttons are drawn as a mock.
 */
@Composable
fun HzTitleBar(
    modifier: Modifier = Modifier,
    project: String? = null,
    branch: String? = null,
    runWidget: (@Composable () -> Unit)? = null,
    actions: (@Composable RowScope.() -> Unit)? = null,
    platform: HzTitleBarPlatform? = null,
    aiActive: Boolean = false,
    onStop: (() -> Unit)? = null,
    onAskApollo: () -> Unit = {},
    onSearch: () -> Unit = {},
    onSettings: () -> Unit = {},
    onProjectClick: () -> Unit = {},
    onBranchClick: () -> Unit = {},
) {
    val window = LocalHzWindowControls.current
    val os = System.getProperty("os.name").orEmpty().lowercase()
    val shown = platform ?: when (window?.chrome) {
        HzWindowChrome.MacNative, null -> HzTitleBarPlatform.Mac
        HzWindowChrome.Drawn -> if (os.startsWith("windows")) HzTitleBarPlatform.Windows else HzTitleBarPlatform.Linux
    }
    val c = HzTheme.colors
    val native = window?.nativeTitleBar
    Row(
        modifier
            .testTag(HzTitleBarTags.Bar)
            .fillMaxWidth()
            .height(window?.titleBarHeight ?: HzTitleBarHeight.dp)
            .then(if (native != null) Modifier.hzNativeTitleBarHitTest(native) else Modifier.hzWindowDragArea(window))
            .padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(LocalHzContentColor provides c.fg) {
            if (shown == HzTitleBarPlatform.Mac) {
                if (window?.chrome == HzWindowChrome.MacNative) {
                    // The system draws the lights here: keep their room free. The web's room is 12 + 52 + 12 (the
                    // chip at 82). A system inset ends with a margin after its buttons (JBR reports 84 on a 44pt
                    // bar): the chip may take 12 of it, as the web's 12 after its mock lights.
                    val room = maxOf((native?.leftInset ?: 0.dp) - 12.dp, 12.dp + LIGHTS_WIDTH + 12.dp)
                    Spacer(Modifier.width(room - 12.dp))
                } else {
                    Row(
                        Modifier.testTag(HzTitleBarTags.Lights).padding(end = 12.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        for (light in LIGHTS) Box(Modifier.size(12.dp).background(light, CircleShape))
                    }
                }
            }
            if (project != null) {
                HzTitleChip("Project $project", onProjectClick) {
                    Box(
                        Modifier.testTag(HzTags.Item).size(18.dp).background(c.cat2, RoundedCornerShape(HzTheme.radius.chip)),
                        contentAlignment = Alignment.Center,
                    ) {
                        BasicText(
                            hzInitials(project),
                            style = hzTextStyle(HzTextStep(9.sp, 9.sp), HzType.semibold, c.onFill),
                            maxLines = 1,
                            softWrap = false,
                        )
                    }
                    HzText(project, Modifier.testTag(HzTags.Item), step = HzType.base, weight = HzType.medium, maxLines = 1)
                    HzIcon(HzIcons.ChevronsUpDown, Modifier.testTag(HzTags.Item), size = 14.dp, color = c.fgSubtle)
                }
            }
            if (branch != null) {
                HzTitleChip("Branch $branch", onBranchClick, fg = c.fgMuted) {
                    HzIcon(HzIcons.GitBranch, Modifier.testTag(HzTags.Item), size = 14.dp)
                    HzText(branch, Modifier.testTag(HzTags.Item), step = HzType.base, weight = HzType.medium, maxLines = 1)
                }
            }
            Spacer(Modifier.weight(1f))
            runWidget?.invoke()
            Row(
                Modifier.semantics { contentDescription = "Window actions" },
                horizontalArrangement = Arrangement.spacedBy(4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (actions != null) {
                    actions()
                } else {
                    if (onStop != null) {
                        HzKey(HzIcons.Stop, "Stop all", onClick = onStop, size = HzKeySize.Sm, shape = HzKeyShape.Round, look = HzKeyLook.Ghost, tone = HzKeyTone.Danger)
                        HzGroove(Modifier.height(16.dp))
                    }
                    Box(if (aiActive) Modifier.hzShadow(HzTheme.shadows.aiGlow, CircleShape) else Modifier) {
                        HzKey(
                            HzIcons.Sparkles, if (aiActive) "Ask Apollo, working" else "Ask Apollo", onClick = onAskApollo,
                            size = HzKeySize.Sm, shape = HzKeyShape.Round, look = HzKeyLook.Ghost, tone = HzKeyTone.Ai,
                            state = if (aiActive) HzControlState.Pressed else null,
                            live = if (aiActive) HzLive.Ai else null,
                        )
                    }
                    HzKey(HzIcons.Search, "Search", onClick = onSearch, size = HzKeySize.Sm, shape = HzKeyShape.Round, look = HzKeyLook.Ghost)
                    HzKey(HzIcons.Settings, "Settings", onClick = onSettings, size = HzKeySize.Sm, shape = HzKeyShape.Round, look = HzKeyLook.Ghost)
                }
            }
            if (shown != HzTitleBarPlatform.Mac) {
                Row(Modifier.testTag(HzTitleBarTags.WindowButtons).padding(start = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    val maximized = window?.maximized == true
                    HzIconButton(HzIcons.WindowMinimize, "Minimize window", { window?.minimize() }, size = HzSize.Sm)
                    HzIconButton(
                        HzIcons.WindowMaximize, if (maximized) "Restore window" else "Maximize window", { window?.toggleMaximize() },
                        size = HzSize.Sm,
                    )
                    HzIconButton(HzIcons.WindowClose, "Close window", { window?.close() }, size = HzSize.Sm)
                }
            }
        }
    }
}

/**
 * The pill chip of the title bar and the run control (web `CHIP`): 28 high, 12 side padding, items 8 apart, `base`
 * medium, 14px icons, hover `hover` unless it has its own [fill].
 */
@Composable
internal fun HzTitleChip(
    label: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    fg: Color = HzTheme.colors.fg,
    fill: Color? = null,
    content: @Composable RowScope.() -> Unit,
) {
    val c = HzTheme.colors
    val source = remember { MutableInteractionSource() }
    val look = hzLook(source)
    val bg = fill ?: if (look.hovered) c.hover else Color.Transparent
    Row(
        modifier
            .testTag(HzTags.Key)
            .height(28.dp)
            .hzFocusRing(look.focused, CircleShape, c.focusRing)
            .background(bg, CircleShape)
            .clickable(source, indication = null, role = Role.Button, onClick = onClick)
            .semantics { contentDescription = label }
            .padding(horizontal = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        CompositionLocalProvider(LocalHzContentColor provides fg, LocalHzIconSize provides 14.dp) { content() }
    }
}

/** Web `RunControl` `status`. */
enum class HzRunStatus { Idle, Running, Debugging, Building }

/**
 * Run configuration chip and run buttons (web `shell/RunControl.tsx`), items 4 apart. The chip names the current
 * configuration with a down chevron and opens a radio menu of [configurations]; while live it takes the status tone's
 * tint with a 6px dot (running success, debugging info, building warning), and building lays a 2px indeterminate
 * warning bar along its bottom, 16 in from each end. Idle: Run and Debug buttons; live: Rerun (not while building) and
 * a danger Stop. [configuration] is controlled when not null, else it starts at [defaultConfiguration].
 */
@Composable
fun HzRunControl(
    modifier: Modifier = Modifier,
    status: HzRunStatus = HzRunStatus.Idle,
    configuration: String? = null,
    defaultConfiguration: String? = null,
    configurations: List<String> = emptyList(),
    onConfigurationChange: (String) -> Unit = {},
    onRun: () -> Unit = {},
    onDebug: () -> Unit = {},
    onStop: () -> Unit = {},
) {
    var own by remember { mutableStateOf(defaultConfiguration ?: configurations.firstOrNull().orEmpty()) }
    val current = configuration ?: own
    val all = if (current.isEmpty() || current in configurations) configurations else listOf(current) + configurations
    val c = HzTheme.colors
    val tone = when (status) {
        HzRunStatus.Idle -> null
        HzRunStatus.Running -> HzTone.Success
        HzRunStatus.Debugging -> HzTone.Info
        HzRunStatus.Building -> HzTone.Warning
    }
    val items = listOf(
        HzMenuItem.Radio(
            "configurations", current, all.map { HzMenuOption(it, it) },
            onValueChange = {
                if (configuration == null) own = it
                onConfigurationChange(it)
            },
        ),
    )
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        Box {
            HzDropdownMenu(items, trigger = { toggle ->
                val name = "$current, ${if (tone == null) "configuration" else status.name.lowercase()}"
                HzTitleChip(name, toggle, fg = tone?.onTint(c) ?: c.fg, fill = tone?.tint(c)) {
                    if (tone != null) {
                        Box(
                            Modifier.testTag(HzTags.Item).size(6.dp).hzRingPulse(tone.hue(c), CircleShape)
                                .background(tone.fill(c), CircleShape),
                        )
                    }
                    HzText(current, Modifier.testTag(HzTags.Item), step = HzType.base, weight = HzType.medium, maxLines = 1)
                    HzIcon(HzIcons.ChevronDown, Modifier.testTag(HzTags.Item), size = 14.dp, color = c.fgSubtle)
                }
            })
            if (status == HzRunStatus.Building) {
                // Over the chip, never sizing it: `absolute inset-x-4 bottom-0`.
                Box(Modifier.matchParentSize().padding(horizontal = 16.dp), contentAlignment = Alignment.BottomCenter) {
                    HzProgressBar(
                        null, tone = HzProgressTone.Warning, size = HzProgressSize.Xs, contentDescription = "Building $current",
                    )
                }
            }
        }
        if (tone != null) {
            if (status != HzRunStatus.Building) HzIconButton(HzIcons.Rerun, "Rerun", onRun, size = HzSize.Sm)
            HzDangerIconButton(HzIcons.Stop, "Stop", onStop)
        } else {
            HzIconButton(HzIcons.Play, "Run", onRun, size = HzSize.Sm)
            HzIconButton(HzIcons.Debug, "Debug", onDebug, size = HzSize.Sm)
        }
    }
}

/** A small ghost icon button whose glyph is `danger` (web `IconButton className="text-hz-danger"`). */
@Composable
private fun HzDangerIconButton(icon: HzIcon, label: String, onClick: () -> Unit) {
    val danger = HzTheme.colors.danger
    HzTooltip(label, side = HzSide.Bottom) {
        HzButton(
            text = null, onClick = onClick, variant = HzButtonVariant.Ghost, size = HzSize.Sm, square = true,
            leading = { HzIcon(icon, color = danger) }, contentDescription = label,
        )
    }
}
