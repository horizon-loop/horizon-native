#if os(macOS)
import HorizonCore
import SwiftUI

/// A reviewer's decision on a hunk.
public enum HzDiffDecision: String, Sendable, CaseIterable { case accepted, rejected }

/// A hunk's review state (web `DiffHunk.status`).
public enum HzDiffHunkStatus: String, Sendable, CaseIterable { case pending, accepted, rejected }

/// Unified (one column) or split (before | after) diff layout.
public enum HzDiffView: String, Sendable, CaseIterable { case unified, split }

/// One hunk of a file's change (web `DiffHunk`): its `@@ -a,b +c,d @@ context` header seeds the line numbers; lines
/// carry `diff` (.add / .remove) or none for context. `status` set controls the hunk; nil lets the reviewer decide.
public struct HzDiffHunk: Identifiable, Sendable, Equatable {
    public let id: String
    public let header: String
    public let lines: [HzCodeLine]
    public let status: HzDiffHunkStatus?

    public init(_ id: String, header: String, lines: [HzCodeLine], status: HzDiffHunkStatus? = nil) {
        self.id = id
        self.header = header
        self.lines = lines
        self.status = status
    }
}

/// A changed file (web `DiffFile`); `added` and `removed` default to the counts of its hunks' lines.
public struct HzDiffFile: Identifiable, Sendable, Equatable {
    public let path: String
    public let kind: HzFileKind
    public let hunks: [HzDiffHunk]
    public let added: Int
    public let removed: Int
    public var id: String { path }

    public init(_ path: String, kind: HzFileKind? = nil, hunks: [HzDiffHunk], added: Int? = nil,
                removed: Int? = nil) {
        self.path = path
        self.kind = kind ?? HzFileKind.from(name: path)
        self.hunks = hunks
        self.added = added ?? hunks.reduce(0) { $0 + $1.lines.filter { $0.diff == .add }.count }
        self.removed = removed ?? hunks.reduce(0) { $0 + $1.lines.filter { $0.diff == .remove }.count }
    }
}

/// The pure rules of `HzDiffReview`: numbering, split pairing, totals, the summary text and bulk decisions.
public enum HzDiffReviewLogic {
    /// A numbered line: context counts on both sides, removals on the old, additions on the new.
    public struct Row: Sendable, Equatable {
        public let line: HzCodeLine
        public let oldNumber: Int?
        public let newNumber: Int?
    }

    /// A split row: the before and after cells (nil: the side has no line there).
    public struct SplitRow: Sendable, Equatable {
        public let before: Row?
        public let after: Row?
    }

    /// Numbers a hunk's lines from its header's start lines (1 when the header has none).
    public static func numbered(_ hunk: HzDiffHunk) -> [Row] {
        var old = 1, new = 1
        if let match = hunk.header.firstMatch(of: #/@@ -(\d+)(?:,\d+)? \+(\d+)/#) {
            old = Int(match.1) ?? 1
            new = Int(match.2) ?? 1
        }
        return hunk.lines.map { line in
            switch line.diff {
            case .remove: defer { old += 1 }; return Row(line: line, oldNumber: old, newNumber: nil)
            case .add: defer { new += 1 }; return Row(line: line, oldNumber: nil, newNumber: new)
            case nil: defer { old += 1; new += 1 }; return Row(line: line, oldNumber: old, newNumber: new)
            }
        }
    }

    /// Pairs each run of removals with the run of additions after it so the two columns line up.
    public static func split(_ rows: [Row]) -> [SplitRow] {
        var out: [SplitRow] = []
        var i = 0
        while i < rows.count {
            if rows[i].line.diff == nil { out.append(SplitRow(before: rows[i], after: rows[i])); i += 1; continue }
            var removed: [Row] = [], added: [Row] = []
            while i < rows.count, rows[i].line.diff == .remove { removed.append(rows[i]); i += 1 }
            while i < rows.count, rows[i].line.diff == .add { added.append(rows[i]); i += 1 }
            for k in 0..<max(removed.count, added.count) {
                out.append(SplitRow(before: k < removed.count ? removed[k] : nil,
                                    after: k < added.count ? added[k] : nil))
            }
        }
        return out
    }

    /// Lines added and removed across `files`.
    public static func totals(_ files: [HzDiffFile]) -> (added: Int, removed: Int) {
        (files.reduce(0) { $0 + $1.added }, files.reduce(0) { $0 + $1.removed })
    }

    /// "1 file changed", "2 files changed".
    public static func summary(_ files: [HzDiffFile]) -> String {
        "\(files.count) \(files.count == 1 ? "file" : "files") changed"
    }

    /// The key of a hunk in the local decisions: its file index and id.
    public static func key(file: Int, hunk: String) -> String { "\(file):\(hunk)" }

    /// A hunk's state: its own `status`, else the local decision, else pending.
    public static func status(of hunk: HzDiffHunk, file: Int,
                              decisions: [String: HzDiffDecision]) -> HzDiffHunkStatus {
        if let status = hunk.status { return status }
        switch decisions[key(file: file, hunk: hunk.id)] {
        case .accepted: return .accepted
        case .rejected: return .rejected
        case nil: return .pending
        }
    }

    /// The pending hunks, in order, as (file index, hunk id).
    public static func pending(_ files: [HzDiffFile], decisions: [String: HzDiffDecision]) -> [(Int, String)] {
        files.enumerated().flatMap { index, file in
            file.hunks.filter { status(of: $0, file: index, decisions: decisions) == .pending }.map { (index, $0.id) }
        }
    }

    /// The collapsed files after a click on `path`'s header: a collapsed file opens, an open one collapses.
    public static func toggling(_ path: String, in collapsed: Set<String>) -> Set<String> {
        collapsed.symmetricDifference([path])
    }

    /// Whether a pending hunk shows Reject and Accept: on hover, or while keyboard focus is inside it (its rows
    /// region, or either button; web `group-hover` / `group-focus-within`).
    public static func showsHunkActions(hovered: Bool, regionFocused: Bool, focusedHunk: String?,
                                        hunk: String) -> Bool {
        hovered || regionFocused || focusedHunk == hunk
    }
}

/// A review surface for a multi-file change (web `DiffReview`): a summary tray (files changed, +added −removed, the
/// Unified / Split switch, Reject all and Accept all), then a card per file, a disclosure whose header is the file
/// icon and mono path with its counts, holding the file's hunks. Each hunk has a 28 tall header strip (its `@@`
/// line) and Reject / Accept buttons that show on hover; a decided hunk collapses to a one-line receipt.
///
/// Without `onAcceptAll` / `onRejectAll` the bulk buttons decide every pending hunk here, reporting each through
/// `onHunkDecision`; with them the host owns bulk decisions (set `status` on the hunks).
public struct HzDiffReview: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let files: [HzDiffFile]
    let externalView: Binding<HzDiffView>?
    let onHunkDecision: (Int, String, HzDiffDecision) -> Void
    let onAcceptAll: (() -> Void)?
    let onRejectAll: (() -> Void)?

    @State private var ownView: HzDiffView
    @State private var decisions: [String: HzDiffDecision] = [:]
    @State private var collapsed: Set<String> = []
    @Environment(\.hzDesktopTheme) private var theme

    public init(files: [HzDiffFile], view: Binding<HzDiffView>? = nil, defaultView: HzDiffView = .unified,
                onHunkDecision: @escaping (Int, String, HzDiffDecision) -> Void = { _, _, _ in },
                onAcceptAll: (() -> Void)? = nil, onRejectAll: (() -> Void)? = nil) {
        self.files = files
        self.externalView = view
        self.onHunkDecision = onHunkDecision
        self.onAcceptAll = onAcceptAll
        self.onRejectAll = onRejectAll
        _ownView = State(initialValue: defaultView)
    }

    private var view: Binding<HzDiffView> { externalView ?? $ownView }

    private func decide(_ file: Int, _ hunk: String, _ decision: HzDiffDecision) {
        decisions[HzDiffReviewLogic.key(file: file, hunk: hunk)] = decision
        onHunkDecision(file, hunk, decision)
        AccessibilityNotification.Announcement("Hunk \(decision.rawValue)").post()
    }

    private func decideAll(_ decision: HzDiffDecision, host: (() -> Void)?) {
        if let host { return host() }
        let pending = HzDiffReviewLogic.pending(files, decisions: decisions)
        for (file, hunk) in pending { decisions[HzDiffReviewLogic.key(file: file, hunk: hunk)] = decision }
        for (file, hunk) in pending { onHunkDecision(file, hunk, decision) }
        AccessibilityNotification.Announcement(
            "\(pending.count) \(pending.count == 1 ? "hunk" : "hunks") \(decision.rawValue)").post()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            summary
            ForEach(Array(files.enumerated()), id: \.element.path) { index, file in
                HzDiffFileCard(file: file, fileIndex: index, view: view.wrappedValue, decisions: decisions,
                               isOpen: !collapsed.contains(file.path),
                               onToggle: { collapsed = HzDiffReviewLogic.toggling(file.path, in: collapsed) }) {
                    decide(index, $0, $1)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Diff review")
    }

    private var summary: some View {
        let totals = HzDiffReviewLogic.totals(files)
        let anyPending = !HzDiffReviewLogic.pending(files, decisions: decisions).isEmpty
        let base = HzDesktopTextStyle(hz.type.base)
        return HStack(spacing: hz(T.Space.s12)) {
            HStack(alignment: .firstTextBaseline, spacing: hz(T.Space.s8)) {
                HzLabel(HzDiffReviewLogic.summary(files), base).foregroundStyle(theme.colors.fg)
                HzTabularText("+\(totals.added)", base).foregroundStyle(HzTone.success.foreground(theme.colors))
                HzTabularText("−\(totals.removed)", base).foregroundStyle(HzTone.danger.foreground(theme.colors))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .hzAuditTag("diff.summary.text")
            HzSegmentedControl([HzSegmentedOption(HzDiffView.unified, label: "Unified"),
                                HzSegmentedOption(HzDiffView.split, label: "Split")],
                               selection: view, size: .sm, label: "Diff view")
            HzButton("Reject all", size: .sm) {
                decideAll(.rejected, host: onRejectAll)
            }
            .disabled(!anyPending)
            HzButton("Accept all", variant: .ai, size: .sm, leading: .check) {
                decideAll(.accepted, host: onAcceptAll)
            }
            .disabled(!anyPending)
            .hzAuditTag("diff.summary.accept")
        }
        .padding(.vertical, hz(T.Space.s8))
        .padding(.leading, hz(14)) // web: pl-3.5
        .padding(.trailing, hz(T.Space.s8))
        .hzTray(in: HzTrayShape(radius: .key, metrics: hz))
        .hzAuditTag("diff.summary", radius: hz.radius.card)
    }
}

/// Text in the tabular-figures face (web `hz-tabular`).
struct HzTabularText: View {
    let text: String
    let style: HzDesktopTextStyle

    init(_ text: String, _ style: HzDesktopTextStyle) {
        self.text = text
        self.style = style
    }

    var body: some View {
        Text(verbatim: text)
            .font(HzFontRegistry.font(postScriptName: style.postScriptName, size: style.size, features: ["tnum"]))
            .hzFont(style)
            .fixedSize()
    }
}

/// A file's card: surface, elevation 1, card radius; a 36 disclosure header (8 sideways, chevron 16 subtle, 8 gaps,
/// file icon and mono sm path, the counts sm at the end), open by default, then the hunks under hairlines.
struct HzDiffFileCard: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let file: HzDiffFile
    let fileIndex: Int
    let view: HzDiffView
    let decisions: [String: HzDiffDecision]
    let isOpen: Bool
    let onToggle: () -> Void
    let decide: (String, HzDiffDecision) -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        VStack(alignment: .leading, spacing: 0) {
            header
            if isOpen {
                ForEach(file.hunks) { hunk in
                    HzDiffHunkView(hunk: hunk, path: file.path, view: view,
                                   status: HzDiffReviewLogic.status(of: hunk, file: fileIndex, decisions: decisions)) {
                        decide(hunk.id, $0)
                    }
                    .overlay(alignment: .top) { theme.colors.line.frame(height: 1) }
                }
            }
        }
        .clipShape(shape)
        .hzSurface(.card, in: shape)
        .hzAuditTag("diff.file", radius: hz.radius.card)
    }

    private var header: some View {
        HzPressable(action: onToggle) { interaction in
            HStack(spacing: hz(T.Space.s8)) {
                HzIconView(.chevronRight, size: 16).foregroundStyle(theme.colors.fgSubtle)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                HzFileIcon(file.kind)
                Text(verbatim: file.path)
                    .hzFont(HzDesktopTextStyle(hz.type.sm, family: .mono))
                    .foregroundStyle(theme.colors.fg)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: hz(T.Space.s8)) {
                    HzTabularText("+\(file.added)", HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(HzTone.success.foreground(theme.colors))
                    HzTabularText("−\(file.removed)", HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(HzTone.danger.foreground(theme.colors))
                }
            }
            .hzAuditTag("diff.file.header.content")
            .padding(.horizontal, hz(T.Space.s8))
            .frame(height: hz(36))
            .background(RoundedRectangle(cornerRadius: hz.radius.control)
                .fill(interaction.isHovered ? theme.colors.hover2 : .clear))
            .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.control))
            .contentShape(Rectangle())
        }
        .hzAuditTag("diff.file.header")
        .accessibilityLabel("\(file.path), \(file.added) added, \(file.removed) removed")
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }
}

/// One hunk: the 28 tall `@@` strip on hover-2 (12 sideways, mono xs muted), Reject and Accept at its top right,
/// shown on hover and while keyboard focus is inside the hunk (web `group-focus-within`), then the rows; a decided
/// hunk is a 32 tall receipt.
private struct HzDiffHunkView: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let hunk: HzDiffHunk
    let path: String
    let view: HzDiffView
    let status: HzDiffHunkStatus
    let decide: (HzDiffDecision) -> Void
    @State private var hovered = false
    @FocusState private var regionFocused: Bool
    @FocusedValue(\.hzDiffHunkFocus) private var focusedHunk
    @Environment(\.hzDesktopTheme) private var theme

    private var focusKey: String { "\(path)#\(hunk.id)" }

    var body: some View {
        if status == .pending { pending } else { receipt }
    }

    private var pending: some View {
        let rows = HzDiffReviewLogic.numbered(hunk)
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: hunk.header)
                .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                .foregroundStyle(theme.colors.fgMuted)
                .lineLimit(1).truncationMode(.tail)
                .padding(.horizontal, hz(T.Space.s12))
                .frame(maxWidth: .infinity, minHeight: hz(28), maxHeight: hz(28), alignment: .leading)
                .background(theme.colors.hover2)
                .hzAuditTag("diff.hunk.header")
            Group {
                if view == .split {
                    HzDiffSplitRows(rows: rows)
                } else {
                    // web: the unified rows are a focusable region (tabIndex 0) that scrolls sideways.
                    HzDiffSideScroll { HzDiffLines(rows: rows) }
                        .focusable(interactions: .edit)
                        .focused($regionFocused)
                        .focusEffectDisabled()
                        .hzFocusRing(regionFocused, in: Rectangle())
                }
            }
            .padding(.vertical, hz(T.Space.s4))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Changes in \(path), \(hunk.header)")
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: hz(T.Space.s4)) {
                HzButton("Reject", size: .sm, action: { decide(.rejected) }) {
                    HzIconView(.close, size: 14).foregroundStyle(HzTone.danger.foreground(theme.colors))
                } trailing: { EmptyView() }
                .accessibilityLabel("Reject hunk")
                HzButton("Accept", size: .sm, action: { decide(.accepted) }) {
                    HzIconView(.check, size: 14).foregroundStyle(HzTone.success.foreground(theme.colors))
                } trailing: { EmptyView() }
                .accessibilityLabel("Accept hunk")
            }
            .padding(.top, hz(T.Space.s2))
            .padding(.trailing, hz(T.Space.s8))
            .opacity(shows ? 1 : 0)
            .hzAuditTag(shows ? "diff.hunk.actions" : "diff.hunk.actions.hidden")
        }
        .focusedValue(\.hzDiffHunkFocus, focusKey)
        .onHover { hovered = $0 }
    }

    /// Focus within: the rows region or either button (published through `hzDiffHunkFocus`).
    private var shows: Bool {
        HzDiffReviewLogic.showsHunkActions(hovered: hovered, regionFocused: regionFocused, focusedHunk: focusedHunk,
                                           hunk: focusKey)
    }

    private var receipt: some View {
        let accepted = status == .accepted
        return HStack(spacing: hz(T.Space.s8)) {
            HzIconView(accepted ? .check : .close, size: 14)
            Text(accepted ? "Accepted" : "Rejected")
                .hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.medium))
            Text(verbatim: hunk.header)
                .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                .lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .strikethrough(!accepted)
        .foregroundStyle(accepted ? theme.colors.successFg : theme.colors.fgSubtle)
        .padding(.horizontal, hz(T.Space.s12))
        .frame(height: hz(32))
        .background(accepted ? theme.colors.successTint : .clear)
        .accessibilityElement(children: .combine)
    }
}

private struct HzDiffHunkFocusKey: FocusedValueKey {
    typealias Value = String
}

extension FocusedValues {
    /// The hunk (file path and hunk id) holding keyboard focus, published by the hunk's subtree.
    fileprivate var hzDiffHunkFocus: String? {
        get { self[HzDiffHunkFocusKey.self] }
        set { self[HzDiffHunkFocusKey.self] = newValue }
    }
}

/// Unified diff rows (web `DiffReview` unified): per line the old and new numbers (40 wide, 8 in, xs subtle,
/// tabular, right-aligned), a 16 sign column (+ success, − danger), then the tokens in mono sm on 20 lines, 12 room
/// after; added lines on the success tint, removed on the danger tint with the text (not its indentation) struck.
public struct HzDiffLines: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let rows: [HzDiffReviewLogic.Row]
    @Environment(\.hzDesktopTheme) private var theme

    public init(rows: [HzDiffReviewLogic.Row]) { self.rows = rows }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    HzDiffNumber(row.oldNumber)
                    HzDiffNumber(row.newNumber)
                    Text(row.line.diff == .add ? "+" : row.line.diff == .remove ? "−" : "")
                        .hzFont(HzDiffText.style)
                        .foregroundStyle(row.line.diff == .add ? HzTone.success.foreground(theme.colors)
                            : HzTone.danger.foreground(theme.colors))
                        .frame(width: hz(16))
                        .accessibilityHidden(true)
                    HzDiffText(line: row.line)
                        .padding(.trailing, hz(T.Space.s12))
                }
                .frame(maxWidth: .infinity, minHeight: hz(20), alignment: .leading)
                .background(HzDiffText.tint(row.line.diff, theme.colors))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Split rows: before | after halves, the after half behind a hairline; a side without a line is panel-filled.
private struct HzDiffSplitRows: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let rows: [HzDiffReviewLogic.Row]
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(HzDiffReviewLogic.split(rows).enumerated()), id: \.offset) { _, pair in
                HStack(alignment: .top, spacing: 0) {
                    cell(pair.before, number: pair.before?.oldNumber)
                    cell(pair.after, number: pair.after?.newNumber)
                        .overlay(alignment: .leading) { theme.colors.line.frame(width: 1) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func cell(_ row: HzDiffReviewLogic.Row?, number: Int?) -> some View {
        HStack(alignment: .top, spacing: 0) {
            HzDiffNumber(number)
            if let row { HzDiffText(line: row.line, wraps: true).padding(.trailing, hz(T.Space.s12)) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(row.map { HzDiffText.tint($0.line.diff, theme.colors) } ?? theme.colors.panel)
    }
}

private struct HzDiffNumber: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let number: Int?
    @Environment(\.hzDesktopTheme) private var theme

    init(_ number: Int?) { self.number = number }

    var body: some View {
        HzTabularText(number.map(String.init) ?? "", HzDesktopTextStyle(family: .mono, size: 11, lineHeight: 20))
            .foregroundStyle(theme.colors.fgSubtle)
            .padding(.horizontal, hz(T.Space.s8))
            .frame(width: hz(40), alignment: .trailing)
            .accessibilityHidden(true)
    }
}

/// A diff line's tokens in mono sm on a 20 line; removals strike the text after the indentation (danger at 60 %).
struct HzDiffText: View {
    let line: HzCodeLine
    var wraps = false
    @Environment(\.hzDesktopTheme) private var theme

    static let style = HzDesktopTextStyle(family: .mono, size: 12, lineHeight: 20)

    static func tint(_ diff: HzCodeLine.Diff?, _ c: HzDesktopColors) -> Color {
        switch diff {
        case .add: return c.successTint
        case .remove: return c.dangerTint
        case nil: return .clear
        }
    }

    var body: some View {
        let strike = line.diff == .remove
        var indent = strike ? line.text.prefix { $0 == " " || $0 == "\t" }.count : 0
        let text = line.tokens.reduce(Text(verbatim: "")) { text, token in
            let color = token.kind.color(theme.colors)
            let lead = min(indent, token.text.count)
            indent -= lead
            var piece = Text(verbatim: String(token.text.prefix(lead))).foregroundColor(color)
            if lead < token.text.count {
                piece = piece + Text(verbatim: String(token.text.dropFirst(lead))).foregroundColor(color)
                    .strikethrough(strike, color: theme.colors.danger.opacity(0.6))
            }
            return text + piece
        }
        let prefix = line.diff == .add ? "Added: " : strike ? "Removed: " : ""
        return Group {
            if wraps { text.hzFont(Self.style).fixedSize(horizontal: false, vertical: true) } else {
                text.hzFont(Self.style).fixedSize()
            }
        }
        .accessibilityLabel(prefix + line.text)
    }
}

/// Unified rows scroll sideways when a line is wider than the card (web `overflow-x-auto`, rows `w-full min-w-max`):
/// the rows are at least as wide as the card, so their tints span it. Still renders show the rows clipped at the
/// leading edge, as the scroller shows them at rest.
struct HzDiffSideScroll<Content: View>: View {
    let content: Content
    @State private var width: CGFloat = 0
    @Environment(\.hzStaticRendering) private var isStatic

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        if isStatic {
            HzAtLeastProposedWidth { content }.clipped()
        } else {
            ScrollView(.horizontal) { content.frame(minWidth: width, alignment: .leading) }
                .scrollIndicators(.automatic)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { width = $0 }
        }
    }
}

/// Offers its child the larger of its ideal width and the proposed one, and takes the proposed width itself.
private struct HzAtLeastProposedWidth: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let ideal = child.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height))
        let width = proposal.width ?? ideal.width
        return CGSize(width: width, height: child.sizeThatFits(ProposedViewSize(width: max(width, ideal.width),
                                                                                height: proposal.height)).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let ideal = child.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height))
        child.place(at: bounds.origin, anchor: .topLeading,
                    proposal: ProposedViewSize(width: max(bounds.width, ideal.width), height: bounds.height))
    }
}
#endif
