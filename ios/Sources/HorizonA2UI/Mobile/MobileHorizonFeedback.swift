#if os(iOS)
import A2UICore
import A2UISwiftUI
import HorizonMobile
import JSONSchema
import SwiftUI
import UIKit

// HorizonUI feedback, disclosure and content components on the phone: Banner, InlineAlert, ProgressBar,
// ProgressSteps, EmptyState, ErrorCard, Accordion, Stepper, Markdown, CodeBlock.

enum MobileToneIcon {
    static func of(_ tone: String?) -> String {
        switch tone {
        case "danger": return "Error"
        case "warning": return "Warning"
        case "success": return "Success"
        case "ai": return "Sparkles"
        default: return "Info"
        }
    }
}

/// `Banner`: a full-width tinted strip (r16): tone icon, title and message, the action, and a 44pt close key.
struct MobileBanner: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let toneName = node.string(for: "tone") ?? "info"
        let (tint, fg) = theme.tone(MobileTone.of(toneName, default: .accent))
        HStack(alignment: .center, spacing: hz.space.md) {
            MobileNamedIcon(name: MobileToneIcon.of(toneName)).foregroundStyle(fg)
            VStack(alignment: .leading, spacing: hz(2)) {
                if let title = node.string(for: "title") {
                    Text(title).hzFont(hz.type.subheadStrong).foregroundStyle(theme.colors.fg)
                }
                if let text = node.string(for: "text") {
                    Text(A2UIMarkdownBlock.inline(text, style: hz.type.footnote, metrics: hz))
                        .hzFont(hz.type.footnote)
                        .foregroundStyle(node.string(for: "title") == nil ? theme.colors.fg : theme.colors.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let action = node.child(for: "action") { ComponentNodeView(node: action) }
            if node.a2uiHasAction("onDismiss") {
                Button { node.a2uiPerform("onDismiss") } label: {
                    HzIconView(.x, size: hz.size.iconSmall).foregroundStyle(theme.colors.muted)
                        .frame(width: hz.size.minTarget, height: hz.size.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HzPressStyle(shape: Circle()))
                .padding(.trailing, hz(-10))
                .accessibilityLabel("Dismiss")
            }
        }
        .padding(.leading, hz.space.lg)
        .padding(.trailing, hz.space.md)
        .padding(.vertical, hz.space.sm)
        .frame(minHeight: hz.size.row)
        .background(RoundedRectangle(cornerRadius: hz.radius.card, style: .circular).fill(tint))
        .accessibilityElement(children: .contain)
    }
}

/// `InlineAlert`: a tinted callout (r14, 16 padding) with the tone icon, title and text.
struct MobileInlineAlert: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let toneName = node.string(for: "tone") ?? "info"
        let (tint, fg) = theme.tone(MobileTone.of(toneName, default: .accent))
        HStack(alignment: .top, spacing: hz.space.md) {
            MobileNamedIcon(name: node.string(for: "icon") ?? MobileToneIcon.of(toneName)).foregroundStyle(fg)
                .padding(.top, hz(2))
            VStack(alignment: .leading, spacing: hz(2)) {
                if let title = node.string(for: "title") {
                    Text(title).hzFont(hz.type.subheadStrong).foregroundStyle(theme.colors.fg)
                }
                if let text = node.string(for: "text") {
                    Text(A2UIMarkdownBlock.inline(text, style: hz.type.footnote, metrics: hz))
                        .hzFont(hz.type.footnote)
                        .foregroundStyle(node.string(for: "title") == nil ? theme.colors.fg : theme.colors.muted)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(hz.space.lg)
        .background(RoundedRectangle(cornerRadius: hz.radius.field, style: .circular).fill(tint))
        .accessibilityElement(children: .combine)
    }
}

/// `ProgressBar`: label and value over a sunken track filled in the tone (indeterminate: a sweeping segment).
struct MobileProgressBar: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let max = Swift.max(node.double(for: "max") ?? 100, 0.0001)
        let value = node.double(for: "value") ?? 0
        let indeterminate = node.bool(for: "indeterminate") == true || node.double(for: "value") == nil
        let toneName = node.string(for: "tone") ?? "accent"
        let color = toneName == "ink" ? theme.colors.fg : MobileTone.solid(MobileTone.of(toneName, default: .accent), theme)
        let height: CGFloat = switch node.string(for: "size") {
        case "xs": 4
        case "md": 8
        default: 6
        }
        VStack(alignment: .leading, spacing: hz.space.sm) {
            let label = node.string(for: "label")
            if label != nil || node.bool(for: "showValue") == true {
                HStack {
                    if let label {
                        Text(label).hzFont(hz.type.footnote).foregroundStyle(theme.colors.muted)
                    }
                    Spacer(minLength: hz.space.sm)
                    if node.bool(for: "showValue") == true, !indeterminate {
                        Text("\(Int((value / max * 100).rounded()))%").hzFont(hz.type.code)
                            .foregroundStyle(theme.colors.fg)
                    }
                }
            }
            MobileProgressTrack(fraction: indeterminate ? nil : value / max, color: color, height: height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(node.string(for: "label") ?? "Progress")
        .accessibilityValue(indeterminate ? "In progress" : "\(Int((value / max * 100).rounded())) percent")
    }
}

/// `ProgressSteps`: vertical: status marks on a rail with label and description; horizontal: marks joined by
/// connectors with the labels under them.
struct MobileProgressSteps: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let steps = node.a2uiList("steps")
        if node.string(for: "orientation") == "horizontal" {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    VStack(spacing: hz(6)) {
                        HStack(spacing: hz(4)) {
                            connector(visible: index > 0, done: isDone(steps[safe: index - 1]))
                            MobileStatusMark(status: step.a2uiString("status"), size: hz(20))
                            connector(visible: index < steps.count - 1, done: isDone(step))
                        }
                        Text(step.a2uiString("label") ?? "").hzFont(hz.type.caption)
                            .foregroundStyle(step.a2uiString("status") == "pending" ? theme.colors.muted : theme.colors.fg)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, hz(2))
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: hz.space.md) {
                        VStack(spacing: hz(4)) {
                            MobileStatusMark(status: step.a2uiString("status"), size: hz(20))
                            if index < steps.count - 1 {
                                (isDone(step) ? theme.colors.ok : theme.colors.hair).frame(width: 1.5)
                                    .frame(maxHeight: .infinity)
                            }
                        }
                        VStack(alignment: .leading, spacing: hz(2)) {
                            Text(step.a2uiString("label") ?? "").hzFont(hz.type.bodyStrong)
                                .foregroundStyle(step.a2uiString("status") == "pending" ? theme.colors.muted : theme.colors.fg)
                            if let description = step.a2uiString("description") { MobileCaption(text: description) }
                        }
                        .padding(.bottom, index < steps.count - 1 ? hz.space.lg : 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func isDone(_ step: JSONValue?) -> Bool { step?.a2uiString("status") == "done" }

    private func connector(visible: Bool, done: Bool) -> some View {
        (visible ? (done ? theme.colors.ok : theme.colors.hair) : Color.clear).frame(height: 1.5)
            .frame(maxWidth: .infinity)
    }
}

/// `EmptyState`: centred large lead tile, title, description and the actions under them.
struct MobileEmptyState: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let small = node.string(for: "size") == "sm"
        VStack(spacing: hz.space.md) {
            MobileLead(icon: node.string(for: "icon") ?? "Inbox", large: true)
            VStack(spacing: hz.space.xs) {
                Text(node.string(for: "title") ?? "").hzFont(small ? hz.type.headline : hz.type.title)
                    .foregroundStyle(theme.colors.fg)
                if let description = node.string(for: "description") { MobileCaption(text: description) }
            }
            .multilineTextAlignment(.center)
            if let actions = node.child(for: "actions") {
                ComponentNodeView(node: actions).padding(.top, hz.space.sm)
            }
        }
        .padding(.vertical, small ? hz.space.xxl : hz.space.xxxl + hz.space.sm)
        .padding(.horizontal, hz.space.xxl)
        .frame(maxWidth: .infinity)
    }
}

/// `ErrorCard`: a card with the risk tile, title and message, a disclosure row for the stack trace (mono, in a
/// sunken well), and Retry / Report / Copy.
struct MobileErrorCard: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var showsStack = false
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let stack = node.string(for: "stack")
        MobileCardIfNeeded {
            VStack(alignment: .leading, spacing: hz.space.md) {
                HStack(alignment: .top, spacing: hz.space.md) {
                    MobileLead(icon: "Error", tone: .risk)
                    VStack(alignment: .leading, spacing: hz(2)) {
                        Text(node.string(for: "title") ?? "Something went wrong")
                            .hzFont(hz.type.headline).foregroundStyle(theme.colors.fg)
                        if let message = node.string(for: "message") { MobileCaption(text: message) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let stack, !stack.isEmpty {
                    Button { showsStack.toggle() } label: {
                        HStack(spacing: hz(6)) {
                            HzIconView(showsStack ? .chevronDown : .chevronRight, size: hz.size.iconXSmall)
                            Text(showsStack ? "Hide details" : "Show details").hzFont(hz.type.subheadStrong)
                        }
                        .foregroundStyle(theme.colors.muted)
                        .frame(minHeight: hz.size.minTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if showsStack {
                        Text(verbatim: stack).hzFont(hz.type.code).foregroundStyle(theme.colors.fg)
                            .lineLimit(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(hz.space.md)
                            .hzDepth(theme.depths.sunken,
                                     in: RoundedRectangle(cornerRadius: hz.radius.code, style: .circular))
                    }
                }
                HStack(spacing: hz.space.sm) {
                    if node.a2uiHasAction("onRetry") {
                        HzButton("Retry", variant: .secondary, size: .small, icon: .retry) { node.a2uiPerform("onRetry") }
                    }
                    if node.a2uiHasAction("onReport") {
                        HzButton("Report", variant: .ghost, size: .small) { node.a2uiPerform("onReport") }
                    }
                    if let stack, !stack.isEmpty {
                        HzButton("Copy", variant: .ghost, size: .small) {
                            UIPasteboard.general.string = [node.string(for: "message"), stack].compactMap { $0 }
                                .joined(separator: "\n")
                        }
                    }
                }
            }
        }
    }
}

/// `Accordion`: rows with a chevron that open their content below (card: a row group; plain: hairlines only);
/// `single` keeps one open. Open sections write back to a bound `value`.
struct MobileAccordion: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var open: [String]?
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let items = node.a2uiList("items")
        let current = open ?? node.a2uiStrings("value")
        Group {
            if node.string(for: "variant") == "plain" {
                MobileSeparated(inset: 0) { sections(items, current: current) }
            } else {
                MobileRowGroup { sections(items, current: current) }
            }
        }
    }

    private func sections(_ items: [JSONValue], current: [String]) -> some View {
        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
            let value = item.a2uiString("value") ?? "\(index)"
            let isOpen = current.contains(value)
            VStack(alignment: .leading, spacing: 0) {
                HzRow(chevron: isOpen ? .chevronDown : .chevronRight, action: { toggle(value, current: current) }) {
                    HStack(spacing: hz(12)) {
                        if let icon = item.a2uiString("icon") { MobileLead(icon: icon) }
                        HzRowText(item.a2uiString("title") ?? "")
                    }
                } trailing: {
                    if let meta = item.a2uiString("meta") {
                        Text(meta).hzFont(hz.type.footnote).foregroundStyle(theme.colors.muted)
                    }
                }
                .padding(.horizontal, node.string(for: "variant") == "plain" ? -16 : 0)
                .accessibilityValue(isOpen ? "expanded" : "collapsed")
                if isOpen, let content = node.a2uiItemNode("items", field: "content", index: index) {
                    ComponentNodeView(node: content)
                        .padding(.horizontal, node.string(for: "variant") == "plain" ? 0 : hz.space.lg)
                        .padding(.bottom, hz.space.lg)
                        .environment(\.mobileCardInset, node.string(for: "variant") == "plain" ? nil : hz.space.lg)
                }
            }
        }
    }

    private func toggle(_ value: String, current: [String]) {
        var next = current
        if let index = next.firstIndex(of: value) {
            next.remove(at: index)
        } else {
            next = node.string(for: "type") == "multiple" ? next + [value] : [value]
        }
        withAnimation(.easeOut(duration: HzTokens.Motion.base)) { open = next }
        node.a2uiWrite("value", .array(next.map(JSONValue.string)))
    }
}

/// `Stepper`: numbered step dots joined by connectors, the current step's title and child, then Back and Next
/// (Finish on the last step, firing `onFinish`). The current index writes back to a bound `current`.
struct MobileStepper: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var fallback: Int?
    @Environment(\.a2uiCatalogs) private var catalogs
    @Environment(\.a2uiDefaultCatalogID) private var defaultCatalogID
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let steps = node.a2uiList("steps")
        let current = min(max(fallback ?? node.int(for: "current") ?? node.double(for: "current").map(Int.init) ?? 0, 0),
                          max(steps.count - 1, 0))
        let children = node.renderedChildren(for: "children", in: catalogs, defaultCatalogID: defaultCatalogID)
        VStack(alignment: .leading, spacing: hz.space.lg) {
            HStack(spacing: hz(6)) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, _ in
                    if index > 0 {
                        (index <= current ? theme.colors.fg : theme.colors.hair).frame(height: 1.5)
                            .frame(maxWidth: .infinity)
                    }
                    dot(index, current: current)
                }
            }
            if let step = steps[safe: current] {
                VStack(alignment: .leading, spacing: hz(2)) {
                    Text("Step \(current + 1) of \(steps.count)").hzFont(hz.type.sectionLabel)
                        .foregroundStyle(theme.colors.muted)
                    Text(step.a2uiString("label") ?? "").hzFont(hz.type.title).foregroundStyle(theme.colors.fg)
                    if let description = step.a2uiString("description") { MobileCaption(text: description) }
                }
            }
            if let child = children[safe: current] { ComponentNodeView(node: child) }
            HStack(spacing: hz.space.sm) {
                HzButton("Back", variant: .secondary, fullWidth: true) { move(to: current - 1) }
                    .disabled(current == 0)
                    .opacity(current == 0 ? 0.5 : 1)
                if current < steps.count - 1 {
                    HzButton("Next", fullWidth: true) { move(to: current + 1) }
                } else {
                    HzButton("Finish", fullWidth: true) { node.a2uiPerform("onFinish") }
                }
            }
        }
    }

    private func dot(_ index: Int, current: Int) -> some View {
        let done = index < current
        let on = index == current
        return ZStack {
            if done {
                HzIconView(.check, size: hz(14)).foregroundStyle(theme.colors.onInk)
            } else {
                Text("\(index + 1)").hzFont(.mono(12, line: 16, weight: 600))
                    .foregroundStyle(on ? theme.colors.onInk : theme.colors.muted)
            }
        }
        .frame(width: hz(28), height: hz(28))
        .background { HzDepthPaint(depth: done || on ? theme.depths.ink : theme.depths.sunken, shape: Circle()) }
        .accessibilityLabel("Step \(index + 1)\(done ? ", done" : on ? ", current" : "")")
    }

    private func move(to index: Int) {
        let steps = node.a2uiList("steps")
        guard steps.indices.contains(index) else { return }
        fallback = index
        node.a2uiWrite("current", .number(Double(index)))
    }
}

/// One block of `Markdown` source: the `Text` blocks plus code fences and tables.
enum MobileMarkdownBlock {
    case text(A2UIMarkdownBlock)
    case code(language: String, lines: [String])
    case table(header: [String], rows: [[String]])

    static func parse(_ source: String) -> [MobileMarkdownBlock] {
        var blocks: [MobileMarkdownBlock] = []
        var prose: [String] = []
        var lines = source.components(separatedBy: "\n")[...]
        func flush() {
            if !prose.isEmpty { blocks += A2UIMarkdownBlock.parse(prose.joined(separator: "\n")).map(MobileMarkdownBlock.text) }
            prose = []
        }
        while let line = lines.popFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                flush()
                var code: [String] = []
                while let next = lines.popFirst(), !next.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(next)
                }
                blocks.append(.code(language: String(trimmed.dropFirst(3)), lines: code))
            } else if trimmed.hasPrefix("|"), let separator = lines.first,
                      separator.trimmingCharacters(in: .whitespaces).hasPrefix("|"), separator.contains("-") {
                flush()
                lines = lines.dropFirst()
                var rows: [[String]] = []
                while let next = lines.first, next.trimmingCharacters(in: .whitespaces).hasPrefix("|") {
                    rows.append(cells(next))
                    lines = lines.dropFirst()
                }
                blocks.append(.table(header: cells(trimmed), rows: rows))
            } else {
                prose.append(line)
            }
        }
        flush()
        return blocks
    }

    private static func cells(_ line: String) -> [String] {
        line.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "|"))
            .components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

/// `Markdown`: headings, paragraphs and lists in the phone type, code fences as code cards, tables as key/value
/// rows. `streaming` fades the last block.
struct MobileMarkdown: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let source = node.string(for: "source") ?? ""
        let blocks = MobileMarkdownBlock.parse(source)
        VStack(alignment: .leading, spacing: hz.space.md) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                self.block(block)
                    .opacity(node.bool(for: "streaming") == true && index == blocks.count - 1 ? 0.55 : 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .a2uiAccessibleText(source)
    }

    @ViewBuilder private func block(_ block: MobileMarkdownBlock) -> some View {
        switch block {
        case .text(let text): prose(text)
        case .code(let language, let lines):
            HzCodeBlock(language.isEmpty ? "code" : language, icon: .file) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in MobileCodeLine(text: line) }
            }
        case .table(let header, let rows):
            MobileRowGroup {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: hz(2)) {
                        Text(A2UIMarkdownBlock.inline(row.first ?? "", style: hz.type.bodyStrong, metrics: hz))
                            .hzFont(hz.type.bodyStrong)
                            .foregroundStyle(theme.colors.fg)
                        ForEach(Array(zip(header.dropFirst(), row.dropFirst()).enumerated()), id: \.offset) { _, pair in
                            HStack(alignment: .firstTextBaseline) {
                                Text(pair.0).foregroundStyle(theme.colors.muted)
                                Spacer(minLength: hz.space.sm)
                                Text(A2UIMarkdownBlock.inline(pair.1, style: hz.type.footnote, metrics: hz))
                                    .foregroundStyle(theme.colors.fg)
                            }
                            .hzFont(hz.type.footnote)
                        }
                    }
                    .padding(.horizontal, hz.space.lg)
                    .padding(.vertical, hz.space.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder private func prose(_ block: A2UIMarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            let style = level <= 1 ? hz.type.title : level == 2 ? hz.type.navTitle
                : hz.type.headline
            Text(A2UIMarkdownBlock.inline(text, style: style, metrics: hz))
                .hzFont(style)
                .foregroundStyle(theme.colors.fg)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            Text(A2UIMarkdownBlock.inline(text, style: hz.type.body, metrics: hz)).hzFont(hz.type.body)
                .foregroundStyle(theme.colors.fg)
        case .bullet(let text): item("•", text)
        case .numbered(let number, let text): item("\(number).", text)
        }
    }

    private func item(_ marker: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: hz.space.sm) {
            Text(marker).foregroundStyle(theme.colors.muted)
            Text(A2UIMarkdownBlock.inline(text, style: hz.type.body, metrics: hz)).foregroundStyle(theme.colors.fg)
        }
        .hzFont(hz.type.body)
    }
}

/// One code line (mono 13/20, 16 side padding) with an optional line number, like `HzDiffLine` without the sign.
struct MobileCodeLine: View {
    @Environment(\.hzMetrics) private var hz
    let text: String
    var number: Int? = nil
    var wraps = false
    @Environment(\.hzTheme) private var theme

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if let number {
                Text(verbatim: "\(number)").foregroundStyle(theme.colors.muted)
                    .frame(width: hz(24), alignment: .trailing).padding(.trailing, hz(12))
            }
            Text(verbatim: text.isEmpty ? " " : text).foregroundStyle(theme.colors.fg)
                .lineLimit(wraps ? nil : 1).truncationMode(.tail)
        }
        .hzFont(hz.type.code)
        .padding(.horizontal, hz(16))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// `CodeBlock`: `HzCodeBlock` (file header with the language tag) over the lines (diff lines for `diff`), with
/// Copy, Insert and Apply (or the Applied tag) under it.
struct MobileCodeBlockView: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let code = node.string(for: "code") ?? ""
        let language = node.string(for: "language")
        let isDiff = node.string(for: "variant") == "diff" || language == "diff"
        let numbers = node.bool(for: "showLineNumbers") == true
        let lines = code.components(separatedBy: "\n")
        let maxLines = node.double(for: "maxHeight").map { max(Int($0 / 20), 1) }
        VStack(alignment: .leading, spacing: hz.space.sm) {
            HzCodeBlock(node.string(for: "filename") ?? language ?? "code", icon: .file,
                        badge: node.string(for: "filename") == nil ? nil : language) {
                ForEach(Array(lines.prefix(maxLines ?? lines.count).enumerated()), id: \.offset) { index, line in
                    if isDiff {
                        MobileUnifiedLine(line: line, number: numbers ? index + 1 : nil)
                    } else {
                        MobileCodeLine(text: line, number: numbers ? index + 1 : nil, wraps: node.bool(for: "wrap") == true)
                    }
                }
                if let maxLines, lines.count > maxLines {
                    Text("\(lines.count - maxLines) more lines").hzFont(hz.type.caption)
                        .foregroundStyle(theme.colors.muted).padding(.horizontal, hz(16)).padding(.top, hz(4))
                }
            }
            .accessibilityLabel(node.string(for: "label") ?? node.string(for: "filename") ?? "Code")
            HStack(spacing: hz.space.sm) {
                HzButton("Copy", variant: .ghost, size: .small) { UIPasteboard.general.string = code }
                Spacer(minLength: 0)
                if node.a2uiHasAction("onInsert") {
                    HzButton("Insert", variant: .secondary, size: .small) { node.a2uiPerform("onInsert") }
                }
                if node.bool(for: "applied") == true {
                    HzTag("Applied", tone: .ok, dot: true)
                } else if node.a2uiHasAction("onApply") {
                    HzButton("Apply", variant: .accent, size: .small) { node.a2uiPerform("onApply") }
                }
            }
        }
    }
}

/// A unified-diff line ("+x", "-y", " z") as `HzDiffLine`.
struct MobileUnifiedLine: View {
    let line: String
    var number: Int? = nil

    var body: some View {
        switch line.first {
        case "+": HzDiffLine(String(line.dropFirst()), kind: .add, number: number)
        case "-": HzDiffLine(String(line.dropFirst()), kind: .remove, number: number)
        case " ": HzDiffLine(String(line.dropFirst()), number: number)
        default:
            if line.hasPrefix("@@") { HzDiffHunk(line) } else { HzDiffLine(line, number: number) }
        }
    }
}
#endif
