#if os(macOS)
import HorizonCore
import HorizonDesktop
import SwiftUI

// HorizonUI agent components: Markdown, CodeBlock, ToolRun, PlanChecklist, PermissionPrompt, DiffReview,
// DecisionCard, AgentStatus, TokenUsage, WorkflowGraph, InsightCarousel.

private typealias T = HzDesktopTokens

/// `Markdown`: HzMarkdown.
struct DesktopMarkdown: View {
    let node: HzNode

    var body: some View {
        HzMarkdown(node.string(for: "source") ?? "", streaming: node.bool(for: "streaming") ?? false)
            .a2uiAccessibleText(node.string(for: "source"), for: node)
    }
}

/// `CodeBlock`: HzCodeBlock; Apply and Insert show when `onApply` / `onInsert` are set.
struct DesktopCodeBlock: View {
    let node: HzNode

    var body: some View {
        HzCodeBlock(code: node.string(for: "code") ?? "", language: node.string(for: "language"),
                    filename: node.string(for: "filename"),
                    variant: node.string(for: "variant") == "diff" ? .diff : .code,
                    showLineNumbers: node.bool(for: "showLineNumbers") ?? false,
                    maxHeight: node.double(for: "maxHeight").map { CGFloat($0) }, wrap: node.bool(for: "wrap") ?? false,
                    applied: node.bool(for: "applied") ?? false, label: node.string(for: "label"),
                    onApply: node.hasAction("onApply") ? { node.perform("onApply") } : nil,
                    onInsert: node.hasAction("onInsert") ? { node.perform("onInsert") } : nil)
    }
}

/// `ToolRun`: HzToolRun for the `call` object.
struct DesktopToolRun: View {
    let node: HzNode

    var body: some View {
        HzToolRun(Self.data(node.json("call") ?? .null))
    }

    static func data(_ call: HzJSON) -> HzToolRunData {
        var data = HzToolRunData(
            id: call["id"]?.stringValue ?? "", tool: call["tool"]?.stringValue ?? "tool", title: call["title"]?.stringValue,
            result: call["result"].map(DesktopProps.display),
            resultKind: call["resultKind"]?.stringValue.flatMap(HzToolRunResultKind.init(rawValue:)) ?? .text,
            status: call["status"]?.stringValue.flatMap(HzToolRunStatus.init(rawValue:)) ?? .pending,
            durationMs: call["durationMs"]?.doubleValue.map { Int($0) }, error: call["error"]?.stringValue)
        data.args = call["args"]?.objectValue?.map { HzToolRunArgument($0.key, DesktopProps.display($0.value)) } ?? []
        return data
    }
}

/// `PlanChecklist`: HzPlanChecklist (list or capsules). `onToggle` makes each step a button that fires with its id
/// as `itemId`.
struct DesktopPlanChecklist: View {
    let node: HzNode

    var body: some View {
        HzPlanChecklist(node.a2uiItems("items").map(Self.item), title: node.string(for: "title") ?? "Plan",
                        variant: node.string(for: "variant") == "capsules" ? .capsules : .list,
                        onToggle: node.hasAction("onToggle")
                            ? { id in node.perform("onToggle", attaching: ["itemId": .string(id)]) } : nil)
    }

    /// A `PlanItem` object (and its `children`) as an `HzPlanItem`.
    static func item(_ json: HzJSON) -> HzPlanItem {
        HzPlanItem(json["id"]?.stringValue ?? "", json["label"]?.stringValue ?? "",
                   status: json["status"]?.stringValue.flatMap(HzPlanStatus.init(rawValue:)) ?? .pending,
                   detail: json["detail"]?.stringValue, children: (json["children"]?.arrayValue ?? []).map(item))
    }
}

/// `PermissionPrompt`: HzPermissionPrompt for the `action`; deciding writes `decided` (and `decidedNote`) and fires
/// `onDecision`.
struct DesktopPermissionPrompt: View {
    let node: HzNode
    @State private var localDecision: String?
    @State private var localNote: String?

    var body: some View {
        let action = node.json("action") ?? .null
        let decided = node.a2uiText("decided", local: $localDecision)
        let note = node.a2uiText("decidedNote", local: $localNote)
        HzPermissionPrompt(
            assistantName: node.string(for: "assistantName") ?? "Apollo", title: node.string(for: "title"),
            description: node.string(for: "description"),
            action: HzPermissionAction(tool: action["tool"]?.stringValue ?? "", summary: action["summary"]?.stringValue ?? "",
                                       command: action["command"]?.stringValue,
                                       files: DesktopProps.strings(action["files"]),
                                       risk: action["risk"]?.stringValue.flatMap(HzPermissionRisk.init(rawValue:)) ?? .low),
            decided: HzPermissionDecision(rawValue: decided.wrappedValue),
            decidedNote: note.wrappedValue.isEmpty ? nil : note.wrappedValue
        ) { decision, decisionNote in
            decided.wrappedValue = decision.rawValue
            note.wrappedValue = decisionNote ?? ""
            node.perform("onDecision")
        }
    }
}

/// `DiffReview`: HzDiffReview over the `files` (unified-diff lines, syntax by file type). A hunk decision writes its
/// `status` into `files` and fires `onHunkDecision` with `fileIndex`, `hunkId` and `decision`; Accept all / Reject
/// all show when their actions are set and settle every pending hunk first.
struct DesktopDiffReview: View {
    let node: HzNode
    @State private var local: HzJSON?

    var body: some View {
        let files = local ?? node.json("files") ?? .array([])
        HzDiffReview(files: Self.files(files),
                     defaultView: node.string(for: "view") == "split" ? .split : .unified,
                     onHunkDecision: { fileIndex, hunkID, decision in
                         write(Self.setting(files, status: decision.rawValue) { $0 == fileIndex && $1 == hunkID })
                         node.perform("onHunkDecision", attaching: [
                             "fileIndex": .integer(fileIndex), "hunkId": .string(hunkID),
                             "decision": .string(decision.rawValue),
                         ])
                     },
                     onAcceptAll: node.hasAction("onAcceptAll") ? { settleAll(files, "accepted", "onAcceptAll") } : nil,
                     onRejectAll: node.hasAction("onRejectAll") ? { settleAll(files, "rejected", "onRejectAll") } : nil)
    }

    private func settleAll(_ files: HzJSON, _ status: String, _ action: String) {
        write(Self.setting(files, status: status, onlyPending: true) { _, _ in true })
        node.perform(action)
    }

    private func write(_ files: HzJSON) {
        if !node.write("files", files) { local = files }
    }

    /// `files` with `status` set on the hunks `matching` (file index, hunk id); `onlyPending` skips decided hunks.
    static func setting(_ files: HzJSON, status: String, onlyPending: Bool = false,
                        matching: (Int, String) -> Bool) -> HzJSON {
        guard let list = files.arrayValue else { return files }
        return .array(list.enumerated().map { fileIndex, file in
            guard var fileObject = file.objectValue, let hunks = fileObject["hunks"]?.arrayValue else { return file }
            fileObject["hunks"] = .array(hunks.map { hunk in
                guard var hunkObject = hunk.objectValue, matching(fileIndex, hunk["id"]?.stringValue ?? "") else { return hunk }
                let current = hunkObject["status"]?.stringValue ?? "pending"
                if onlyPending && current != "pending" { return hunk }
                hunkObject["status"] = .string(status)
                return .object(hunkObject)
            })
            return .object(fileObject)
        })
    }

    static func files(_ json: HzJSON) -> [HzDiffFile] {
        (json.arrayValue ?? []).map { file in
            let path = file["path"]?.stringValue ?? ""
            let kind = HzFileKind.from(name: path)
            let language = HzCodeLanguage.of(fileName: path)
            let hunks = (file["hunks"]?.arrayValue ?? []).enumerated().map { index, hunk in
                HzDiffHunk(hunk["id"]?.stringValue ?? "h\(index)", header: hunk["header"]?.stringValue ?? "",
                           lines: DesktopProps.strings(hunk["lines"]).map { line($0, language: language) },
                           status: hunk["status"]?.stringValue.flatMap(HzDiffHunkStatus.init(rawValue:)))
            }
            return HzDiffFile(path, kind: kind, hunks: hunks, added: file["added"]?.intValue, removed: file["removed"]?.intValue)
        }
    }

    /// A unified-diff line (`+added`, `-removed`, ` context`) as a highlighted code line.
    static func line(_ raw: String, language: HzCodeLanguage) -> HzCodeLine {
        let diff: HzCodeLine.Diff? = raw.hasPrefix("+") ? .add : raw.hasPrefix("-") ? .remove : nil
        let text = raw.hasPrefix("+") || raw.hasPrefix("-") || raw.hasPrefix(" ") ? String(raw.dropFirst()) : raw
        var line = HzSyntax.highlight(text, language: language).first ?? HzCodeLine([HzCodeToken(text)])
        line.diff = diff
        return line
    }
}

/// `AgentStatus`: HzAgentStatus.
struct DesktopAgentStatus: View {
    let node: HzNode

    var body: some View {
        HzAgentStatus(name: node.string(for: "name") ?? "Apollo",
                      state: node.string(for: "state").flatMap(HzAgentState.init(rawValue:)) ?? .idle,
                      detail: node.string(for: "detail"), elapsedMilliseconds: node.double(for: "elapsedMs").map { Int($0) },
                      model: node.string(for: "model"), compact: node.bool(for: "compact") ?? false)
    }
}

/// `TokenUsage`: HzTokenUsage.
struct DesktopTokenUsage: View {
    let node: HzNode

    var body: some View {
        HzTokenUsage(input: node.double(for: "input"), output: node.double(for: "output"),
                     cached: node.double(for: "cached"), cost: node.double(for: "cost"),
                     currency: node.string(for: "currency") ?? "USD", period: node.string(for: "period"),
                     history: DesktopProps.numbers(node.json("history")), budget: node.double(for: "budget") ?? 0)
    }
}

/// `WorkflowGraph`: HzWorkflowGraph; `onNodeClick` fires with the node's id as `nodeId`.
struct DesktopWorkflowGraph: View {
    let node: HzNode

    var body: some View {
        HzWorkflowGraph(
            nodes: node.a2uiItems("nodes").map { item in
                let id = item["id"]?.stringValue ?? ""
                return HzFlowNode(id, label: item["label"]?.stringValue ?? id,
                                  kind: item["kind"]?.stringValue.flatMap(HzFlowNode.Kind.init(rawValue:)) ?? .tool,
                                  status: item["status"]?.stringValue.flatMap(HzFlowNode.Status.init(rawValue:)) ?? .idle,
                                  detail: item["detail"]?.stringValue)
            },
            edges: node.a2uiItems("edges").map {
                HzFlowEdge(from: $0["from"]?.stringValue ?? "", to: $0["to"]?.stringValue ?? "", label: $0["label"]?.stringValue)
            },
            direction: node.string(for: "direction") == "horizontal" ? .horizontal : .vertical,
            onNodeClick: node.hasAction("onNodeClick") ? { id in
                node.perform("onNodeClick", attaching: ["nodeId": .string(id)])
            } : nil)
    }
}

/// `InsightCarousel`: HzInsightCarousel.
struct DesktopInsightCarousel: View {
    let node: HzNode

    var body: some View {
        HzInsightCarousel(
            insights: node.a2uiItems("insights").enumerated().map { index, item in
                HzInsight(item["id"]?.stringValue ?? String(index), title: item["title"]?.stringValue ?? "",
                          value: item["value"]?.stringValue, delta: item["delta"]?.doubleValue, body: item["body"]?.stringValue,
                          series: DesktopProps.numbers(item["series"]),
                          tone: DesktopProps.tone(item["tone"]?.stringValue))
            },
            pageSize: max(node.int(for: "pageSize") ?? 3, 1))
    }
}
#endif
