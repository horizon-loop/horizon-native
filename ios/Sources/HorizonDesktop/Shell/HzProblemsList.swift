#if os(macOS)
import HorizonCore
import SwiftUI

/// A diagnostic (web `Problem`).
public struct HzProblem: Identifiable, Sendable, Equatable {
    public enum Severity: String, Sendable, CaseIterable {
        case error, warning, info, hint

        var icon: HzIcon {
            switch self {
            case .error: return .error
            case .warning: return .warning
            case .info: return .info
            case .hint: return .help
            }
        }

        var tone: HzTone {
            switch self {
            case .error: return .danger
            case .warning: return .warning
            case .info: return .info
            case .hint: return .neutral
            }
        }

        public var label: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    }

    public let id: String
    public let severity: Severity
    public let message: String
    public let file: String
    public let line: Int
    public let column: Int?
    /// The tool that reported it (compiler, lint).
    public let source: String?
    /// Label of an available fix: a lightbulb shows on hover and keyboard focus of the row.
    public let quickFix: String?

    public init(_ id: String, severity: Severity, message: String, file: String, line: Int, column: Int? = nil,
                source: String? = nil, quickFix: String? = nil) {
        self.id = id
        self.severity = severity
        self.message = message
        self.file = file
        self.line = line
        self.column = column
        self.source = source
        self.quickFix = quickFix
    }
}

/// A row of the problems tree: a file group or a problem.
public enum HzProblemsNode: Hashable, Sendable {
    case file(String)
    case problem(String)
}

/// The keyboard and tree rules of `HzProblemsList` (web `ProblemsList` `onKeyDown`).
public struct HzProblemsListLogic: Sendable {
    public enum Key: Sendable { case up, down, home, end, left, right, enter, space, escape }

    /// What a key does.
    public enum Effect: Equatable, Sendable {
        case focus(HzProblemsNode)
        case setOpen(file: String, open: Bool)
        case open(problem: String)
        /// Focus moves to the row's lightbulb (or back to the row, `false`).
        case focusFix(Bool)
        case none
    }

    public let problems: [HzProblem]
    public let groupByFile: Bool
    public let closed: Set<String>

    public init(problems: [HzProblem], groupByFile: Bool = true, closed: Set<String> = []) {
        self.problems = problems
        self.groupByFile = groupByFile
        self.closed = closed
    }

    /// Files in first-seen order.
    public var files: [String] {
        var seen = Set<String>()
        return problems.map(\.file).filter { seen.insert($0).inserted }
    }

    /// The visible rows, in order.
    public var nodes: [HzProblemsNode] {
        guard groupByFile else { return problems.map { .problem($0.id) } }
        return files.flatMap { file -> [HzProblemsNode] in
            [.file(file)] + (closed.contains(file) ? [] : problems.filter { $0.file == file }.map { .problem($0.id) })
        }
    }

    /// "1 error · 1 warning · 1 info", or "No problems".
    public var summary: String {
        guard !problems.isEmpty else { return "No problems" }
        func n(_ s: HzProblem.Severity) -> Int { problems.filter { $0.severity == s }.count }
        var parts: [String] = []
        func add(_ count: Int, _ one: String, _ many: String) {
            if count > 0 { parts.append("\(count) \(count == 1 ? one : many)") }
        }
        add(n(.error), "error", "errors")
        add(n(.warning), "warning", "warnings")
        add(n(.info), "info", "info")
        add(n(.hint), "hint", "hints")
        return parts.joined(separator: " · ")
    }

    /// `key` on `node` (`onFix`: focus is on that row's lightbulb).
    public func handle(_ key: Key, at node: HzProblemsNode, onFix: Bool = false) -> Effect {
        if onFix {
            return key == .escape || key == .left ? .focusFix(false) : .none
        }
        let rows = nodes
        guard let index = rows.firstIndex(of: node) else { return rows.first.map { .focus($0) } ?? .none }
        switch key {
        case .down: return index + 1 < rows.count ? .focus(rows[index + 1]) : .none
        case .up: return index > 0 ? .focus(rows[index - 1]) : .none
        case .home: return .focus(rows[0])
        case .end: return .focus(rows[rows.count - 1])
        case .right:
            switch node {
            case .file(let file):
                if closed.contains(file) { return .setOpen(file: file, open: true) }
                if index + 1 < rows.count, case .problem = rows[index + 1] { return .focus(rows[index + 1]) }
                return .none
            case .problem(let id):
                return problems.first { $0.id == id }?.quickFix != nil ? .focusFix(true) : .none
            }
        case .left:
            switch node {
            case .file(let file): return closed.contains(file) ? .none : .setOpen(file: file, open: false)
            case .problem(let id):
                guard groupByFile, let file = problems.first(where: { $0.id == id })?.file else { return .none }
                return .focus(.file(file))
            }
        case .enter, .space:
            switch node {
            case .file(let file): return .setOpen(file: file, open: closed.contains(file))
            case .problem(let id): return .open(problem: id)
            }
        case .escape: return .none
        }
    }
}

/// Diagnostics for the project as a tree (web `ProblemsList`): a 26 summary strip (12 in, sm muted, hairline
/// under), then problems grouped under collapsible file rows (or a flat list with each problem's file).
///
/// File rows: 26 tall, 6 in, a 12 chevron in 16, the 14 file icon, the name base medium, its count. Problem rows: an
/// icon 14 in the severity's hue, the message, then the file (flat only, sm muted), source (xs muted) and line:column
/// (sm muted, tabular) 8 apart, and a 26 slot whose lightbulb shows on hover and keyboard focus. The list pads 6 and a
/// raised highlight glides under the hovered row.
///
/// One Tab stop: Up, Down, Home, End move; Left and Right collapse, expand and step between a file and its problems;
/// Enter or Space opens a problem (toggles a file); Right on a problem with a fix focuses its lightbulb (Escape or
/// Left comes back, Enter applies it).
public struct HzProblemsList: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let problems: [HzProblem]
    let groupByFile: Bool
    let onOpen: (HzProblem) -> Void
    let onQuickFix: (HzProblem) -> Void

    @State private var closed: Set<String> = []
    @State private var current: HzProblemsNode?
    @State private var onFix = false
    @State private var hovered: HzProblemsNode?
    @State private var keyboard = false
    @FocusState private var focused: Bool
    @Namespace private var glide
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes

    public init(problems: [HzProblem], groupByFile: Bool = true, onOpen: @escaping (HzProblem) -> Void = { _ in },
                onQuickFix: @escaping (HzProblem) -> Void = { _ in }) {
        self.problems = problems
        self.groupByFile = groupByFile
        self.onOpen = onOpen
        self.onQuickFix = onQuickFix
    }

    private var logic: HzProblemsListLogic {
        HzProblemsListLogic(problems: problems, groupByFile: groupByFile, closed: closed)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(logic.summary)
                .hzFont(HzDesktopTextStyle(hz.type.sm))
                .foregroundStyle(theme.colors.fgMuted)
                .padding(.horizontal, hz(T.Space.s12))
                .frame(maxWidth: .infinity, minHeight: sizes.row, maxHeight: sizes.row, alignment: .leading)
                .overlay(alignment: .bottom) { theme.colors.line.frame(height: 1) }
                .hzAuditTag("problems.summary")
            if !problems.isEmpty { tree }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(theme.colors.surface)
    }

    private var tree: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(logic.files, id: \.self) { file in
                if groupByFile {
                    fileRow(file)
                    if !closed.contains(file) {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(problems.filter { $0.file == file }) { problemRow($0, showsFile: false) }
                        }
                        .padding(.bottom, hz(T.Space.s4))
                    }
                }
            }
            if !groupByFile { ForEach(problems) { problemRow($0, showsFile: true) } }
        }
        .padding(hz(T.Space.s6))
        .hzAuditTag("problems.tree")
        .focusable(interactions: .edit)
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { handle($0) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Issues")
    }

    private func handle(_ press: KeyPress) -> KeyPress.Result {
        if !press.modifiers.intersection([.command, .control, .option]).isEmpty { return .ignored }
        let key: HzProblemsListLogic.Key
        switch press.key {
        case .upArrow: key = .up
        case .downArrow: key = .down
        case .home: key = .home
        case .end: key = .end
        case .leftArrow: key = .left
        case .rightArrow: key = .right
        case .escape: key = .escape
        case .space: key = .space
        case .return:
            if onFix, case .problem(let id) = current, let p = problems.first(where: { $0.id == id }) {
                onQuickFix(p)
                return .handled
            }
            key = .enter
        default: return .ignored
        }
        keyboard = true
        let node = current ?? logic.nodes.first
        guard let node else { return .ignored }
        switch logic.handle(key, at: node, onFix: onFix) {
        case .focus(let next): current = next; onFix = false
        case .setOpen(let file, let open): setOpen(file, open); current = node
        case .open(let id): if let p = problems.first(where: { $0.id == id }) { onOpen(p) }
        case .focusFix(let on): onFix = on
        case .none: return key == .escape ? .ignored : .handled
        }
        return .handled
    }

    private func setOpen(_ file: String, _ open: Bool) {
        if open { closed.remove(file) } else { closed.insert(file) }
    }

    private func isFocused(_ node: HzProblemsNode) -> Bool {
        focused && keyboard && (current ?? logic.nodes.first) == node
    }

    private func row<Content: View>(_ node: HzProblemsNode, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.chip)
        return content()
            .frame(height: sizes.row)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if hovered == node {
                    Color.clear.hzRaisedHighlight(in: shape).matchedGeometryEffect(id: "hz.glide", in: glide)
                }
            }
            .hzFocusRing(isFocused(node) && !onFix, in: shape)
            .contentShape(Rectangle())
            .onHover { inside in
                if inside {
                    withAnimation(T.Motion.out.animation(duration: T.Motion.d2)) { hovered = node }
                } else {
                    DispatchQueue.main.async { if hovered == node { hovered = nil } }
                }
            }
    }

    private func fileRow(_ file: String) -> some View {
        let node = HzProblemsNode.file(file)
        let open = !closed.contains(file)
        return row(node) {
            HStack(spacing: hz(T.Space.s6)) {
                HzIconView(.chevronRight, size: 12)
                    .foregroundStyle(theme.colors.fgSubtle)
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .frame(width: hz(16), height: hz(16))
                HzFileIcon(HzFileKind.from(name: file), size: hz(14))
                Text(verbatim: file)
                    .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                    .foregroundStyle(theme.colors.fg)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HzCountBubble(problems.filter { $0.file == file }.count)
            }
            .hzAuditTag("problems.file.content")
            .padding(.leading, hz(T.Space.s6))
            .padding(.trailing, hz(T.Space.s8))
        }
        .hzAuditTag("problems.file", radius: hz.radius.chip)
        .onTapGesture {
            keyboard = false
            current = node
            setOpen(file, !open)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(file)
        .accessibilityValue(open ? "expanded" : "collapsed")
        .accessibilityAddTraits(.isButton)
    }

    private func problemRow(_ problem: HzProblem, showsFile: Bool) -> some View {
        let node = HzProblemsNode.problem(problem.id)
        let showsFix = problem.quickFix != nil && (hovered == node || isFocused(node))
        return row(node) {
            HStack(spacing: hz(T.Space.s8)) {
                HzIconView(problem.severity.icon, size: 14)
                    .foregroundStyle(problem.severity.tone.glyph(theme.colors))
                Text(verbatim: problem.message)
                    .hzFont(HzDesktopTextStyle(hz.type.base))
                    .foregroundStyle(theme.colors.fg)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: hz(T.Space.s8)) {
                    if showsFile {
                        HzLabel(problem.file, HzDesktopTextStyle(hz.type.sm))
                    }
                    if let source = problem.source {
                        HzLabel(source, HzDesktopTextStyle(hz.type.xs))
                    }
                    HzTabularText("\(problem.line):\(problem.column ?? 1)", HzDesktopTextStyle(hz.type.sm))
                }
                .foregroundStyle(theme.colors.fgMuted)
                .padding(.leading, hz(T.Space.s8))
                ZStack {
                    if let fix = problem.quickFix {
                        HzIconButton(.lightbulb, label: "Quick fix: \(fix)", size: .sm,
                                     state: onFix && isFocused(node) ? .focused : nil) { onQuickFix(problem) }
                            .opacity(showsFix ? 1 : 0)
                    }
                }
                .frame(width: sizes.controlSm)
            }
            .hzAuditTag("problems.row.content")
            .padding(.leading, showsFile ? hz(T.Space.s12) : hz(T.Space.s24))
        }
        .hzAuditTag("problems.row", radius: hz.radius.chip)
        .onTapGesture {
            keyboard = false
            current = node
            onOpen(problem)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(problem.severity.label): \(problem.message)")
        .accessibilityValue("\(problem.file) \(problem.source ?? "") \(problem.line):\(problem.column ?? 1)")
    }
}
#endif
