#if os(iOS)
import A2UICore
import A2UISwiftUI
import HorizonMobile
import JSONSchema
import SwiftUI
import UniformTypeIdentifiers

// HorizonUI form inputs on the phone: TextArea, NumberField, Checkbox, RadioGroup, Switch, Select, TagInput,
// FileDrop. Each writes the user's value to its bound path.

/// `TextArea`: the sunken r14 well, `minRows`…`maxRows` lines tall (fixed at `minRows` unless `autoGrow`).
struct MobileTextArea: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic

    var body: some View {
        let text = node.binding(for: "value", default: "")
        let placeholder = node.string(for: "placeholder") ?? ""
        let minRows = max(node.int(for: "minRows") ?? node.double(for: "minRows").map(Int.init) ?? 3, 1)
        let maxRows = max(node.int(for: "maxRows") ?? node.double(for: "maxRows").map(Int.init) ?? 8, minRows)
        let rows = node.bool(for: "autoGrow") == false ? minRows...minRows : minRows...maxRows
        let disabled = node.a2uiDisabled
        Group {
            if isStatic {
                Text(text.wrappedValue.isEmpty ? placeholder : text.wrappedValue)
                    .foregroundStyle(text.wrappedValue.isEmpty ? theme.colors.muted : theme.colors.fg)
                    .lineLimit(rows.upperBound)
            } else {
                TextField(placeholder, text: text, axis: .vertical).lineLimit(rows).tint(theme.colors.accent)
            }
        }
        .hzFont(node.bool(for: "mono") == true ? hz.type.code : hz.type.body)
        .foregroundStyle(theme.colors.fg)
        .frame(maxWidth: .infinity, minHeight: 22 * CGFloat(minRows), alignment: .topLeading)
        .padding(.vertical, hz(15))
        .modifier(MobileFieldWell())
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
        .a2uiAccessibilityControl(for: node, defaultLabel: placeholder)
    }
}

/// `NumberField`: a sunken well with the number (and its unit) between − and + keys (44pt each); the keys step by
/// `step` within `min`…`max`.
struct MobileNumberField: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic

    var body: some View {
        let value = node.binding(for: "value", default: node.double(for: "min") ?? 0)
        let step = node.double(for: "step") ?? 1
        let low = node.double(for: "min") ?? -.infinity
        let high = node.double(for: "max") ?? .infinity
        let disabled = node.a2uiDisabled
        let font = node.bool(for: "mono") == true ? hz.type.codeLarge : hz.type.bodyStrong
        HStack(spacing: 0) {
            key(.minus, label: "Decrease", enabled: value.wrappedValue - step >= low) {
                value.wrappedValue = max(low, value.wrappedValue - step)
            }
            HStack(spacing: hz(6)) {
                if isStatic {
                    Text(MobileFormat.number(value.wrappedValue))
                } else {
                    TextField("", value: value, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .fixedSize()
                        .tint(theme.colors.accent)
                }
                if let unit = node.string(for: "unit") {
                    Text(unit).foregroundStyle(theme.colors.muted)
                }
            }
            .hzFont(font)
            .foregroundStyle(theme.colors.fg)
            .frame(maxWidth: .infinity)
            key(.plus, label: "Increase", enabled: value.wrappedValue + step <= high) {
                value.wrappedValue = min(high, value.wrappedValue + step)
            }
        }
        .padding(.horizontal, hz(4))
        .frame(height: node.string(for: "size") == "sm" ? hz.size.fieldPill : hz.size.field)
        .hzDepth(theme.depths.sunken, in: RoundedRectangle(cornerRadius: hz.radius.field, style: .circular))
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(node.string(for: "unit") ?? "Number")
        .accessibilityValue(MobileFormat.number(value.wrappedValue))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value.wrappedValue = min(high, value.wrappedValue + step)
            case .decrement: value.wrappedValue = max(low, value.wrappedValue - step)
            @unknown default: break
            }
        }
    }

    private enum Key { case minus, plus }

    private func key(_ key: Key, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            MobileNamedIcon(name: key == .minus ? "Minus" : "Plus")
                .foregroundStyle(theme.colors.fg)
                .frame(width: hz.size.minTarget, height: hz.size.minTarget)
        }
        .buttonStyle(HzPressStyle(shape: Circle()))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

/// A 22pt check box: the sunken well ringed in the muted colour (the well alone vanishes on a dark card), ink with a
/// check when on.
struct MobileCheckMark: View {
    @Environment(\.hzMetrics) private var hz
    let isOn: Bool
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz(7), style: .circular)
        HzIconView(.check, size: hz.size.iconXSmall)
            .foregroundStyle(theme.colors.onInk)
            .opacity(isOn ? 1 : 0)
            .frame(width: hz(22), height: hz(22))
            .background { HzDepthPaint(depth: isOn ? theme.depths.ink : theme.depths.sunken, shape: shape) }
            .overlay { if !isOn { shape.strokeBorder(theme.colors.muted.opacity(0.6), lineWidth: 1.5) } }
    }
}

/// `Switch`: the 56pt setting row with `HzSwitch`; the whole row toggles it.
struct MobileSwitchRow: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let isOn = node.binding(for: "checked", default: false)
        let label = node.string(for: "label") ?? ""
        let disabled = node.a2uiDisabled
        HStack(spacing: hz.space.md) {
            Text(label).hzFont(hz.type.bodyStrong).foregroundStyle(theme.colors.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
            HzSwitch(isOn: isOn)
        }
        .frame(minHeight: hz.size.row)
        .contentShape(Rectangle())
        .onTapGesture { if !disabled { isOn.wrappedValue.toggle() } }
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityRepresentation { Toggle(label, isOn: isOn) }
    }
}

/// `RadioGroup`: a row group with a check on the chosen row (vertical), or `HzChip`s (horizontal).
struct MobileRadioGroup: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var fallback = ""
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let options = node.a2uiList("options")
        let current = node.string(for: "value") ?? fallback
        let disabled = node.a2uiDisabled
        Group {
            if node.string(for: "orientation") == "horizontal" {
                A2UIFlowLayout(spacing: hz.space.sm) {
                    ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                        let value = option.a2uiString("value") ?? ""
                        HzChip(option.a2uiString("label") ?? value, isOn: value == current) { choose(value) }
                            .disabled(option.a2uiBool("disabled"))
                            .opacity(option.a2uiBool("disabled") ? 0.5 : 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                MobileRowGroup {
                    ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                        let value = option.a2uiString("value") ?? ""
                        HzRow(option.a2uiString("label") ?? value, subtitle: option.a2uiString("description"),
                              action: { choose(value) }) {
                            if value == current {
                                HzIconView(.check, size: hz.size.iconSmall).foregroundStyle(theme.colors.accent)
                            }
                        }
                        .disabled(option.a2uiBool("disabled"))
                        .opacity(option.a2uiBool("disabled") ? 0.5 : 1)
                        .accessibilityAddTraits(value == current ? .isSelected : [])
                    }
                }
            }
        }
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
    }

    private func choose(_ value: String) {
        fallback = value
        node.a2uiWrite("value", .string(value))
    }
}

/// `Select`: a sunken field showing the choice; tapping it opens a Horizon sheet with the options as rows (grouped,
/// with icons and descriptions).
struct MobileSelect: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var fallback = ""
    @State private var isPresented = false
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let options = node.a2uiList("options")
        let current = node.string(for: "value") ?? fallback
        let chosen = options.first { $0.a2uiString("value") == current }
        let disabled = node.a2uiDisabled
        Button { isPresented = true } label: {
            HStack(spacing: hz(10)) {
                if let icon = chosen?.a2uiString("icon") {
                    MobileNamedIcon(name: icon).foregroundStyle(theme.colors.muted)
                }
                Text(chosen?.a2uiString("label") ?? node.string(for: "placeholder") ?? "Select")
                    .hzFont(hz.type.body)
                    .foregroundStyle(chosen == nil ? theme.colors.muted : theme.colors.fg)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MobileNamedIcon(name: "ChevronsUpDown").foregroundStyle(theme.colors.muted)
            }
            .modifier(MobileFieldWell(pill: node.string(for: "size") == "sm"))
            .contentShape(Rectangle())
        }
        .buttonStyle(HzPressStyle(shape: RoundedRectangle(cornerRadius: hz.radius.field), scales: false))
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
        .accessibilityValue(chosen?.a2uiString("label") ?? "")
        .hzSheet(isPresented: $isPresented) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(groups(options), id: \.name) { group in
                    if !group.name.isEmpty { HzSectionLabel(group.name, top: hz.space.sm) }
                    MobileRowGroup(separatorInset: group.items.contains { $0.a2uiString("icon") != nil } ? 60 : 16) {
                        ForEach(Array(group.items.enumerated()), id: \.offset) { _, option in
                            row(option, current: current)
                        }
                    }
                }
            }
            .padding(.bottom, hz.space.sm)
            .environment(\.mobileCardInset, nil)
        }
    }

    private func row(_ option: JSONValue, current: String) -> some View {
        let value = option.a2uiString("value") ?? ""
        return HzRow(action: {
            fallback = value
            node.a2uiWrite("value", .string(value))
            isPresented = false
        }) {
            HStack(spacing: hz(12)) {
                if let icon = option.a2uiString("icon") { MobileLead(icon: icon) }
                HzRowText(option.a2uiString("label") ?? value, subtitle: option.a2uiString("description"))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if value == current {
                    HzIconView(.check, size: hz.size.iconSmall).foregroundStyle(theme.colors.accent)
                }
            }
        }
        .disabled(option.a2uiBool("disabled"))
        .opacity(option.a2uiBool("disabled") ? 0.5 : 1)
        .accessibilityAddTraits(value == current ? .isSelected : [])
    }

    private struct OptionGroup: Hashable {
        let name: String
        let items: [JSONValue]
    }

    private func groups(_ options: [JSONValue]) -> [OptionGroup] {
        var order: [String] = []
        var items: [String: [JSONValue]] = [:]
        for option in options {
            let name = option.a2uiString("group") ?? ""
            if items[name] == nil { order.append(name) }
            items[name, default: []].append(option)
        }
        return order.map { OptionGroup(name: $0, items: items[$0] ?? []) }
    }
}

/// A removable chip (the `HzChip` 36pt pill, hover fill) whose remove key keeps a 44pt target.
struct MobileRemovableChip: View {
    @Environment(\.hzMetrics) private var hz
    let title: String
    var dot: Color? = nil
    var icon: String? = nil
    let onRemove: (() -> Void)?
    @Environment(\.hzTheme) private var theme

    var body: some View {
        HStack(spacing: hz(6)) {
            if let dot { Circle().fill(dot).frame(width: hz.size.dot, height: hz.size.dot) }
            if let icon { MobileNamedIcon(name: icon, size: hz.size.iconXSmall).foregroundStyle(theme.colors.muted) }
            Text(title).hzFont(hz.type.chip).foregroundStyle(theme.colors.fg).lineLimit(1)
            if let onRemove {
                Button(action: onRemove) {
                    HzIconView(.x, size: hz(14)).foregroundStyle(theme.colors.muted)
                        .frame(width: hz(24), height: hz.size.chip)
                        .contentShape(Rectangle().inset(by: -10))
                }
                .buttonStyle(.plain)
                .padding(.trailing, hz(-8))
                .accessibilityLabel("Remove \(title)")
            }
        }
        .padding(.horizontal, hz(14))
        .frame(height: hz.size.chip)
        .background(Capsule().fill(theme.colors.hover))
        .fixedSize()
    }
}

/// `TagInput`: the tags as removable chips and a field in a sunken well; unused suggestions follow as `HzChip`s.
struct MobileTagInput: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var draft = ""
    @State private var fallback: [String] = []
    @Environment(\.hzTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic

    var body: some View {
        let tags = node.a2uiJSON("value")?.arrayValue?.compactMap(\.stringValue) ?? fallback
        let limit = node.int(for: "max") ?? node.double(for: "max").map(Int.init)
        let full = limit.map { tags.count >= $0 } ?? false
        let suggestions = node.a2uiStrings("suggestions").filter { !tags.contains($0) }
        let disabled = node.a2uiDisabled
        VStack(alignment: .leading, spacing: hz.space.sm) {
            A2UIFlowLayout(spacing: hz.space.sm) {
                ForEach(tags, id: \.self) { tag in
                    MobileRemovableChip(title: tag, onRemove: disabled ? nil : { write(tags.filter { $0 != tag }) })
                }
                if !full { field(tags) }
            }
            .padding(hz.space.sm)
            .frame(maxWidth: .infinity, minHeight: hz.size.field, alignment: .leading)
            .hzDepth(theme.depths.sunken, in: RoundedRectangle(cornerRadius: hz.radius.field, style: .circular))
            if !suggestions.isEmpty, !full {
                A2UIFlowLayout(spacing: hz.space.sm) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        HzChip("+ \(suggestion)") { write(tags + [suggestion]) }
                    }
                }
            }
        }
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
    }

    @ViewBuilder private func field(_ tags: [String]) -> some View {
        let placeholder = node.string(for: "placeholder") ?? "Add"
        Group {
            if isStatic {
                Text(placeholder).foregroundStyle(theme.colors.muted)
            } else {
                TextField(placeholder, text: $draft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit {
                        let tag = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !tag.isEmpty, !tags.contains(tag) { write(tags + [tag]) }
                        draft = ""
                    }
                    .tint(theme.colors.accent)
                    .frame(minWidth: hz(120))
            }
        }
        .hzFont(hz.type.body)
        .foregroundStyle(theme.colors.fg)
        .padding(.horizontal, hz.space.sm)
        .frame(height: hz.size.chip)
    }

    private func write(_ tags: [String]) {
        fallback = tags
        node.a2uiWrite("value", .array(tags.map(JSONValue.string)))
    }
}

/// `FileDrop`: a dashed r16 zone with the upload tile, title and hint, and a Choose files button that opens the
/// document picker; the picked files go to `onFiles` as `files` (name, size, type). Uploading shows the bar.
struct MobileFileDrop: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var isPicking = false
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let status = node.string(for: "status") ?? "idle"
        let disabled = node.a2uiDisabled || status == "uploading"
        let tone: HzTone = status == "error" ? .risk : status == "done" ? .ok : status == "dragging" ? .accent : .neutral
        let shape = RoundedRectangle(cornerRadius: hz.radius.card, style: .circular)
        VStack(spacing: hz.space.md) {
            MobileLead(icon: status == "done" ? "Check" : status == "error" ? "Error" : "Upload", tone: tone, large: true)
            VStack(spacing: hz(2)) {
                Text(node.string(for: "title") ?? (node.bool(for: "multiple") == true ? "Add files" : "Add a file"))
                    .hzFont(hz.type.headline).foregroundStyle(theme.colors.fg)
                if let hint = node.string(for: "hint") ?? node.string(for: "accept") { MobileCaption(text: hint) }
            }
            .multilineTextAlignment(.center)
            if status == "uploading" {
                MobileProgressTrack(fraction: node.double(for: "progress").map { $0 / 100 }, color: theme.colors.accent)
                    .padding(.horizontal, hz.space.xxl)
            } else {
                HzButton("Choose files", variant: .secondary, size: .small) { isPicking = true }
                    .disabled(disabled)
            }
        }
        .padding(hz.space.xxl)
        .frame(maxWidth: .infinity)
        .background(shape.fill(theme.tone(tone).tint.opacity(tone == .neutral ? 0.5 : 1)))
        .overlay(shape.strokeBorder(status == "dragging" ? theme.colors.accent : theme.colors.hair,
                                    style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
        .opacity(node.a2uiDisabled ? 0.5 : 1)
        .fileImporter(isPresented: $isPicking, allowedContentTypes: contentTypes,
                      allowsMultipleSelection: node.bool(for: "multiple") == true) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            node.a2uiPerform("onFiles", attaching: ["files": .array(urls.map(Self.describe))])
        }
        .accessibilityElement(children: .contain)
    }

    /// `accept` (".png,image/*,application/pdf") as content types; anything when empty.
    private var contentTypes: [UTType] {
        let types = (node.string(for: "accept") ?? "").split(separator: ",").compactMap { item -> UTType? in
            let entry = item.trimmingCharacters(in: .whitespaces)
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
        return types.isEmpty ? [.item] : types
    }

    private static func describe(_ url: URL) -> JSONValue {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentTypeKey])
        return .object([
            "name": .string(url.lastPathComponent),
            "size": .integer(values?.fileSize ?? 0),
            "type": .string(values?.contentType?.preferredMIMEType ?? "application/octet-stream"),
        ])
    }
}
#endif
