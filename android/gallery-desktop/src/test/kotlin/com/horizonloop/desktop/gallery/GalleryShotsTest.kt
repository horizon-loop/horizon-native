package com.horizonloop.desktop.gallery

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.ImageComposeScene
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.horizonloop.core.HzScale
import com.horizonloop.desktop.HzTheme
import org.jetbrains.skia.EncodedImageFormat
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

/**
 * Renders offscreen (Skia raster surface, no window or display) at 2x into `build/hz-shots`, for review and
 * `tools/compare.py --desktop`: every gallery page as `<page>-<theme>.png`, and every story as `<story-id>-<theme>.png`
 * at the CSS size of its web reference (checked against `docs/desktop/reference/manifest.json`), with reduced motion
 * like the references. `-Phz.only=<id prefix>[,…]` shoots only matching stories and pages.
 */
class GalleryShotsTest {
    private val out = File(System.getProperty("hz.shots") ?: "build/hz-shots").apply { mkdirs() }
    private val only = System.getProperty("hz.only")?.split(',')?.map { it.trim() }?.filter { it.isNotEmpty() }.orEmpty()

    private fun wanted(id: String) = only.isEmpty() || only.any { id.startsWith(it) }

    @Test fun rendersEveryPageInBothThemes() {
        for (page in GalleryPage.entries.filter { wanted(it.id) }) {
            for (dark in listOf(false, true)) {
                shoot("${page.id}-${theme(dark)}", GALLERY_WIDTH, GALLERY_HEIGHT) {
                    GalleryApp(initialPage = page, initialDark = dark)
                }
            }
        }
    }

    @Test fun rendersEveryStoryAtItsReferenceSize() {
        val manifest = File(System.getProperty("hz.manifest") ?: error("hz.manifest is not set")).readText()
        @Suppress("UNCHECKED_CAST")
        val stories = (Json.parse(manifest) as Map<String, Any?>)["stories"] as Map<String, Map<String, Any?>>
        val ids = allStories.map { it.id }
        assertEquals("duplicate story ids", ids.size, ids.toSet().size)
        for (story in allStories.filter { wanted(it.id) }) {
            val entry = stories[story.id] ?: error("${story.id} is not in the manifest")
            for (dark in listOf(false, true)) {
                @Suppress("UNCHECKED_CAST")
                val css = (entry["css"] as Map<String, Any?>).let { (it[theme(dark)] as Map<String, Any?>?) ?: it }
                assertEquals("${story.id} width", (css["width"] as Number).toInt(), story.width)
                assertEquals("${story.id} height", (css["height"] as Number).toInt(), story.height)
                shoot("${story.id}-${theme(dark)}", story.width, story.height) {
                    HzTheme(dark = dark, reducedMotion = true) {
                        CompositionLocalProvider(LocalStoryShot provides true) {
                            Box(Modifier.fillMaxSize()) { story.content() }
                        }
                    }
                }
            }
        }
    }

    /**
     * `scale-<scale>-<theme>.png`: an open dropdown menu, the button sizes and a tree, each in its story's box (window
     * dp), drawn at every [HzScale]. The regular row matches the story shots pixel for pixel.
     */
    @Test fun rendersMenuButtonsAndTreeAtEveryScale() {
        if (!wanted("scale-")) return
        val stories = listOf("dropdown-menu", "button-sizes", "tree").map { id -> allStories.first { it.id == id } }
        for (scale in HzScale.entries) {
            for (dark in listOf(false, true)) {
                shoot("scale-${scale.name.lowercase()}-${theme(dark)}", stories.sumOf { it.width }, stories.maxOf { it.height }) {
                    Row {
                        for (story in stories) {
                            Box(Modifier.size(story.width.dp, story.height.dp)) {
                                HzTheme(dark = dark, reducedMotion = true, scale = scale) {
                                    CompositionLocalProvider(LocalStoryShot provides true) {
                                        Box(Modifier.fillMaxSize()) { story.content() }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private fun theme(dark: Boolean) = if (dark) "dark" else "light"

    private fun shoot(name: String, width: Int, height: Int, content: @Composable () -> Unit) {
        val file = File(out, "$name.png")
        val scene = ImageComposeScene(width * SCALE, height * SCALE, Density(SCALE.toFloat()), content = content)
        try {
            // Frames: compose and lay out, then settle what depends on measured positions (anchored popups, picks).
            var image = scene.render(0)
            for (t in listOf(100L, 1_000L)) image = scene.render(t * 1_000_000)
            assertEquals(width * SCALE, image.width)
            file.writeBytes(image.encodeToData(EncodedImageFormat.PNG)!!.bytes)
        } finally {
            scene.close()
        }
        assertTrue("$file was not written", file.length() > 0)
    }

    private companion object {
        const val SCALE = 2
    }
}

/** A minimal JSON reader for the manifest: objects → maps, arrays → lists, numbers → Double. */
private object Json {
    fun parse(text: String): Any? = Reader(text).run { value().also { ws(); check(i == s.length) { "trailing JSON" } } }

    private class Reader(val s: String) {
        var i = 0

        fun ws() { while (i < s.length && s[i].isWhitespace()) i++ }

        fun value(): Any? {
            ws()
            return when (s[i]) {
                '{' -> obj()
                '[' -> arr()
                '"' -> str()
                't' -> lit("true", true)
                'f' -> lit("false", false)
                'n' -> lit("null", null)
                else -> num()
            }
        }

        private fun lit(word: String, v: Any?): Any? { check(s.startsWith(word, i)); i += word.length; return v }

        private fun num(): Double {
            val start = i
            while (i < s.length && (s[i].isDigit() || s[i] in "+-.eE")) i++
            return s.substring(start, i).toDouble()
        }

        private fun str(): String {
            val b = StringBuilder()
            i++
            while (s[i] != '"') {
                if (s[i] == '\\') {
                    i++
                    when (val e = s[i]) {
                        'n' -> b.append('\n'); 't' -> b.append('\t'); 'r' -> b.append('\r'); 'b' -> b.append('\b')
                        'f' -> b.append('\u000c')
                        'u' -> { b.append(s.substring(i + 1, i + 5).toInt(16).toChar()); i += 4 }
                        else -> b.append(e)
                    }
                } else {
                    b.append(s[i])
                }
                i++
            }
            i++
            return b.toString()
        }

        private fun obj(): Map<String, Any?> {
            val m = LinkedHashMap<String, Any?>()
            i++
            ws()
            if (s[i] == '}') { i++; return m }
            while (true) {
                ws()
                val k = str()
                ws(); check(s[i] == ':'); i++
                m[k] = value()
                ws()
                if (s[i] == ',') { i++; continue }
                check(s[i] == '}'); i++
                return m
            }
        }

        private fun arr(): List<Any?> {
            val l = ArrayList<Any?>()
            i++
            ws()
            if (s[i] == ']') { i++; return l }
            while (true) {
                l += value()
                ws()
                if (s[i] == ',') { i++; continue }
                check(s[i] == ']'); i++
                return l
            }
        }
    }
}
