#if OpenUI
import HorizonGenUIViews
import OpenUI
import struct OpenUILang.ParsedRule
import func OpenUILang.parseStructuredRules
import func OpenUILang.validate
import SwiftUI

// The OpenUI renderer's side of the views' props seam (`HzNodeProps`): a generated component value, read by prop name,
// with what the runtime gives the component's body (its trigger, its two-way props as form fields). It does what the
// web's `packages/a2ui/src/openui.tsx` does for its views, so a host sees the same events and state from both clients:
//
// - two-way props are state fields named `<statementId ?? Component>.<prop>` (react-lang `useStateField`): a bound
//   `$variable` is read and written, a literal is the field's first value;
// - an action prop triggers with the label `<Component>.<prop>`, plus ` <JSON args>` when the view attaches item
//   context (`nodeId`, `rowId`, ...);
// - validation rules check the first two-way prop: inside a form the form owns the error (shown once it validates),
//   elsewhere the first failing rule shows once the user has changed the value.

// MARK: - Props by name

/// A component's or inline object's props by their spec names (generated: a switch over its stored properties).
@MainActor
protocol OpenUIPropsSource {
    func openUIProp(_ key: String) -> HzOpenUIProp?
}

/// One prop of a generated component, as the adapter reads it. The static functions build it from the stored
/// property's type (the generated switch calls them); nil for an unset prop.
@MainActor
enum HzOpenUIProp {
    /// A value: a scalar, a choice, a list or a record.
    case plain(OpenUIValue)
    /// A two-way prop (`@OpenUIBinding`).
    case bound(any OpenUIErasedBinding)
    /// An action prop.
    case plan(OpenUIActionPlan)
    /// A child slot's entries in order (components and scalars; a single-child slot holds one).
    case slot([OpenUIEntry])
    /// An inline object: its value and its fields by name.
    case object(OpenUIValue, any OpenUIPropsSource)
    /// A list of inline objects: the list's value and each item's fields by name.
    case objects(OpenUIValue, [any OpenUIPropsSource])

    static func value<T: OpenUIPropValue>(_ value: T) -> HzOpenUIProp? {
        let value = value.openUIValue
        return value.isNull ? nil : .plain(value)
    }

    static func binding(_ binding: some OpenUIErasedBinding) -> HzOpenUIProp? { .bound(binding) }
    static func action(_ plan: OpenUIActionPlan?) -> HzOpenUIProp? { plan.map(HzOpenUIProp.plan) }
    static func entry(_ child: OpenUIChild?) -> HzOpenUIProp? { child.map { .slot([.child($0)]) } }
    static func entry(_ entry: OpenUIEntry?) -> HzOpenUIProp? { entry.map { .slot([$0]) } }
    static func entries(_ children: OpenUIChildren?) -> HzOpenUIProp? { children.map { .slot(Array($0)) } }
    static func entries(_ entries: [OpenUIEntry]?) -> HzOpenUIProp? { entries.map(HzOpenUIProp.slot) }

    static func model<Model: OpenUIPropsSource & OpenUIPropValue>(_ model: Model?) -> HzOpenUIProp? {
        model.map { .object($0.openUIValue, $0) }
    }

    static func models<Model: OpenUIPropsSource & OpenUIPropValue>(_ models: [Model]?) -> HzOpenUIProp? {
        models.map { .objects($0.openUIValue, $0) }
    }
}

// MARK: - Two-way props

/// An `OpenUIBinding` of any value type.
@MainActor
protocol OpenUIErasedBinding {
    /// The prop as the form field `name` (react-lang `useStateField(name, value)`), registering `rules` with the
    /// enclosing form; `content` draws with the field.
    func formField(_ name: String, rules: OpenUIRules?,
                   content: @escaping @MainActor (any OpenUIFieldAccess) -> AnyView) -> AnyView
    /// The prop read and written as the runtime binds it (a parent reading a child's prop).
    var direct: any OpenUIFieldAccess { get }
}

extension OpenUIBinding: OpenUIErasedBinding {
    func formField(_ name: String, rules: OpenUIRules?,
                   content: @escaping @MainActor (any OpenUIFieldAccess) -> AnyView) -> AnyView {
        AnyView(OpenUIFormField(name, value: self, rules: rules) { field in
            content(OpenUIBoundField(binding: field.$value, error: field.error))
        })
    }

    var direct: any OpenUIFieldAccess { OpenUIBoundField(binding: binding, error: nil) }
}

/// A two-way prop's value, of any type.
@MainActor
protocol OpenUIFieldAccess {
    var value: OpenUIValue { get }
    /// Sets the value (one user change); false when `value` does not fit the prop's type.
    func set(_ value: OpenUIValue) -> Bool
    /// The value as a binding of `Value` (`Value?` props too); nil when the prop holds another type.
    func typed<Value>(_ type: Value.Type) -> Binding<Value?>?
    /// The enclosing form's validation message for the field.
    var error: String? { get }
}

struct OpenUIBoundField<Value: OpenUIBindable>: OpenUIFieldAccess {
    let binding: Binding<Value>
    let error: String?

    var value: OpenUIValue { binding.wrappedValue.openUIValue }

    func set(_ value: OpenUIValue) -> Bool {
        guard let made = Value._openUIMake(value) else { return false }
        binding.wrappedValue = made
        return true
    }

    func typed<Wanted>(_ type: Wanted.Type) -> Binding<Wanted?>? {
        // `Value` is `Wanted` or `Wanted?`: reading casts (unwrapping the optional), writing wraps; nil writes nothing.
        guard Value.self == Wanted.self || Value.self == Wanted?.self else { return nil }
        let binding = self.binding
        return Binding(get: { binding.wrappedValue as? Wanted },
                       set: { if let new = $0, let value = new as Any as? Value { binding.wrappedValue = value } })
    }
}

// MARK: - The adapter

/// What the component drawing itself has besides its props: its trigger, its two-way props as form fields, and its
/// validation.
@MainActor
struct OpenUIHostState {
    let trigger: OpenUITrigger
    let fields: [String: any OpenUIFieldAccess]
    /// The two-way prop the validation rules check.
    let checked: String?
    let error: String?
    /// Marks the checked value changed by the user.
    let touch: @MainActor () -> Void
}

/// A generated OpenUI component (or a child entry) as `HzNodeProps`.
@MainActor
struct OpenUINodeProps: HzNodeProps {
    /// `statementId ?? Component` for a drawing component; a child: its parent's id, the slot and the index.
    let id: String
    /// The component's name; "" for a scalar entry (text in a child slot).
    let type: String
    /// The props; nil for a scalar entry, or a child whose required props are not all there yet.
    let source: (any OpenUIPropsSource)?
    /// A child as the runtime draws it; nil for the component drawing itself.
    let entry: OpenUIEntry?
    /// The drawing component's own state; nil for a child.
    let host: OpenUIHostState?

    private func prop(_ key: String) -> HzOpenUIProp? { source?.openUIProp(key) }

    /// A form field while the component draws; a child's prop as the runtime binds it.
    private func field(_ key: String, _ binding: any OpenUIErasedBinding) -> any OpenUIFieldAccess {
        host?.fields[key] ?? binding.direct
    }

    private func value(_ key: String) -> OpenUIValue? {
        switch prop(key) {
        case .plain(let value)?, .object(let value, _)?, .objects(let value, _)?:
            return value
        case .bound(let binding)?:
            let value = field(key, binding).value
            return value.isNull ? nil : value
        default:
            return nil
        }
    }

    // MARK: Scalars

    func string(for key: String) -> String? {
        guard let value = value(key) else { return nil }
        switch value.kind {
        case .string(let text): return text.string
        case .number, .bool: return value.displayString
        default: return nil
        }
    }

    func double(for key: String) -> Double? { value(key)?.numberValue }
    func int(for key: String) -> Int? { value(key)?.numberValue.flatMap { Int(exactly: $0) } }
    func bool(for key: String) -> Bool? { value(key)?.boolValue }
    func json(_ key: String) -> HzJSON? { value(key).map(Self.json) }

    // MARK: Two-way values

    func isBound(_ key: String) -> Bool {
        if case .bound? = prop(key) { return true }
        return false
    }

    @discardableResult
    func write(_ key: String, _ value: HzJSON) -> Bool {
        guard case .bound(let binding)? = prop(key), field(key, binding).set(Self.value(value)) else { return false }
        if key == host?.checked { host?.touch() }
        return true
    }

    func bound<Value: Sendable & Equatable>(_ key: String, as type: Value.Type) -> Binding<Value?>? {
        guard case .bound(let binding)? = prop(key), let typed = field(key, binding).typed(type) else { return nil }
        guard let host, key == host.checked else { return typed }
        let touch = host.touch
        return Binding(get: { typed.wrappedValue }, set: { typed.wrappedValue = $0; touch() })
    }

    // MARK: Children

    func child(for key: String) -> (any HzNodeProps)? { children(for: key).first }

    func children(for key: String) -> [any HzNodeProps] {
        guard case .slot(let entries)? = prop(key) else { return [] }
        return entries.enumerated().map { child($1, path: "\(key).\($0)") }
    }

    /// Components, and text the runtime draws (a null or a plain object in a slot draws nothing).
    func renderedChildren(for key: String) -> [any HzNodeProps] {
        guard case .slot(let entries)? = prop(key) else { return [] }
        return entries.enumerated().compactMap { index, entry in
            if case .scalar(let value) = entry {
                switch value.kind {
                case .null, .object: return nil
                default: break
                }
            }
            return child(entry, path: "\(key).\(index)")
        }
    }

    /// The child an inline object of a list holds in `field` (`tabs[index].child`, `items[index].content`).
    func itemChild(_ key: String, field: String, index: Int) -> (any HzNodeProps)? {
        guard case .objects(_, let items)? = prop(key), items.indices.contains(index),
              case .slot(let entries)? = items[index].openUIProp(field), let entry = entries.first else { return nil }
        return child(entry, path: "\(key).\(index).\(field)")
    }

    private func child(_ entry: OpenUIEntry, path: String) -> OpenUINodeProps {
        let id = "\(self.id)/\(path)"
        switch entry {
        case .child(let child):
            return OpenUINodeProps(id: id, type: child.typeName, source: HorizonOpenUI.components[child.typeName]?(child),
                                   entry: entry, host: nil)
        case .scalar:
            return OpenUINodeProps(id: id, type: "", source: nil, entry: entry, host: nil)
        }
    }

    func render() -> AnyView {
        if let entry { return AnyView(entry) }
        return HorizonOpenUI.builder(for: type)(self)
    }

    // MARK: Actions

    func hasAction(_ key: String) -> Bool {
        if case .plan? = prop(key) { return true }
        return false
    }

    /// The web's `trigger("<Component>.<prop>" + (args ? " " + JSON.stringify(args) : ""), formName, action)`; the
    /// arguments' keys in sorted order. A child's action (a parent pressing it) runs as the runtime labels it.
    func perform(_ key: String, attaching: [String: HzJSON]) {
        guard isValid, case .plan(let plan)? = prop(key) else { return }
        guard let host else { return plan() }
        var label = "\(type).\(key)"
        if !attaching.isEmpty {
            let args = attaching.sorted { $0.key < $1.key }.map { ($0.key, Self.value($0.value)) }
            label += " " + OpenUIValue.record(args).jsonString
        }
        host.trigger(label, plan, validateForm: false)
    }

    // MARK: Checks

    var isValid: Bool { host?.error == nil }
    var validationErrors: [String] { host?.error.map { [$0] } ?? [] }

    // MARK: Accessibility (OpenUI components have no accessibility props: the views' own labels apply)

    var explicitAccessibilityLabel: String? { nil }

    func accessibilityElement(_ content: AnyView, children: AccessibilityChildBehavior) -> AnyView { content }

    func accessibilityControl(_ content: AnyView, defaultLabel: String?) -> AnyView {
        guard let defaultLabel, !defaultLabel.isEmpty else { return content }
        return AnyView(content.accessibilityLabel(defaultLabel))
    }

    func accessibleText(_ content: AnyView, text: @escaping () -> String?) -> AnyView { content }

    // MARK: Values

    static func json(_ value: OpenUIValue) -> HzJSON {
        switch value.kind {
        case .null, .element, .action, .binding: return .null
        case .bool(let bool): return .boolean(bool)
        case .number(let number): return .number(number)
        case .string(let text): return .string(text.string)
        case .array(let items): return .array(items.items.map(json))
        case .object(let object):
            return .object(HzJSONObject(uniqueKeysWithValues: object.entries.map { ($0.key, json($0.value)) }))
        }
    }

    static func value(_ json: HzJSON) -> OpenUIValue {
        switch json {
        case .string(let string): return .string(string)
        case .number(let number): return .number(number)
        case .integer(let int): return .number(Double(int))
        case .boolean(let bool): return .bool(bool)
        case .null: return .null
        case .array(let items): return .list(items.map(value))
        case .object(let members): return .record(members.map { ($0.key, value($0.value)) })
        }
    }
}

// MARK: - The component's body

/// A generated component's body: its two-way props as form fields, then HorizonUI's view with the props.
struct OpenUIComponentHost<Component: HorizonOpenUIComponent>: View {
    let component: Component
    @Environment(\.openUITrigger) private var trigger
    @Environment(\.openUIStatementId) private var statementId
    @Environment(\.openUIFormName) private var formName
    /// The user changed the checked value (react: `touched`): only then does a field outside a form show its error.
    @State private var touched = false

    var body: some View {
        let name = statementId ?? Component.horizonName
        let rules: OpenUIValue? = if case .object(let value, _)? = component.openUIProp("rules") { value } else { nil }
        fields(from: 0, [:], name: name, rules: rules, checked: rules == nil ? nil : Component.horizonBound.first)
    }

    /// Wraps the two-way props from `index` on in their form fields, one inside the other.
    private func fields(from index: Int, _ open: [String: any OpenUIFieldAccess], name: String, rules: OpenUIValue?,
                        checked: String?) -> AnyView {
        let bound = Component.horizonBound
        guard index < bound.count else { return draw(open, name: name, rules: rules, checked: checked) }
        let prop = bound[index]
        guard case .bound(let binding)? = component.openUIProp(prop) else {
            return fields(from: index + 1, open, name: name, rules: rules, checked: checked)
        }
        let formRules = prop == checked ? rules.flatMap(OpenUIRules._openUIMake) : nil
        return binding.formField("\(name).\(prop)", rules: formRules) { field in
            var open = open
            open[prop] = field
            return fields(from: index + 1, open, name: name, rules: rules, checked: checked)
        }
    }

    private func draw(_ fields: [String: any OpenUIFieldAccess], name: String, rules: OpenUIValue?,
                      checked: String?) -> AnyView {
        var error: String?
        if let checked, let field = fields[checked], let rules {
            // react: `form ? form.getFieldError(field) : touched ? validate(value, rules) : undefined`.
            error = formName != nil ? field.error : touched ? validate(field.value, parseStructuredRules(rules)) : nil
        }
        let touched = $touched
        let state = OpenUIHostState(trigger: trigger, fields: fields, checked: checked, error: error,
                                    touch: { if !touched.wrappedValue { touched.wrappedValue = true } })
        let props = OpenUINodeProps(id: name, type: Component.horizonName, source: component, entry: nil, host: state)
        return HorizonOpenUI.builder(for: Component.horizonName)(props)
    }
}
#endif
