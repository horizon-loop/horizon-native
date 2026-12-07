import SwiftUI

/// One component instance as HorizonUI's generative-UI views read it: its props, children, two-way values, actions
/// and checks. A renderer (HorizonA2UI's A2UI `Node`, an OpenUI element) adapts its node to this; the views in this
/// module never see the renderer's own types.
///
/// A protocol, not a struct of closures: the views hold it as `any HzNodeProps` (`HzNode`), so an adapter is one
/// small value (A2UI: the `Node` and the surface's catalogs) instead of some twenty closures allocated per component
/// per body evaluation, and the generic reads (`bound(_:as:)`) stay generic.
///
/// Reads happen in a view's `body`, so a renderer whose values are observable (A2UI's are `@Observable`) gets the
/// view updated when they change.
@MainActor
public protocol HzNodeProps {
    /// The component's id: unique among its siblings, the SwiftUI identity of children in lists.
    var id: String { get }
    /// The component's name (`Text`, `Button`, ...): containers style some children by kind.
    var type: String { get }

    // MARK: Scalars (literal or bound; nil when unset or of another type)

    /// A string prop. Numbers and booleans read as their text (`"3"`, `"true"`).
    func string(for key: String) -> String?
    /// A number prop (integers too).
    func double(for key: String) -> Double?
    /// An integer prop (whole numbers too).
    func int(for key: String) -> Int?
    func bool(for key: String) -> Bool?

    /// Any prop as JSON: scalars, lists and objects, literal or bound. Child references inside read as `null`.
    func json(_ key: String) -> HzJSON?

    // MARK: Two-way values

    /// Whether `key` is bound to the renderer's data model (inputs write there; literals keep local state).
    func isBound(_ key: String) -> Bool
    /// Writes `value` where `key` is bound; false when `key` is a literal or unset (nothing to write).
    @discardableResult
    func write(_ key: String, _ value: HzJSON) -> Bool
    /// The value bound to `key` when the binding holds a `Value` (`String`, `Double`, `Bool`, `[String]`), as a
    /// two-way binding (setting nil writes nothing); nil when `key` is not bound to a `Value`.
    func bound<Value: Sendable & Equatable>(_ key: String, as type: Value.Type) -> Binding<Value?>?

    // MARK: Children

    func child(for key: String) -> (any HzNodeProps)?
    func children(for key: String) -> [any HzNodeProps]
    /// The children under `key` that the renderer can draw; layout containers leave the others out so they take no
    /// spacing or `Spacer` slot.
    func renderedChildren(for key: String) -> [any HzNodeProps]
    /// The component a list item names in `field` (`items[index].content`, `tabs[index].child`): a child reference
    /// or a component id.
    func itemChild(_ key: String, field: String, index: Int) -> (any HzNodeProps)?
    /// This component drawn by the renderer (its view, plus the renderer's own wrapping such as accessibility).
    func render() -> AnyView

    // MARK: Actions

    /// Whether `key` holds an action (the views show the control that fires it only then).
    func hasAction(_ key: String) -> Bool
    /// Runs the action under `key` (a user gesture) if the component is valid. `attaching` is the item context of
    /// the event (`nodeId`, `findingId`, `text`, ...).
    func perform(_ key: String, attaching: [String: HzJSON])

    // MARK: Checks

    /// Whether no error-severity check fails.
    var isValid: Bool { get }
    /// The failing checks' messages.
    var validationErrors: [String] { get }

    // MARK: Accessibility

    /// The accessibility label the agent set explicitly (nil: the views infer one from what they show).
    var explicitAccessibilityLabel: String? { get }
    /// `content` as one accessibility element when the agent set a label or description (`.contain` for
    /// interactive groups, `.combine` for read-only content); unchanged otherwise.
    func accessibilityElement(_ content: AnyView, children: AccessibilityChildBehavior) -> AnyView
    /// `content` as the component's focusable control: it carries the explicit label (else `defaultLabel`) and
    /// description instead of the component's root.
    func accessibilityControl(_ content: AnyView, defaultLabel: String?) -> AnyView
    /// `content` reporting the text it shows (as it reads, without Markdown syntax) for live-region announcements.
    func accessibleText(_ content: AnyView, text: @escaping () -> String?) -> AnyView
}

/// A component as the views hold it.
typealias HzNode = any HzNodeProps

/// Builds a component's view from its props.
public typealias HzViewBuilder = @MainActor (any HzNodeProps) -> AnyView

extension HzNodeProps {
    /// `perform` without item context; `key` defaults to `action`.
    func perform(_ key: String = "action") { perform(key, attaching: [:]) }

    /// A two-way binding to the `Value` bound to `key`; constant `fallback` when `key` is not bound to a `Value`.
    func binding<Value: Sendable & Equatable>(for key: String, default fallback: Value) -> Binding<Value> {
        guard let bound = bound(key, as: Value.self) else { return .constant(fallback) }
        return Binding(get: { bound.wrappedValue ?? fallback }, set: { bound.wrappedValue = $0 })
    }
}

/// A child component, drawn by its renderer.
struct HzNodeView: View {
    let node: HzNode

    var body: some View { node.render() }
}

extension View {
    /// See `HzNodeProps.accessibilityElement(_:children:)`.
    func a2uiAccessibilityElement(for node: HzNode, children: AccessibilityChildBehavior) -> AnyView {
        node.accessibilityElement(AnyView(self), children: children)
    }

    /// See `HzNodeProps.accessibilityControl(_:defaultLabel:)`.
    func a2uiAccessibilityControl(for node: HzNode, defaultLabel: String? = nil) -> AnyView {
        node.accessibilityControl(AnyView(self), defaultLabel: defaultLabel)
    }

    /// See `HzNodeProps.accessibleText(_:text:)`.
    func a2uiAccessibleText(_ text: @autoclosure @escaping () -> String?, for node: HzNode) -> AnyView {
        node.accessibleText(AnyView(self), text: text)
    }
}
