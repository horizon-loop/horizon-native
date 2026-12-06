#if os(macOS)
import HorizonCore
import SwiftUI

/// The colour of a terminal line (web `TerminalTone`).
public enum HzTerminalTone: String, Sendable, CaseIterable {
    case `default`, muted, success, warning, danger, info, accent

    func color(_ c: HzDesktopColors) -> Color {
        switch self {
        case .default: return c.fg
        case .muted: return c.fgMuted
        case .success: return c.successFg
        case .warning: return c.warningFg
        case .danger: return c.dangerFg
        case .info: return c.infoFg
        case .accent: return c.accentFg
        }
    }
}

/// One line of terminal output (web `TerminalLine`); `isPrompt` shows the prompt glyph and working directory first.
public struct HzTerminalLine: Sendable, Equatable {
    public let text: String
    public let tone: HzTerminalTone
    public let isPrompt: Bool

    public init(_ text: String, tone: HzTerminalTone = .default, isPrompt: Bool = false) {
        self.text = text
        self.tone = tone
        self.isPrompt = isPrompt
    }

    /// The web demo: a test run with passing, failing, skipped and summary lines.
    public static let demo: [HzTerminalLine] = [
        HzTerminalLine("./build test", isPrompt: true),
        HzTerminalLine("Compiling 14 sources", tone: .muted),
        HzTerminalLine("✓ InvoiceServiceTest › posts a converted line item  (42 ms)", tone: .success),
        HzTerminalLine("✓ InvoiceServiceTest › rounds half up  (18 ms)", tone: .success),
        HzTerminalLine("✗ InvoiceServiceTest › missing rate throws MissingRateException", tone: .danger),
        HzTerminalLine("    expected MissingRateException, but nothing was thrown", tone: .danger),
        HzTerminalLine("    at InvoiceService.post (InvoiceService.kt:10)", tone: .muted),
        HzTerminalLine("! 1 test skipped: LegacyAdapterTest", tone: .warning),
        HzTerminalLine("6 checks · 5 ok · 1 failed", tone: .info),
        HzTerminalLine("Apollo can suggest a fix for the failing test", tone: .accent),
        HzTerminalLine(""),
    ]
}

/// How a terminal wraps a line (`white-space: pre-wrap; overflow-wrap: break-word` in a monospaced face): spaces are
/// kept, a line breaks after the spaces that end a word once the next word does not fit (the spaces hang past the
/// edge), and a word longer than a whole line breaks at the edge.
public enum HzMonoWrap {
    public static func lines(_ text: String, columns: Int) -> [String] {
        guard columns > 0, text.count > columns else { return [text] }
        // Runs of one word and the spaces after it.
        var runs: [String] = []
        var current = ""
        var inSpaces = false
        for ch in text {
            if ch == " " {
                inSpaces = true
                current.append(ch)
            } else {
                if inSpaces {
                    runs.append(current)
                    current = ""
                    inSpaces = false
                }
                current.append(ch)
            }
        }
        if !current.isEmpty { runs.append(current) }

        var out: [String] = []
        var line = ""
        for run in runs {
            let word = run.prefix { $0 != " " }
            if !line.isEmpty && line.count + word.count > columns {
                out.append(line)
                line = ""
            }
            var rest = Substring(run)
            // A word longer than a line breaks at the edge.
            while line.isEmpty && rest.prefix(while: { $0 != " " }).count > columns {
                out.append(String(rest.prefix(columns)))
                rest = rest.dropFirst(columns)
            }
            line += rest
        }
        if !line.isEmpty || out.isEmpty { out.append(line) }
        return out
    }
}

/// A terminal pane (web `Terminal`, output only): JetBrains Mono sm on 20pt lines, on the inset colour, 12 from the
/// sides and 8 from the top and bottom. Each line in its tone; prompt lines start with the prompt glyph (muted) and
/// the working directory (accent), 8 apart. Long lines wrap the way the browser wraps preformatted text.
public struct HzTerminal: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let lines: [HzTerminalLine]
    let prompt: String
    let cwd: String?
    @Environment(\.hzDesktopTheme) private var theme

    public init(lines: [HzTerminalLine], prompt: String = "❯", cwd: String? = nil) {
        self.lines = lines
        self.prompt = prompt
        self.cwd = cwd
    }

    /// The web demo run in `~/kotlin-service`.
    public static var demo: HzTerminal { HzTerminal(lines: HzTerminalLine.demo, cwd: "~/kotlin-service") }

    static let style = HzDesktopTextStyle(family: .mono, size: 12, lineHeight: 20)

    public var body: some View {
        GeometryReader { proxy in
            HzScrollArea {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        lineView(line, width: proxy.size.width - 2 * hz(T.Space.s12))
                    }
                }
                .padding(.horizontal, hz(T.Space.s12))
                .padding(.vertical, hz(T.Space.s8))
                .frame(width: proxy.size.width, alignment: .leading)
            }
        }
        .background(theme.colors.inset)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Terminal output")
    }

    private func lineView(_ line: HzTerminalLine, width: CGFloat) -> some View {
        let style = Self.style
        let cell = style.cellWidth
        let promptWidth = line.isPrompt
            ? style.width(of: prompt) + hz(T.Space.s8) + (cwd.map { style.width(of: $0) + hz(T.Space.s8) } ?? 0) : 0
        let columns = max(1, Int(((width - promptWidth) / cell).rounded(.down)))
        return HStack(alignment: .top, spacing: hz(T.Space.s8)) {
            if line.isPrompt {
                Text(prompt).hzFont(style).foregroundStyle(theme.colors.fgMuted).fixedSize()
                if let cwd { Text(cwd).hzFont(style).foregroundStyle(theme.colors.accentFg).fixedSize() }
            }
            if line.text.isEmpty {
                Color.clear.frame(height: hz(16)) // web: an empty line is its min-h-4
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(HzMonoWrap.lines(line.text, columns: columns).enumerated()), id: \.offset) { _, piece in
                        Text(verbatim: piece).hzFont(style).fixedSize()
                    }
                }
            }
        }
        .foregroundStyle(line.tone.color(theme.colors))
        .frame(minHeight: hz(16), alignment: .topLeading) // web: min-h-4, an empty line still takes room
    }
}
#endif
