package com.horizonloop.desktop

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.horizonloop.desktop.tokens.HzDesktopTokens
import com.horizonloop.desktop.tokens.HzTextStep

/**
 * Web `FileKind` (`src/icons/fileTypes.tsx`): structural kinds draw a tinted Lucide glyph, languages and config files a
 * two-letter monogram badge. [mono] is the badge text, [cat] the categorical colour (1..8; 0 = `fg-subtle`).
 */
enum class HzFileKind(internal val mono: String?, internal val cat: Int) {
    Folder(null, 0), FolderOpen(null, 0), Module(null, 1), SourceFolder(null, 1), TestFolder(null, 6), Resources(null, 5),
    Ts("TS", 1), Tsx("TX", 1), Js("JS", 1), Jsx("JX", 1), Json("{}", 5), Css("CS", 3), Html("<>", 3), Md("MD", 8),
    Kotlin("KT", 2), Java("JV", 4), Go("GO", 6), Rust("RS", 4), Python("PY", 6), Swift("SW", 2), Yaml("YM", 5),
    Toml("TM", 5), Xml("XM", 7), Sql("SQ", 7), Shell("SH", 6), Docker("DK", 7), Git("GT", 8), Lock("LK", 8),
    Image(null, 3), Env("EV", 5), Config("CF", 6), File(null, 0),
}

private val EXT: Map<String, HzFileKind> = buildMap {
    fun put(kind: HzFileKind, vararg ext: String) = ext.forEach { put(it, kind) }
    put(HzFileKind.Ts, "ts", "mts", "cts"); put(HzFileKind.Tsx, "tsx"); put(HzFileKind.Js, "js", "mjs", "cjs")
    put(HzFileKind.Jsx, "jsx"); put(HzFileKind.Json, "json", "jsonc"); put(HzFileKind.Css, "css", "scss")
    put(HzFileKind.Html, "html", "htm"); put(HzFileKind.Md, "md", "mdx"); put(HzFileKind.Kotlin, "kt", "kts")
    put(HzFileKind.Java, "java"); put(HzFileKind.Go, "go"); put(HzFileKind.Rust, "rs"); put(HzFileKind.Python, "py")
    put(HzFileKind.Swift, "swift"); put(HzFileKind.Yaml, "yaml", "yml"); put(HzFileKind.Toml, "toml")
    put(HzFileKind.Xml, "xml"); put(HzFileKind.Sql, "sql"); put(HzFileKind.Shell, "sh", "bash", "zsh")
    put(HzFileKind.Lock, "lock"); put(HzFileKind.Image, "png", "jpg", "jpeg", "gif", "svg", "webp")
    put(HzFileKind.Env, "env"); put(HzFileKind.Config, "config", "conf", "cfg", "ini")
}

/** Web `fileKindFromName`: the kind of a file name or path; unknown names are [HzFileKind.File]. */
fun hzFileKindFromName(filename: String): HzFileKind {
    val lower = filename.substringAfterLast('/').lowercase()
    if (lower == "dockerfile" || lower.startsWith("dockerfile.") || lower == "docker-compose.yml" || lower == "docker-compose.yaml") {
        return HzFileKind.Docker
    }
    if (lower in setOf("package-lock.json", "yarn.lock", "pnpm-lock.yaml", "cargo.lock", "go.sum")) return HzFileKind.Lock
    if (lower.startsWith(".git")) return HzFileKind.Git
    if (lower == ".env" || lower.startsWith(".env.")) return HzFileKind.Env
    val dot = lower.lastIndexOf('.')
    if (dot < 0 || dot == lower.length - 1) return HzFileKind.File
    return EXT[lower.substring(dot + 1)] ?: HzFileKind.File
}

/** The badge text: `text-[7px] leading-none font-bold tracking-[-0.02em]`. */
private val BadgeText = HzTextStep(7.sp, 7.sp)

/**
 * File or folder icon (web `FileIcon`): a Lucide glyph at [size] tinted `fg-subtle` or its category colour for
 * structural kinds (folders, module, image, file), a 15px monogram badge for languages (category fill, chip radius,
 * `shadow-hz-hi`, 7px bold `fg-on-accent` letters; badges ignore [size], as on the web).
 */
@Composable
fun HzFileIcon(kind: HzFileKind, modifier: Modifier = Modifier, size: Dp = 16.dp) = HzFileIcon(kind, modifier, size, null)

/**
 * [HzFileIcon]; a [strike] colour draws the badge letters struck through in it (a deleted file's row decoration
 * reaches them in the row's colour, as CSS propagates `line-through`).
 */
@Composable
internal fun HzFileIcon(kind: HzFileKind, modifier: Modifier, size: Dp, strike: Color?) {
    val c = HzTheme.colors
    val cat: Color = if (kind.cat == 0) c.fgSubtle else hzCatColors()[kind.cat - 1]
    val mono = kind.mono
    if (mono == null) {
        val glyph = when (kind) {
            HzFileKind.Folder, HzFileKind.SourceFolder, HzFileKind.TestFolder, HzFileKind.Resources -> HzIcons.Folder
            HzFileKind.FolderOpen -> HzIcons.FolderOpen
            HzFileKind.Module -> HzIcons.Box
            HzFileKind.Image -> HzIcons.Image
            else -> HzIcons.File
        }
        HzIcon(glyph, modifier, size, cat)
        return
    }
    val shape = RoundedCornerShape(HzTheme.radius.chip)
    Box(
        modifier.size(15.dp).hzDepth(HzTheme.shadows.hi, shape, cat),
        contentAlignment = Alignment.Center,
    ) {
        val line = remember { arrayOfNulls<androidx.compose.ui.text.TextLayoutResult>(1) }
        BasicText(
            mono,
            Modifier.hzStrike(strike, line),
            style = hzTextStyle(BadgeText, androidx.compose.ui.text.font.FontWeight.Bold, c.fgOnAccent, tracking = (-0.02).em),
            maxLines = 1,
            softWrap = false,
            onTextLayout = { line[0] = it },
        )
    }
}
