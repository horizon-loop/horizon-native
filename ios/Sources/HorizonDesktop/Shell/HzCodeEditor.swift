#if os(macOS)
import CoreText
import HorizonCore
import SwiftUI

/// Code sizes (web `fontSize`): 12, 13 or 14pt JetBrains Mono on 20, 21 or 22pt lines.
public enum HzCodeFontSize: Int, Sendable, CaseIterable {
    case small = 12, regular = 13, large = 14

    var style: HzDesktopTextStyle {
        switch self {
        case .small: return HzDesktopTextStyle(family: .mono, size: 12, lineHeight: 20)
        case .regular: return HzDesktopTextStyle(family: .mono, size: 13, lineHeight: 21)
        case .large: return HzDesktopTextStyle(family: .mono, size: 14, lineHeight: 22)
        }
    }
}

/// A read-only code surface (web `CodeEditor`, unwrapped): a gutter of breakpoints, line numbers and VCS markers, the
/// caret row, selected and diff lines, indent guides every four columns, ghost suggestions with a "Tab to accept"
/// chip, and the caret. Rows are one line tall; long lines scroll sideways (the whole surface scrolls).
///
/// Gutter: 16 for the breakpoint (a 9pt danger dot with a soft ring when set, a faint dot on hover), 34 for the
/// number (xs, subtle, tabular, 12 from its right), 3 for the marker. Code starts 14 after the marker and keeps 16
/// after the longest line; the surface pads 10 above and below. The gutter is one Tab stop (Up, Down, Home, End move
/// between lines; Return or Space toggles the breakpoint). Each line reads out as its number and text.
public struct HzCodeEditor: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let lines: [HzCodeLine]
    let firstLine: Int
    let caretLine: Int?
    let selection: ClosedRange<Int>?
    let showsGutter: Bool
    let fontSize: HzCodeFontSize
    let externalBreakpoints: Binding<Set<Int>>?
    let label: String
    let inlineHints: [Int: HzCodeHint]

    @State private var ownBreakpoints: Set<Int>
    @State private var roving = HzRovingFocus(axis: .vertical, loops: false)
    @Environment(\.hzDesktopTheme) private var theme

    public init(lines: [HzCodeLine], firstLine: Int = 1, caretLine: Int? = nil, selection: ClosedRange<Int>? = nil,
                showsGutter: Bool = true, fontSize: HzCodeFontSize = .regular,
                breakpoints: Binding<Set<Int>>? = nil, defaultBreakpoints: Set<Int> = [],
                label: String = "Code editor", inlineHints: [Int: HzCodeHint] = [:]) {
        self.lines = lines
        self.firstLine = firstLine
        self.caretLine = caretLine
        self.selection = selection
        self.showsGutter = showsGutter
        self.fontSize = fontSize
        self.externalBreakpoints = breakpoints
        self.label = label
        self.inlineHints = inlineHints
        _ownBreakpoints = State(initialValue: defaultBreakpoints)
    }

    /// Tokenizes `code` in `language`.
    public init(code: String, language: HzCodeLanguage, firstLine: Int = 1, caretLine: Int? = nil,
                selection: ClosedRange<Int>? = nil, showsGutter: Bool = true, fontSize: HzCodeFontSize = .regular,
                breakpoints: Binding<Set<Int>>? = nil, defaultBreakpoints: Set<Int> = [],
                label: String = "Code editor", inlineHints: [Int: HzCodeHint] = [:]) {
        self.init(lines: HzSyntax.highlight(code, language: language), firstLine: firstLine, caretLine: caretLine,
                  selection: selection, showsGutter: showsGutter, fontSize: fontSize, breakpoints: breakpoints,
                  defaultBreakpoints: defaultBreakpoints, label: label, inlineHints: inlineHints)
    }

    /// The web demo: `HzCodeDemo` with the caret on line 11 and a breakpoint on line 8.
    public static var demo: HzCodeEditor {
        HzCodeEditor(lines: HzCodeDemo.lines, caretLine: HzCodeDemo.caretLine,
                     defaultBreakpoints: HzCodeDemo.breakpoints)
    }

    private var breakpoints: Set<Int> { externalBreakpoints?.wrappedValue ?? ownBreakpoints }

    private func toggle(_ line: Int) {
        var set = breakpoints
        if set.contains(line) { set.remove(line) } else { set.insert(line) }
        if let externalBreakpoints { externalBreakpoints.wrappedValue = set } else { ownBreakpoints = set }
    }

    static let gutterWidth: CGFloat = 16 + 34 + 3
    static let codeLeading: CGFloat = 14 // web: pl-3.5
    static let codeTrailing: CGFloat = 16 // web: pr-4

    public var body: some View {
        GeometryReader { proxy in
            HzScrollArea([.horizontal, .vertical]) {
                rows(minWidth: proxy.size.width)
                    .padding(.vertical, hz(T.Space.s10))
            }
        }
        .background(theme.colors.surface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func rows(minWidth: CGFloat) -> some View {
        let style = fontSize.style
        let cell = style.cellWidth
        let longest = lines.map { visualColumns($0.text + ($0.ghost ?? "")) }.max() ?? 0
        let codeWidth = hz(Self.codeLeading) + CGFloat(longest) * cell + Self.codeTrailing + 2 + 1
        let width = max(minWidth, (showsGutter ? Self.gutterWidth : 0) + codeWidth)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                row(line, number: firstLine + index, style: style, cell: cell)
                    .frame(width: width, height: style.lineHeight, alignment: .leading)
            }
        }
        .hzRovingFocus(roving)
    }

    private func row(_ line: HzCodeLine, number: Int, style: HzDesktopTextStyle, cell: CGFloat) -> some View {
        HStack(spacing: 0) {
            if showsGutter { gutter(line, number: number, style: style) }
            code(line, number: number, style: style, cell: cell)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(rowFill(line, number: number))
    }

    private func rowFill(_ line: HzCodeLine, number: Int) -> Color {
        if number == caretLine { return theme.colors.caretRow }
        if let selection, selection.contains(number) { return theme.colors.selected }
        switch line.diff {
        case .add: return theme.colors.successTint
        case .remove: return theme.colors.dangerTint
        case nil: return .clear
        }
    }

    // MARK: Gutter

    private func gutter(_ line: HzCodeLine, number: Int, style: HzDesktopTextStyle) -> some View {
        HStack(spacing: 0) {
            HzBreakpointButton(line: number, isOn: breakpoints.contains(number), height: style.lineHeight) {
                toggle(number)
            }
            Text("\(number)")
                // web: text-hz-xs in the editor's mono family (inherited), tabular.
                .hzFont(HzDesktopTextStyle(family: .mono, size: 11, lineHeight: style.lineHeight))
                .foregroundStyle(theme.colors.fgSubtle)
                .padding(.trailing, hz(T.Space.s12))
                .frame(width: hz(34), alignment: .trailing)
                .accessibilityHidden(true)
            Group {
                if let marker = line.marker {
                    RoundedRectangle(cornerRadius: 1.5).fill(markerColor(marker))
                } else {
                    Color.clear
                }
            }
            .frame(width: hz(3))
            .accessibilityHidden(true)
        }
        .frame(height: style.lineHeight)
    }

    private func markerColor(_ marker: HzCodeLine.Marker) -> Color {
        switch marker {
        case .added: return theme.colors.vcsAdded
        case .modified: return theme.colors.vcsModified
        case .deleted: return theme.colors.vcsDeleted
        }
    }

    // MARK: Code

    private func code(_ line: HzCodeLine, number: Int, style: HzDesktopTextStyle, cell: CGFloat) -> some View {
        let lead = leadingSpaces(line)
        let guides = lead / 4
        let textColumns = visualColumns(line.text)
        return ZStack(alignment: .topLeading) {
            // Indent guides: a hairline at the start of every full four-column indent.
            ForEach(0..<guides, id: \.self) { guide in
                theme.colors.line.frame(width: 1, height: style.lineHeight)
                    .offset(x: hz(Self.codeLeading) + CGFloat(guide * 4) * cell)
            }
            if let diff = line.diff {
                Text(diff == .add ? "+" : "−").hzFont(style)
                    .foregroundStyle(diff == .add ? theme.colors.successFg : theme.colors.dangerFg)
                    .offset(x: hz(2))
                    .accessibilityHidden(true)
            }
            HStack(spacing: 0) {
                text(line, style: style)
                if number == caretLine { caret(style) }
                if let ghost = line.ghost {
                    Text(verbatim: ghost).font(style.obliqueFont).hzFont(style)
                        .foregroundStyle(theme.colors.fgSubtle)
                        .fixedSize()
                }
            }
            .padding(.leading, hz(Self.codeLeading))
            let hint = inlineHints[number]
            if line.ghost != nil || hint != nil {
                // web: the decoration cell, items centred: a spacer as wide as text and ghost, the chip 10 after it,
                // the hint 24 after that (sans sm).
                HStack(spacing: 0) {
                    if line.ghost != nil { HzGhostChip().padding(.leading, hz(10)) }
                    if let hint {
                        hint.content.hzFont(HzDesktopTextStyle(hz.type.sm))
                            .fixedSize()
                            .hzAuditTag("code.hint.\(number)")
                            .padding(.leading, hz(T.Space.s24))
                    }
                }
                .frame(height: style.lineHeight)
                .offset(x: hz(Self.codeLeading) + CGFloat(visualColumns(line.text + (line.ghost ?? ""))) * cell)
            }
            Color.clear.frame(width: hz(Self.codeLeading) + CGFloat(textColumns) * cell, height: style.lineHeight)
        }
        .frame(height: style.lineHeight, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel(Self.lineLabel(number, hint: inlineHints[number]))
        .accessibilityValue(line.text)
    }

    /// A line's spoken label: "Line 6", with its hint after a comma ("Line 6, Apollo"), as the web's screen-reader
    /// text puts the hint beside the line number.
    static func lineLabel(_ number: Int, hint: HzCodeHint?) -> String {
        hint.map { "Line \(number), \($0.label)" } ?? "Line \(number)"
    }

    private func text(_ line: HzCodeLine, style: HzDesktopTextStyle) -> some View {
        let italic = style.obliqueFont
        let joined = line.tokens.reduce(Text(verbatim: "")) { text, token in
            let piece = Text(verbatim: token.text).foregroundColor(token.kind.color(theme.colors))
            return text + (token.kind == .comment ? piece.font(italic) : piece)
        }
        return joined.hzFont(style).fixedSize()
    }

    /// web: a 2pt bar 1.15em tall, 1 after the text, its bottom on the text's bottom (`align-text-bottom`).
    private func caret(_ style: HzDesktopTextStyle) -> some View {
        let metrics = HzCSSLineMetrics(style)
        let font = CTFontCreateWithName(style.postScriptName as CFString, style.size, nil)
        let bottom = metrics.cssBaseline + CTFontGetDescent(font)
        let height = style.size * 1.15
        return RoundedRectangle(cornerRadius: 1).fill(theme.colors.fg)
            .frame(width: hz(2), height: height)
            .padding(.leading, 1)
            .padding(.top, max(0, bottom - height))
            .frame(height: style.lineHeight, alignment: .top)
            .accessibilityHidden(true)
    }

    private func leadingSpaces(_ line: HzCodeLine) -> Int {
        guard let first = line.tokens.first, first.kind == .plain else { return 0 }
        return first.text.prefix { $0 == " " }.count
    }

    /// Width in character cells, tabs expanded to the next multiple of four.
    private func visualColumns(_ text: String) -> Int {
        var column = 0
        for ch in text { column += ch == "\t" ? 4 - column % 4 : 1 }
        return column
    }
}

/// A gutter cell's breakpoint toggle: 16 wide, a line tall.
private struct HzBreakpointButton: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let line: Int
    let isOn: Bool
    let height: CGFloat
    let action: () -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HzPressable(rovingID: line, action: action) { interaction in
            Circle()
                .fill(isOn ? theme.colors.danger : interaction.isHovered ? theme.colors.danger.opacity(0.3) : .clear)
                .frame(width: hz(9), height: hz(9))
                .background { if isOn { Circle().fill(theme.colors.danger.opacity(0.2)).padding(hz(-2)) } }
                .frame(width: hz(16), height: height)
                .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.chip))
        }
        .accessibilityLabel("Toggle breakpoint on line \(line)")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The ghost suggestion's "Tab to accept" chip: a 20 tall keycap pill, 8 sideways, xs medium muted.
private struct HzGhostChip: View {
    @Environment(\.hzDesktopMetrics) private var hz
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        Text("Tab to accept")
            .hzFont(HzDesktopTextStyle(size: 11, lineHeight: 11, weight: T.Typography.Weight.medium))
            .foregroundStyle(theme.colors.fgMuted)
            .padding(.horizontal, hz(T.Space.s8))
            .frame(height: hz(20))
            .hzBoxShadow(theme.shadows.key, fill: theme.keyFill, in: Capsule())
            .fixedSize()
            .accessibilityHidden(true)
    }
}

/// Content after a line of code (web `CodeEditor` `inlineHints`: an AI suggestion chip, an error lens): the view,
/// and what VoiceOver says for it as part of the line's label.
public struct HzCodeHint {
    public let label: String
    let content: AnyView

    public init<Content: View>(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = AnyView(content().accessibilityHidden(true))
    }
}
#endif
