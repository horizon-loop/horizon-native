#if OpenUI
import Foundation
import OpenUILang

// OpenUI's Appendix B program runner (spec-1.0/README.md), ported from lang-core's reference runner
// (`packages/lang-core/src/__tests__/conformance.test.ts` at @openuidev/lang-core 1.3.0) onto OpenUILang: parse a
// program (whole, streamed chunk by chunk, or merged with a patch), evaluate it at stream end, and compare its
// canonical JSON (`root`, `errors`, `unresolved`, `orphans`, `incomplete`, `state`, `statements`, `errorObjects`)
// with `expected.json` by the README's rules.

/// JSON as the comparison sees it: object key order does not count, a number is a number (`5` == `5.0`).
indirect enum CanonicalJSON: Equatable, CustomStringConvertible {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([CanonicalJSON])
    case object([String: CanonicalJSON])

    subscript(key: String) -> CanonicalJSON? {
        if case .object(let members) = self { return members[key] }
        return nil
    }

    var arrayValue: [CanonicalJSON]? {
        if case .array(let items) = self { return items }
        return nil
    }

    var stringValue: String? {
        if case .string(let string) = self { return string }
        return nil
    }

    /// Plain data as JSON (`JSON.parse(JSON.stringify(v))`): absent object members are dropped, an absent array item
    /// is null. Elements, plans and bindings are summarized by `Canonical`, never here.
    init(_ value: PropValue) {
        switch value.kind {
        case .null, .element, .action, .binding: self = .null
        case .bool(let bool): self = .bool(bool)
        case .number(let number): self = .number(number)
        case .string(let text): self = .string(text.string)
        case .array(let items): self = .array(items.items.map(CanonicalJSON.init))
        case .object(let object):
            self = .object(Dictionary(uniqueKeysWithValues: object.entries.filter { !$0.value.isAbsent }
                .map { ($0.key, CanonicalJSON($0.value)) }))
        }
    }

    init(json text: String) throws {
        self.init(try PropValue(json: LangText(text)))
    }

    var description: String {
        switch self {
        case .null: return "null"
        case .bool(let bool): return String(bool)
        case .number(let number): return number == number.rounded() && abs(number) < 1e15 ? String(Int(number)) : String(number)
        case .string(let string):
            let data = try? JSONSerialization.data(withJSONObject: string, options: [.fragmentsAllowed, .withoutEscapingSlashes])
            return data.map { String(decoding: $0, as: UTF8.self) } ?? "\"\(string)\""
        case .array(let items): return "[" + items.map(\.description).joined(separator: ",") + "]"
        case .object(let members):
            return "{" + members.sorted { $0.key < $1.key }
                .map { CanonicalJSON.string($0.key).description + ":" + $0.value.description }.joined(separator: ",") + "}"
        }
    }
}

/// One library and its runner: the canonical result of a program case, and the case's differences from expected.
struct Canonical {
    let library: Library
    /// Each custom action's params, in key order (a custom action step's args).
    let actionParams: [String: [String]]

    /// A library from its `LibrarySpec` JSON; `functions` implements its functions.
    init(spec: String, functions: [String: LibraryFunction] = [:]) throws {
        library = try Library(json: LangText(spec), functions: functions)
        var params: [String: [String]] = [:]
        let parsed = try PropValue(json: LangText(spec))
        for (name, action) in Self.object(Self.member(Self.member(parsed, "schema"), "actions")) {
            params[name] = Self.object(Self.member(Self.member(action, "params"), "properties")).map(\.key)
        }
        actionParams = params
    }

    // MARK: Running a case (files by name)

    /// The README's comparison for one case folder's files; empty when the case passes.
    func run(_ files: [String: String], id: String) throws -> [String] {
        let expected = try CanonicalJSON(json: try XCTUnwrapFile(files["expected.json"], "expected.json"))
        if let chunks = files["chunks.json"] {
            let pieces = try CanonicalJSON(json: chunks).arrayValue?.compactMap(\.stringValue) ?? []
            var stream = library.stream()
            for piece in pieces { _ = stream.push(LangText(piece)) }
            return check(expected, stream.finish()).map { "streamed \($0)" }
                + check(expected, library.parse(LangText(pieces.joined()))).map { "batch \($0)" }
        }
        let input = try XCTUnwrapFile(files["input.oui"], "input.oui")
        guard let patch = files["patch.oui"] else { return check(expected, library.parse(LangText(input))) }
        let merged = mergeStatements(LangText(input), LangText(patch)).string
        return check(expected, library.parse(LangText(merged)), statements: Self.statements(merged))
    }

    /// A validation case: each value passes or fails its rules as listed (messages are not compared).
    static func runValidation(_ text: String) throws -> [String] {
        guard case .array(let cases)? = member(try PropValue(json: LangText(text)), "cases")?.kind else { return ["no cases"] }
        return cases.items.enumerated().compactMap { index, item in
            let rules = member(item, "rules") ?? .null, value = member(item, "value") ?? .null
            let error = validate(value, parseStructuredRules(rules))
            let valid = if case .bool(true)? = member(item, "valid")?.kind { true } else { false }
            return (error == nil) == valid ? nil : "case \(index) \(rules.json().string) \(value.json().string): got \(error ?? "valid")"
        }
    }

    static func member(_ value: PropValue?, _ key: String) -> PropValue? {
        if case .object(let object)? = value?.kind { return object[key] }
        return nil
    }

    static func object(_ value: PropValue?) -> [(key: String, value: PropValue)] {
        if case .object(let object)? = value?.kind { return object.entries }
        return []
    }

    /// Statement names of a merged program: each line that starts with `name =` at column 0.
    static func statements(_ program: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: #"^(\$?\w+)\s*=(?!=)"#)
        return program.split(separator: "\n", omittingEmptySubsequences: false).compactMap { line in
            let line = String(line)
            guard let match = pattern.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let range = Range(match.range(at: 1), in: line) else { return nil }
            return String(line[range])
        }
    }

    // MARK: The canonical result

    /// The canonical JSON at stream end (README, "How the tree is summarized").
    func evaluate(_ result: ParseResult) -> [String: CanonicalJSON] {
        var store = Store()
        _ = store.initialize(defaults: result.stateDeclarations, persisted: .empty)
        let runtime = ErrorSink()
        // At stream end no fetch has returned: a query reads its defaults, a mutation is idle.
        let context = EvaluationContext(state: store.snapshot, reportError: { runtime.append($0) })
        let tree = result.evaluateRoot(context)
        let root = tree.map { summarize(PropValue(.element($0)), result, context) } ?? .null
        let errors = result.meta.errors + runtime.errors
        return [
            "root": root,
            "errors": .array(errors.map { .object(["code": .string($0.code.rawValue), "statementId": Self.text($0.statementId)]) }),
            "errorObjects": .array(errors.map { error in
                .object(["source": .string(error.source.rawValue), "code": .string(error.code.rawValue),
                         "statementId": Self.text(error.statementId), "component": Self.text(error.component),
                         "path": Self.text(error.path.flatMap { $0.isEmpty ? nil : $0 })])
            }),
            "unresolved": .array(result.meta.unresolved.map(CanonicalJSON.string)),
            "orphans": .array(result.meta.orphaned.map(CanonicalJSON.string)),
            "incomplete": .bool(result.meta.incomplete),
            "state": CanonicalJSON(PropValue(.object(result.stateDeclarations))),
        ]
    }

    private static func text(_ string: String?) -> CanonicalJSON { string.map(CanonicalJSON.string) ?? .null }

    private func summarize(_ value: PropValue, _ result: ParseResult, _ context: EvaluationContext) -> CanonicalJSON {
        switch value.kind {
        case .element(let element):
            var props: [String: CanonicalJSON] = [:]
            for (key, prop) in element.props.entries where !prop.isAbsent {
                let summary = summarize(prop, result, context)
                if summary != .null { props[key] = summary }
            }
            return .object(["type": .string(element.typeName), "props": .object(props)])
        case .action(let plan):
            return .object(["actions": .array(plan.steps.map { summarize($0, result, context) })])
        case .binding(let binding):
            return .object(["$binding": .string(binding.target)])
        case .array(let items):
            return .array(items.items.map { $0.isAbsent ? .null : summarize($0, result, context) })
        case .object(let object):
            return .object(Dictionary(uniqueKeysWithValues: object.entries.filter { !$0.value.isAbsent }
                .map { ($0.key, summarize($0.value, result, context)) }))
        default:
            return CanonicalJSON(value)
        }
    }

    private func summarize(_ step: ActionStep, _ result: ParseResult, _ context: EvaluationContext) -> CanonicalJSON {
        func action(_ name: String, _ args: [CanonicalJSON]) -> CanonicalJSON {
            .object(["action": .string(name), "args": .array(args)])
        }
        switch step {
        case .continueConversation(let message, let context):
            let message = CanonicalJSON.string(message.string)
            guard let context, !context.isNull, !context.isAbsent else { return action("ToAssistant", [message]) }
            return action("ToAssistant", [message, summarize(context, result, self.contextless)])
        case .openURL(let url):
            return action("OpenUrl", [.string(url.string)])
        case .set(let target, let valueAST):
            return action("Set", [.string(target), summarize(result.evaluate(valueAST, context), result, context)])
        case .reset(let targets):
            return action("Reset", targets.map(CanonicalJSON.string))
        case .run(let statementId, _):
            return action("Run", [.string(statementId)])
        case .custom(let name, let params):
            let keys = actionParams[name] ?? params.keys
            return action(name, keys.map { key in params[key].map { summarize($0, result, context) } ?? .null })
        case .unknown:
            // lang-core summarizes a step it cannot name as `{args: []}` (its name is undefined).
            return .object(["args": .array([])])
        }
    }

    private var contextless: EvaluationContext { EvaluationContext() }

    // MARK: Comparison (README, "Comparison")

    func check(_ expected: CanonicalJSON, _ result: ParseResult, statements: [String]? = nil) -> [String] {
        var actual = evaluate(result)
        if let statements { actual["statements"] = .array(statements.map(CanonicalJSON.string)) }
        var diffs: [String] = []
        for key in ["root", "errors", "unresolved", "orphans", "incomplete", "state", "statements", "errorObjects"] {
            let want = expected[key]
            if want == nil, ["state", "statements", "errorObjects"].contains(key) { continue }
            let got = actual[key] ?? .null
            let ok: Bool
            switch key {
            case "errors":
                let wanted = want?.arrayValue ?? [], gotten = got.arrayValue ?? []
                ok = wanted.count == gotten.count && Self.claims(wanted, gotten)
            case "errorObjects": ok = Self.claims(want?.arrayValue ?? [], got.arrayValue ?? [])
            case "unresolved", "orphans": ok = Self.asSet(want ?? .null) == Self.asSet(got)
            default: ok = (want ?? .null) == got
            }
            if !ok { diffs.append("\(key): expected \(want ?? .null), got \(got)") }
        }
        return diffs
    }

    /// Each expected entry claims its own actual entry that agrees on the keys it lists (missing reads as null);
    /// entries listing more keys go first.
    static func claims(_ expected: [CanonicalJSON], _ actual: [CanonicalJSON]) -> Bool {
        var pool = actual
        for entry in expected.sorted(by: { Self.keyCount($0) > Self.keyCount($1) }) {
            guard case .object(let wanted) = entry,
                  let index = pool.firstIndex(where: { got in wanted.allSatisfy { (got[$0.key] ?? .null) == $0.value } })
            else { return false }
            pool.remove(at: index)
        }
        return true
    }

    private static func keyCount(_ value: CanonicalJSON) -> Int {
        if case .object(let members) = value { return members.count }
        return 0
    }

    private static func asSet(_ value: CanonicalJSON) -> CanonicalJSON {
        guard let items = value.arrayValue else { return value }
        return .array(Array(Set(items.map(\.description))).sorted().map(CanonicalJSON.string))
    }
}

/// Runtime errors as `EvaluationContext.reportError` reports them (synchronously, on the caller's thread).
private final class ErrorSink: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [OpenUILang.OpenUIError] = []
    var errors: [OpenUILang.OpenUIError] { lock.withLock { stored } }
    func append(_ error: OpenUILang.OpenUIError) { lock.withLock { stored.append(error) } }
}

struct MissingFile: Error, CustomStringConvertible {
    let name: String
    var description: String { "no \(name)" }
}

func XCTUnwrapFile(_ text: String?, _ name: String) throws -> String {
    guard let text else { throw MissingFile(name: name) }
    return text
}

/// The files of each case folder under `root` (`<area>/<case>/`), by case id (`area/case`), sorted.
func caseFolders(_ root: URL) throws -> [(id: String, files: [String: String])] {
    let manager = FileManager.default
    var cases: [(id: String, files: [String: String])] = []
    for area in try manager.contentsOfDirectory(atPath: root.path).sorted() {
        let areaURL = root.appendingPathComponent(area)
        var isDirectory: ObjCBool = false
        guard manager.fileExists(atPath: areaURL.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
        for name in try manager.contentsOfDirectory(atPath: areaURL.path).sorted() {
            let caseURL = areaURL.appendingPathComponent(name)
            guard manager.fileExists(atPath: caseURL.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            var files: [String: String] = [:]
            for file in try manager.contentsOfDirectory(atPath: caseURL.path) {
                files[file] = try String(contentsOf: caseURL.appendingPathComponent(file), encoding: .utf8)
            }
            cases.append(("\(area)/\(name)", files))
        }
    }
    return cases
}
#endif
