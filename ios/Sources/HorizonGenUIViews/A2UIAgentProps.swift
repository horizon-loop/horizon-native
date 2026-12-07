import HorizonCore
import SwiftUI

// The agent components' A2UI props (Blueprint, Question, ReviewFinding, DecisionCard) read into the shared
// HorizonCore data both kits draw, and the writes the renderer makes back (web `views.tsx`: `useTwoWay`, the finding
// status and reply writes).

@MainActor
enum A2UIAgent {
    static func strings(_ json: HzJSON?) -> [String] { json?.arrayValue?.compactMap(\.stringValue) ?? [] }

    static func diagram(_ node: HzNode) -> HzBlueprintDiagram {
        HzBlueprintDiagram(
            title: node.string(for: "title"),
            nodes: (node.json("nodes")?.arrayValue ?? []).map {
                HzBlueprintNode(id: $0["id"]?.stringValue ?? "", label: $0["label"]?.stringValue ?? "",
                                detail: $0["detail"]?.stringValue,
                                kind: $0["kind"]?.stringValue.flatMap(HzBlueprintKind.init(rawValue:)) ?? .service,
                                group: $0["group"]?.stringValue)
            },
            groups: (node.json("groups")?.arrayValue ?? []).map {
                HzBlueprintGroup(id: $0["id"]?.stringValue ?? "", label: $0["label"]?.stringValue ?? "",
                                 parent: $0["parent"]?.stringValue)
            },
            edges: (node.json("edges")?.arrayValue ?? []).map {
                HzBlueprintEdge(from: $0["from"]?.stringValue ?? "", to: $0["to"]?.stringValue ?? "",
                                label: $0["label"]?.stringValue,
                                kind: $0["kind"]?.stringValue.flatMap(HzBlueprintEdgeKind.init(rawValue:)) ?? .data)
            },
            flows: (node.json("flows")?.arrayValue ?? []).map { flow in
                HzBlueprintFlow(id: flow["id"]?.stringValue ?? "", label: flow["label"]?.stringValue ?? "",
                                steps: (flow["steps"]?.arrayValue ?? []).map {
                                    HzBlueprintStep(from: $0["from"]?.stringValue ?? "", to: $0["to"]?.stringValue ?? "",
                                                    text: $0["text"]?.stringValue ?? "")
                                })
            })
    }

    /// Question options (`label`), or DecisionCard options (`title`).
    static func options(_ json: HzJSON?) -> [HzQuestionOption] {
        (json?.arrayValue ?? []).map {
            HzQuestionOption(id: $0["id"]?.stringValue ?? "",
                             label: $0["label"]?.stringValue ?? $0["title"]?.stringValue ?? "",
                             description: $0["description"]?.stringValue, pros: strings($0["pros"]),
                             cons: strings($0["cons"]), recommended: $0["recommended"]?.boolValue ?? false,
                             effort: $0["effort"]?.stringValue.flatMap(HzQuestionEffort.init(rawValue:)),
                             detail: $0["detail"]?.stringValue)
        }
    }

    static func thread(_ json: HzJSON?) -> [HzThreadReply] {
        (json?.arrayValue ?? []).map {
            HzThreadReply(id: $0["id"]?.stringValue, author: $0["author"]?.stringValue ?? "",
                          text: $0["text"]?.stringValue ?? "", meta: $0["meta"]?.stringValue,
                          agent: $0["agent"]?.boolValue ?? false)
        }
    }

    /// `thread` with the user's reply appended (`{ author: "You", text }`).
    static func appending(_ text: String, to thread: HzJSON?) -> HzJSON {
        .array((thread?.arrayValue ?? []) + [.object(["author": .string("You"), "text": .string(text)])])
    }

    static func findings(_ json: HzJSON?) -> [HzFinding] {
        (json?.arrayValue ?? []).map {
            HzFinding(id: $0["id"]?.stringValue ?? "",
                      severity: $0["severity"]?.stringValue.flatMap(HzFindingSeverity.init(rawValue:)) ?? .minor,
                      title: $0["title"]?.stringValue ?? "", file: $0["file"]?.stringValue ?? "",
                      line: $0["line"]?.intValue ?? $0["line"]?.doubleValue.map { Int($0) } ?? 1,
                      endLine: $0["endLine"]?.intValue ?? $0["endLine"]?.doubleValue.map { Int($0) },
                      reviewer: $0["reviewer"]?.stringValue, category: $0["category"]?.stringValue,
                      code: $0["code"]?.stringValue,
                      codeStart: $0["codeStart"]?.intValue ?? $0["codeStart"]?.doubleValue.map { Int($0) },
                      reasoning: $0["reasoning"]?.stringValue, fix: strings($0["fix"]),
                      fixStart: $0["fixStart"]?.intValue ?? $0["fixStart"]?.doubleValue.map { Int($0) },
                      status: $0["status"]?.stringValue.flatMap(HzFindingStatus.init(rawValue:)),
                      resolution: $0["resolution"]?.stringValue, replies: thread($0["replies"]))
        }
    }

    /// `findings` with `key` of finding `id` set to `value(old)`.
    static func updating(_ findings: HzJSON, id: String, key: String,
                         _ value: (HzJSON?) -> HzJSON) -> HzJSON {
        .array((findings.arrayValue ?? []).map { item in
            guard var object = item.objectValue, item["id"]?.stringValue == id else { return item }
            object[key] = value(object[key])
            return .object(object)
        })
    }
}

/// The agent components' two-way props on a node: bound ones write to the data model, literal ones keep the user's
/// change in local state (web `useTwoWay`).
@MainActor
struct A2UIAgentBindings {
    let node: HzNode

    func json(_ key: String, local: Binding<HzJSON?>) -> Binding<HzJSON> {
        Binding(get: { local.wrappedValue ?? node.json(key) ?? .array([]) },
                set: { if !node.write(key, $0) { local.wrappedValue = $0 } })
    }

    func text(_ key: String, local: Binding<String?>, default fallback: String = "") -> Binding<String> {
        Binding(get: { local.wrappedValue ?? node.json(key)?.stringValue ?? fallback },
                set: { if !node.write(key, .string($0)) { local.wrappedValue = $0 } })
    }

    func strings(_ key: String, local: Binding<[String]?>) -> Binding<[String]> {
        Binding(get: { local.wrappedValue ?? A2UIAgent.strings(node.json(key)) },
                set: { if !node.write(key, .array($0.map(HzJSON.string))) { local.wrappedValue = $0 } })
    }

    /// `step` as an index.
    func step(local: Binding<Int?>) -> Binding<Int> {
        Binding(get: { local.wrappedValue ?? node.json("step")?.intValue
                    ?? node.json("step")?.doubleValue.map { Int($0) } ?? 0 },
                set: { if !node.write("step", .number(Double($0))) { local.wrappedValue = $0 } })
    }
}

/// The renderer's side of the agent components, the same on both platforms: the props in, the writes and actions
/// out. Each platform wraps its kit's view around these.
@MainActor
enum A2UIAgentActions {
    /// `flow` ("" shows the first flow).
    static func flow(_ flow: Binding<String>, _ diagram: HzBlueprintDiagram) -> Binding<String> {
        Binding(get: { flow.wrappedValue.isEmpty ? (diagram.flows.first?.id ?? "") : flow.wrappedValue },
                set: { flow.wrappedValue = $0 })
    }

    static func nodeClick(_ node: HzNode) -> ((String) -> Void)? {
        node.hasAction("onNodeClick") ? { node.perform("onNodeClick", attaching: ["nodeId": .string($0)]) } : nil
    }

    /// Send: the status becomes `answered`, then `onSubmit` fires (value and otherText are in the data model).
    static func submit(_ node: HzNode, status: Binding<String>) -> ([String], String?) -> Void {
        { _, _ in
            status.wrappedValue = "answered"
            node.perform("onSubmit")
        }
    }

    /// A reply: appended to `thread`, then `onReply` with its `text`; nil without the action (no reply field).
    static func reply(_ node: HzNode, thread: Binding<HzJSON>) -> ((String) -> Void)? {
        guard node.hasAction("onReply") else { return nil }
        return { text in
            thread.wrappedValue = A2UIAgent.appending(text, to: thread.wrappedValue)
            node.perform("onReply", attaching: ["text": .string(text)])
        }
    }

    /// A finding action: its JSON changed (status, replies), then the action with `findingId` (and `text`).
    static func finding(_ node: HzNode, findings: Binding<HzJSON>, action: String, status: String?)
        -> (String) -> Void {
        { id in
            if let status {
                findings.wrappedValue = A2UIAgent.updating(findings.wrappedValue, id: id, key: "status") { _ in .string(status) }
            }
            node.perform(action, attaching: ["findingId": .string(id)])
        }
    }

    static func findingReply(_ node: HzNode, findings: Binding<HzJSON>) -> (String, String) -> Void {
        { id, text in
            findings.wrappedValue = A2UIAgent.updating(findings.wrappedValue, id: id, key: "replies") {
                A2UIAgent.appending(text, to: $0)
            }
            node.perform("onReply", attaching: ["findingId": .string(id), "text": .string(text)])
        }
    }
}
