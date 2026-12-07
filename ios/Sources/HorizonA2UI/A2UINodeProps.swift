import A2UICore
import A2UISwiftUI
import Foundation
import HorizonGenUIViews
import JSONSchema
import SwiftUI

// The A2UI renderer's side of the views' props seam (`HzNodeProps`): a resolved `Node`, with the surface's catalogs
// for picking the children it can draw.

/// A resolved A2UI node as `HzNodeProps`.
@MainActor
struct A2UINodeProps: HzNodeProps {
    let node: Node
    let catalogs: [String: Catalog<ComponentImplementation>]
    let defaultCatalogID: String?

    private func props(_ child: Node) -> A2UINodeProps {
        A2UINodeProps(node: child, catalogs: catalogs, defaultCatalogID: defaultCatalogID)
    }

    var id: String { node.id }
    var type: String { node.type }

    func string(for key: String) -> String? { node.string(for: key) }
    func double(for key: String) -> Double? { node.double(for: key) }
    /// Whole numbers too: the catalog types `gap`, `elevation`, ... as "number", which A2UI resolves to a `Double`.
    func int(for key: String) -> Int? { node.int(for: key) ?? node.double(for: key).flatMap { Int(exactly: $0) } }
    func bool(for key: String) -> Bool? { node.bool(for: key) }

    /// Literals, resolved lists and objects, and bound values (lists, objects, scalars).
    func json(_ key: String) -> HzJSON? { Self.json(node.properties[key]) }

    func isBound(_ key: String) -> Bool {
        switch node.properties[key] {
        case is DataBinding<String>, is DataBinding<Double>, is DataBinding<Bool>, is DataBinding<[String]>,
             is DataBinding<JSONValue>, is DataBinding<Int>:
            return true
        default:
            return false
        }
    }

    /// Writes to the data model path `key` is bound to.
    @discardableResult
    func write(_ key: String, _ value: HzJSON) -> Bool {
        switch node.properties[key] {
        case let binding as DataBinding<JSONValue>: binding.set(Self.json(value))
        case let binding as DataBinding<String>: value.stringValue.map(binding.set)
        case let binding as DataBinding<Double>: value.doubleValue.map(binding.set)
        case let binding as DataBinding<Bool>: value.boolValue.map(binding.set)
        case let binding as DataBinding<[String]>: value.arrayValue.map { binding.set($0.compactMap(\.stringValue)) }
        default: return false
        }
        return true
    }

    func bound<Value: Sendable & Equatable>(_ key: String, as type: Value.Type) -> Binding<Value?>? {
        (node.dataBinding(for: key) as DataBinding<Value>?)?.swiftUIBinding
    }

    func child(for key: String) -> (any HzNodeProps)? { node.child(for: key).map(props) }
    func children(for key: String) -> [any HzNodeProps] { node.children(for: key).map(props) }

    func renderedChildren(for key: String) -> [any HzNodeProps] {
        node.renderedChildren(for: key, in: catalogs, defaultCatalogID: defaultCatalogID).map(props)
    }

    /// Resolved in place (a `Node`), else by component id among the node's descendants.
    func itemChild(_ key: String, field: String, index: Int) -> (any HzNodeProps)? {
        if let array = node.array(for: key), array.indices.contains(index),
           let dictionary = array[index] as? ResolvedDictionary {
            if let child = dictionary[field] as? Node { return props(child) }
            if let id = Self.resolvedString(dictionary[field]) { return descendant(id) }
        }
        guard let items = json(key)?.arrayValue, items.indices.contains(index),
              let id = Self.text(items[index][field]) else { return nil }
        return descendant(id)
    }

    private func descendant(_ id: String) -> (any HzNodeProps)? {
        node.allChildNodes.first { $0.id == id }.map(props)
    }

    func render() -> AnyView { AnyView(ComponentNodeView(node: node)) }

    func hasAction(_ key: String) -> Bool { node.properties[key] is ResolvedAction }

    /// `attaching` goes to the outbound action's `metadata.extensions.horizonui` (the HorizonUI catalog's convention
    /// for item actions: a node's `nodeId`, a row's `rowId`, ...).
    func perform(_ key: String, attaching: [String: HzJSON]) {
        guard node.isValid, let action = node.action(for: key, userActivation: true) else { return }
        if attaching.isEmpty {
            action()
        } else {
            let context = JSONValue.object(.init(uniqueKeysWithValues: attaching.sorted { $0.key < $1.key }
                .map { ($0.key, Self.json($0.value)) }))
            try? action(metadata: ["extensions": .object(["horizonui": context])])
        }
    }

    var isValid: Bool { node.isValid }
    var validationErrors: [String] { node.validationErrors }

    func accessibilityControl(_ content: AnyView, defaultLabel: String?) -> AnyView {
        AnyView(content.a2uiAccessibilityControl(for: node, defaultLabel: defaultLabel))
    }

    func accessibleText(_ content: AnyView, text: @escaping () -> String?) -> AnyView {
        AnyView(content.a2uiAccessibleText(text()))
    }

    var explicitAccessibilityLabel: String? { node.explicitAccessibilityAttributes?.label }

    func accessibilityElement(_ content: AnyView, children: AccessibilityChildBehavior) -> AnyView {
        AnyView(content.a2uiAccessibilityElement(for: node, children: children))
    }

    // MARK: - Values

    /// A string that may be a literal or a data binding (inside resolved arrays and dictionaries).
    private static func resolvedString(_ value: (any Resolved)?) -> String? {
        (value as? String) ?? (value as? DataBinding<String>)?.value
    }

    /// A JSON scalar as text (a component id written as a number reads as its digits).
    private static func text(_ value: HzJSON?) -> String? {
        switch value {
        case .string(let string)?: return string
        case .integer(let int)?: return String(int)
        case .number(let double)?: return Int(exactly: double).map(String.init) ?? String(double)
        case .boolean(let bool)?: return String(bool)
        default: return nil
        }
    }

    static func json(_ value: (any Resolved)?) -> HzJSON? {
        switch value {
        case let json as JSONValue: return Self.json(json)
        case let string as String: return .string(string)
        case let bool as Bool: return .boolean(bool)
        case let int as Int: return .integer(int)
        case let double as Double: return .number(double)
        case let array as ResolvedArray: return .array(array.elements.map { json($0) ?? .null })
        case let dictionary as ResolvedDictionary:
            return .object(.init(uniqueKeysWithValues: dictionary.storage.sorted { $0.key < $1.key }
                .map { ($0.key, json($0.value) ?? .null) }))
        case let binding as DataBinding<JSONValue>: return binding.value.map(Self.json)
        case let binding as DataBinding<String>: return binding.value.map(HzJSON.string)
        case let binding as DataBinding<Double>: return binding.value.map(HzJSON.number)
        case let binding as DataBinding<Bool>: return binding.value.map(HzJSON.boolean)
        case let binding as DataBinding<[String]>: return binding.value.map { .array($0.map(HzJSON.string)) }
        default: return nil
        }
    }

    static func json(_ value: JSONValue) -> HzJSON {
        switch value {
        case .string(let string): return .string(string)
        case .number(let number): return .number(number)
        case .integer(let int): return .integer(int)
        case .boolean(let bool): return .boolean(bool)
        case .null: return .null
        case .array(let items): return .array(items.map(json))
        case .object(let members): return .object(.init(uniqueKeysWithValues: members.map { ($0.key, json($0.value)) }))
        }
    }

    static func json(_ value: HzJSON) -> JSONValue {
        switch value {
        case .string(let string): return .string(string)
        case .number(let number): return .number(number)
        case .integer(let int): return .integer(int)
        case .boolean(let bool): return .boolean(bool)
        case .null: return .null
        case .array(let items): return .array(items.map(json))
        case .object(let members): return .object(.init(uniqueKeysWithValues: members.map { ($0.key, json($0.value)) }))
        }
    }
}

/// Hands a component view its node as `HzNodeProps`, with the catalogs `Surface` put in the environment.
struct A2UIPropsView: View {
    @Environment(\.a2uiCatalogs) private var catalogs
    @Environment(\.a2uiDefaultCatalogID) private var defaultCatalogID
    let node: Node
    let build: HzViewBuilder

    var body: some View {
        build(A2UINodeProps(node: node, catalogs: catalogs, defaultCatalogID: defaultCatalogID))
    }
}
