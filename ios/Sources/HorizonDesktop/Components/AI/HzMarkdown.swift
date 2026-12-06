#if os(macOS)
import CoreText
import HorizonCore
import SwiftUI

// MARK: Model

/// Column alignment of a Markdown table (web `Align`).
public enum HzMarkdownAlign: String, Sendable, Equatable { case left, center, right }

/// One block of Markdown-lite (web `Block`): a paragraph, a heading, a bullet or numbered list, a quote, a fenced
/// code block or a pipe table. Text inside blocks is still raw inline Markdown (see `HzMarkdownParser.spans`).
public enum HzMarkdownBlock: Sendable, Equatable {
    case paragraph(String)
    case heading(level: Int, text: String)
    case bulletList([String])
    case orderedList([String])
    case quote(String)
    case code(language: String, code: String)
    case table(head: [String], align: [HzMarkdownAlign], rows: [[String]])
}

/// An inline run (web `inline`): plain text, a code span, strong or emphasised runs (nesting), or a link whose URL
/// passed the safety check (unsafe links become their label as text).
public indirect enum HzMarkdownSpan: Sendable, Equatable {
    case text(String)
    case code(String)
    case strong([HzMarkdownSpan])
    case emphasis([HzMarkdownSpan])
    case link(label: String, url: String)
}

/// The web `Markdown` parser, ported line for line: block structure, inline spans, the safe-URL rule (R85), the
/// fence-language table and the streaming fix-up that hides an unclosed opener on the last line.
public enum HzMarkdownParser {
    // swiftlint:disable force_try
    private static let fence = try! NSRegularExpression(pattern: #"^\s*```([\w+#.-]*)\s*$"#)
    private static let fenceClose = try! NSRegularExpression(pattern: #"^\s*```\s*$"#)
    private static let heading = try! NSRegularExpression(pattern: #"^(#{1,6})\s+(.*)$"#)
    private static let ul = try! NSRegularExpression(pattern: #"^\s*[-*+]\s+(.*)$"#)
    private static let ol = try! NSRegularExpression(pattern: #"^\s*\d+[.)]\s+(.*)$"#)
    private static let quote = try! NSRegularExpression(pattern: #"^\s*>\s?(.*)$"#)
    private static let tableSep = try! NSRegularExpression(
        pattern: #"^\s*\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)*\|?\s*$"#)
    private static let inline = try! NSRegularExpression(pattern: "(`[^`\\n]+`)|(\\*\\*\\*[^*\\n]+\\*\\*\\*)"
        + "|(\\*\\*(?=\\S)(?:[^*\\n]|\\*[^*\\n]+\\*)+?\\*\\*)|(\\*[^*\\s][^*\\n]*\\*)"
        + "|(\\[[^\\[\\]\\n]+\\]\\((?:[^()\\s]|\\([^()\\s]*\\))+\\))")
    private static let link = try! NSRegularExpression(pattern: #"^\[([^\[\]\n]+)\]\(((?:[^()\s]|\([^()\s]*\))+)\)$"#)
    private static let scheme = try! NSRegularExpression(pattern: "^[a-z][a-z0-9+.-]*:", options: .caseInsensitive)
    private static let safeScheme = try! NSRegularExpression(pattern: "^(https?:|mailto:)", options: .caseInsensitive)
    private static let bullet = try! NSRegularExpression(pattern: #"^\s*(?:[-*+]|\d+[.)])\s+"#)
    private static let openFence = try! NSRegularExpression(pattern: "^\\s*```", options: .anchorsMatchLines)
    // swiftlint:enable force_try

    /// The capture groups of `re` on the whole of `s` (nil when it does not match; a missing group is "").
    private static func groups(_ re: NSRegularExpression, _ s: String) -> [String]? {
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map {
            let r = m.range(at: $0)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
    }

    private static func test(_ re: NSRegularExpression, _ s: String) -> Bool { groups(re, s) != nil }

    /// Splits a table row on unescaped pipes outside code spans; `\|` is a literal pipe.
    static func cells(_ line: String) -> [String] {
        let t = Array(line.trimmingCharacters(in: .whitespaces))
        var out: [String] = []
        var cur = ""
        var inCode = false
        var i = 0
        while i < t.count {
            let ch = t[i]
            if ch == "\\" && i + 1 < t.count && t[i + 1] == "|" {
                cur.append("|")
                i += 2
                continue
            }
            if ch == "`" { inCode.toggle() }
            if ch == "|" && !inCode {
                out.append(cur.trimmingCharacters(in: .whitespaces))
                cur = ""
                i += 1
                continue
            }
            cur.append(ch)
            i += 1
        }
        out.append(cur.trimmingCharacters(in: .whitespaces))
        if t.first == "|" { out.removeFirst() }
        if !out.isEmpty, t.last == "|", !(t.count >= 2 && t[t.count - 2] == "\\") { out.removeLast() }
        return out
    }

    private static func isTableStart(_ lines: [String], _ n: Int) -> Bool {
        lines[n].contains("|") && n + 1 < lines.count && lines[n + 1].contains("-") && test(tableSep, lines[n + 1])
    }

    /// The blocks of `source` (web `parseBlocks`). An unterminated fence runs to the end (text still streaming).
    public static func blocks(_ source: String) -> [HzMarkdownBlock] {
        let lines = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var blocks: [HzMarkdownBlock] = []
        var i = 0
        func startsBlock(_ n: Int) -> Bool {
            let l = lines[n]
            return test(fence, l) || test(heading, l) || test(ul, l) || test(ol, l) || test(quote, l)
                || isTableStart(lines, n)
        }
        while i < lines.count {
            let line = lines[i]
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                i += 1
                continue
            }
            if let m = groups(fence, line) {
                var body: [String] = []
                i += 1
                while i < lines.count && !test(fenceClose, lines[i]) {
                    body.append(lines[i])
                    i += 1
                }
                i += 1
                blocks.append(.code(language: m[1], code: body.joined(separator: "\n")))
                continue
            }
            if let m = groups(heading, line) {
                blocks.append(.heading(level: m[1].count, text: m[2]))
                i += 1
                continue
            }
            if isTableStart(lines, i) {
                let head = cells(line)
                let align = cells(lines[i + 1]).map { c -> HzMarkdownAlign in
                    c.hasPrefix(":") && c.hasSuffix(":") ? .center : c.hasSuffix(":") ? .right : .left
                }
                var rows: [[String]] = []
                i += 2
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).isEmpty
                    && lines[i].contains("|") {
                    rows.append(cells(lines[i]))
                    i += 1
                }
                blocks.append(.table(head: head, align: align, rows: rows))
                continue
            }
            if test(quote, line) {
                var body: [String] = []
                while i < lines.count, let m = groups(quote, lines[i]) {
                    body.append(m[1])
                    i += 1
                }
                blocks.append(.quote(body.joined(separator: " ")))
                continue
            }
            if let list = test(ul, line) ? ul : test(ol, line) ? ol : nil {
                var items: [String] = []
                while i < lines.count, let m = groups(list, lines[i]) {
                    items.append(m[1])
                    i += 1
                }
                blocks.append(list === ul ? .bulletList(items) : .orderedList(items))
                continue
            }
            var para = [line.trimmingCharacters(in: .whitespaces)]
            i += 1
            while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).isEmpty && !startsBlock(i) {
                para.append(lines[i].trimmingCharacters(in: .whitespaces))
                i += 1
            }
            blocks.append(.paragraph(para.joined(separator: " ")))
        }
        return blocks
    }

    /// The inline spans of `text` (web `inline`): text nodes only, nothing is ever interpreted as markup beyond
    /// code, strong, emphasis and safe links.
    public static func spans(_ text: String) -> [HzMarkdownSpan] {
        var out: [HzMarkdownSpan] = []
        var rest = text as NSString
        while rest.length > 0 {
            guard let m = inline.firstMatch(in: rest as String, range: NSRange(location: 0, length: rest.length)) else {
                out.append(.text(rest as String))
                break
            }
            if m.range.location > 0 { out.append(.text(rest.substring(to: m.range.location))) }
            let tok = rest.substring(with: m.range) as NSString
            func inner(_ trim: Int) -> String { tok.substring(with: NSRange(location: trim, length: tok.length - 2 * trim)) }
            if m.range(at: 1).location != NSNotFound {
                out.append(.code(inner(1)))
            } else if m.range(at: 2).location != NSNotFound {
                out.append(.strong([.emphasis(spans(inner(3)))]))
            } else if m.range(at: 3).location != NSNotFound {
                out.append(.strong(spans(inner(2))))
            } else if m.range(at: 4).location != NSNotFound {
                out.append(.emphasis(spans(inner(1))))
            } else if let parts = groups(link, tok as String) {
                out.append(isSafeURL(parts[2]) ? .link(label: parts[1], url: parts[2]) : .text(parts[1]))
            }
            rest = rest.substring(from: m.range.location + m.range.length) as NSString
        }
        return out
    }

    /// What a browser sees before it picks a scheme: C0 controls and spaces trimmed, tab/newline/CR removed,
    /// backslashes read as slashes.
    private static func normalize(_ url: String) -> String {
        let trimmed = url.trimmingCharacters(in: CharacterSet(charactersIn: Unicode.Scalar(0)...Unicode.Scalar(32)))
        return trimmed.filter { $0 != "\t" && $0 != "\n" && $0 != "\r" }.replacingOccurrences(of: "\\", with: "/")
    }

    /// R85: only http(s), mailto and relative URLs become links; any other scheme and protocol-relative `//host`
    /// stay text.
    public static func isSafeURL(_ url: String?) -> Bool {
        guard let url else { return false }
        let u = normalize(url)
        if u.isEmpty || u.hasPrefix("//") { return false }
        if test(safeScheme, u) { return true }
        return !test(scheme, u)
    }

    /// An http(s) link (opens in the browser).
    public static func isExternalURL(_ url: String) -> Bool {
        let u = normalize(url).lowercased()
        return u.hasPrefix("http:") || u.hasPrefix("https:")
    }

    private static let languages: Set<String> = ["kotlin", "typescript", "tsx", "javascript", "python", "go", "rust",
                                                 "json", "bash", "diff", "plain"]
    private static let aliases = ["kt": "kotlin", "ts": "typescript", "js": "javascript", "py": "python",
                                  "sh": "bash", "shell": "bash", "zsh": "bash", "rs": "rust", "jsx": "tsx"]

    /// The code-block language of a fence's info string (web `toLanguage`): a known name, an alias, else "plain".
    public static func language(_ fence: String) -> String {
        let l = fence.lowercased()
        return languages.contains(l) ? l : aliases[l] ?? "plain"
    }

    /// While text is still arriving, an opener on the last line that has not closed yet (a backtick, `**`, `*`) is
    /// hidden instead of shown raw (web `hideDangling`).
    public static func hideDangling(_ source: String) -> String {
        let ns = source as NSString
        let fences = openFence.numberOfMatches(in: source, range: NSRange(location: 0, length: ns.length))
        if fences % 2 == 1 { return source }
        let nl = source.lastIndex(of: "\n").map { source.index(after: $0) } ?? source.startIndex
        let head = String(source[..<nl])
        var line = String(source[nl...])
        if line.filter({ $0 == "`" }).count % 2 == 1, let k = line.lastIndex(of: "`") {
            line.remove(at: k)
            return head + line
        }
        let lead = groups(bullet, line)?[0].count ?? 0
        let prefix = String(line.prefix(lead))
        var body = String(line.dropFirst(lead))
        if body.components(separatedBy: "**").count % 2 == 0, let r = body.range(of: "**", options: .backwards) {
            body.removeSubrange(r)
        }
        if body.replacingOccurrences(of: "**", with: "").filter({ $0 == "*" }).count % 2 == 1,
           let k = body.lastIndex(of: "*") {
            body.remove(at: k)
        }
        return head + prefix + body
    }
}

// MARK: Inline layout

/// One styled piece of an inline atom.
struct HzInlineSegment {
    enum Kind: Equatable {
        case text
        /// A code span: mono sm on an inset chip.
        case code
        case link(String)
        /// The streaming caret (`idle` blinks).
        case caret(idle: Bool)
    }

    var text: String
    var kind: Kind
    var bold = false
    var italic = false
    var width: CGFloat = 0
}

/// An unbreakable run of segments (a word, or a word glued to a code span or punctuation), with the width of the
/// space that precedes it (none at the start of a paragraph, hidden at the start of a line).
struct HzInlineAtom {
    var segments: [HzInlineSegment] = []
    var spaceBefore: CGFloat = 0
    var width: CGFloat { segments.reduce(0) { $0 + $1.width } }
}

/// Inline text geometry: the paragraph style, its code-span style and the atoms a list of spans breaks into.
struct HzInlineMetrics {
    let style: HzDesktopTextStyle
    /// The UI scale of the text (the code chip's step and padding).
    var hz: HzDesktopMetrics = .regular
    /// The code chip's fill (web `bg-hz-inset`; the agent threads use `hover-2`); nil draws code spans as plain mono
    /// at the paragraph's size, with no chip and no padding (a footnote's `font-hz-mono`).
    var chip: KeyPath<HzDesktopColors, Color>? = \.inset
    var code: HzDesktopTextStyle {
        chip == nil ? style.family(.mono) : HzDesktopTextStyle(hz.type.sm, family: .mono)
    }

    /// web: `px-1` on a code span.
    static let codePadding: CGFloat = T.Space.s4
    /// The code span's side padding: `codePadding` on a chip, none without.
    var padding: CGFloat { chip == nil ? 0 : hz(Self.codePadding) }
    /// web: the caret is `w-0.5` after `ml-0.5`.
    static let caretWidth: CGFloat = 4

    func textStyle(bold: Bool) -> HzDesktopTextStyle {
        bold ? style.weighted(max(style.weight, T.Typography.Weight.semibold)) : style
    }

    func width(of segment: HzInlineSegment) -> CGFloat {
        switch segment.kind {
        case .code: return code.width(of: segment.text) + 2 * padding
        case .caret: return hz(Self.caretWidth)
        case .text, .link: return textStyle(bold: segment.bold).width(of: segment.text)
        }
    }

    /// Breaks `spans` into atoms at spaces (runs of spaces collapse; code spans and links never break), then
    /// appends the caret to the last atom.
    func atoms(_ spans: [HzMarkdownSpan], caret: Bool?) -> [HzInlineAtom] {
        var atoms: [HzInlineAtom] = []
        var current = HzInlineAtom()
        var pendingSpace: CGFloat?

        func append(_ segment: HzInlineSegment) {
            var segment = segment
            segment.width = width(of: segment)
            if current.segments.isEmpty {
                current.spaceBefore = pendingSpace ?? 0
                pendingSpace = nil
            }
            current.segments.append(segment)
        }
        func space(bold: Bool) {
            if !current.segments.isEmpty {
                atoms.append(current)
                current = HzInlineAtom()
            }
            if !atoms.isEmpty { pendingSpace = textStyle(bold: bold).spaceWidth }
        }
        func walk(_ spans: [HzMarkdownSpan], bold: Bool, italic: Bool) {
            for span in spans {
                switch span {
                case .text(let text):
                    for (index, piece) in text.split(separator: " ", omittingEmptySubsequences: false).enumerated() {
                        if index > 0 { space(bold: bold) }
                        if !piece.isEmpty {
                            append(HzInlineSegment(text: String(piece), kind: .text, bold: bold, italic: italic))
                        }
                    }
                case .code(let code):
                    append(HzInlineSegment(text: code, kind: .code, bold: bold, italic: italic))
                case .link(let label, let url):
                    append(HzInlineSegment(text: label, kind: .link(url), bold: bold, italic: italic))
                case .strong(let inner):
                    walk(inner, bold: true, italic: italic)
                case .emphasis(let inner):
                    walk(inner, bold: bold, italic: true)
                }
            }
        }
        walk(spans, bold: false, italic: false)
        if let caret { append(HzInlineSegment(text: "", kind: .caret(idle: caret))) }
        if !current.segments.isEmpty { atoms.append(current) }
        return atoms
    }
}

/// Greedy line breaking of atoms (Chrome's for `white-space: normal`): each line takes atoms while they fit; the
/// space before the first atom of a line is dropped.
enum HzInlineLines {
    struct Line: Equatable {
        /// Atom indices and their x offsets.
        var items: [(index: Int, x: CGFloat)] = []
        var width: CGFloat = 0

        static func == (a: Line, b: Line) -> Bool {
            a.width == b.width && a.items.map(\.index) == b.items.map(\.index) && a.items.map(\.x) == b.items.map(\.x)
        }
    }

    static func arrange(_ atoms: [(width: CGFloat, spaceBefore: CGFloat)], width: CGFloat) -> [Line] {
        var lines: [Line] = []
        var line = Line()
        for (index, atom) in atoms.enumerated() {
            let x = line.items.isEmpty ? 0 : line.width + atom.spaceBefore
            if !line.items.isEmpty && x + atom.width > width + 0.01 {
                lines.append(line)
                line = Line()
                line.items.append((index, 0))
                line.width = atom.width
            } else {
                line.items.append((index, x))
                line.width = x + atom.width
            }
        }
        if !line.items.isEmpty { lines.append(line) }
        return lines
    }
}

private struct HzInlineAtomKey: LayoutValueKey {
    static let defaultValue: (width: CGFloat, spaceBefore: CGFloat) = (0, 0)
}

/// Places atoms on `HzInlineLines`, every line `lineHeight` tall. Its width is CSS fit-content: the one line's width
/// when everything fits on one line, else the offered width.
struct HzInlineFlow: Layout {
    let lineHeight: CGFloat

    private func lines(_ subviews: Subviews, width: CGFloat) -> [HzInlineLines.Line] {
        HzInlineLines.arrange(subviews.map { $0[HzInlineAtomKey.self] }, width: width)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let available = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? .infinity
        let lines = lines(subviews, width: available)
        let width = lines.count > 1 ? available : lines.first?.width ?? 0
        return CGSize(width: width, height: CGFloat(max(lines.count, 1)) * lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (row, line) in lines(subviews, width: bounds.width).enumerated() {
            for item in line.items {
                subviews[item.index].place(at: CGPoint(x: bounds.minX + item.x,
                                                       y: bounds.minY + CGFloat(row) * lineHeight),
                                           proposal: .unspecified)
            }
        }
    }
}

/// Inline Markdown in CSS line boxes: words wrap greedily, code spans sit on an inset chip on the text's baseline,
/// links open in the browser, the streaming caret follows the last word. `fadeTail` is the web's `hz-stream-tail`:
/// the last 3.5em of the text fade out (the caret stays solid).
struct HzInlineText: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let spans: [HzMarkdownSpan]
    let style: HzDesktopTextStyle
    /// The text colour; nil inherits the foreground style (an `hzAIShimmer` around it).
    var color: KeyPath<HzDesktopColors, Color>? = \.fg
    var caret: Bool?
    var fadeTail = false
    /// The code chip's fill; nil: plain mono (see `HzInlineMetrics.chip`).
    var chip: KeyPath<HzDesktopColors, Color>? = \.inset

    @Environment(\.hzDesktopTheme) private var theme

    private var metrics: HzInlineMetrics { HzInlineMetrics(style: style, hz: hz, chip: chip) }

    var body: some View {
        let atoms = metrics.atoms(spans, caret: caret)
        let geometry = atoms.map { (width: $0.width, spaceBefore: $0.spaceBefore) }
        HzInlineFlow(lineHeight: style.lineHeight) {
            ForEach(Array(atoms.enumerated()), id: \.offset) { _, atom in
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(atom.segments.enumerated()), id: \.offset) { _, segment in
                        HzInlineSegmentView(segment: segment, metrics: metrics)
                    }
                }
                .frame(width: atom.width, height: style.lineHeight, alignment: .topLeading)
                .layoutValue(key: HzInlineAtomKey.self, value: (atom.width, atom.spaceBefore))
            }
        }
        .foregroundStyle(color.map { AnyShapeStyle(theme.colors[keyPath: $0]) } ?? AnyShapeStyle(.foreground))
        .mask {
            if fadeTail {
                GeometryReader { proxy in tailMask(geometry, atoms: atoms, size: proxy.size) }
            } else {
                Rectangle()
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// Opaque everywhere but the end of the last line's text, which fades to transparent over 3.5em.
    private func tailMask(_ geometry: [(width: CGFloat, spaceBefore: CGFloat)], atoms: [HzInlineAtom],
                          size: CGSize) -> some View {
        let lines = HzInlineLines.arrange(geometry, width: size.width)
        let row = CGFloat(max(lines.count - 1, 0)) * style.lineHeight
        var end: CGFloat = 0
        if let last = lines.last?.items.last {
            let caretWidth = atoms[last.index].segments.last.map {
                if case .caret = $0.kind { return $0.width }
                return 0
            } ?? 0
            end = last.x + geometry[last.index].width - caretWidth
        }
        let fade = style.size * 3.5
        let start = max(0, end - fade)
        return ZStack(alignment: .topLeading) {
            Rectangle().frame(width: size.width, height: row)
            Rectangle().frame(width: start, height: style.lineHeight).offset(y: row)
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: end - start, height: style.lineHeight).offset(x: start, y: row)
            Rectangle().frame(width: max(0, size.width - end), height: style.lineHeight).offset(x: end, y: row)
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }
}

/// One segment drawn in a `lineHeight` tall box with its baseline on the paragraph's.
private struct HzInlineSegmentView: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let segment: HzInlineSegment
    let metrics: HzInlineMetrics

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.openURL) private var openURL

    var body: some View {
        let style = metrics.textStyle(bold: segment.bold)
        switch segment.kind {
        case .text:
            label(style)
        case .link(let url):
            HzPressable(cursor: .pointer, action: { if let target = URL(string: url) { openURL(target) } }) { state in
                label(style)
                    .underline(state.isHovered, color: theme.colors.accentFg)
                    .foregroundStyle(theme.colors.accentFg)
                    .hzFocusRing(state.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.chip))
            }
            .accessibilityAddTraits(.isLink)
            .accessibilityLabel(segment.text)
        case .code:
            codeChip
        case .caret(let idle):
            HzCaret(idle: idle, lineStyle: metrics.style).frame(height: metrics.style.lineHeight, alignment: .top)
        }
    }

    private func label(_ style: HzDesktopTextStyle) -> some View {
        Group {
            if segment.italic {
                Text(verbatim: segment.text).font(style.obliqueFont).hzFont(style)
            } else {
                Text(verbatim: segment.text).hzFont(style)
            }
        }
        .hzExactWidth(segment.width)
        .frame(width: segment.width, height: metrics.style.lineHeight, alignment: .topLeading)
    }

    /// web: `rounded-hz-chip bg-hz-inset px-1 py-px font-hz-mono text-hz-sm`, an inline box on the paragraph's
    /// baseline; the background covers the code face's ascent and descent plus 1 above and below.
    private var codeChip: some View {
        let code = metrics.code
        let line = HzCSSLineMetrics(metrics.style)
        let own = HzCSSLineMetrics(code)
        let font = CTFontCreateWithName(code.postScriptName as CFString, code.size, nil)
        let ascent = (CTFontGetAscent(font) * 2).rounded() / 2, descent = (CTFontGetDescent(font) * 2).rounded() / 2
        let baseline = line.cssBaseline
        return ZStack(alignment: .topLeading) {
            if let chip = metrics.chip {
                RoundedRectangle(cornerRadius: hz.radius.chip)
                    .fill(theme.colors[keyPath: chip])
                    .frame(width: segment.width, height: ascent + descent + 2)
                    .offset(y: baseline - ascent - 1)
            }
            Text(verbatim: segment.text).hzFont(code)
                .hzExactWidth(segment.width - 2 * metrics.padding)
                .offset(x: metrics.padding, y: baseline - own.cssBaseline)
        }
        .frame(width: segment.width, height: metrics.style.lineHeight, alignment: .topLeading)
    }
}

// MARK: Markdown

/// Markdown-lite (web `Markdown`), no dependencies: paragraphs, bold, italic, code, safe links, bullet and numbered
/// lists, quotes, headings, fenced code (an `HzCodeBlock` with Copy) and tables, 12 apart in md text. Source text is
/// shown, never interpreted as anything else. `streaming` hides an unclosed opener on the last line and fades the
/// tail of the last block.
public struct HzMarkdown: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let source: String
    let streaming: Bool
    let onCopyCode: ((String) -> Void)?
    /// The caret after the last block's text (`HzStreamedAnswer`); `true` blinks.
    var caret: Bool?

    @Environment(\.hzDesktopTheme) private var theme

    public init(_ source: String, streaming: Bool = false, onCopyCode: ((String) -> Void)? = nil) {
        self.source = source
        self.streaming = streaming
        self.onCopyCode = onCopyCode
    }

    init(_ source: String, streaming: Bool, caret: Bool?, onCopyCode: ((String) -> Void)? = nil) {
        self.init(source, streaming: streaming, onCopyCode: onCopyCode)
        self.caret = caret
    }

    static let body = HzDesktopTextStyle(T.Typography.md)
    private var bodyStyle: HzDesktopTextStyle { hz(Self.body) }

    public var body: some View {
        let blocks = HzMarkdownParser.blocks(streaming ? HzMarkdownParser.hideDangling(source) : source)
        VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            if blocks.isEmpty, let caret {
                HzInlineText(spans: [], style: bodyStyle, caret: caret)
            }
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                let last = index == blocks.count - 1
                self.block(block, tail: streaming && last, caret: last ? caret : nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(theme.colors.fg)
    }

    private func headingStyle(_ level: Int) -> HzDesktopTextStyle {
        let semibold = T.Typography.Weight.semibold
        switch level {
        case 1: return HzDesktopTextStyle(hz.type.xl, weight: semibold)
        case 2: return HzDesktopTextStyle(hz.type.lg, weight: semibold)
        case 3, 4: return HzDesktopTextStyle(hz.type.md, weight: semibold)
        default: return HzDesktopTextStyle(hz.type.base, weight: semibold)
        }
    }

    @ViewBuilder
    private func block(_ block: HzMarkdownBlock, tail: Bool, caret: Bool?) -> some View {
        switch block {
        case .paragraph(let text):
            HzInlineText(spans: HzMarkdownParser.spans(text), style: bodyStyle, caret: caret, fadeTail: tail)
                .accessibilityAddTraits(.isStaticText)
        case .heading(let level, let text):
            HzInlineText(spans: HzMarkdownParser.spans(text), style: headingStyle(level), caret: caret,
                         fadeTail: tail)
                .accessibilityAddTraits(.isHeader)
        case .bulletList(let items):
            list(items, tail: tail, caret: caret) { _ in
                // web: list-disc; Chrome's disc is a 5px dot centred 13.5 before the text, 4.75 above the baseline.
                Circle().fill(theme.colors.fgSubtle).frame(width: hz(5), height: hz(5))
                    .offset(x: hz(T.Space.s20) - 13.5 - 2.5,
                            y: HzCSSLineMetrics(bodyStyle).cssBaseline - 4.75 - 2.5)
            }
        case .orderedList(let items):
            list(items, tail: tail, caret: caret) { index in
                Text("\(index + 1).").hzFont(bodyStyle).foregroundStyle(theme.colors.fgMuted)
                    .frame(width: hz(T.Space.s20) - bodyStyle.spaceWidth, alignment: .trailing)
            }
        case .quote(let text):
            HzInlineText(spans: HzMarkdownParser.spans(text), style: bodyStyle, color: \.fgMuted, caret: caret,
                         fadeTail: tail)
                .padding(.leading, hz(T.Space.s12))
                .overlay(alignment: .leading) { theme.colors.lineStrong.frame(width: hz(2)) }
        case .code(let language, let code):
            VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
                HzCodeBlock(code: code, language: HzMarkdownParser.language(language), onCopy: onCopyCode)
                if let caret { HzInlineText(spans: [], style: bodyStyle, caret: caret) }
            }
        case .table(let head, let align, let rows):
            VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
                HzMarkdownTable(head: head, align: align, rows: rows)
                if let caret { HzInlineText(spans: [], style: bodyStyle, caret: caret) }
            }
        }
    }

    /// web: `flex flex-col gap-1 pl-5`, the marker in the 20pt indent; the last item carries the tail and caret.
    private func list<Marker: View>(_ items: [String], tail: Bool, caret: Bool?,
                                    @ViewBuilder marker: @escaping (Int) -> Marker) -> some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                let last = index == items.count - 1
                HStack(alignment: .top, spacing: 0) {
                    marker(index).frame(width: hz(T.Space.s20), height: bodyStyle.lineHeight, alignment: .topLeading)
                        .accessibilityHidden(true)
                    HzInlineText(spans: HzMarkdownParser.spans(item), style: bodyStyle, caret: last ? caret : nil,
                                 fadeTail: tail && last)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .hzAuditTag("markdown.item")
            }
        }
    }
}

/// web: a table on the inset well (card radius), base text, header cells semibold ink, body cells muted, a
/// hairline above every body row, cells 12 × 6.
private struct HzMarkdownTable: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let head: [String]
    let align: [HzMarkdownAlign]
    let rows: [[String]]
    @Environment(\.hzDesktopTheme) private var theme

    private var text: HzDesktopTextStyle { HzDesktopTextStyle(hz.type.base) }

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(head.enumerated()), id: \.offset) { column, cell in
                    self.cell(cell, column: column, style: text.weighted(T.Typography.Weight.semibold),
                              color: \.fg)
                }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(Array(head.indices), id: \.self) { column in
                        self.cell(column < row.count ? row[column] : "", column: column, style: text,
                                  color: \.fgMuted)
                    }
                }
                .overlay(alignment: .top) { theme.colors.line.frame(height: 1) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.colors.inset, in: RoundedRectangle(cornerRadius: hz.radius.card))
    }

    private func cell(_ text: String, column: Int, style: HzDesktopTextStyle,
                      color: KeyPath<HzDesktopColors, Color>) -> some View {
        let a = column < align.count ? align[column] : .left
        return HzInlineText(spans: HzMarkdownParser.spans(text), style: style, color: color)
            .padding(.horizontal, hz(T.Space.s12))
            .padding(.vertical, hz(T.Space.s6))
            .frame(maxWidth: .infinity, alignment: a == .center ? .center : a == .right ? .trailing : .leading)
    }
}
#endif
