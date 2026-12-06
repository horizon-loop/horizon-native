package com.horizonloop.a2ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.isSpecified
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.horizonloop.mobile.HzCard
import com.horizonloop.mobile.HzIcon
import com.horizonloop.mobile.HzIconButton
import com.horizonloop.mobile.HzIcons
import com.horizonloop.mobile.HzText
import com.horizonloop.mobile.HzTheme
import com.horizonloop.mobile.HzType
import com.horizonloop.mobile.LocalHzContentColor
import com.horizonloop.mobile.hzDepth
import com.horizonloop.mobile.tokens.HzTokens

// Basic Catalog content views: Text, Image, Icon, Video, AudioPlayer.

/** `Text`: Markdown blocks in body type; `caption` muted caption; `h1`…`h5` as headings. */
@Composable
internal fun A2uiComponentScope.MobileText(props: HzProps, modifier: Modifier) {
    val text = props.text("text")
    when (val variant = props.string("variant") ?: "body") {
        "caption" -> {
            val colors = HzTheme.colors
            HzText(A2uiMarkdown.inline(text, colors), modifier, style = HzType.caption, color = colors.muted)
        }
        "h1", "h2", "h3", "h4", "h5" -> MarkdownHeading(variant.drop(1).toInt(), text, modifier)
        else -> MarkdownBlocks(text, modifier)
    }
}

/**
 * `Image`: the variant's frame (icon 24, avatar 40 round, small 96, medium 180, large 280, header 200 tall) in the
 * sunken fill until the bitmap arrives. No image library: [A2uiImages] loads `http(s)`, `data:` and `file:` URLs.
 */
@Composable
internal fun A2uiComponentScope.MobileImage(props: HzProps, modifier: Modifier) {
    val variant = props.string("variant") ?: "mediumFeature"
    val (width, height) = when (variant) {
        "icon" -> 24.dp to 24.dp
        "avatar" -> 40.dp to 40.dp
        "smallFeature" -> 96.dp to 96.dp
        "largeFeature" -> null to 280.dp
        "header" -> null to 200.dp
        else -> null to 180.dp
    }
    val radius = when {
        variant == "avatar" -> height / 2
        height <= 24.dp -> 4.dp
        height <= 96.dp -> HzTheme.radius.card / 2
        else -> HzTheme.radius.card
    }
    val shape = RoundedCornerShape(radius)
    val bitmap = A2uiImages.load(props.string("url"))
    val description = props.string("description")
    Box(
        modifier
            .then(if (width != null) Modifier.size(width, height) else Modifier.fillMaxWidth().height(height))
            .clip(shape)
            .then(if (bitmap == null) Modifier.hzDepth(HzTheme.depths.sunken, shape) else Modifier)
            .then(
                // The surface applies an `@accessibility` label; the image's own description stands in without one.
                if (props.accessibility.label == null && description != null) {
                    Modifier.semantics { contentDescription = description }
                } else {
                    Modifier
                },
            ),
    ) {
        if (bitmap != null) {
            Image(
                bitmap,
                contentDescription = null,
                modifier = Modifier.fillMaxSize(),
                contentScale = when (props.string("fit")) {
                    "contain" -> ContentScale.Fit
                    "scaleDown" -> ContentScale.Inside
                    "none" -> ContentScale.None
                    "fill" -> ContentScale.FillBounds
                    else -> ContentScale.Crop
                },
            )
        }
    }
}

/** A minimal image loader for `Image` and `Video.posterUrl`: decoded bitmaps in a small memory cache (32). */
internal object A2uiImages {
    private const val CAPACITY = 32

    // Read and written on the main thread only (composition and produceState's main-thread continuation).
    private val cache = LinkedHashMap<String, ImageBitmap>()

    private fun cached(url: String): ImageBitmap? {
        val bitmap = cache.remove(url) ?: return null
        cache[url] = bitmap
        return bitmap
    }

    private fun store(url: String, bitmap: ImageBitmap) {
        cache[url] = bitmap
        while (cache.size > CAPACITY) cache.remove(cache.keys.first())
    }

    /** The bitmap at [url], null while it loads or when it cannot be read. */
    @Composable
    fun load(url: String?): ImageBitmap? {
        if (url.isNullOrEmpty()) return null
        val state = produceState(cached(url), url) {
            if (value == null) value = loadImage(url.trim())?.also { store(url, it) }
        }
        return state.value
    }
}

/**
 * `Icon`: the Basic Catalog names and raw SVG paths (`{"svgPath": ...}`) as Lucide outlines (stroke 1.75); other
 * names as HorizonUI icons. Decorative unless `@accessibility` labels it.
 */
@Composable
internal fun A2uiComponentScope.MobileIcon(props: HzProps, modifier: Modifier) {
    val m = if (props.accessibility.label != null) modifier else modifier.clearAndSetSemantics {}
    val content = LocalHzContentColor.current
    val tint = if (content.isSpecified) content else HzTheme.colors.fg
    val name = props.json("name")
    val svgPath = (props.map("name")?.get("svgPath") as? String) ?: props.string("svgPath")
    when {
        svgPath != null -> HzIcon(A2uiIcons.svg(svgPath), m, tint = tint)
        name == null -> HzIcon(A2uiIcons.namedOrHelp("help"), m, tint = tint)
        else -> {
            val text = props.text("name")
            if (text in A2uiIcons.basicNames) HzIcon(A2uiIcons.namedOrHelp(text), m, tint = tint)
            else NamedIcon(text, m, tint = tint)
        }
    }
}

/** The flat Horizon card that frames the platform media views. */
@Composable
private fun MediaFrame(modifier: Modifier, content: @Composable () -> Unit) {
    HzCard(modifier.fillMaxWidth(), contentPadding = PaddingValues(0.dp)) { content() }
}

/**
 * `Video`: the platform video view with its own controls in a flat Horizon card (16:9); `posterUrl` shows over it
 * with a play key until playback starts.
 */
@Composable
internal fun A2uiComponentScope.MobileVideo(props: HzProps, modifier: Modifier) {
    val url = props.text("url")
    val poster = A2uiImages.load(props.string("posterUrl"))
    var started by remember(url) { mutableStateOf(false) }
    MediaFrame(modifier) {
        Box(Modifier.fillMaxWidth().aspectRatio(16f / 9f).background(HzTheme.colors.bg)) {
            if (url.isNotEmpty()) PlatformVideo(url, started, Modifier.fillMaxSize())
            if (!started) {
                if (poster != null) Image(poster, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                PlayKey(Modifier.align(Alignment.Center)) { started = true }
            }
        }
    }
}

@Composable
private fun PlayKey(modifier: Modifier, onClick: () -> Unit) {
    HzIconButton(A2uiIcons.namedOrHelp("play"), "Play", onClick, modifier, on = true)
}

/** `AudioPlayer`: a flat Horizon card row (play / pause key, description) driving the platform audio player. */
@Composable
internal fun A2uiComponentScope.MobileAudioPlayer(props: HzProps, modifier: Modifier) {
    val url = props.text("url")
    var playing by remember(url) { mutableStateOf(false) }
    val player = remember(url) { AudioPlayback(url) }
    player.onEnd = { playing = false }
    DisposableEffect(player) { onDispose { player.release() } }
    MediaFrame(modifier) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = HzTheme.size.row).padding(horizontal = HzTheme.space.sm),
            horizontalArrangement = Arrangement.spacedBy(HzTheme.space.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            HzIconButton(
                if (playing) HzIcons.Pause else A2uiIcons.namedOrHelp("play"),
                if (playing) "Pause" else "Play",
                onClick = {
                    if (playing) player.pause() else player.play()
                    playing = !playing
                },
                enabled = url.isNotEmpty(),
            )
            Column(Modifier.weight(1f)) {
                HzText(
                    props.string("description") ?: url.substringAfterLast('/'),
                    style = HzType.bodyStrong,
                    maxLines = 1,
                )
            }
            Box(Modifier.width(HzTheme.space.sm))
        }
    }
}
