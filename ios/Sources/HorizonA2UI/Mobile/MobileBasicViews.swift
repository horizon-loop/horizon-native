#if os(iOS)
import A2UICore
import A2UISwiftUI
import BasicCatalogSwiftUI
import HorizonMobile
import SwiftUI

// The 18 A2UI Basic Catalog components drawn with HorizonMobile (phone scale). Where the phone kit has no
// counterpart yet, the closest Horizon look stands in; `MobileViews.substitutes` lists those.

@MainActor
enum MobileViews {
    static let basic: [String: ComponentViewBuilder] = [
        "Text": { AnyView(MobileText(node: $0)) },
        "Image": { AnyView(MobileImage(node: $0)) },
        "Icon": { AnyView(MobileIcon(node: $0)) },
        "Video": { node in AnyView(MobileMediaFrame { A2UIVideo(node: node) }) },
        "AudioPlayer": { node in AnyView(MobileMediaFrame { A2UIAudioPlayer(node: node) }) },
        "Row": { AnyView(MobileRow(node: $0)) },
        "Column": { AnyView(MobileGapColumn(node: $0)) },
        "List": { AnyView(MobileList(node: $0)) },
        "Card": { AnyView(MobileCard(node: $0)) },
        "Tabs": { AnyView(MobileTabs(node: $0)) },
        "Modal": { AnyView(MobileModal(node: $0)) },
        "Divider": { AnyView(MobileDivider(node: $0)) },
        "Button": { AnyView(MobileButton(node: $0)) },
        "TextField": { AnyView(MobileTextField(node: $0)) },
        "CheckBox": { AnyView(MobileCheckBox(node: $0)) },
        "ChoicePicker": { AnyView(MobileChoicePicker(node: $0)) },
        "Slider": { AnyView(MobileSlider(node: $0)) },
        "DateTimeInput": { AnyView(MobileDateTimeInput(node: $0)) },
    ]

    static let basicSubstitutes: [String: String] = [
        "Image": "AsyncImage in a Horizon card frame (no HorizonMobile image view)",
        "Video": "the A2UI SwiftUI renderer's Video in a Horizon card frame",
        "AudioPlayer": "the A2UI SwiftUI renderer's AudioPlayer in a Horizon card frame",
        "Tabs": "HzSegmented over the selected tab's content (the phone's in-content tabs); underline: text tabs over a hairline",
        "Modal": "hzSheet (Horizon bottom sheet)",
        "CheckBox": "a 56pt row with a 22pt sunken box that turns ink with a check (HorizonMobile has no checkbox)",
        "ChoicePicker": "HzChip (chips) or a HzListGroup of rows with a check mark (checkbox style)",
        "Slider": "the phone slider drawn from the kit's depths: sunken track, accent fill, raised knob (no HorizonMobile slider)",
        "DateTimeInput": "a raised value pill in a Horizon row opening an hzSheet with the graphical DatePicker",
        "Card": "HzCard (flat: elevation is not drawn, the phone keeps one raised tray per screen) with the HorizonUI header and footer",
        "Row": "the shared Row layout on the gap scale; a row of buttons becomes the phone's shared button bar, a row that does not fit stacks, `wrap` flows",
        "Column": "the shared Column layout on the gap scale (web steps of 4pt)",
    ]
}

/// Field label (footnote, muted) and the first failing check (caption, risk) around an input.
struct MobileFieldFrame<Content: View>: View {
    @Environment(\.hzMetrics) private var hz
    let label: String?
    let error: String?
    @ViewBuilder let content: Content
    @Environment(\.hzTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: hz.space.sm) {
            if let label, !label.isEmpty {
                Text(label).hzFont(hz.type.footnote).foregroundStyle(theme.colors.muted)
                    .accessibilityHidden(true)
            }
            content
            if let error {
                Text(error).hzFont(hz.type.caption).foregroundStyle(theme.colors.risk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension A2UIMarkdownBlock {
    /// Inline Markdown set in a phone type style the way the Compose renderer and the web set it: `**strong**` at
    /// SemiBold (at least; SwiftUI's own bold would take Geist Bold, 700, and set wider), `` `code` `` in Geist Mono
    /// at the code size (13) rather than SwiftUI's monospaced body size. `*emphasis*` stays as SwiftUI draws it:
    /// upright, since the kit bundles no Geist italic.
    static func inline(_ text: String, style: HzTypeStyle, metrics hz: HzMetrics = .regular) -> AttributedString {
        var string = inline(text)
        let runs = string.runs[\.inlinePresentationIntent].compactMap { intent, range in intent.map { ($0, range) } }
        for (intent, range) in runs {
            if intent.contains(.code) {
                string[range].swiftUI.font = hz.type.code.font
            } else if intent.contains(.stronglyEmphasized) {
                string[range].swiftUI.font = style.weighted(max(style.weight, 600)).font
            } else {
                continue
            }
            let rest = intent.subtracting([.code, .stronglyEmphasized])
            string[range].inlinePresentationIntent = rest.isEmpty ? nil : rest
        }
        return string
    }
}

struct MobileText: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let text = node.string(for: "text") ?? ""
        Group {
            switch node.string(for: "variant") ?? "body" {
            case "caption":
                Text(A2UIMarkdownBlock.inline(text, style: hz.type.caption, metrics: hz))
                    .hzFont(hz.type.caption)
                    .foregroundStyle(theme.colors.muted)
            // A2UI 0.9 heading variants (1.0 writes them as Markdown `#` markers).
            case "h1", "h2", "h3", "h4", "h5":
                heading(level: Int(node.string(for: "variant")!.dropFirst()) ?? 1, text: text)
            default:
                VStack(alignment: .leading, spacing: hz.space.sm) {
                    ForEach(Array(A2UIMarkdownBlock.parse(text).enumerated()), id: \.offset) { _, block in
                        self.block(block)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .a2uiAccessibleText(text)
        .a2uiAccessibilityElement(for: node, children: .combine)
    }

    @ViewBuilder private func block(_ block: A2UIMarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text): heading(level: level, text: text)
        case .paragraph(let text):
            Text(A2UIMarkdownBlock.inline(text, style: hz.type.body, metrics: hz)).hzFont(hz.type.body)
                .foregroundStyle(theme.colors.fg)
        case .bullet(let text): listItem("•", text)
        case .numbered(let number, let text): listItem("\(number).", text)
        }
    }

    private func heading(level: Int, text: String) -> some View {
        let style = level <= 1 ? hz.type.title
            : level == 2 ? hz.type.navTitle : hz.type.headline
        return Text(A2UIMarkdownBlock.inline(text, style: style, metrics: hz)).hzFont(style).foregroundStyle(theme.colors.fg)
            .accessibilityAddTraits(.isHeader)
    }

    private func listItem(_ marker: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: hz.space.sm) {
            Text(marker).hzFont(hz.type.body).foregroundStyle(theme.colors.muted)
            Text(A2UIMarkdownBlock.inline(text, style: hz.type.body, metrics: hz)).hzFont(hz.type.body)
                .foregroundStyle(theme.colors.fg)
        }
    }
}

struct MobileImage: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let variant = node.string(for: "variant") ?? "mediumFeature"
        let size = A2UIImageSize(variant: variant)
        let shape = RoundedRectangle(cornerRadius: variant == "avatar" ? size.height / 2 : size.radius(card: hz.radius.card),
                                     style: .circular)
        AsyncImage(url: URL(string: node.string(for: "url") ?? "")) { phase in
            if let image = phase.image {
                A2UIImageFit(image: image, fit: node.string(for: "fit"))
            } else {
                theme.sunkenFill
            }
        }
        .frame(width: size.width, height: size.height)
        .frame(maxWidth: size.width == nil ? .infinity : nil)
        .clipShape(shape)
        .accessibilityLabel(node.string(for: "description") ?? "")
    }
}

struct MobileIcon: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        A2UIIconView(source: A2UIIconSource(node: node), size: hz.size.icon,
                     strokeWidth: HzTokens.Size.strokeWidth)
            .foregroundStyle(theme.colors.fg)
            .accessibilityHidden(node.explicitAccessibilityAttributes?.label == nil)
    }
}

/// `Row` on the phone, `gap` on the 4pt step scale: a row made only of buttons is the shared button bar (equal
/// full-width pills, or stacked with the primary first); `wrap` flows onto new lines; a row without weighted children
/// that does not fit on one line stacks.
struct MobileRow: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.a2uiCatalogs) private var catalogs
    @Environment(\.a2uiDefaultCatalogID) private var defaultCatalogID

    var body: some View {
        let children = node.renderedChildren(for: "children", in: catalogs, defaultCatalogID: defaultCatalogID)
        let gap = hz(node.a2uiGap(default: 2))
        if children.count > 1, children.allSatisfy({ $0.type == "Button" }) {
            MobileButtonBar(buttons: children)
                .a2uiAccessibilityElement(for: node, children: .contain)
        } else if node.bool(for: "wrap") == true {
            A2UIFlowLayout(spacing: gap) { ForEach(children) { ComponentNodeView(node: $0) } }
                .frame(maxWidth: .infinity, alignment: .leading)
                .a2uiAccessibilityElement(for: node, children: .contain)
        } else if children.contains(where: { $0.a2uiWeight != nil }) {
            A2UIStack(node: node, axis: .horizontal, spacing: gap)
        } else {
            ViewThatFits(in: .horizontal) {
                A2UIStack(node: node, axis: .horizontal, spacing: gap)
                VStack(alignment: .leading, spacing: max(gap, hz.space.sm)) {
                    ForEach(children) { ComponentNodeView(node: $0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .a2uiAccessibilityElement(for: node, children: .contain)
            }
        }
    }
}

struct MobileMediaFrame<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HzCard(padding: 0) { content }
    }
}

/// `Card`: a flat `HzCard` with the HorizonUI header (title, description, trailing actions), the child and a
/// footer. Interactive cards press like rows. Inside another card it draws no second card, only its content.
struct MobileCard: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.mobileCardInset) private var outerInset
    @Environment(\.hzTheme) private var theme

    /// Text stays ≥ 16 from the card edge, so `sm` pads like `md`.
    private var padding: CGFloat {
        switch node.string(for: "padding") {
        case "none": return 0
        case "lg": return hz.space.xl
        default: return hz.space.lg
        }
    }

    var body: some View {
        let interactive = node.bool(for: "interactive") == true && node.a2uiHasAction("onClick")
        let disabled = node.a2uiDisabled
        Group {
            if interactive {
                Button { node.a2uiPerform("onClick") } label: { surface }
                    .buttonStyle(HzPressStyle(shape: RoundedRectangle(cornerRadius: hz.radius.card,
                                                                      style: .circular)))
                    .disabled(disabled)
                    .opacity(disabled ? 0.5 : 1)
            } else {
                surface
            }
        }
        .a2uiAccessibilityElement(for: node, children: .contain)
    }

    @ViewBuilder private var surface: some View {
        if outerInset != nil {
            content
        } else {
            HzCard(padding: padding) { content.environment(\.mobileCardInset, padding) }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: hz.space.lg) {
            header
            if let child = node.child(for: "child") { ComponentNodeView(node: child) }
            if let footer = node.child(for: "footer") { ComponentNodeView(node: footer) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var header: some View {
        let title = node.string(for: "title")
        let description = node.string(for: "description")
        let actions = node.child(for: "actions")
        if title != nil || description != nil || actions != nil {
            HStack(alignment: .top, spacing: hz.space.md) {
                VStack(alignment: .leading, spacing: hz(2)) {
                    if let title {
                        Text(title).hzFont(hz.type.navTitle).foregroundStyle(theme.colors.fg)
                            .accessibilityAddTraits(.isHeader)
                    }
                    if let description { MobileCaption(text: description) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let actions { ComponentNodeView(node: actions) }
            }
        }
    }
}

/// `Tabs`: `HzSegmented` (pill) or text tabs over a hairline with an ink underline (underline).
struct MobileTabs: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var selection = 0
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let tabs = node.a2uiTabs
        let style: HzTypeStyle = node.string(for: "size") == "sm" ? .sans(14, line: 16, weight: 500)
            : .sans(15, line: 20, weight: 500)
        VStack(alignment: .leading, spacing: hz.space.lg) {
            if node.string(for: "variant") == "underline" {
                HStack(spacing: hz.space.xl) {
                    ForEach(tabs) { tab in
                        let on = tab.index == selection
                        Button { selection = tab.index } label: {
                            Text(tab.title).hzFont(style).lineLimit(1)
                                .foregroundStyle(on ? theme.colors.fg : theme.colors.muted)
                                .frame(minHeight: hz.size.minTarget)
                                .overlay(alignment: .bottom) {
                                    if on { theme.colors.fg.frame(height: hz(2)).clipShape(Capsule()) }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { theme.colors.hair.frame(height: 1) }
            } else {
                HzSegmented(tabs.map(\.title), selection: $selection, textStyle: style)
            }
            if tabs.indices.contains(selection), let child = tabs[selection].child {
                ComponentNodeView(node: child)
            }
        }
    }
}

struct MobileModal: View {
    let node: Node
    @State private var isPresented = false

    var body: some View {
        Group {
            if let trigger = node.child(for: "trigger") {
                A2UIModalTrigger(trigger: trigger) { isPresented = true }
            }
        }
        .hzSheet(isPresented: $isPresented) {
            HzSheet(style: .presented) {
                if let content = node.child(for: "content") {
                    ComponentNodeView(node: content).environment(\.a2uiModalOpen, nil)
                        .environment(\.mobileCardInset, nil).environment(\.mobileFillButtons, false)
                }
            }
        }
    }
}

/// `Divider`: the hairline (dashed when asked); a label turns it into the mono caps section label with the line
/// running on after it.
struct MobileDivider: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        if node.string(for: "axis") == "vertical" {
            theme.colors.hair.frame(width: 1).frame(maxHeight: .infinity)
        } else if let label = node.string(for: "label"), !label.isEmpty {
            HStack(spacing: hz.space.md) {
                Text(label).hzFont(hz.type.sectionLabel).foregroundStyle(theme.colors.muted)
                    .lineLimit(1).fixedSize()
                    .accessibilityAddTraits(.isHeader)
                line
            }
            .padding(.leading, hz(4))
            .padding(.top, hz.space.sm)
        } else {
            line
        }
    }

    @ViewBuilder private var line: some View {
        if node.string(for: "variant") == "dashed" {
            Path { $0.addLines([.zero, CGPoint(x: 2000, y: 0)]) }
                .stroke(theme.colors.hair, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .frame(height: 1).frame(maxWidth: .infinity).clipped()
        } else {
            theme.colors.hair.frame(height: 1).frame(maxWidth: .infinity)
        }
    }
}

/// `Button`: the kit's pill (52, or 36 for `sm`) in the variant's depth. `label` (or a Text child) with an optional
/// leading HorizonUI icon; any other child sits in the same pill. Loading shows the spinner and ignores taps.
struct MobileButton: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.a2uiModalOpen) private var modalOpen
    @Environment(\.mobileFillButtons) private var fillsBar
    @Environment(\.hzTheme) private var theme

    private var variant: HzButtonVariant {
        switch node.string(for: "variant") {
        case "primary": return .primary
        case "borderless", "ghost": return .ghost
        case "accent": return .accent
        case "danger": return .danger
        case "ai": return .ai
        default: return .secondary
        }
    }

    private var small: Bool { node.string(for: "size") == "sm" }

    var body: some View {
        let child = node.child(for: "child")
        let title = node.string(for: "label") ?? (child?.type == "Text" ? child?.string(for: "text") : nil)
        let leading = node.string(for: "leading")
        let loading = node.bool(for: "loading") == true
        let fullWidth = fillsBar || node.bool(for: "fullWidth") == true
        let enabled = node.isValid && !node.a2uiDisabled && !loading
        Group {
            if let title, leading == nil, !loading {
                HzButton(title, variant: variant, size: small ? .small : .regular, fullWidth: fullWidth, action: press)
            } else {
                // A HorizonUI icon name, the spinner, or a non-text child: the same pill drawn here.
                Button(action: press) {
                    HStack(spacing: small ? 6 : 8) {
                        if loading {
                            MobileSpinner(size: small ? hz.size.iconXSmall : hz.size.iconSmall)
                        } else if let leading {
                            MobileNamedIcon(name: leading, size: small ? hz.size.iconXSmall : hz.size.iconSmall)
                        }
                        if let title {
                            Text(title).hzFont(small ? hz.type.buttonSmall : hz.type.headline)
                                .lineLimit(1)
                        } else if let child {
                            ComponentNodeView(node: child)
                        }
                    }
                    .foregroundStyle(foreground)
                    .padding(.horizontal, child?.type == "Icon" && title == nil ? 0 : fullWidth ? 12 : (small ? 16 : 24))
                    .frame(maxWidth: fullWidth ? .infinity : nil)
                    .frame(minWidth: small ? hz.size.buttonSmall : hz.size.button,
                           minHeight: small ? hz.size.buttonSmall : hz.size.button)
                    .background { if let depth { HzDepthPaint(depth: depth, shape: Capsule()) } }
                }
                .buttonStyle(HzPressStyle(shape: Capsule()))
            }
        }
        .disabled(!enabled)
        .opacity(enabled || loading ? 1 : 0.5)
        .accessibilityAddTraits(loading ? .updatesFrequently : [])
        .preference(key: A2UIModalOpenHandledKey.self, value: modalOpen != nil)
    }

    private var depth: HzDepth? {
        switch variant {
        case .primary: return theme.depths.ink
        case .secondary: return theme.depths.raised
        case .ghost: return nil
        case .danger: return theme.depths.danger
        case .accent: return theme.depths.accent
        case .ai: return theme.depths.ai
        }
    }

    private var foreground: Color {
        switch variant {
        case .primary: return theme.colors.onInk
        case .secondary, .ghost: return theme.colors.fg
        case .danger, .accent, .ai: return theme.colors.accentFg
        }
    }

    private func press() {
        node.a2uiPerform()
        modalOpen?()
    }
}

/// `TextField`: the HzField well (sunken r14 52, or the 44 pill for `sm`), with the HorizonUI extras: a leading
/// icon, mono text, a clear key while it has a value, disabled.
struct MobileTextField: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic

    var body: some View {
        let label = node.string(for: "label")
        let text = node.binding(for: "value", default: "")
        let variant = node.string(for: "variant") ?? "shortText"
        let lines = variant == "longText" ? 3 : 1
        let disabled = node.a2uiDisabled
        MobileFieldFrame(label: label, error: node.a2uiErrorMessage) {
            HStack(alignment: lines > 1 ? .top : .center, spacing: hz(10)) {
                if let leading = node.string(for: "leading") {
                    MobileNamedIcon(name: leading).foregroundStyle(theme.colors.muted)
                }
                field(text: text, variant: variant)
                    .hzFont(node.bool(for: "mono") == true ? hz.type.codeLarge : hz.type.body)
                    .foregroundStyle(theme.colors.fg)
                    .tint(theme.colors.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if node.bool(for: "clearable") == true, !text.wrappedValue.isEmpty, !disabled {
                    Button { text.wrappedValue = "" } label: {
                        HzIconView(.xCircle, size: hz.size.iconSmall).foregroundStyle(theme.colors.muted)
                            .frame(width: hz.size.minTarget, height: hz.size.minTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, hz(-12))
                    .accessibilityLabel("Clear")
                }
            }
            .padding(.vertical, lines > 1 ? 15 : 0)
            .frame(minHeight: lines > 1 ? 22 * CGFloat(lines) + 30 : nil, alignment: .topLeading)
            .modifier(MobileFieldWell(pill: node.string(for: "size") == "sm" && lines == 1))
            .disabled(disabled)
            .opacity(disabled ? 0.5 : 1)
        }
        .a2uiAccessibilityControl(for: node, defaultLabel: label)
    }

    @ViewBuilder private func field(text: Binding<String>, variant: String) -> some View {
        let placeholder = node.string(for: "placeholder") ?? ""
        if isStatic {
            // Snapshots: platform text views do not render flattened, so draw the value.
            let value = variant == "obscured" ? String(repeating: "•", count: text.wrappedValue.count) : text.wrappedValue
            Text(value.isEmpty ? placeholder : value)
                .foregroundStyle(value.isEmpty ? theme.colors.muted : theme.colors.fg)
                .lineLimit(variant == "longText" ? 8 : 1)
        } else {
            switch variant {
            case "longText": TextField(placeholder, text: text, axis: .vertical).lineLimit(3...8)
            case "obscured": SecureField(placeholder, text: text)
            case "number": TextField(placeholder, text: text).keyboardType(.decimalPad)
            default: TextField(placeholder, text: text)
            }
        }
    }
}

/// The HzField well: sunken, 16 side padding, 52 tall r14 (or the 44 pill).
struct MobileFieldWell: ViewModifier {
    @Environment(\.hzMetrics) private var hz
    var pill = false
    @Environment(\.hzTheme) private var theme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, hz.space.lg)
            .frame(minHeight: pill ? hz.size.fieldPill : hz.size.field)
            .background {
                if pill {
                    HzDepthPaint(depth: theme.depths.sunken, shape: Capsule())
                } else {
                    HzDepthPaint(depth: theme.depths.sunken,
                                 shape: RoundedRectangle(cornerRadius: hz.radius.field, style: .circular))
                }
            }
    }
}

/// `CheckBox`: a 56pt row (the whole row toggles) with a 22pt box (sunken, ink with a check when on), the label, the
/// HorizonUI `description` and `disabled`, and the first failing check.
struct MobileCheckBox: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let isOn = node.binding(for: "value", default: false)
        let label = node.string(for: "label") ?? ""
        let disabled = node.a2uiDisabled
        VStack(alignment: .leading, spacing: hz.space.xs) {
            Button { isOn.wrappedValue.toggle() } label: {
                HStack(alignment: .center, spacing: hz.space.md) {
                    MobileCheckMark(isOn: isOn.wrappedValue)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(label).hzFont(hz.type.bodyStrong).foregroundStyle(theme.colors.fg)
                        if let description = node.string(for: "description") { MobileCaption(text: description) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, hz.space.sm)
                .frame(minHeight: hz.size.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(HzPressStyle(shape: Rectangle(), tint: false, scales: false))
            .disabled(disabled)
            .opacity(disabled ? 0.5 : 1)
            if let error = node.a2uiErrorMessage {
                Text(error).hzFont(hz.type.caption).foregroundStyle(theme.colors.risk)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityRepresentation { Toggle(label, isOn: isOn) }
    }
}

struct MobileChoicePicker: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var fallback: [String] = []
    @State private var filter = ""
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let selection = A2UIChoiceSelection(node: node, fallback: $fallback)
        let options = node.a2uiOptions.filter { filter.isEmpty || $0.label.localizedCaseInsensitiveContains(filter) }
        MobileFieldFrame(label: node.string(for: "label"), error: node.a2uiErrorMessage) {
            if node.bool(for: "filterable") == true {
                HzField("Filter", text: $filter, icon: .search, shape: .pill)
            }
            if node.string(for: "displayStyle") == "chips" {
                A2UIFlowLayout(spacing: hz.space.sm) {
                    ForEach(options) { option in
                        HzChip(option.label, isOn: selection.isSelected(option.value)) { selection.toggle(option.value) }
                    }
                }
            } else {
                MobileRowGroup {
                    ForEach(options) { option in
                        HzRow(option.label, action: { selection.toggle(option.value) }) {
                            if selection.isSelected(option.value) {
                                HzIconView(.check, size: hz.size.iconSmall).foregroundStyle(theme.colors.accent)
                            }
                        }
                        .accessibilityAddTraits(selection.isSelected(option.value) ? .isSelected : [])
                    }
                }
            }
        }
    }
}

/// `Slider`: the phone slider row with the value readout (`showValue`), tick marks under the track (`marks`), the
/// AI fill (`tone`), disabled.
struct MobileSlider: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let (range, step) = node.a2uiSliderRange
        let value = node.binding(for: "value", default: range.lowerBound)
        let label = node.string(for: "label") ?? ""
        let disabled = node.a2uiDisabled
        let marks = (node.a2uiJSON("marks")?.arrayValue ?? []).compactMap(\.doubleValue)
        MobileFieldFrame(label: label, error: node.a2uiErrorMessage) {
            HStack(spacing: hz.space.md) {
                MobileSliderTrack(value: value, range: range, step: step, marks: marks,
                                  fill: node.string(for: "tone") == "ai" ? theme.depths.ai : theme.depths.accent)
                if node.bool(for: "showValue") != false {
                    Text(A2UISliderValue.format(value.wrappedValue, step: step))
                        .hzFont(hz.type.code).foregroundStyle(theme.colors.muted)
                        .frame(minWidth: hz(36), alignment: .trailing)
                }
            }
            .disabled(disabled)
            .opacity(disabled ? 0.5 : 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityRepresentation {
            if let step { Slider(value: value, in: range, step: step) { Text(label) } }
            else { Slider(value: value, in: range) { Text(label) } }
        }
    }
}

/// The phone slider in the kit's language: a sunken 6pt track, the accent fill up to a raised 28pt knob, the
/// whole 44pt row draggable; values snap to `step`. `marks` draw as ticks under the track.
struct MobileSliderTrack: View {
    @Environment(\.hzMetrics) private var hz
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double?
    var marks: [Double] = []
    var fill: HzDepth? = nil
    @Environment(\.hzTheme) private var theme

    private static let knob: CGFloat = 28

    var body: some View {
        GeometryReader { geometry in
            let usable = max(geometry.size.width - Self.knob, 1)
            let span = range.upperBound - range.lowerBound
            let fraction = span > 0 ? min(max((value - range.lowerBound) / span, 0), 1) : 0
            let x = usable * CGFloat(fraction)
            ZStack(alignment: .leading) {
                Color.clear.frame(height: hz(6)).hzDepth(theme.depths.sunken, in: Capsule())
                ForEach(marks.filter { range.contains($0) && span > 0 }, id: \.self) { mark in
                    theme.colors.muted.frame(width: 1.5, height: hz(6))
                        .offset(x: Self.knob / 2 + usable * CGFloat((mark - range.lowerBound) / span) - 0.75, y: 10)
                }
                Color.clear.frame(width: x + Self.knob / 2, height: hz(6))
                    .hzDepth(fill ?? theme.depths.accent, in: Capsule())
                Color.clear.frame(width: Self.knob, height: Self.knob)
                    .hzDepth(theme.depths.raised.withFill([theme.colors.knob]), in: Circle())
                    .offset(x: x)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                let position = min(max((drag.location.x - Self.knob / 2) / usable, 0), 1)
                var next = range.lowerBound + Double(position) * span
                if let step, step > 0 { next = range.lowerBound + ((next - range.lowerBound) / step).rounded() * step }
                if next != value { value = min(max(next, range.lowerBound), range.upperBound) }
            })
        }
        .frame(height: hz.size.minTarget)
    }
}

/// A row with the label and the value in a raised pill; tapping it opens a Horizon sheet with the graphical
/// picker.
struct MobileDateTimeInput: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @State private var fallback = Date()
    @State private var isPresented = false
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let enableDate = node.bool(for: "enableDate") ?? false
        let enableTime = node.bool(for: "enableTime") ?? false
        let components: DatePickerComponents = enableDate && enableTime ? [.date, .hourAndMinute]
            : enableTime ? [.hourAndMinute] : [.date]
        let label = node.string(for: "label") ?? ""
        let date = node.a2uiDateBinding(fallback: $fallback)
        let value = A2UIDateValue.parse(node.string(for: "value"))
        VStack(alignment: .leading, spacing: hz.space.xs) {
            HStack(spacing: hz.space.md) {
                Text(label).hzFont(hz.type.bodyStrong).foregroundStyle(theme.colors.fg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { isPresented = true } label: {
                    Text(value.map { A2UIDateValue.display($0, enableDate: enableDate || !enableTime,
                                                           enableTime: enableTime) } ?? "Select")
                        .hzFont(hz.type.chip)
                        .foregroundStyle(value == nil ? theme.colors.muted : theme.colors.fg)
                        .padding(.horizontal, hz(14))
                        .frame(height: hz.size.chip)
                        .hzDepth(theme.depths.raised, in: Capsule())
                        .frame(minHeight: hz.size.minTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(HzPressStyle(shape: Capsule()))
                .accessibilityLabel(label)
            }
            .frame(minHeight: hz.size.row)
            if let error = node.a2uiErrorMessage {
                Text(error).hzFont(hz.type.caption).foregroundStyle(theme.colors.risk)
            }
        }
        .hzSheet(isPresented: $isPresented) {
            HzSheet(style: .presented) {
                VStack(spacing: hz.space.lg) {
                    DatePicker(label, selection: date, in: A2UIDateValue.range(node), displayedComponents: components)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .tint(theme.colors.accent)
                    HzButton("Done", fullWidth: true) { isPresented = false }
                }
            }
        }
    }
}
/// `A2UIListView` with the scale's `space.sm` between items.
struct MobileList: View {
    let node: Node
    @Environment(\.hzMetrics) private var hz

    var body: some View { A2UIListView(node: node, spacing: hz.space.sm) }
}

/// A Column: `A2UIStack` with its gap at the UI scale.
struct MobileGapColumn: View {
    let node: Node
    @Environment(\.hzMetrics) private var hz

    var body: some View { A2UIStack(node: node, axis: .vertical, spacing: hz(node.a2uiGap(default: 2))) }
}
#endif
