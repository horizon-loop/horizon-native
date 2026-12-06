#if os(macOS)
import AppKit
import HorizonCore
import SwiftUI

/// How a code block colours its rows (web `variant`): `code` plain, `diff` tints added and removed lines (from the
/// lines' `diff`, or from `+` / `-` prefixes in the code).
public enum HzCodeBlockVariant: String, Sendable, CaseIterable { case code, diff }

/// What a code block shows and copies, apart from the view (tests reach it).
public enum HzCodeBlockLogic {
    /// The language a block uses: the given one, else `diff` for the diff variant, else `plain`.
    public static func language(_ language: String?, variant: HzCodeBlockVariant) -> String {
        language ?? (variant == .diff ? "diff" : "plain")
    }

    /// The header's language label: `text` for plain code (web `lang === "plain" ? "text" : lang`).
    public static func label(_ language: String) -> String { language == "plain" ? "text" : language }

    /// The rows to draw: the given lines, else `code` tokenized by `HzSyntax` for the language name (`kt`, `sh`,
    /// `typescript`, …; names it does not know are plain text).
    public static func rows(code: String, language: String, lines: [HzCodeLine]?) -> [HzCodeLine] {
        lines ?? HzSyntax.highlight(code, language: HzCodeLanguage.named(language))
    }

    /// A line's tokens split at each space into the words a wrapped block breaks between (runs of spaces give
    /// empty words, so the gaps keep their width); each word keeps its pieces' syntax kinds.
    public static func words(_ line: HzCodeLine) -> [[HzCodeToken]] {
        var words: [[HzCodeToken]] = [[]]
        for token in line.tokens {
            for (index, piece) in token.text.components(separatedBy: " ").enumerated() {
                if index > 0 { words.append([]) }
                if !piece.isEmpty { words[words.count - 1].append(HzCodeToken(piece, token.kind)) }
            }
        }
        return words
    }

    /// The text Copy writes: `code`, else the lines' text one per row.
    public static func source(code: String?, lines: [HzCodeLine]?) -> String {
        code ?? lines?.map(\.text).joined(separator: "\n") ?? ""
    }

    /// Writes `source` to `pasteboard` as plain text; whether it was written.
    @discardableResult
    public static func copy(_ source: String, to pasteboard: NSPasteboard = .general) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(source, forType: .string)
    }
}

/// A fenced code surface (web `CodeBlock`): a 32 tall panel header with the file (icon and name), the language in
/// caps and Copy / Insert / Apply, over a syntax-coloured mono body (12/20, 10 above and below, rows 12 in from the
/// sides) on the inset well, card radius. Copy writes the code to the general pasteboard, reads "Copied" with a
/// success check for 1.5s and calls `onCopy` first. The body scrolls sideways (and past `maxHeight` down) unless
/// `wrap`.
public struct HzCodeBlock: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let code: String?
    let language: String
    let filename: String?
    let lines: [HzCodeLine]?
    let variant: HzCodeBlockVariant
    let showLineNumbers: Bool
    let maxHeight: CGFloat?
    let wrap: Bool
    let applied: Bool
    let label: String?
    let onCopy: ((String) -> Void)?
    let onApply: (() -> Void)?
    let onInsert: (() -> Void)?

    @State private var copied = false
    @State private var resetTask: Task<Void, Never>?
    @Environment(\.hzDesktopTheme) private var theme

    /// `language` is the web's language name (`kotlin`, `json`, `diff`, `typescript`, …; default `plain`, or `diff`
    /// for the diff variant); `lines` (pre-tokenized) win over `code`.
    public init(code: String? = nil, language: String? = nil, filename: String? = nil, lines: [HzCodeLine]? = nil,
                variant: HzCodeBlockVariant = .code, showLineNumbers: Bool = false, maxHeight: CGFloat? = nil,
                wrap: Bool = false, applied: Bool = false, label: String? = nil,
                onCopy: ((String) -> Void)? = nil, onApply: (() -> Void)? = nil, onInsert: (() -> Void)? = nil) {
        self.code = code
        self.language = HzCodeBlockLogic.language(language, variant: variant)
        self.filename = filename
        self.lines = lines
        self.variant = variant
        self.showLineNumbers = showLineNumbers
        self.maxHeight = maxHeight
        self.wrap = wrap
        self.applied = applied
        self.label = label
        self.onCopy = onCopy
        self.onApply = onApply
        self.onInsert = onInsert
    }

    var codeStyle: HzDesktopTextStyle { HzDesktopTextStyle(family: .mono, size: hz.type.sm.size, lineHeight: 20) }
    /// web: `py-2.5` around the rows.
    var bodyPadding: CGFloat { hz(T.Space.s10) }
    static let headerHeight: CGFloat = 32

    private var source: String { HzCodeBlockLogic.source(code: code, lines: lines) }

    public var body: some View {
        let rows = HzCodeBlockLogic.rows(code: code ?? "", language: language, lines: lines)
        VStack(alignment: .leading, spacing: 0) {
            header
            codeBody(rows)
        }
        .foregroundStyle(theme.colors.fg)
        .background(theme.colors.inset)
        .clipShape(RoundedRectangle(cornerRadius: hz.radius.card))
        .hzAuditTag("codeblock", radius: hz.radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(filename ?? "\(language) code")
    }

    private var header: some View {
        HStack(spacing: hz(T.Space.s8)) {
            if let filename {
                HzFileIcon(HzFileKind.from(name: filename)).hzAuditTag("codeblock.header.icon")
                let style = HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.medium)
                // Chrome's fractional advance keeps the language label where the web puts it.
                Text(verbatim: filename).hzFont(style)
                    .lineLimit(1).truncationMode(.tail)
                    .hzExactWidth(style.width(of: filename), truncates: true)
            }
            Text(verbatim: HzCodeBlockLogic.label(language))
                .hzFont(.caps(hz.type.xs))
                .foregroundStyle(filename == nil ? theme.colors.fgMuted : theme.colors.fgSubtle)
                .hzExactWidth(HzDesktopTextStyle.caps(hz.type.xs).width(of: HzCodeBlockLogic.label(language)))
                .hzAuditTag("codeblock.header.language")
            Spacer(minLength: 0)
            if applied { HzBadge("Applied", tone: .success, size: .sm, icon: .check) }
            HzButton(copied ? "Copied" : "Copy", variant: .ghost, size: .sm, action: copy) {
                if copied {
                    HzIconView(.check, size: 14).foregroundStyle(theme.colors.successFg)
                } else {
                    HzIconView(.copy, size: 14)
                }
            } trailing: {
                EmptyView()
            }
            .accessibilityLabel("Copy code")
            .accessibilityValue(copied ? "Copied" : "")
            .hzAuditTag("codeblock.header.copy")
            if let onInsert { HzButton("Insert", variant: .ghost, size: .sm, action: onInsert) }
            if let onApply, !applied { HzButton("Apply", variant: .ai, size: .sm, action: onApply) }
        }
        .padding(.leading, hz(T.Space.s12))
        .padding(.trailing, hz(T.Space.s6))
        .frame(height: hz(Self.headerHeight))
        .background(theme.colors.panel)
        .hzAuditTag("codeblock.header")
    }

    @ViewBuilder
    private func codeBody(_ rows: [HzCodeLine]) -> some View {
        let column = VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, line in
                row(line, number: index + 1)
            }
        }
        .padding(.vertical, bodyPadding)
        if wrap {
            column.frame(maxWidth: .infinity, alignment: .leading)
                .frame(maxHeight: maxHeight, alignment: .top)
                .clipped()
        } else {
            let natural = CGFloat(rows.count) * codeStyle.lineHeight + 2 * bodyPadding
            let height = maxHeight.map { min($0, natural) } ?? natural
            HzScrollArea(height < natural ? [.horizontal, .vertical] : .horizontal) {
                column.frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .frame(height: height)
            .accessibilityLabel(label ?? (filename.map { "\($0) source" } ?? "Code"))
        }
    }

    private func row(_ line: HzCodeLine, number: Int) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if showLineNumbers {
                // web: the body's mono face (its digits are tabular).
                Text(verbatim: "\(number)")
                    .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .padding(.trailing, hz(T.Space.s12))
                    // web: w-9; the xs line (16) sits at the top of the code's 20 line.
                    .frame(width: hz(36), alignment: .topTrailing)
                    .accessibilityHidden(true)
            }
            text(line)
                .padding(.leading, showLineNumbers ? 0 : hz(T.Space.s12))
                .padding(.trailing, hz(T.Space.s12))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(diffFill(line))
    }

    private func diffFill(_ line: HzCodeLine) -> Color {
        guard variant == .diff, let diff = line.diff else { return .clear }
        return diff == .add ? theme.colors.successTint : theme.colors.dangerTint
    }

    @ViewBuilder
    private func text(_ line: HzCodeLine) -> some View {
        if wrap {
            // web `whitespace-pre-wrap`: lines break at spaces, filling each line (Text would also break at `/`).
            HzGreedyLines(space: codeStyle.spaceWidth) {
                ForEach(Array(HzCodeBlockLogic.words(line).enumerated()), id: \.offset) { _, word in
                    joined(word).hzFont(codeStyle).lineLimit(1)
                        .hzExactWidth(codeStyle.width(of: word.map(\.text).joined()))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(line.text)
        } else {
            joined(line.tokens).hzFont(codeStyle).fixedSize()
        }
    }

    private func joined(_ tokens: [HzCodeToken]) -> Text {
        tokens.reduce(Text(verbatim: tokens.isEmpty ? " " : "")) { text, token in
            text + Text(verbatim: token.text).foregroundColor(token.kind.color(theme.colors))
        }
    }

    private func copy() {
        let text = source
        onCopy?(text)
        guard HzCodeBlockLogic.copy(text) else { return }
        copied = true
        resetTask?.cancel()
        resetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { copied = false }
        }
    }
}
#endif
