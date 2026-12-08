#if os(macOS)
import HorizonDesktop
import SwiftUI

// The 18 A2UI Basic Catalog components drawn with HorizonDesktop (web density). Where the desktop kit has no
// counterpart yet, the closest Horizon look stands in; `DesktopViews.basicSubstitutes` lists those.

private typealias T = HzDesktopTokens

@MainActor
enum DesktopViews {
    static let basic: [String: HzViewBuilder] = [
        "Text": { AnyView(DesktopText(node: $0)) },
        "Image": { AnyView(DesktopImage(node: $0)) },
        "Icon": { AnyView(DesktopIcon(node: $0)) },
        "Row": { node in
            DesktopStack.handles(node, axis: .horizontal) ? AnyView(DesktopStack(node: node, axis: .horizontal))
                : AnyView(DesktopGapStack(node: node, axis: .horizontal))
        },
        "Column": { node in
            DesktopStack.handles(node, axis: .vertical) ? AnyView(DesktopStack(node: node, axis: .vertical))
                : AnyView(DesktopGapStack(node: node, axis: .vertical))
        },
        "List": { AnyView(DesktopList(node: $0)) },
        "Card": { AnyView(DesktopCard(node: $0)) },
        "Tabs": { AnyView(DesktopTabs(node: $0)) },
        "Modal": { AnyView(DesktopModal(node: $0)) },
        "Divider": { AnyView(DesktopDivider(node: $0)) },
        "Button": { AnyView(DesktopButton(node: $0)) },
        "TextField": { AnyView(DesktopTextField(node: $0)) },
        "CheckBox": { AnyView(DesktopCheckBox(node: $0)) },
        "ChoicePicker": { AnyView(DesktopChoicePicker(node: $0)) },
        "Slider": { AnyView(DesktopSlider(node: $0)) },
        "DateTimeInput": { AnyView(DesktopDateTimeInput(node: $0)) },
    ]

    static let basicSubstitutes: [String: String] = [
        "Image": "AsyncImage in a Horizon card frame (no HorizonDesktop image view)",
        "Video": "the A2UI SwiftUI renderer's Video in a Horizon card frame",
        "AudioPlayer": "the A2UI SwiftUI renderer's AudioPlayer in a Horizon card frame",
        "Modal": "an HzDialogPanel in a window sheet",
        "TextField": "HzTextField / HzTextArea; `obscured` is a SecureField in HzFieldWell",
        "DateTimeInput": "a SwiftUI DatePicker (field style) in HzFormField (no HorizonDesktop date picker)",
    ]
}

struct DesktopText: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let text = node.string(for: "text") ?? ""
        Group {
            switch node.string(for: "variant") ?? "body" {
            case "caption":
                Text(A2UIMarkdownBlock.inline(text)).hzFont(HzDesktopTextStyle(hz.type.sm))
                    .foregroundStyle(theme.colors.fgMuted)
            case let variant where variant.count == 2 && variant.hasPrefix("h"):
                // A2UI 0.9 heading variants; 1.0 writes `#` markers, which HzMarkdown draws.
                HzMarkdown(String(repeating: "#", count: Int(variant.dropFirst()) ?? 1) + " " + text)
            default:
                HzMarkdown(text)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .a2uiAccessibleText(text, for: node)
        .a2uiAccessibilityElement(for: node, children: .combine)
    }
}

struct DesktopImage: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let variant = node.string(for: "variant") ?? "mediumFeature"
        let size = A2UIImageSize(variant: variant)
        let shape = RoundedRectangle(cornerRadius: variant == "avatar" ? size.height / 2 : size.radius(card: hz.radius.card))
        AsyncImage(url: URL(string: node.string(for: "url") ?? "")) { phase in
            if let image = phase.image {
                A2UIImageFit(image: image, fit: node.string(for: "fit"))
            } else {
                theme.colors.well
            }
        }
        .frame(width: size.width, height: size.height)
        .frame(maxWidth: size.width == nil ? .infinity : nil)
        .clipShape(shape)
        .accessibilityLabel(node.string(for: "description") ?? "")
    }
}

struct DesktopIcon: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        A2UIIconView(source: A2UIIconSource(node: node), size: hz(16), strokeWidth: 1.6)
            .foregroundStyle(theme.colors.fg)
            .accessibilityHidden(node.explicitAccessibilityLabel == nil)
    }
}

struct DesktopMediaFrame<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HzCard(padding: .none) { content }
    }
}

/// `Card`: HzCard with the HorizonUI props: `title` / `description` and the `actions` component in the title row,
/// the `footer` component under a hairline, `padding`, `elevation`, `interactive` cards that fire `onClick`.
struct DesktopCard: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let padding = node.string(for: "padding").flatMap(HzCardPadding.init(rawValue:)) ?? .md
        let elevation = node.int(for: "elevation").flatMap(HzElevation.init(rawValue:)) ?? .card
        let title = node.string(for: "title")
        let description = node.string(for: "description")
        let interactive = node.bool(for: "interactive") ?? false
        let action = { node.perform("onClick") }
        // HzCard draws its title row whenever it has an actions slot, so the slot is passed only when set.
        Group {
            if let actions = node.child(for: "actions") {
                HzCard(title: title, description: description, elevation: elevation, interactive: interactive,
                       padding: padding, action: action) {
                    content(padding)
                } actions: {
                    HzNodeView(node: actions)
                }
            } else {
                HzCard(title: title, description: description, elevation: elevation, interactive: interactive,
                       padding: padding, action: action) {
                    content(padding)
                }
            }
        }
        .disabled(node.bool(for: "disabled") ?? false)
        .a2uiAccessibilityElement(for: node, children: .contain)
    }

    private func content(_ padding: HzCardPadding) -> some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            if let child = node.child(for: "child") { HzNodeView(node: child) }
            if let footer = node.child(for: "footer") { footerView(footer, padding: padding) }
        }
    }

    /// HzCard's footer treatment (a hairline across the card, the card's padding around it) for a component.
    private func footerView(_ footer: HzNode, padding: HzCardPadding) -> some View {
        HzNodeView(node: footer)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, padding == .lg ? hz(T.Space.s16) : hz(T.Space.s12))
            .padding(.bottom, padding == .none ? hz(T.Space.s16) : 0)
            .padding(.horizontal, padding == .none ? hz(T.Space.s16) : hz(padding.inset))
            .overlay(alignment: .top) { theme.colors.line.frame(height: 1) }
            .padding(.horizontal, -hz(padding.inset))
            .padding(.top, hz(T.Space.s4))
    }
}

/// `A2UIListView` 8 apart at the UI scale.
struct DesktopList: View {
    let node: HzNode
    @Environment(\.hzDesktopMetrics) private var hz

    var body: some View { A2UIListView(node: node, spacing: hz(T.Space.s8)) }
}

/// `A2UIStack` with its gap at the UI scale.
struct DesktopGapStack: View {
    let node: HzNode
    let axis: Axis
    @Environment(\.hzDesktopMetrics) private var hz

    var body: some View { A2UIStack(node: node, axis: axis, spacing: hz(DesktopStack.gap(node))) }
}

private extension HzCardPadding {
    var inset: CGFloat {
        switch self {
        case .none: return 0
        case .sm: return T.Space.s12
        case .md: return T.Space.s16
        case .lg: return T.Space.s24
        }
    }
}

struct DesktopTabs: View {
    let node: HzNode
    @State private var selection = "0"

    var body: some View {
        let tabs = node.a2uiTabs
        HzTabs(items: tabs.map { HzTabItem(String($0.index), $0.title) }, selection: $selection,
               variant: node.string(for: "variant").flatMap(HzTabsVariant.init(rawValue:)) ?? .underline,
               size: node.string(for: "size").flatMap(HzTabsSize.init(rawValue:)) ?? .md) {
            ForEach(tabs) { tab in
                HzTabPanel(String(tab.index)) {
                    if let child = tab.child { HzNodeView(node: child) }
                }
            }
        }
    }
}

struct DesktopModal: View {
    let node: HzNode
    @State private var isPresented = false

    var body: some View {
        Group {
            if let trigger = node.child(for: "trigger") {
                A2UIModalTrigger(trigger: trigger) { isPresented = true }
            }
        }
        .sheet(isPresented: $isPresented) {
            HzDialogPanel(onClose: { isPresented = false }) {
                if let content = node.child(for: "content") {
                    HzNodeView(node: content).environment(\.a2uiModalOpen, nil)
                }
            }
        }
    }
}

/// `Divider`: a 1pt hairline; `label` splits it around caps text; `dashed` draws a dashed line-strong rule.
struct DesktopDivider: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        if node.string(for: "axis") == "vertical" {
            theme.colors.line.frame(width: 1).frame(maxHeight: .infinity)
        } else if let label = node.string(for: "label"), !label.isEmpty {
            HStack(spacing: hz(T.Space.s12)) {
                theme.colors.line.frame(height: 1)
                Text(label)
                    .hzFont(HzDesktopTextStyle(hz.type.xs, tracking: T.Typography.Tracking.wide, uppercase: true))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .fixedSize()
                theme.colors.line.frame(height: 1)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement()
            .accessibilityLabel(label)
        } else if node.string(for: "variant") == "dashed" {
            Line()
                .stroke(theme.colors.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .frame(height: 1)
                .frame(maxWidth: .infinity)
        } else {
            theme.colors.line.frame(height: 1).frame(maxWidth: .infinity)
        }
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

/// `Button`: HzButton titled by `label` or a Text child, with the HorizonUI `variant`, `size`, `loading`, `leading`
/// icon, `fullWidth` and `disabled`. Any other child (an Icon, a Row) is drawn inside the same control shape.
struct DesktopButton: View {
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @Environment(\.a2uiModalOpen) private var modalOpen
    @Environment(\.hzDesktopTheme) private var theme

    static func variant(_ node: HzNode) -> HzButtonVariant {
        switch node.string(for: "variant") {
        case "borderless": return .ghost
        case "default", nil: return .secondary
        case let name?: return HzButtonVariant(rawValue: name) ?? .secondary
        }
    }

    static func title(_ node: HzNode) -> String? {
        if let label = node.string(for: "label"), !label.isEmpty { return label }
        if let child = node.child(for: "child"), child.type == "Text" { return child.string(for: "text") }
        return nil
    }

    /// The HzButton a titled Button node draws (nil for a Button whose child is not text).
    static func hzButton(_ node: HzNode, extra: @escaping () -> Void = {}) -> HzButton? {
        guard let title = title(node) else { return nil }
        let action = { node.perform(); extra() }
        let size = DesktopProps.size(node.string(for: "size"))
        let loading = node.bool(for: "loading") ?? false
        let fullWidth = node.bool(for: "fullWidth") ?? false
        let leading = node.string(for: "leading")
        if let leading, DesktopProps.icon(leading) == nil {
            return HzButton(title, variant: variant(node), size: size, isLoading: loading, fullWidth: fullWidth,
                            action: action, leading: { DesktopGlyph(name: leading, size: 14) },
                            trailing: { EmptyView() })
        }
        return HzButton(title, variant: variant(node), size: size, isLoading: loading, fullWidth: fullWidth,
                        leading: DesktopProps.icon(leading), action: action)
    }

    var body: some View {
        let child = node.child(for: "child")
        let variant = Self.variant(node)
        let disabled = !node.isValid || (node.bool(for: "disabled") ?? false)
        Group {
            if let button = Self.hzButton(node, extra: { modalOpen?() }) {
                button.disabled(disabled)
            } else {
                // Any other child (an Icon, a Row of icon and text) inside the same control shape.
                Button(action: press) {
                    Group { if let child { HzNodeView(node: child) } }
                        .foregroundStyle(variant == .primary ? theme.colors.onInk : theme.colors.fg)
                        .padding(.horizontal, hz(child?.type == "Icon" ? 7 : 12))
                        .frame(minWidth: sizes.controlMd, minHeight: sizes.controlMd)
                        .background {
                            let shape = RoundedRectangle(cornerRadius: hz.radius.control)
                            if variant == .primary {
                                shape.fill(theme.colors.ink)
                            } else if variant == .secondary {
                                Color.clear.hzSurface(.raised, in: shape)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(disabled)
            }
        }
        .preference(key: A2UIModalOpenHandledKey.self, value: modalOpen != nil)
    }

    private func press() {
        node.perform()
        modalOpen?()
    }
}

/// `TextField`: HzTextField / HzTextArea with the HorizonUI `size`, `mono`, `clearable`, `leading` icon and
/// `disabled`. Inside a HorizonUI `FormField` (no label, no failing check) it takes the field's validation.
struct DesktopTextField: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @State private var local: String?
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let label = node.string(for: "label")
        let error = node.a2uiErrorMessage
        Group {
            if label != nil || error != nil {
                HzFormField(label, message: error, validation: error == nil ? .none : .error) { field(error: error) }
            } else {
                field(error: nil)
            }
        }
        .disabled(node.a2uiDisabled)
        .a2uiAccessibilityControl(for: node, defaultLabel: label)
    }

    @ViewBuilder
    private func field(error: String?) -> some View {
        let placeholder = node.string(for: "placeholder") ?? ""
        let text = node.a2uiText("value", local: $local)
        let validation: HzValidation? = error == nil ? nil : .error
        let size = DesktopProps.size(node.string(for: "size"))
        let mono = node.bool(for: "mono") ?? false
        switch node.string(for: "variant") ?? "shortText" {
        case "longText":
            HzTextArea(placeholder, text: text, mono: mono, validation: validation,
                       accessibilityLabel: node.string(for: "label"))
        case "obscured":
            HzFieldWell(size: size, interaction: HzInteraction(), validation: validation ?? .none) {
                Group {
                    if isStatic {
                        Text(text.wrappedValue.isEmpty ? placeholder
                             : String(repeating: "•", count: text.wrappedValue.count))
                            .foregroundStyle(text.wrappedValue.isEmpty ? theme.colors.fgSubtle : theme.colors.fg)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        SecureField(placeholder, text: text).textFieldStyle(.plain)
                    }
                }
                .hzFont(HzDesktopTextStyle(hz.type.md))
            }
            .frame(idealWidth: A2UIFlexRow.inputBasis(), maxWidth: .infinity)
        default:
            HzTextField(placeholder, text: text, size: size, validation: validation,
                        leading: DesktopProps.icon(node.string(for: "leading")),
                        clearable: node.bool(for: "clearable") ?? false,
                        mono: mono || node.string(for: "variant") == "number")
                .frame(idealWidth: A2UIFlexRow.inputBasis(
                    leading: node.string(for: "leading") != nil,
                    clear: node.bool(for: "clearable") == true && !text.wrappedValue.isEmpty),
                       maxWidth: .infinity)
        }
    }
}

/// `CheckBox`: HzCheckbox with the HorizonUI `description` and `disabled`.
struct DesktopCheckBox: View {
    let node: HzNode
    @State private var local: Bool?

    var body: some View {
        DesktopCheckField(node: node) {
            HzCheckbox(node.string(for: "label"), isOn: node.a2uiBool("value", local: $local),
                       description: node.string(for: "description"))
        }
        .disabled(node.a2uiDisabled)
    }
}

/// `ChoicePicker`: small HzToggleButtons for chips, else HzRadioGroup (one of many) or an HzCheckbox list (many); a
/// filter field above when `filterable`.
struct DesktopChoicePicker: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @State private var fallback: [String] = []
    @State private var filter = ""

    var body: some View {
        let selection = A2UIChoiceSelection(node: node, fallback: $fallback)
        let options = node.a2uiOptions.filter { filter.isEmpty || $0.label.localizedCaseInsensitiveContains(filter) }
        let error = node.a2uiErrorMessage
        HzFormField(node.string(for: "label"), message: error, validation: error == nil ? .none : .error) {
            VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
                if node.bool(for: "filterable") == true {
                    HzTextField("Filter", text: $filter, size: .sm, leading: .search, clearable: true)
                }
                if node.string(for: "displayStyle") == "chips" {
                    A2UIFlowLayout(spacing: hz(T.Space.s8)) {
                        ForEach(options) { option in
                            HzToggleButton(option.label, isOn: Binding(get: { selection.isSelected(option.value) },
                                                                       set: { _ in selection.toggle(option.value) }),
                                           size: .sm)
                        }
                    }
                } else if selection.isExclusive {
                    HzRadioGroup(options.map { HzRadioOption($0.value, label: $0.label) },
                                 selection: Binding(get: { selection.values.first },
                                                    set: { if let value = $0 { selection.write([value]) } }),
                                 label: node.string(for: "label"))
                } else {
                    ForEach(options) { option in
                        HzCheckbox(option.label, isOn: Binding(get: { selection.isSelected(option.value) },
                                                               set: { _ in selection.toggle(option.value) }))
                    }
                }
            }
        }
        .disabled(node.a2uiDisabled)
    }
}

/// `Slider`: HzSlider with the HorizonUI `showValue`, `marks`, `tone` and `disabled`.
struct DesktopSlider: View {
    let node: HzNode
    @State private var local: Double?

    var body: some View {
        let (range, step) = node.a2uiSliderRange
        let error = node.a2uiErrorMessage
        HzFormField(node.string(for: "label"), message: error, validation: error == nil ? .none : .error) {
            HzSlider(value: node.a2uiNumber("value", local: $local, default: range.lowerBound), in: range,
                     step: step ?? (range.upperBound - range.lowerBound) / 100,
                     showValue: node.bool(for: "showValue") ?? true,
                     format: { A2UISliderValue.format($0, step: step) },
                     marks: DesktopProps.numbers(node.json("marks")),
                     tone: node.string(for: "tone").flatMap(HzSliderTone.init(rawValue:)) ?? .accent,
                     accessibilityLabel: node.string(for: "label"))
        }
        .disabled(node.a2uiDisabled)
    }
}

/// An HzFieldWell showing the value and a calendar glyph; clicking it opens the graphical picker in a popover.
struct DesktopDateTimeInput: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @State private var fallback = Date()
    @State private var isPresented = false
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let enableDate = node.bool(for: "enableDate") ?? false
        let enableTime = node.bool(for: "enableTime") ?? false
        let components: DatePickerComponents = enableDate && enableTime ? [.date, .hourAndMinute]
            : enableTime ? [.hourAndMinute] : [.date]
        let label = node.string(for: "label")
        let error = node.a2uiErrorMessage
        let value = A2UIDateValue.parse(node.string(for: "value"))
        HzFormField(label, message: error, validation: error == nil ? .none : .error) {
            Button { isPresented = true } label: {
                HzFieldWell(interaction: HzInteraction(isFocused: isPresented),
                            validation: error == nil ? .none : .error) {
                    HStack(spacing: hz(T.Space.s8)) {
                        Text(value.map { A2UIDateValue.display($0, enableDate: enableDate || !enableTime,
                                                               enableTime: enableTime) } ?? "Select")
                            .foregroundStyle(value == nil ? theme.colors.fgSubtle : theme.colors.fg)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        A2UIIconView(source: .named(enableDate || !enableTime ? "calendarToday" : "event"),
                                     size: hz(14), strokeWidth: 1.6)
                            .foregroundStyle(theme.colors.fgMuted)
                    }
                    .hzFont(HzDesktopTextStyle(hz.type.md))
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label ?? "")
            .popover(isPresented: $isPresented, arrowEdge: .bottom) {
                DatePicker(label ?? "", selection: node.a2uiDateBinding(fallback: $fallback),
                           in: A2UIDateValue.range(node), displayedComponents: components)
                    .labelsHidden()
                    .datePickerStyle(.graphical)
                    .tint(theme.colors.accent)
                    .padding(hz(T.Space.s12))
            }
        }
    }
}
#endif
