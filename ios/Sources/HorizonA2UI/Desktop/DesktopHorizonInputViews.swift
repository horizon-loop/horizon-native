#if os(macOS)
import A2UICore
import A2UISwiftUI
import AppKit
import HorizonCore
import HorizonDesktop
import JSONSchema
import SwiftUI
import UniformTypeIdentifiers

// HorizonUI inputs: FormField, TextArea, NumberField, RadioGroup, Switch, Select, TagInput, FileDrop. Each writes
// the user's value to its bound path; a literal value keeps the user's edits locally.

private typealias T = HzDesktopTokens

/// `FormField`: HzFormField (label, hint, message, validation, required, orientation) around its child.
struct DesktopFormField: View {
    let node: Node

    var body: some View {
        HzFormField(node.string(for: "label"), hint: node.string(for: "hint"), message: node.string(for: "message"),
                    validation: node.string(for: "validation").flatMap(HzValidation.init(rawValue:)) ?? .none,
                    isRequired: node.bool(for: "required") ?? false,
                    orientation: node.string(for: "orientation") == "horizontal" ? .horizontal : .vertical) {
            if let child = node.child(for: "child") { ComponentNodeView(node: child) }
        }
        .a2uiAccessibilityElement(for: node, children: .contain)
    }
}

/// `TextArea`: HzTextArea; `autoGrow` off pins it to `minRows`.
struct DesktopTextArea: View {
    let node: Node
    @State private var local: String?

    var body: some View {
        let minRows = node.int(for: "minRows") ?? 3
        let maxRows = node.bool(for: "autoGrow") == false ? minRows : max(node.int(for: "maxRows") ?? 12, minRows)
        HzTextArea(node.string(for: "placeholder") ?? "", text: node.a2uiText("value", local: $local),
                   minRows: minRows, maxRows: maxRows, mono: node.bool(for: "mono") ?? false)
            .disabled(node.a2uiDisabled)
            .a2uiAccessibilityControl(for: node)
    }
}

/// `NumberField`: HzTextField with the unit and stacked stepper chevrons; Return commits the typed value, the
/// chevrons step; values clamp to `min` / `max` (web defaults 0 and 100).
struct DesktopNumberField: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @State private var local: Double?
    @State private var draft: String?
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let low = node.double(for: "min") ?? 0
        let high = max(node.double(for: "max") ?? 100, low)
        let step = node.double(for: "step") ?? 1
        let value = node.a2uiNumber("value", local: $local, default: low)
        let clamp = { (number: Double) -> Double in
            let decimals = Self.decimals(step)
            let factor = pow(10, Double(decimals))
            return min(high, max(low, (number * factor).rounded() / factor))
        }
        let text = Binding(get: { draft ?? Self.format(value.wrappedValue, step: step) }, set: { draft = $0 })
        HzTextField("", text: text, size: DesktopProps.size(node.string(for: "size")), mono: node.bool(for: "mono") ?? false,
                    onSubmit: {
                        if let typed = draft.flatMap({ Double($0.trimmingCharacters(in: .whitespaces)) }) {
                            value.wrappedValue = clamp(typed)
                        }
                        draft = nil
                    }) {
            if let unit = node.string(for: "unit") {
                Text(unit).hzFont(HzDesktopTextStyle(hz.type.sm)).foregroundStyle(theme.colors.fgSubtle).fixedSize()
            }
            VStack(spacing: 0) {
                chevron(.chevronUp, label: "Increase", enabled: value.wrappedValue < high) {
                    draft = nil
                    value.wrappedValue = clamp(value.wrappedValue + step)
                }
                chevron(.chevronDown, label: "Decrease", enabled: value.wrappedValue > low) {
                    draft = nil
                    value.wrappedValue = clamp(value.wrappedValue - step)
                }
            }
            .padding(.trailing, -hz(T.Space.s6))
        }
        .disabled(node.a2uiDisabled)
        .accessibilityValue(Self.format(value.wrappedValue, step: step))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value.wrappedValue = clamp(value.wrappedValue + step)
            case .decrement: value.wrappedValue = clamp(value.wrappedValue - step)
            @unknown default: break
            }
        }
    }

    private func chevron(_ icon: HzIcon, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        HzPressable(isEnabled: enabled, focusable: false, action: action) { interaction in
            HzIconView(icon, size: 12)
                .foregroundStyle(interaction.isHovered ? theme.colors.fg : theme.colors.fgSubtle)
                .frame(width: hz(20), height: hz(14))
                .background(RoundedRectangle(cornerRadius: hz.radius.chip)
                    .fill(interaction.isHovered ? theme.colors.hover : .clear))
                .opacity(enabled ? 1 : 0.45)
        }
        .accessibilityLabel(label)
    }

    static func decimals(_ number: Double) -> Int {
        let text = String(number)
        guard let dot = text.firstIndex(of: "."), text[text.index(after: dot)...] != "0" else { return 0 }
        return text.distance(from: dot, to: text.endIndex) - 1
    }

    static func format(_ value: Double, step: Double) -> String {
        let decimals = decimals(step)
        return decimals == 0 && value.rounded() == value ? String(Int(value)) : String(format: "%.\(max(decimals, 1))f", value)
    }
}

/// `Switch`: HzSwitch.
struct DesktopSwitch: View {
    let node: Node
    @State private var local: Bool?

    var body: some View {
        HzSwitch(node.string(for: "label"), isOn: node.a2uiBool("checked", local: $local),
                 size: node.string(for: "size") == "sm" ? .sm : .md)
            .disabled(node.a2uiDisabled)
    }
}

/// `Select`: HzSelect with each option's icon, description, disabled flag and group.
struct DesktopSelect: View {
    let node: Node
    @State private var local: String?

    var body: some View {
        let options = node.a2uiItems("options").map { option in
            HzSelectOption(option["value"]?.stringValue ?? "", label: option["label"]?.stringValue ?? "",
                           icon: DesktopProps.icon(option["icon"]?.stringValue),
                           description: option["description"]?.stringValue,
                           isDisabled: option["disabled"]?.boolValue ?? false, group: option["group"]?.stringValue)
        }
        HzSelect(options, selection: node.a2uiText("value", local: $local),
                 placeholder: node.string(for: "placeholder") ?? "", size: DesktopProps.size(node.string(for: "size")),
                 accessibilityLabel: node.explicitAccessibilityAttributes?.label)
            .disabled(node.a2uiDisabled)
    }
}

/// `RadioGroup`: HzRadioGroup (vertical, or wrapping when `orientation` is horizontal); choosing writes `value`.
struct DesktopRadioGroup: View {
    let node: Node
    @State private var local: String?

    var body: some View {
        let options = node.a2uiItems("options").map { option in
            let value = option["value"]?.stringValue ?? ""
            return HzRadioOption(value, label: option["label"]?.stringValue ?? value,
                                 description: option["description"]?.stringValue,
                                 isDisabled: option["disabled"]?.boolValue ?? false)
        }
        HzRadioGroup(options, selection: node.a2uiText("value", local: $local),
                     orientation: node.string(for: "orientation") == "horizontal" ? .horizontal : .vertical,
                     label: node.explicitAccessibilityAttributes?.label)
            .disabled(node.a2uiDisabled)
    }
}

/// `TagInput`: removable tags and a bare text field in a sunken well; Return or comma adds, Delete on an empty
/// field removes the last tag. While focused, the unused suggestions show under it as small buttons.
struct DesktopTagInput: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @State private var local: [String]?
    @State private var text = ""
    @FocusState private var focused: Bool
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.hzFieldValidation) private var formValidation

    var body: some View {
        let tags = node.a2uiStrings("value", local: $local)
        let max = node.int(for: "max")
        let disabled = node.a2uiDisabled
        let full = max.map { tags.wrappedValue.count >= $0 } ?? false
        let taken = { (tag: String) in tags.wrappedValue.contains { $0.caseInsensitiveCompare(tag) == .orderedSame } }
        let query = text.trimmingCharacters(in: .whitespaces).lowercased()
        let offered = full || disabled ? [] : DesktopProps.strings(node.a2uiJSON("suggestions"))
            .filter { !taken($0) && (query.isEmpty || $0.lowercased().contains(query)) }
        let add = { (raw: String) in
            let tag = raw.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: ","))
            text = ""
            if !tag.isEmpty, !full, !taken(tag) { tags.wrappedValue.append(tag) }
        }
        let shape = RoundedRectangle(cornerRadius: hz.radius.field)
        VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
            A2UIFlowLayout(spacing: hz(T.Space.s6)) {
                ForEach(tags.wrappedValue, id: \.self) { tag in
                    DesktopTagChip(label: tag, onRemove: disabled ? nil : { tags.wrappedValue.removeAll { $0 == tag } })
                }
                input(placeholder: tags.wrappedValue.isEmpty ? (node.string(for: "placeholder") ?? "Add tag…") : "",
                      add: add, removeLast: { if !tags.wrappedValue.isEmpty { tags.wrappedValue.removeLast() } })
            }
            .padding(.horizontal, hz(T.Space.s12))
            .padding(.vertical, hz(T.Space.s6))
            .frame(maxWidth: .infinity, minHeight: T.Size.field, alignment: .leading)
            .hzBoxShadow(wellShadows, fill: .color(focused ? theme.colors.surface : theme.colors.well), in: shape)
            .contentShape(shape)
            .onTapGesture { focused = true }
            .hzDisabledLook(disabled)
            if focused, !offered.isEmpty {
                A2UIFlowLayout(spacing: hz(T.Space.s6)) {
                    ForEach(offered, id: \.self) { suggestion in
                        HzButton(suggestion, variant: .soft, size: .sm, leading: .plus) { add(suggestion) }
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(node.explicitAccessibilityAttributes?.label ?? "Tags")
    }

    private var wellShadows: [HzShadowLayer] {
        var shadows = focused ? theme.shadows.focus : theme.shadows.well
        let ring: Color? = switch formValidation {
        case .none: nil
        case .error: theme.colors.danger
        case .warning: theme.colors.warning
        case .success: theme.colors.success
        }
        if let ring { shadows.insert(theme.ring(ring, width: 2), at: 0) }
        return shadows
    }

    @ViewBuilder
    private func input(placeholder: String, add: @escaping (String) -> Void, removeLast: @escaping () -> Void) -> some View {
        let style = HzDesktopTextStyle(hz.type.md)
        if isStatic {
            Text(placeholder).hzFont(style).foregroundStyle(theme.colors.fgSubtle).frame(minWidth: hz(64), alignment: .leading)
        } else {
            TextField("", text: $text, prompt: Text(placeholder).foregroundColor(theme.colors.fgSubtle))
                .textFieldStyle(.plain)
                .font(style.font)
                .focused($focused)
                .focusEffectDisabled()
                .frame(minWidth: hz(64), maxWidth: hz(200))
                .onSubmit { add(text); focused = true }
                .onChange(of: text) { _, new in if new.hasSuffix(",") { add(new) } }
                .onKeyPress(.delete) {
                    guard text.isEmpty else { return .ignored }
                    removeLast()
                    return .handled
                }
        }
    }
}

/// `FileDrop`: a dashed drop zone (idle, dragging, uploading with an accent progress line, done, error). Dropping
/// files or clicking to browse fires `onFiles` with the files' names, sizes and types attached as `files`.
struct DesktopFileDrop: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @State private var targeted = false
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic

    var body: some View {
        let status = node.string(for: "status") ?? "idle"
        let disabled = node.a2uiDisabled
        let locked = disabled || status == "uploading"
        let shown = targeted && status == "idle" && !disabled ? "dragging" : status
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        Button { if !locked { browse() } } label: {
            VStack(spacing: hz(T.Space.s4)) {
                HzIconView(shown == "done" ? .success : shown == "error" ? .error : .upload, size: 20)
                    .foregroundStyle(iconColor(shown))
                if let title = node.string(for: "title") {
                    Text(title).hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.medium))
                        .foregroundStyle(theme.colors.fg)
                }
                if let hint = node.string(for: "hint") {
                    Text(hint).hzFont(HzDesktopTextStyle(hz.type.sm)).foregroundStyle(theme.colors.fgSubtle)
                }
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, hz(T.Space.s16))
            .padding(.vertical, hz(T.Space.s24))
            .frame(maxWidth: .infinity)
            .background(fill(shown))
            .overlay(alignment: .bottom) {
                if shown == "uploading" {
                    GeometryReader { proxy in
                        let progress = min(100, max(0, node.double(for: "progress") ?? 0)) / 100
                        ZStack(alignment: .leading) {
                            theme.colors.lineSoft
                            theme.colors.accent.frame(width: proxy.size.width * progress)
                        }
                    }
                    .frame(height: hz(2))
                }
            }
            .clipShape(shape)
            .overlay(shape.inset(by: 0.5).stroke(border(shown), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .hzDisabledLook(disabled)
        .hzCursor(locked ? .arrow : .pointer)
        .modifier(FileDropTarget(isActive: !isStatic, locked: locked, targeted: $targeted, send: send))
        .accessibilityLabel(node.string(for: "title") ?? "Upload files")
    }

    /// The drop target (a platform view, so not under static rendering).
    private struct FileDropTarget: ViewModifier {
        let isActive: Bool
        let locked: Bool
        @Binding var targeted: Bool
        let send: ([URL]) -> Void

        func body(content: Content) -> some View {
            if isActive {
                content.dropDestination(for: URL.self) { urls, _ in
                    guard !locked else { return false }
                    send(urls)
                    return true
                } isTargeted: { targeted = $0 }
            } else {
                content
            }
        }
    }

    private func browse() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = node.bool(for: "multiple") ?? false
        panel.canChooseDirectories = false
        let accept = (node.string(for: "accept") ?? "").split(separator: ",")
            .compactMap { Self.type(String($0).trimmingCharacters(in: .whitespaces)) }
        if !accept.isEmpty { panel.allowedContentTypes = accept }
        if panel.runModal() == .OK { send(panel.urls) }
    }

    /// An `accept` entry (`.png`, `image/png`, `image/*`) as a content type.
    private static func type(_ entry: String) -> UTType? {
        if entry.hasPrefix(".") { return UTType(filenameExtension: String(entry.dropFirst())) }
        if entry.hasSuffix("/*") {
            switch entry.dropLast(2) {
            case "image": return .image
            case "video": return .movie
            case "audio": return .audio
            case "text": return .text
            default: return nil
            }
        }
        return UTType(mimeType: entry)
    }

    private func send(_ urls: [URL]) {
        let chosen = (node.bool(for: "multiple") ?? false) ? urls : Array(urls.prefix(1))
        guard !chosen.isEmpty else { return }
        let files: [JSONValue] = chosen.map { url in
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let type = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? ""
            return .object(["name": .string(url.lastPathComponent), "size": .integer(size), "type": .string(type)])
        }
        node.a2uiPerform("onFiles", attaching: ["files": .array(files)])
    }

    private func fill(_ status: String) -> Color {
        switch status {
        case "dragging": return theme.colors.accentTint
        case "uploading": return theme.colors.inset
        case "done": return theme.colors.successTint
        case "error": return theme.colors.dangerTint
        default: return .clear
        }
    }

    private func border(_ status: String) -> Color {
        switch status {
        case "dragging": return theme.colors.accent
        case "done": return theme.colors.success
        case "error": return theme.colors.danger
        default: return theme.colors.lineStrong
        }
    }

    private func iconColor(_ status: String) -> Color {
        switch status {
        case "dragging": return theme.colors.accent
        case "done": return theme.colors.successFg
        case "error": return theme.colors.dangerFg
        default: return theme.colors.fgSubtle
        }
    }
}
#endif
