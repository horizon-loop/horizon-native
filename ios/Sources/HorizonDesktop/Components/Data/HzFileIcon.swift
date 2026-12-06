#if os(macOS)
import HorizonCore
import SwiftUI

/// The kind of a file-tree entry (web `FileKind`): structural kinds draw a tinted Lucide glyph, languages a
/// two-letter monogram badge.
public enum HzFileKind: String, Sendable, CaseIterable {
    case folder, folderOpen = "folder-open", module, sourceFolder = "source-folder", testFolder = "test-folder"
    case resources, ts, tsx, js, jsx, json, css, html, md, kotlin, java, go, rust, python, swift, yaml, toml, xml
    case sql, shell, docker, git, lock, image, env, config, file

    /// The kind for a file name (web `fileKindFromName`); unknown names are `.file`.
    public static func from(name filename: String) -> HzFileKind {
        let lower = (filename.split(separator: "/").last.map(String.init) ?? filename).lowercased()
        if lower == "dockerfile" || lower.hasPrefix("dockerfile.") || lower == "docker-compose.yml"
            || lower == "docker-compose.yaml" { return .docker }
        if ["package-lock.json", "yarn.lock", "pnpm-lock.yaml", "cargo.lock", "go.sum"].contains(lower) { return .lock }
        if lower.hasPrefix(".git") { return .git }
        if lower == ".env" || lower.hasPrefix(".env.") { return .env }
        guard let dot = lower.lastIndex(of: "."), lower.index(after: dot) != lower.endIndex else { return .file }
        return extensions[String(lower[lower.index(after: dot)...])] ?? .file
    }

    private static let extensions: [String: HzFileKind] = [
        "ts": .ts, "mts": .ts, "cts": .ts, "tsx": .tsx, "js": .js, "mjs": .js, "cjs": .js, "jsx": .jsx,
        "json": .json, "jsonc": .json, "css": .css, "scss": .css, "html": .html, "htm": .html, "md": .md, "mdx": .md,
        "kt": .kotlin, "kts": .kotlin, "java": .java, "go": .go, "rs": .rust, "py": .python, "swift": .swift,
        "yaml": .yaml, "yml": .yaml, "toml": .toml, "xml": .xml, "sql": .sql, "sh": .shell, "bash": .shell,
        "zsh": .shell, "lock": .lock, "png": .image, "jpg": .image, "jpeg": .image, "gif": .image, "svg": .image,
        "webp": .image, "env": .env, "config": .config, "conf": .config, "cfg": .config, "ini": .config,
    ]

    var monogram: String? {
        switch self {
        case .ts: return "TS"
        case .tsx: return "TX"
        case .js: return "JS"
        case .jsx: return "JX"
        case .json: return "{}"
        case .css: return "CS"
        case .html: return "<>"
        case .md: return "MD"
        case .kotlin: return "KT"
        case .java: return "JV"
        case .go: return "GO"
        case .rust: return "RS"
        case .python: return "PY"
        case .swift: return "SW"
        case .yaml: return "YM"
        case .toml: return "TM"
        case .xml: return "XM"
        case .sql: return "SQ"
        case .shell: return "SH"
        case .docker: return "DK"
        case .git: return "GT"
        case .lock: return "LK"
        case .env: return "EV"
        case .config: return "CF"
        default: return nil
        }
    }

    var glyph: HzIcon {
        switch self {
        case .folderOpen: return .folderOpen
        case .module: return .box
        case .image: return .image
        case .folder, .sourceFolder, .testFolder, .resources: return .folder
        default: return .file
        }
    }

    func color(_ c: HzDesktopColors) -> Color {
        switch self {
        case .folder, .folderOpen, .file: return c.fgSubtle
        case .module, .sourceFolder, .ts, .tsx, .js, .jsx: return c.cat1
        case .kotlin, .swift: return c.cat2
        case .image, .html, .css: return c.cat3
        case .java, .rust: return c.cat4
        case .resources, .json, .yaml, .toml, .env: return c.cat5
        case .testFolder, .go, .python, .config, .shell: return c.cat6
        case .xml, .sql, .docker: return c.cat7
        case .md, .lock, .git: return c.cat8
        }
    }
}

/// File or folder icon (web `FileIcon`): a tinted Lucide glyph for structural kinds, a 15 × 15 monogram badge
/// (7px bold, on the kind's categorical colour, chip radius, top highlight) for languages.
public struct HzFileIcon: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let kind: HzFileKind
    let size: CGFloat
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ kind: HzFileKind = .file, size: CGFloat = 16) {
        self.kind = kind
        self.size = size
    }

    public var body: some View {
        Group {
            if let mono = kind.monogram {
                Text(mono)
                    .hzFont(HzDesktopTextStyle(size: 7, lineHeight: 7, weight: 700, tracking: -0.02)) // web: text-[7px]
                    .foregroundStyle(theme.colors.fgOnAccent)
                    .frame(width: hz(15), height: hz(15)) // web: 15 × 15 badge
                    .hzBoxShadow(theme.shadows.hi, fill: .color(kind.color(theme.colors)),
                                 in: RoundedRectangle(cornerRadius: hz.radius.chip))
            } else {
                HzIconView(kind.glyph, size: size).foregroundStyle(kind.color(theme.colors))
            }
        }
        .accessibilityHidden(true)
    }
}
#endif
