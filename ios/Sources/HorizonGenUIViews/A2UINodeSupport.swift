import Foundation
import SwiftUI

// What the HorizonMobile and HorizonDesktop component views share: reading component props (options, tabs,
// selections, icon sources) and the Modal trigger plumbing. No drawing here.

/// One `ChoicePicker` option.
struct A2UIOption: Identifiable, Equatable {
    let label: String
    let value: String
    var id: String { value }
}

/// One `Tabs` entry: its title and the node it shows.
struct A2UITab: Identifiable {
    let index: Int
    let title: String
    let child: HzNode?
    var id: Int { index }
}

@MainActor
extension HzNodeProps {
    /// The `ChoicePicker` options (strings or `{label, value}` objects).
    var a2uiOptions: [A2UIOption] {
        json("options")?.arrayValue?.enumerated().map { index, item in
            if let string = item.stringValue { return A2UIOption(label: string, value: string) }
            let value = item["value"]?.stringValue ?? "\(index)"
            return A2UIOption(label: item["label"]?.stringValue ?? value, value: value)
        } ?? []
    }

    /// The `Tabs` entries.
    var a2uiTabs: [A2UITab] {
        json("tabs")?.arrayValue?.enumerated().map { index, item in
            A2UITab(index: index, title: item["title"]?.stringValue ?? "Tab \(index + 1)",
                    child: itemChild("tabs", field: "child", index: index))
        } ?? []
    }

    /// The first failing check's message, shown under inputs.
    var a2uiErrorMessage: String? { validationErrors.first }

    /// A `weight` (CSS flex-grow) set on a `Row` / `Column` child.
    var a2uiWeight: Double? { double(for: "weight") ?? int(for: "weight").map(Double.init) }
}

/// The selected values of a `ChoicePicker`: the bound `value` (a string list, or one string), else local state.
@MainActor
struct A2UIChoiceSelection {
    let node: HzNode
    let fallback: Binding<[String]>

    var isExclusive: Bool { (node.string(for: "variant") ?? "mutuallyExclusive") == "mutuallyExclusive" }

    var values: [String] {
        if let list = node.bound("value", as: [String].self) { return list.wrappedValue ?? fallback.wrappedValue }
        if let one = node.bound("value", as: String.self) {
            if let value = one.wrappedValue, !value.isEmpty { return [value] }
            return fallback.wrappedValue
        }
        if let value = node.string(for: "value"), !value.isEmpty { return [value] }
        return fallback.wrappedValue
    }

    func isSelected(_ value: String) -> Bool { values.contains(value) }

    /// Selects `value` (exclusive pickers) or toggles it (multiple selection).
    func toggle(_ value: String) {
        var next = values
        if isExclusive {
            next = [value]
        } else if let index = next.firstIndex(of: value) {
            next.remove(at: index)
        } else {
            next.append(value)
        }
        write(next)
    }

    func write(_ next: [String]) {
        if let list = node.bound("value", as: [String].self) {
            list.wrappedValue = next
        } else if let one = node.bound("value", as: String.self) {
            one.wrappedValue = next.first ?? ""
        } else {
            fallback.wrappedValue = next
        }
    }
}

/// What an `Icon` draws: a Basic Catalog name (Lucide outline from `icons.json`) or raw SVG path data.
enum A2UIIconSource: Equatable {
    case named(String)
    case svg(String)
    case none

    @MainActor
    init(node: HzNode) {
        if let name = node.json("name"), name.objectValue != nil,
           let path = (name["svgPath"] ?? name["path"])?.stringValue, !path.isEmpty {
            self = .svg(path)
        } else if let path = node.string(for: "svgPath"), !path.isEmpty {
            self = .svg(path)
        } else if let name = node.string(for: "name")?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !name.isEmpty {
            self = name.first == "M" || name.first == "m" ? .svg(name) : .named(name)
        } else {
            self = .none
        }
    }
}

// MARK: - Modal triggers

/// Opens the enclosing `Modal`, or nil outside a Modal's trigger. A `Button` in the trigger opens it after its
/// own action; any other trigger opens it on tap.
struct A2UIModalOpenKey: EnvironmentKey {
    static let defaultValue: (@MainActor () -> Void)? = nil
}

/// Set by a `Button` that opens the enclosing Modal itself, so the Modal adds no tap gesture of its own.
struct A2UIModalOpenHandledKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension EnvironmentValues {
    var a2uiModalOpen: (@MainActor () -> Void)? {
        get { self[A2UIModalOpenKey.self] }
        set { self[A2UIModalOpenKey.self] = newValue }
    }
}

/// The trigger of a `Modal`: renders `trigger` with the open action in the environment and opens on tap when no
/// button inside handles it.
struct A2UIModalTrigger: View {
    let trigger: HzNode
    let open: @MainActor () -> Void
    @State private var handledByButton = false

    var body: some View {
        HzNodeView(node: trigger)
            .environment(\.a2uiModalOpen, open)
            .onPreferenceChange(A2UIModalOpenHandledKey.self) { handled in
                MainActor.assumeIsolated { handledByButton = handled }
            }
            .modifier(TapToOpen(isEnabled: !handledByButton, open: open))
            .transformPreference(A2UIModalOpenHandledKey.self) { $0 = false }
    }

    private struct TapToOpen: ViewModifier {
        let isEnabled: Bool
        let open: @MainActor () -> Void

        func body(content: Content) -> some View {
            if isEnabled {
                content
                    .contentShape(Rectangle())
                    .simultaneousGesture(TapGesture().onEnded { open() })
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { open() }
            } else {
                content
            }
        }
    }
}

// MARK: - Markdown

/// The block structure of a `Text` value (A2UI 1.0 writes headings as Markdown `#` markers): headings, list items
/// and paragraphs, each with inline Markdown kept for `AttributedString`.
enum A2UIMarkdownBlock: Equatable {
    case heading(level: Int, text: String)
    case bullet(String)
    case numbered(String, String)
    case paragraph(String)

    static func parse(_ source: String) -> [A2UIMarkdownBlock] {
        var blocks: [A2UIMarkdownBlock] = []
        var paragraph: [String] = []
        func flush() {
            if !paragraph.isEmpty { blocks.append(.paragraph(paragraph.joined(separator: "\n"))) }
            paragraph = []
        }
        for rawLine in source.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { flush(); continue }
            let hashes = line.prefix(while: { $0 == "#" }).count
            if (1...5).contains(hashes), line.dropFirst(hashes).first == " " {
                flush()
                blocks.append(.heading(level: hashes, text: String(line.dropFirst(hashes + 1))))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flush()
                blocks.append(.bullet(String(line.dropFirst(2))))
            } else if let dot = line.firstIndex(of: "."), line[..<dot].allSatisfy(\.isNumber), !line[..<dot].isEmpty,
                      line[line.index(after: dot)...].first == " " {
                flush()
                blocks.append(.numbered(String(line[..<dot]), String(line[line.index(dot, offsetBy: 2)...])))
            } else {
                paragraph.append(line)
            }
        }
        flush()
        return blocks
    }

    /// Inline Markdown (bold, italic, code, links) as an attributed string; plain text if it does not parse.
    static func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

// MARK: - DateTimeInput values

/// `DateTimeInput` values are ISO 8601 strings: `yyyy-MM-dd` (date), `HH:mm` (time) or a full date-time.
enum A2UIDateValue {
    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = format
        return formatter
    }

    static func parse(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        if let date = ISO8601DateFormatter().date(from: value) { return date }
        for format in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd", "HH:mm:ss", "HH:mm"] {
            if let date = formatter(format).date(from: value) { return date }
        }
        return nil
    }

    static func format(_ date: Date, enableDate: Bool, enableTime: Bool) -> String {
        switch (enableDate, enableTime) {
        case (true, false): return formatter("yyyy-MM-dd").string(from: date)
        case (false, true): return formatter("HH:mm").string(from: date)
        default: return formatter("yyyy-MM-dd'T'HH:mm:ss").string(from: date)
        }
    }
}

@MainActor
extension HzNodeProps {
    /// The `DateTimeInput` value as a `Date` binding that writes the ISO string back to the data model.
    func a2uiDateBinding(fallback: Binding<Date>) -> Binding<Date> {
        let enableDate = bool(for: "enableDate") ?? false
        let enableTime = bool(for: "enableTime") ?? false
        return Binding(
            get: { A2UIDateValue.parse(self.string(for: "value")) ?? fallback.wrappedValue },
            set: { date in
                fallback.wrappedValue = date
                self.bound("value", as: String.self)?.wrappedValue =
                    A2UIDateValue.format(date, enableDate: enableDate || !enableTime, enableTime: enableTime)
            })
    }

    /// The `Slider` range and step (`steps` intervals between `min` and `max`).
    var a2uiSliderRange: (range: ClosedRange<Double>, step: Double?) {
        let low = double(for: "min") ?? 0
        let high = max(double(for: "max") ?? 100, low)
        guard let steps = int(for: "steps"), steps > 0, high > low else { return (low...high, nil) }
        return (low...high, (high - low) / Double(steps))
    }
}

extension A2UIDateValue {
    /// The value as the user reads it (locale date and/or time).
    static func display(_ date: Date, enableDate: Bool, enableTime: Bool) -> String {
        date.formatted(date: enableDate ? .abbreviated : .omitted, time: enableTime ? .shortened : .omitted)
    }
}
