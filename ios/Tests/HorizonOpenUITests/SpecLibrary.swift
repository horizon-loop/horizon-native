#if OpenUI
import OpenUI
import SwiftUI

// OpenUI's spec 1.0 test library (spec-1.0/library.json: root Stack, twelve components, `@Upper`, `@CopyToClipboard`)
// as typed components, for the interaction cases. Only Form, Input and Button do anything (the reference runner's
// test renderers); the others draw their children so the controls inside them mount.

/// The press and typing handlers of the drawn Buttons and Inputs, by statement id.
@MainActor
enum SpecRegistry {
    static var clicks: [String: @MainActor () -> Void] = [:]
    static var inputs: [String: @MainActor (String) -> Void] = [:]
}

enum SpecLibrary {
    static let library = OpenUILibrary(
        root: SpecStack.self,
        components: [SpecStack.self, SpecCard.self, SpecText.self, SpecTag.self, SpecMetric.self, SpecButton.self,
                     SpecForm.self, SpecInput.self, SpecSelect.self, SpecSelectItem.self, SpecTable.self, SpecCol.self],
        functions: [Upper.self],
        actions: [CopyToClipboard.self])
}

/// A vertical or horizontal stack
@OpenUIName("Stack")
@OpenUIComponent
struct SpecStack: View {
    var children: OpenUIChildren
    var direction: Direction?
    var body: some View { VStack { children } }

    enum Direction: String, OpenUIChoice {
        case row, column
    }
}

/// A card with a title
@OpenUIName("Card")
@OpenUIComponent
struct SpecCard: View {
    var title: String
    var children: OpenUIChildren?
    var body: some View {
        VStack {
            Text(title)
            if let children { children }
        }
    }
}

/// Some text
@OpenUIName("Text")
@OpenUIComponent
struct SpecText: View {
    var text: String
    var variant: Variant?
    var body: some View { Text(text) }

    enum Variant: String, OpenUIChoice {
        case body, heading
    }
}

/// A colored tag
@OpenUIName("Tag")
@OpenUIComponent
struct SpecTag: View {
    var text: String
    var color: TagColor?
    var body: some View { Text(text) }

    enum TagColor: String, OpenUIChoice {
        case gray, green, red
    }
}

/// A labelled number
@OpenUIName("Metric")
@OpenUIComponent
struct SpecMetric: View {
    var label: String
    var value: Double
    var body: some View { Text("\(label) \(value)") }
}

/// A clickable button
@OpenUIName("Button")
@OpenUIComponent
struct SpecButton: View {
    var label: String
    var action: OpenUIActionPlan?
    var variant: Variant?
    var share: OpenUIActionPlan?
    @Environment(\.openUITrigger) private var trigger
    @Environment(\.openUIStatementId) private var statementId

    var body: some View {
        // react-lang `triggerAction(label, formName, action)`: no form validation, the label when there is no action.
        let _ = statementId.map { id in
            SpecRegistry.clicks[id] = { [trigger, label, action] in trigger(label, action, validateForm: false) }
        }
        Text(label)
    }

    enum Variant: String, OpenUIChoice {
        case primary, secondary
    }
}

/// A form
@OpenUIName("Form")
@OpenUIComponent
struct SpecForm: View {
    var name: String
    var children: OpenUIChildren
    var body: some View { OpenUIForm(name) { _ in children } }
}

/// A text field
@OpenUIName("Input")
@OpenUIComponent
struct SpecInput: View {
    var name: String
    var placeholder: String?
    @OpenUIBinding var value: String?
    var rules: OpenUIRules?
    @Environment(\.openUIStatementId) private var statementId

    var body: some View {
        // A bound `$variable` takes the typed text; otherwise the form field under `name` does.
        OpenUIFormField(name, value: $value, rules: rules) { field in
            let _ = statementId.map { id in SpecRegistry.inputs[id] = { field.value = $0 } }
            Text(field.value ?? "")
        }
    }
}

/// A dropdown
@OpenUIName("Select")
@OpenUIComponent
struct SpecSelect: View {
    var name: String
    var items: OpenUIChildren
    @OpenUIBinding var value: String?
    var body: some View { VStack { items } }
}

/// One dropdown option
@OpenUIName("SelectItem")
@OpenUIComponent
struct SpecSelectItem: View {
    var value: String
    var label: String
    var body: some View { Text(label) }
}

/// A table
@OpenUIName("Table")
@OpenUIComponent
struct SpecTable: View {
    var columns: OpenUIChildren
    var body: some View { HStack { columns } }
}

/// A table column
@OpenUIName("Col")
@OpenUIComponent
struct SpecCol: View {
    var label: String
    var data: [OpenUIValue]?
    var body: some View { Text(label) }
}

/// The text in upper case
@OpenUIFunction
struct Upper {
    var text: String
    func callAsFunction() -> String { text.uppercased() }
}

/// Copies text to the clipboard
@OpenUIAction
struct CopyToClipboard {
    var text: String
}
#endif
