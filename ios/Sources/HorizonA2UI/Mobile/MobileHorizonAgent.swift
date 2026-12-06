#if os(iOS)
import A2UICore
import A2UISwiftUI
import HorizonMobile
import JSONSchema
import SwiftUI

// HorizonUI agent components on the phone: ToolRun, PlanChecklist, PermissionPrompt, DiffReview, DecisionCard,
// AgentStatus, TokenUsage, WorkflowGraph, InsightCarousel. They follow the Horizon Mobile session, review and
// approve screens.

// MARK: - ToolRun

/// `ToolRun`: the session screen's tool row: a lead tile for the tool, the title over the mono call, the status tag
/// and duration, and a chevron that opens the arguments and the result.
struct MobileToolRun: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var isOpen = false
    @Environment(\.hzTheme) private var theme

    private static let labels = ["pending": "Queued", "running": "Running", "success": "Done", "error": "Failed",
                                 "denied": "Denied"]

    var body: some View {
        let call = node.a2uiJSON("call") ?? .object([:])
        let status = call.a2uiString("status") ?? "pending"
        let tool = call.a2uiString("tool") ?? ""
        let tone: HzTone = switch status {
        case "success": .ok
        case "error": .risk
        case "running": .accent
        default: .neutral
        }
        let hasDetail = call["args"] != nil || call.a2uiString("result") != nil || call.a2uiString("error") != nil
        MobileRowGroup(separatorInset: 0, edges: false) {
            HzRow(chevron: hasDetail ? (isOpen ? .chevronDown : .chevronRight) : nil,
                  action: hasDetail ? { withAnimation(.easeOut(duration: HzTokens.Motion.base)) { isOpen.toggle() } } : nil) {
                HStack(spacing: hz(12)) {
                    MobileLead(icon: Self.icon(tool), tone: status == "error" ? .risk : .neutral)
                    HzRowText(call.a2uiString("title") ?? tool, subtitle: Self.summary(call),
                              subtitleStyle: .mono(13, line: 20, weight: 400))
                }
            } trailing: {
                VStack(alignment: .trailing, spacing: hz(2)) {
                    HStack(spacing: hz(6)) {
                        if status == "running" { MobileSpinner(size: hz(12)).foregroundStyle(theme.colors.accentText) }
                        MobilePill(text: Self.labels[status] ?? status, tone: tone,
                                   dot: status == "running" ? nil : theme.tone(tone).fg)
                    }
                    if let ms = call.a2uiDouble("durationMs") {
                        Text(MobileFormat.duration(ms)).hzFont(.mono(12, line: 16, weight: 500))
                            .foregroundStyle(theme.colors.muted)
                    }
                }
            }
            .accessibilityValue(isOpen ? "expanded" : "collapsed")
            if isOpen { detail(call) }
        }
    }

    @ViewBuilder private func detail(_ call: JSONValue) -> some View {
        VStack(alignment: .leading, spacing: hz.space.sm) {
            if let args = call["args"], let text = Self.pretty(args) {
                HzSectionLabel("Arguments", top: 0)
                MobileCodeWell(text: text)
            }
            if let error = call.a2uiString("error") {
                Text(error).hzFont(hz.type.footnote).foregroundStyle(theme.colors.riskFg)
            }
            if let result = call.a2uiString("result") {
                HzSectionLabel("Result", top: hz.space.xs)
                if call.a2uiString("resultKind") == "diff" {
                    VStack(spacing: 0) {
                        ForEach(Array(result.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                            MobileUnifiedLine(line: line)
                        }
                    }
                    .padding(.vertical, hz.space.sm)
                    .hzDepth(theme.depths.sunken, in: RoundedRectangle(cornerRadius: hz.radius.code, style: .circular))
                } else {
                    MobileCodeWell(text: result, mono: call.a2uiString("resultKind") != "text")
                }
            }
        }
        .padding(.horizontal, hz.space.lg)
        .padding(.bottom, hz.space.lg)
    }

    static func icon(_ tool: String) -> String {
        let tool = tool.lowercased()
        if tool.contains("bash") || tool.contains("shell") || tool.contains("run") || tool.contains("exec") { return "Terminal" }
        if tool.contains("search") || tool.contains("grep") || tool.contains("find") { return "Search" }
        if tool.contains("write") || tool.contains("edit") || tool.contains("patch") { return "PenLine" }
        if tool.contains("read") || tool.contains("file") { return "FileText" }
        if tool.contains("test") { return "ListChecks" }
        if tool.contains("fetch") || tool.contains("http") || tool.contains("web") { return "Globe" }
        return "Tool"
    }

    /// `tool · first argument value` (mono subtitle).
    static func summary(_ call: JSONValue) -> String {
        let tool = call.a2uiString("tool") ?? ""
        guard let args = call["args"]?.objectValue, let first = args.values.first else { return tool }
        let value = first.stringValue ?? pretty(first) ?? ""
        return value.isEmpty ? tool : "\(tool) · \(value)"
    }

    static func pretty(_ json: JSONValue) -> String? {
        if let string = json.stringValue { return string }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        return (try? encoder.encode(json)).flatMap { String(data: $0, encoding: .utf8) }
    }
}

/// Mono (or body) text in a sunken r14 well.
struct MobileCodeWell: View {
    @Environment(\.hzMetrics) private var hz
    let text: String
    var mono = true
    @Environment(\.hzTheme) private var theme

    var body: some View {
        Text(verbatim: text).hzFont(mono ? hz.type.code : hz.type.footnote)
            .foregroundStyle(theme.colors.fg)
            .lineLimit(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(hz.space.md)
            .hzDepth(theme.depths.sunken, in: RoundedRectangle(cornerRadius: hz.radius.code, style: .circular))
    }
}

// MARK: - PlanChecklist

/// `PlanChecklist`: the plan as status rows (done check, active arc, pending ring, failed cross, skipped dash) with
/// the step's detail; sub-steps indent. With `onToggle` the mark ticks the step (`itemId`). `capsules`: status tags.
struct MobilePlanChecklist: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    private struct Line: Identifiable {
        let item: JSONValue
        let depth: Int
        let path: [Int]
        var id: String { item.a2uiString("id") ?? path.map(String.init).joined(separator: ".") }
    }

    var body: some View {
        let items = node.a2uiList("items")
        let lines = flatten(items, depth: 0, path: [])
        let done = lines.filter { $0.item.a2uiString("status") == "done" }.count
        VStack(alignment: .leading, spacing: hz.space.sm) {
            HStack(alignment: .firstTextBaseline) {
                if let title = node.string(for: "title") {
                    Text(title).hzFont(hz.type.headline).foregroundStyle(theme.colors.fg)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer(minLength: hz.space.sm)
                Text("\(done)/\(lines.count)").hzFont(.mono(13, line: 20, weight: 500)).foregroundStyle(theme.colors.muted)
            }
            if node.string(for: "variant") == "capsules" {
                A2UIFlowLayout(spacing: hz.space.sm) {
                    ForEach(lines) { line in
                        let status = line.item.a2uiString("status")
                        MobilePill(text: line.item.a2uiString("label") ?? "", tone: MobileTone.status(status),
                                   dot: theme.tone(MobileTone.status(status)).fg)
                    }
                }
            } else {
                MobileRowGroup(separatorInset: 48) {
                    ForEach(lines) { line in row(line, items: items) }
                }
            }
        }
    }

    private func flatten(_ items: [JSONValue], depth: Int, path: [Int]) -> [Line] {
        items.enumerated().flatMap { index, item in
            [Line(item: item, depth: depth, path: path + [index])]
                + flatten(item.a2uiList("children"), depth: depth + 1, path: path + [index])
        }
    }

    private func row(_ line: Line, items: [JSONValue]) -> some View {
        let status = line.item.a2uiString("status") ?? "pending"
        let toggles = node.a2uiHasAction("onToggle")
        return HStack(alignment: .center, spacing: hz.space.md) {
            Button { toggle(line, items: items) } label: {
                MobileStatusMark(status: status, size: hz(20))
                    .frame(width: hz(24), height: hz.size.minTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!toggles)
            .accessibilityLabel(status)
            VStack(alignment: .leading, spacing: 0) {
                Text(line.item.a2uiString("label") ?? "").hzFont(hz.type.bodyStrong)
                    .foregroundStyle(status == "done" || status == "skipped" ? theme.colors.muted : theme.colors.fg)
                    .strikethrough(status == "skipped")
                if let detail = line.item.a2uiString("detail") {
                    Text(detail).hzFont(hz.type.footnote)
                        .foregroundStyle(status == "failed" ? theme.colors.riskFg : theme.colors.muted)
                }
            }
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 12 + CGFloat(line.depth) * 24)
        .padding(.trailing, hz(16))
        .padding(.vertical, hz(4))
        .frame(minHeight: hz.size.row)
        .accessibilityElement(children: .combine)
    }

    /// Ticks a step (done ↔ pending) in a bound list and fires `onToggle` with its `itemId`.
    private func toggle(_ line: Line, items: [JSONValue]) {
        let next = line.item.a2uiString("status") == "done" ? "pending" : "done"
        node.a2uiWrite("items", .array(Self.setting(items, path: line.path[...], status: next)))
        node.a2uiPerform("onToggle", attaching: ["itemId": .string(line.id)])
    }

    private static func setting(_ items: [JSONValue], path: ArraySlice<Int>, status: String) -> [JSONValue] {
        guard let index = path.first, items.indices.contains(index) else { return items }
        var items = items
        if path.count == 1 {
            items[index] = items[index].a2uiSetting("status", .string(status))
        } else {
            let children = setting(items[index].a2uiList("children"), path: path.dropFirst(), status: status)
            items[index] = items[index].a2uiSetting("children", .array(children))
        }
        return items
    }
}

// MARK: - PermissionPrompt

/// `PermissionPrompt`: the approve sheet as a card: the risk tile, title and description, the tool and summary,
/// the command in a dark well, the files, an "Always allow" switch row, then Allow (primary, full width) over Deny.
/// Deny opens a note field first. The decision writes `decided` / `decidedNote` and fires `onDecision`; a decided
/// prompt collapses to its receipt.
struct MobilePermissionPrompt: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var always = false
    @State private var noteOpen = false
    @State private var note = ""
    @State private var local: (decision: String, note: String?)?
    @Environment(\.hzTheme) private var theme

    private static let risks: [String: (HzTone, String)] = [
        "low": (.ok, "Low risk"), "medium": (.warn, "Medium risk"), "high": (.risk, "High risk"),
    ]

    var body: some View {
        let action = node.a2uiJSON("action") ?? .object([:])
        let decided = node.string(for: "decided").flatMap { $0.isEmpty ? nil : $0 } ?? local?.decision
        MobileCardIfNeeded {
            if let decided {
                receipt(decided, action: action)
            } else {
                pending(action)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var assistant: String { node.string(for: "assistantName") ?? "Apollo" }

    private func receipt(_ decision: String, action: JSONValue) -> some View {
        let note = node.string(for: "decidedNote").flatMap { $0.isEmpty ? nil : $0 } ?? local?.note
        let (icon, text, tone): (String, String, HzTone) = switch decision {
        case "allow-always": ("ShieldCheck", "Always allowed", .ok)
        case "deny": ("Ban", "Denied", .neutral)
        default: ("Check", "Allowed once", .ok)
        }
        return HStack(alignment: .center, spacing: hz.space.md) {
            MobileLead(icon: icon, tone: tone)
            VStack(alignment: .leading, spacing: 0) {
                Text(text).hzFont(hz.type.bodyStrong).foregroundStyle(theme.colors.fg)
                if let command = action.a2uiString("command") ?? action.a2uiString("summary") {
                    Text(command).hzFont(.mono(13, line: 20, weight: 400)).foregroundStyle(theme.colors.muted)
                        .lineLimit(1)
                }
                if let note { Text(note).hzFont(hz.type.footnote).foregroundStyle(theme.colors.muted) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: hz.size.minTarget)
    }

    private func pending(_ action: JSONValue) -> some View {
        let risk = Self.risks[action.a2uiString("risk") ?? "low"] ?? (.ok, "Low risk")
        let tool = action.a2uiString("tool") ?? "command"
        return VStack(alignment: .leading, spacing: hz.space.lg) {
            HStack(alignment: .top, spacing: hz.space.md) {
                MobileLead(icon: "Shield", tone: risk.0 == .ok ? .ai : risk.0, large: true)
                VStack(alignment: .leading, spacing: hz.space.xs) {
                    Text(node.string(for: "title") ?? "\(assistant) wants to run a command")
                        .hzFont(hz.type.title).foregroundStyle(theme.colors.fg)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(node.string(for: "description") ?? "\(assistant) asks before actions it cannot undo.")
                        .hzFont(hz.type.subhead).foregroundStyle(theme.colors.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(alignment: .leading, spacing: hz.space.sm) {
                HStack(spacing: hz.space.sm) {
                    Text(tool).hzFont(hz.type.sectionLabel).foregroundStyle(theme.colors.muted)
                    HzTag(risk.1, tone: risk.0, dot: true)
                }
                if let summary = action.a2uiString("summary") {
                    Text(summary).hzFont(hz.type.body).foregroundStyle(theme.colors.fg)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let command = action.a2uiString("command") {
                (Text("$ ").foregroundStyle(theme.colors.muted) + Text(verbatim: command).foregroundStyle(theme.colors.fg))
                    .hzFont(hz.type.codeLarge)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(hz.space.lg)
                    .hzDepth(theme.depths.sunken, in: RoundedRectangle(cornerRadius: hz.radius.code, style: .circular))
            }
            let files = action.a2uiStrings("files")
            if !files.isEmpty {
                // One per line: long paths shorten in the middle instead of running off the card.
                VStack(alignment: .leading, spacing: hz(6)) {
                    ForEach(files, id: \.self) { file in
                        HStack(spacing: hz(6)) {
                            HzIconView(.file, size: hz(14))
                            Text(verbatim: file).hzFont(.mono(12, line: 16, weight: 500)).lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .foregroundStyle(theme.colors.muted)
                        .padding(.horizontal, hz(10))
                        .frame(height: hz.size.tag)
                        .background(Capsule().fill(theme.colors.hover))
                    }
                }
            }
            if noteOpen {
                HzField("Tell \(assistant) what to do instead", text: $note)
            } else {
                HStack(spacing: hz.space.md) {
                    Text("Always allow \(tool) here").hzFont(hz.type.bodyStrong)
                        .foregroundStyle(theme.colors.fg)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HzSwitch(isOn: $always)
                }
                .frame(minHeight: hz.size.row)
                .contentShape(Rectangle())
                .onTapGesture { always.toggle() }
                .overlay(alignment: .top) { theme.colors.hair.frame(height: 1) }
                .overlay(alignment: .bottom) { theme.colors.hair.frame(height: 1) }
            }
            VStack(spacing: hz.space.xs) {
                if noteOpen {
                    HzButton("Deny", variant: .danger, fullWidth: true) {
                        decide("deny", note: note.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                    HzButton("Cancel", variant: .ghost, fullWidth: true) { noteOpen = false }
                } else {
                    HzButton(always ? "Always allow" : "Allow once", fullWidth: true) {
                        decide(always ? "allow-always" : "allow-once", note: nil)
                    }
                    HzButton("Deny", variant: .ghost, fullWidth: true) { noteOpen = true }
                }
            }
        }
    }

    private func decide(_ decision: String, note: String?) {
        HzHaptics.impact()
        let note = note.flatMap { $0.isEmpty ? nil : $0 }
        local = (decision, note)
        node.a2uiWrite("decided", .string(decision))
        node.a2uiWrite("decidedNote", .string(note ?? ""))
        node.a2uiPerform("onDecision")
    }
}

// MARK: - DiffReview

/// `DiffReview`: the review screen's file cards: header row (file tile, path, directory, +added −removed, fold
/// chevron), each hunk as `HzDiffHunk` + numbered `HzDiffLine`s and an Accept / Reject bar (or its decision tag with
/// Undo). Accept all / Reject all close the review. Decisions write the hunk `status` into `files` and fire
/// `onHunkDecision` with `fileIndex`, `hunkId` and `decision`. Unified view only: split columns do not fit a phone.
struct MobileDiffReview: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var folded: Set<Int> = []
    @State private var fallback: [JSONValue]?
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let files = fallback ?? node.a2uiList("files")
        let hunks = files.flatMap { $0.a2uiList("hunks") }
        let pending = hunks.filter { ($0.a2uiString("status") ?? "pending") == "pending" }.count
        let added = files.reduce(0) { $0 + Int($1.a2uiDouble("added") ?? 0) }
        let removed = files.reduce(0) { $0 + Int($1.a2uiDouble("removed") ?? 0) }
        VStack(alignment: .leading, spacing: hz.space.md) {
            HStack(spacing: hz.space.sm) {
                Text("\(files.count) \(files.count == 1 ? "file" : "files")").foregroundStyle(theme.colors.fg)
                Text("+\(added)").foregroundStyle(theme.colors.okFg)
                Text("\u{2212}\(removed)").foregroundStyle(theme.colors.riskFg)
                Spacer(minLength: hz.space.sm)
                Text(pending == 0 ? "All reviewed" : "\(pending) of \(hunks.count) to review")
                    .hzFont(hz.type.footnote).foregroundStyle(theme.colors.muted)
            }
            .hzFont(.mono(15, line: 22, weight: 500))
            ForEach(Array(files.enumerated()), id: \.offset) { index, file in
                fileCard(file, index: index, files: files)
            }
            if pending > 0, node.a2uiHasAction("onAcceptAll") || node.a2uiHasAction("onRejectAll") {
                HStack(spacing: hz.space.sm) {
                    if node.a2uiHasAction("onRejectAll") {
                        HzButton("Reject all", variant: .ghost, fullWidth: true) { decideAll("rejected", files: files) }
                    }
                    if node.a2uiHasAction("onAcceptAll") {
                        HzButton("Accept all", variant: .secondary, icon: .check, fullWidth: true) {
                            decideAll("accepted", files: files)
                        }
                    }
                }
            }
        }
    }

    private func fileCard(_ file: JSONValue, index: Int, files: [JSONValue]) -> some View {
        let path = file.a2uiString("path") ?? ""
        let parts = path.split(separator: "/")
        let isFolded = folded.contains(index)
        return MobileRowGroup(separatorInset: 0, edges: true) {
            HzRow(chevron: isFolded ? .chevronRight : .chevronDown, action: {
                if isFolded { folded.remove(index) } else { folded.insert(index) }
            }) {
                HStack(spacing: hz(12)) {
                    MobileLead(icon: "FileCode")
                    HzRowText(String(parts.last ?? Substring(path)),
                              subtitle: parts.count > 1 ? parts.dropLast().joined(separator: "/") : nil,
                              titleStyle: .mono(15, line: 22, weight: 500))
                }
            } trailing: {
                HStack(spacing: hz(6)) {
                    Text("+\(Int(file.a2uiDouble("added") ?? 0))").foregroundStyle(theme.colors.okFg)
                    Text("\u{2212}\(Int(file.a2uiDouble("removed") ?? 0))").foregroundStyle(theme.colors.riskFg)
                }
                .hzFont(.mono(14, line: 20, weight: 500))
            }
            .accessibilityValue(isFolded ? "collapsed" : "expanded")
            if !isFolded {
                ForEach(Array(file.a2uiList("hunks").enumerated()), id: \.offset) { _, hunk in
                    hunkView(hunk, fileIndex: index, files: files)
                }
            }
        }
    }

    private func hunkView(_ hunk: JSONValue, fileIndex: Int, files: [JSONValue]) -> some View {
        let header = hunk.a2uiString("header") ?? ""
        let status = hunk.a2uiString("status") ?? "pending"
        let id = hunk.a2uiString("id") ?? ""
        return VStack(spacing: 0) {
            HzDiffHunk(header)
            VStack(spacing: 0) {
                ForEach(Array(Self.numbered(hunk.a2uiStrings("lines"), header: header).enumerated()), id: \.offset) { _, line in
                    HzDiffLine(line.text, kind: line.kind, number: line.number)
                }
            }
            .padding(.vertical, hz.space.sm)
            .opacity(status == "rejected" ? 0.45 : 1)
            HStack(spacing: hz.space.sm) {
                if status == "pending" {
                    Spacer(minLength: 0)
                    HzButton("Reject", variant: .ghost, size: .small, icon: .x) {
                        decide(id, fileIndex: fileIndex, decision: "rejected", files: files)
                    }
                    HzButton("Accept", variant: .secondary, size: .small, icon: .check) {
                        decide(id, fileIndex: fileIndex, decision: "accepted", files: files)
                    }
                } else {
                    HzTag(status == "accepted" ? "Accepted" : "Rejected", tone: status == "accepted" ? .ok : .risk,
                          dot: true)
                    Spacer(minLength: 0)
                    HzButton("Undo", variant: .ghost, size: .small) {
                        decide(id, fileIndex: fileIndex, decision: "pending", files: files)
                    }
                }
            }
            .padding(.horizontal, hz.space.md)
            .frame(minHeight: hz.size.row)
            .overlay(alignment: .top) { theme.colors.hair.frame(height: 1) }
        }
    }

    struct NumberedLine {
        let text: String
        let kind: HzDiffKind
        let number: Int?
    }

    /// Unified-diff lines with their line numbers from the `@@ -a,b +c,d @@` header: the new number for context
    /// and added lines, the old one for removed lines.
    static func numbered(_ lines: [String], header: String) -> [NumberedLine] {
        let numbers = header.split(separator: " ").compactMap { part -> Int? in
            guard part.first == "-" || part.first == "+" else { return nil }
            return Int(part.dropFirst().split(separator: ",").first ?? "")
        }
        var old = numbers.first, new = numbers.count > 1 ? numbers[1] : nil
        return lines.map { line in
            switch line.first {
            case "+":
                defer { new = new.map { $0 + 1 } }
                return NumberedLine(text: String(line.dropFirst()), kind: .add, number: new)
            case "-":
                defer { old = old.map { $0 + 1 } }
                return NumberedLine(text: String(line.dropFirst()), kind: .remove, number: old)
            default:
                defer { old = old.map { $0 + 1 }; new = new.map { $0 + 1 } }
                return NumberedLine(text: String(line.dropFirst(line.first == " " ? 1 : 0)), kind: .context, number: new)
            }
        }
    }

    private func decide(_ hunkID: String, fileIndex: Int, decision: String, files: [JSONValue]) {
        let next = files.enumerated().map { index, file -> JSONValue in
            guard index == fileIndex else { return file }
            return file.a2uiSetting("hunks", .array(file.a2uiList("hunks").map { hunk in
                hunk.a2uiString("id") == hunkID ? hunk.a2uiSetting("status", .string(decision)) : hunk
            }))
        }
        write(next)
        guard decision != "pending" else { return }
        node.a2uiPerform("onHunkDecision", attaching: [
            "fileIndex": .integer(fileIndex), "hunkId": .string(hunkID), "decision": .string(decision),
        ])
    }

    private func decideAll(_ decision: String, files: [JSONValue]) {
        let next = files.map { file in
            file.a2uiSetting("hunks", .array(file.a2uiList("hunks").map { hunk in
                (hunk.a2uiString("status") ?? "pending") == "pending" ? hunk.a2uiSetting("status", .string(decision)) : hunk
            }))
        }
        write(next)
        node.a2uiPerform(decision == "accepted" ? "onAcceptAll" : "onRejectAll")
    }

    private func write(_ files: [JSONValue]) {
        if !node.a2uiWrite("files", .array(files)) { fallback = files }
    }
}

// MARK: - AgentStatus

/// `AgentStatus`: the session header: the AI tile, the name and state tag, the detail and the model with the
/// elapsed time. `compact`: one 24pt line.
struct MobileAgentStatus: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    private static let labels = ["idle": "Idle", "thinking": "Thinking", "acting": "Working",
                                 "waiting": "Waiting for you", "error": "Error", "done": "Done"]

    var body: some View {
        let state = node.string(for: "state") ?? "idle"
        let tone: HzTone = switch state {
        case "thinking", "acting": .ai
        case "waiting": .warn
        case "error": .risk
        case "done": .ok
        default: .neutral
        }
        let name = node.string(for: "name") ?? "Agent"
        let live = state == "thinking" || state == "acting"
        let label = Self.labels[state] ?? state
        if node.bool(for: "compact") == true {
            HStack(spacing: hz.space.sm) {
                MobileLead(icon: "Sparkles", tone: .ai).scaleEffect(0.75).frame(width: hz(24), height: hz(24))
                Text(name).hzFont(hz.type.subheadStrong).foregroundStyle(theme.colors.fg)
                Text(label).hzFont(hz.type.footnote).foregroundStyle(theme.tone(tone).fg)
                if let detail = node.string(for: "detail") {
                    Text(detail).hzFont(hz.type.footnote).foregroundStyle(theme.colors.muted).lineLimit(1)
                }
            }
            .frame(minHeight: hz(24))
            .accessibilityElement(children: .combine)
        } else {
            HStack(alignment: .top, spacing: hz.space.md) {
                MobileLead(icon: "Sparkles", tone: .ai)
                VStack(alignment: .leading, spacing: hz(2)) {
                    HStack(spacing: hz.space.sm) {
                        Text(name).hzFont(hz.type.headline).foregroundStyle(theme.colors.fg)
                        HStack(spacing: hz(6)) {
                            if live { MobileSpinner(size: hz(12)) }
                            else { Circle().fill(theme.tone(tone).fg).frame(width: hz.size.dot, height: hz.size.dot) }
                            Text(label).hzFont(hz.type.caption)
                        }
                        .foregroundStyle(theme.tone(tone).fg)
                        .padding(.horizontal, hz(10))
                        .frame(height: hz.size.tag)
                        .background(Capsule().fill(theme.tone(tone).tint))
                        .fixedSize()
                        Spacer(minLength: 0)
                    }
                    if let detail = node.string(for: "detail") {
                        Text(detail).hzFont(hz.type.subhead).foregroundStyle(theme.colors.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    let meta = [node.string(for: "model"), node.double(for: "elapsedMs").map(MobileFormat.duration)]
                        .compactMap { $0 }
                    if !meta.isEmpty {
                        Text(meta.joined(separator: " · ")).hzFont(.mono(12, line: 16, weight: 500))
                            .foregroundStyle(theme.colors.muted)
                            .padding(.top, hz(2))
                    }
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - TokenUsage

/// `TokenUsage`: the period and cost, the budget bar (warning from 80%), the input / output / cached totals and
/// the trend.
struct MobileTokenUsage: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let currency = node.string(for: "currency") ?? "USD"
        let cost = node.double(for: "cost")
        let budget = node.double(for: "budget") ?? 0
        let history = (node.a2uiJSON("history")?.arrayValue ?? []).compactMap(\.doubleValue)
        MobileCardIfNeeded {
            VStack(alignment: .leading, spacing: hz.space.md) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: hz(2)) {
                        Text(node.string(for: "period") ?? "Usage").hzFont(hz.type.footnote)
                            .foregroundStyle(theme.colors.muted)
                        HStack(alignment: .firstTextBaseline, spacing: hz(6)) {
                            Text(cost.map { MobileFormat.currency($0, code: currency) } ?? "—")
                                .hzFont(hz.type.title).foregroundStyle(theme.colors.fg)
                            if budget > 0 {
                                Text("of \(MobileFormat.currency(budget, code: currency))")
                                    .hzFont(hz.type.footnote).foregroundStyle(theme.colors.muted)
                            }
                        }
                    }
                    Spacer(minLength: hz.space.md)
                    if history.count > 1 {
                        MobileSparkline(values: history, color: theme.colors.ai2, area: true, height: 32)
                            .frame(width: hz(96))
                    }
                }
                if budget > 0, let cost {
                    let fraction = cost / budget
                    MobileProgressTrack(fraction: fraction, color: fraction >= 0.8 ? theme.colors.warn : theme.colors.accent)
                }
                HStack(spacing: hz.space.md) {
                    figure("Input", node.double(for: "input"))
                    figure("Output", node.double(for: "output"))
                    figure("Cached", node.double(for: "cached"))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func figure(_ label: String, _ value: Double?) -> some View {
        if let value {
            VStack(alignment: .leading, spacing: 0) {
                Text(label).hzFont(hz.type.caption).foregroundStyle(theme.colors.muted)
                Text(MobileFormat.compact(value)).hzFont(hz.type.codeLarge).foregroundStyle(theme.colors.fg)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - WorkflowGraph

/// `WorkflowGraph` on the phone: the nodes in flow order as rows (kind tile, label, detail, status tag), joined by
/// connectors carrying the edge labels; branches list their targets. A tap fires `onNodeClick` with `nodeId`.
struct MobileWorkflowGraph: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    private static let labels = ["idle": "Not started", "running": "Running", "done": "Done", "error": "Failed"]

    var body: some View {
        let nodes = node.a2uiList("nodes")
        let edges = node.a2uiList("edges")
        let ordered = Self.order(nodes, edges: edges)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { index, item in
                let id = item.a2uiString("id") ?? ""
                let outgoing = edges.filter { $0.a2uiString("from") == id }
                let nextID = ordered[safe: index + 1]?.a2uiString("id")
                nodeRow(item)
                if index < ordered.count - 1 {
                    connector(outgoing: outgoing, next: nextID, nodes: nodes)
                }
            }
        }
    }

    private func nodeRow(_ item: JSONValue) -> some View {
        let id = item.a2uiString("id") ?? ""
        let status = item.a2uiString("status") ?? "idle"
        let tone = MobileTone.status(status)
        return MobileRowGroup(separatorInset: 0, edges: false) {
            HzRow(action: node.a2uiHasAction("onNodeClick") ? {
                node.a2uiPerform("onNodeClick", attaching: ["nodeId": .string(id)])
            } : nil) {
                HStack(spacing: hz(12)) {
                    MobileLead(icon: Self.icon(item.a2uiString("kind")), tone: item.a2uiString("kind") == "agent" ? .ai : .neutral)
                    HzRowText(item.a2uiString("label") ?? id, subtitle: item.a2uiString("detail"))
                }
            } trailing: {
                HStack(spacing: hz(6)) {
                    if status == "running" { MobileSpinner(size: hz(12)).foregroundStyle(theme.colors.accentText) }
                    MobilePill(text: Self.labels[status] ?? status, tone: tone,
                               dot: status == "running" ? nil : theme.tone(tone).fg)
                }
            }
        }
    }

    private func connector(outgoing: [JSONValue], next: String?, nodes: [JSONValue]) -> some View {
        let toNext = outgoing.first { $0.a2uiString("to") == next }
        let others = outgoing.filter { $0.a2uiString("to") != next }.compactMap { edge -> String? in
            let target = nodes.first { $0.a2uiString("id") == edge.a2uiString("to") }
            let name = target?.a2uiString("label") ?? edge.a2uiString("to")
            return [edge.a2uiString("label"), name].compactMap { $0 }.joined(separator: " → ")
        }
        return HStack(alignment: .center, spacing: hz.space.md) {
            VStack(spacing: 0) {
                (toNext == nil ? Color.clear : theme.colors.hair).frame(width: 1.5).frame(maxHeight: .infinity)
                if toNext != nil { HzIconView(.chevronDown, size: hz(12)).foregroundStyle(theme.colors.muted) }
            }
            .frame(width: hz.size.rowLead)
            .padding(.leading, hz.space.lg)
            VStack(alignment: .leading, spacing: hz(2)) {
                if let label = toNext?.a2uiString("label") {
                    Text(label).hzFont(hz.type.caption).foregroundStyle(theme.colors.muted)
                }
                ForEach(others, id: \.self) { text in
                    Text("also \(text)").hzFont(hz.type.caption).foregroundStyle(theme.colors.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: hz(24))
    }

    /// Breadth-first from the nodes nothing points to; unreachable nodes keep their order at the end.
    static func order(_ nodes: [JSONValue], edges: [JSONValue]) -> [JSONValue] {
        let ids = nodes.map { $0.a2uiString("id") ?? "" }
        let targets = Set(edges.compactMap { $0.a2uiString("to") })
        var queue = ids.filter { !targets.contains($0) }
        if queue.isEmpty, let first = ids.first { queue = [first] }
        var seen: [String] = []
        while !queue.isEmpty {
            let id = queue.removeFirst()
            guard !seen.contains(id) else { continue }
            seen.append(id)
            queue += edges.filter { $0.a2uiString("from") == id }.compactMap { $0.a2uiString("to") }
        }
        seen += ids.filter { !seen.contains($0) }
        return seen.compactMap { id in nodes.first { $0.a2uiString("id") == id } }
    }

    static func icon(_ kind: String?) -> String {
        switch kind {
        case "trigger": return "Zap"
        case "agent": return "Bot"
        case "tool": return "Tool"
        case "condition": return "GitBranch"
        case "output": return "Flag"
        default: return "Circle"
        }
    }
}

// MARK: - InsightCarousel

/// `InsightCarousel`: `pageSize` metric cards a page at a time (stacked on the phone), then the 44pt previous and
/// next keys around one dot per page and "Page N of M".
struct MobileInsightCarousel: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var page = 0
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let insights = node.a2uiList("insights")
        let size = max(node.int(for: "pageSize") ?? node.double(for: "pageSize").map(Int.init) ?? 1, 1)
        let pages = max((insights.count + size - 1) / size, 1)
        let current = min(page, pages - 1)
        VStack(spacing: hz.space.md) {
            ForEach(Array(insights.dropFirst(current * size).prefix(size).enumerated()), id: \.offset) { _, insight in
                card(insight)
            }
            if pages > 1 {
                HStack(spacing: hz.space.sm) {
                    HzIconButton(.back, label: "Previous") { page = max(current - 1, 0) }
                        .disabled(current == 0).opacity(current == 0 ? 0.4 : 1)
                    Spacer(minLength: 0)
                    VStack(spacing: hz(4)) {
                        HStack(spacing: hz(6)) {
                            ForEach(0..<pages, id: \.self) { index in
                                Circle().fill(index == current ? theme.colors.fg : theme.colors.hair)
                                    .frame(width: hz.size.dot, height: hz.size.dot)
                            }
                        }
                        Text("Page \(current + 1) of \(pages)").hzFont(hz.type.caption)
                            .foregroundStyle(theme.colors.muted)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer(minLength: 0)
                    HzIconButton(.chevronRight, label: "Next") { page = min(current + 1, pages - 1) }
                        .disabled(current == pages - 1).opacity(current == pages - 1 ? 0.4 : 1)
                }
            }
        }
    }

    private func card(_ insight: JSONValue) -> some View {
        let tone = MobileTone.of(insight.a2uiString("tone"), default: .accent)
        let series = insight.a2uiList("series").compactMap(\.doubleValue)
        return MobileCardIfNeeded {
            VStack(alignment: .leading, spacing: hz.space.sm) {
                Text(insight.a2uiString("title") ?? "").hzFont(hz.type.subheadStrong)
                    .foregroundStyle(theme.colors.fg)
                if let value = insight.a2uiString("value") {
                    HStack(alignment: .firstTextBaseline, spacing: hz.space.sm) {
                        Text(value).hzFont(hz.type.largeTitle).foregroundStyle(theme.colors.fg)
                        if let delta = insight.a2uiDouble("delta") {
                            Text(MobileFormat.delta(delta)).hzFont(hz.type.footnote)
                                .foregroundStyle(theme.tone(MobileTone.of(insight.a2uiString("tone"),
                                                                          default: delta < 0 ? .risk : .ok)).fg)
                        }
                    }
                }
                if let body = insight.a2uiString("body") { MobileCaption(text: body) }
                if series.count > 1 {
                    MobileSparkline(values: series, color: MobileTone.solid(tone, theme), area: true, height: 40)
                        .padding(.top, hz.space.xs)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
