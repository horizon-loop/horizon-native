#if OpenUI
import Foundation
import OpenUI
import SwiftUI
import XCTest
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The `interactions.json` part of OpenUI's spec 1.0 cases (spec-1.0/README.md, "Action and form cases"), run through
/// OpenUI's Swift runtime as react-lang's reference runner (`conformance.interactions.test.tsx`) runs them through
/// `<Renderer>`: the test library is the spec's (`SpecLibrary`), its Button and Input register their press and typing
/// by statement id, the program is mounted in a window, and the host events, the state and the tool calls are
/// compared with `expected`.
///
/// One allowance, which the README makes: "`componentType` is up to each platform's components". The Swift runtime
/// stores a form field as `{value}` (react-ui's Input adds `componentType: "input"`), so `componentType` is dropped
/// from the expected form state.
@MainActor
final class InteractionTests: XCTestCase {
    func testSpecConformanceInteractionCases() async throws {
        let root = try HorizonOpenUITests.fixtures().appendingPathComponent("spec-1.0")
        var passed = 0, run = 0, componentTypeAllowances = 0
        for (id, files) in try caseFolders(root) {
            guard let interactions = files["interactions.json"], let program = files["input.oui"] else { continue }
            run += 1
            let (diffs, allowances) = try await runInteractions(program, CanonicalJSON(json: interactions))
            componentTypeAllowances += allowances
            if diffs.isEmpty { passed += 1 } else { XCTFail("\(id)#interactions\n  " + diffs.joined(separator: "\n  ")) }
        }
        print("openui spec-1.0 interactions: \(passed)/\(run) pass through the runtime "
              + "(\(componentTypeAllowances) expected form fields compared without componentType)")
        XCTAssertEqual(run, 12)
    }

    private func runInteractions(_ program: String, _ spec: CanonicalJSON) async throws -> (diffs: [String], allowances: Int) {
        SpecRegistry.clicks = [:]
        SpecRegistry.inputs = [:]
        let steps = spec["interactions"]?.arrayValue ?? []
        let expected = spec["expected"] ?? .object([:])
        let tools = SpecTools()
        let events = EventLog()
        let state = StateBox()
        // Tool steps before the first user step apply before the program mounts.
        var index = 0
        while index < steps.count, let tool = steps[index]["tool"]?.stringValue {
            tools.set(tool, steps[index]["result"] ?? .null)
            index += 1
        }
        let view = OpenUIView(program, isStreaming: false, state: Binding(get: { state.value }, set: { state.value = $0 }))
            .openUILibrary(SpecLibrary.library)
            .openUITools(tools)
            .onOpenUIAction { events.events.append($0) }
        let window = Mounted(view)
        defer { window.close() }
        await window.settle()

        var diffs: [String] = []
        for step in steps[index...] {
            if let tool = step["tool"]?.stringValue {
                tools.set(tool, step["result"] ?? .null)
                continue
            }
            if let typed = step["type"]?.arrayValue, let id = typed.first?.stringValue {
                guard let input = SpecRegistry.inputs[id] else { diffs.append("nothing rendered for \(id)"); break }
                input(typed.last?.stringValue ?? "")
            } else if let id = step["click"]?.stringValue {
                guard let click = SpecRegistry.clicks[id] else { diffs.append("nothing rendered for \(id)"); break }
                click()
            }
            await window.settle()
        }

        // Each expected event is compared on the keys it lists; null means absent or null.
        var allowances = 0
        let want = expected["events"]?.arrayValue ?? []
        let got = events.events.map(Self.json)
        var eventsOK = want.count == got.count
        if eventsOK {
            for (wanted, actual) in zip(want, got) {
                guard case .object(let keys) = wanted else { continue }
                for (key, value) in keys {
                    var value = value
                    if key == "formState", let stripped = Self.droppingComponentType(value), stripped != value {
                        value = stripped
                        allowances += 1
                    }
                    if (actual[key] ?? .null) != value { eventsOK = false }
                }
            }
        }
        if !eventsOK { diffs.append("events: expected \(CanonicalJSON.array(want)), got \(CanonicalJSON.array(got))") }
        if case .object(let keys)? = expected["state"] {
            let store = try CanonicalJSON(json: state.value.json)
            for (key, value) in keys where (store[key] ?? .null) != value {
                diffs.append("state \(key): expected \(value), got \(store[key] ?? .null)")
            }
        }
        if let wanted = expected["toolCalls"] {
            // Consecutive identical calls count once.
            var calls: [CanonicalJSON] = []
            for call in tools.calls where calls.last != call { calls.append(call) }
            if wanted != .array(calls) { diffs.append("toolCalls: expected \(wanted), got \(CanonicalJSON.array(calls))") }
        }
        return (diffs, allowances)
    }

    private static func json(_ event: OpenUIActionEvent) -> CanonicalJSON {
        .object([
            "type": .string(event.type),
            "params": CanonicalJSON(event.params),
            "humanFriendlyMessage": .string(event.humanFriendlyMessage),
            "formName": event.formName.map(CanonicalJSON.string) ?? .null,
            "formState": event.formState.flatMap { try? CanonicalJSON(json: $0.json) } ?? .null,
        ])
    }

    /// The form state with every `componentType` member of a field (`{value, componentType}`) left out.
    private static func droppingComponentType(_ value: CanonicalJSON) -> CanonicalJSON? {
        guard case .object(let members) = value else { return nil }
        if members["value"] != nil, members["componentType"] != nil {
            return .object(members.filter { $0.key != "componentType" })
        }
        return .object(members.mapValues { droppingComponentType($0) ?? $0 })
    }
}

// MARK: - Host plumbing

@MainActor
private final class EventLog {
    var events: [OpenUIActionEvent] = []
}

@MainActor
private final class StateBox {
    var value = OpenUIState([:])
}

/// The tools the interactions set: each answers with its last result; an unknown tool is `tool-not-found`.
private final class SpecTools: OpenUIToolProvider, @unchecked Sendable {
    private let lock = NSLock()
    private var results: [String: CanonicalJSON] = [:]
    private var recorded: [CanonicalJSON] = []

    var calls: [CanonicalJSON] { lock.withLock { recorded } }

    func set(_ name: String, _ result: CanonicalJSON) { lock.withLock { results[name] = result } }

    func call(_ name: String, arguments: OpenUIValue) async throws -> OpenUIValue {
        let result: CanonicalJSON = try lock.withLock {
            guard let result = results[name] else { throw OpenUIToolNotFound(name: name, available: results.keys.sorted()) }
            recorded.append(.object(["tool": .string(name), "args": CanonicalJSON(arguments)]))
            return result
        }
        return try OpenUIValue(json: result.description)
    }
}

/// A view in a window, so it appears, its tasks run and its state lives, as a mounted React root.
@MainActor
private final class Mounted {
    #if os(macOS)
    private let window: NSWindow

    init<Content: View>(_ content: Content) {
        _ = NSApplication.shared
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 480, height: 640), styleMask: [.borderless],
                          backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: content)
        window.orderFrontRegardless()
    }

    private func layout() {
        window.contentView?.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
    }

    func close() { window.close() }
    #else
    private let window: UIWindow

    init<Content: View>(_ content: Content) {
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.rootViewController = UIHostingController(rootView: content)
        window.isHidden = false
    }

    private func layout() { window.layoutIfNeeded() }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }
    #endif

    /// Lets the view take its text, run its plans and tool calls, and redraw (React's `act` and macrotask turns).
    func settle() async {
        for _ in 0..<20 {
            layout()
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        layout()
    }
}
#endif
