#if os(macOS)
import HorizonCore
import SwiftUI

/// What a search field shows and does that tests can reach (web `SearchField`, and the dashboard's "button in
/// disguise" read-only field).
public enum HzSearchFieldLogic {
    /// The shortcut keycaps show while the field is empty and not loading.
    public static func showsShortcut(text: String, loading: Bool, shortcut: [String]) -> Bool {
        text.isEmpty && !loading && !shortcut.isEmpty
    }

    /// What a click on a read-only search field opens it with: an empty query.
    public static let clickQuery = ""

    /// What a key press on a read-only search field opens it with: Return opens it empty, a printable character
    /// (not a space) opens it with that character as the query; anything else (or with ⌘, ⌃ or ⌥ held) does not
    /// open it. Focus alone never opens it, so Escape stays closed.
    public static func openQuery(for characters: String, isReturn: Bool, modifiers: EventModifiers) -> String? {
        if !modifiers.isDisjoint(with: [.command, .control, .option]) { return nil }
        if isReturn { return "" }
        guard characters.count == 1, let c = characters.first, c != " ",
              !c.isNewline, c.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }),
              // Arrow, function and other special keys arrive as private-use characters.
              c.unicodeScalars.allSatisfy({ !(0xF700...0xF8FF).contains($0.value) }) else { return nil }
        return characters
    }
}

/// Search input (web `SearchField`): an `HzTextField` with a magnifier, a clear button while filled, the `shortcut`
/// keycaps while empty, and a 14pt spinner (subtle) while `loading`. `shape: .pill` is the web's
/// `className="rounded-full"` (Compose `shape = CircleShape`); `state` sets a static look (mocks and still renders).
///
/// `readOnly` makes it a button in disguise (the web's `readOnly` field with `onClick` / `onKeyDown`): the same
/// well and placeholder, focusable, and `onOpen` runs with the query to start from: "" on a click or Return, the
/// typed character when a printable key is pressed (`HzSearchFieldLogic.openQuery`). Focus alone does nothing.
public struct HzSearchField: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let placeholder: String
    let text: Binding<String>?
    let shortcut: [String]
    let loading: Bool
    let size: HzControlSize
    let state: HzControlState?
    let shape: HzFieldShape
    let onSubmit: () -> Void
    let onOpen: ((String) -> Void)?

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.hzDesktopSizes) private var sizes
    @FocusState private var focused: Bool

    /// An editable search field.
    public init(_ placeholder: String = "Search", text: Binding<String>, shortcut: [String] = [],
                loading: Bool = false, size: HzControlSize = .md, state: HzControlState? = nil,
                shape: HzFieldShape = .field, onSubmit: @escaping () -> Void = {}) {
        self.placeholder = placeholder
        self.text = text
        self.shortcut = shortcut
        self.loading = loading
        self.size = size
        self.state = state
        self.shape = shape
        self.onSubmit = onSubmit
        self.onOpen = nil
    }

    /// A read-only search field that opens something else (a command palette) with the query to start from.
    public init(_ placeholder: String = "Search", readOnly onOpen: @escaping (String) -> Void,
                shortcut: [String] = [], size: HzControlSize = .md, shape: HzFieldShape = .field) {
        self.placeholder = placeholder
        self.text = nil
        self.shortcut = shortcut
        self.loading = false
        self.size = size
        self.state = nil
        self.shape = shape
        self.onSubmit = {}
        self.onOpen = onOpen
    }

    public var body: some View {
        if let text {
            HzTextField(placeholder, text: text, size: size, state: state, leading: .search, clearable: true,
                        shape: shape, onSubmit: onSubmit) {
                trailing(text.wrappedValue)
            }
        } else if let onOpen {
            readOnlyField(onOpen)
        }
    }

    @ViewBuilder private func trailing(_ value: String) -> some View {
        if loading {
            HzSpinner(size: 14).foregroundStyle(theme.colors.fgSubtle)
        } else if HzSearchFieldLogic.showsShortcut(text: value, loading: loading, shortcut: shortcut) {
            HzKbd(shortcut).hzAuditTag("search.shortcut")
        }
    }

    private func readOnlyField(_ onOpen: @escaping (String) -> Void) -> some View {
        HzHoverable(cursor: .text) { hover in
            let interaction = HzInteraction(isHovered: hover.isHovered, isFocused: focused && enabled,
                                            isEnabled: hover.isEnabled)
            HzFieldWell(size: size, interaction: interaction, shape: shape) {
                HzIconView(.search, size: 16).foregroundStyle(theme.colors.fgSubtle)
                    .hzAuditTag("field.leading")
                Text(placeholder)
                    .hzFont(HzDesktopTextStyle(hz.type.md))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .hzAuditTag("field.text")
                trailing("")
            }
            .contentShape(Rectangle())
            .hzAuditTag("field", radius: shape.radius(hz.radius.field, height: HzFieldWell<EmptyView>.height(size, sizes)))
        }
        .focusable(enabled, interactions: .edit)
        .focused($focused)
        .hzFocusScopeItem($focused, isField: true, isEnabled: enabled)
        .focusEffectDisabled()
        .onTapGesture {
            guard enabled else { return }
            focused = true
            onOpen(HzSearchFieldLogic.clickQuery)
        }
        .onKeyPress(phases: .down) { press in
            guard let query = HzSearchFieldLogic.openQuery(for: press.characters, isReturn: press.key == .return,
                                                           modifiers: press.modifiers) else { return .ignored }
            onOpen(query)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(placeholder)
        .accessibilityAddTraits(.isSearchField)
        .accessibilityAction { onOpen(HzSearchFieldLogic.clickQuery) }
    }
}
#endif
