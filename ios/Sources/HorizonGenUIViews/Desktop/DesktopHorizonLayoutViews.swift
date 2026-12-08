#if os(macOS)
import HorizonDesktop
import SwiftUI

// HorizonUI layout and action components (Row and Column as HorizonUI's Stack / Inline), Tray, IconButton,
// ButtonGroup, SegmentedControl, Link.

private typealias T = HzDesktopTokens

/// `Column` and `Row` drawn like the web renderer's HorizonUI `Stack` / `Inline`: `gap` in 4pt steps (default 3,
/// web `gap-N`), `align` across the axis (Column stretches, Row centres), Row's `justify` (start, center, end,
/// spaceBetween) and `wrap`. A Row without weighted children is the web's flex row (`A2UIFlexRow`: each child at its
/// content's width); with weights, the weighted children share the free width. A start-justified Row hugs its content
/// (inside a stretching Column it reads as the web's full-width flex row); end / center / spaceBetween fill the
/// width. `DesktopViews.basic` sends the other justify values to `A2UIStack`.
struct DesktopStack: View {
    let node: HzNode
    let axis: Axis
    @Environment(\.hzDesktopMetrics) private var hz

    /// Whether this view draws the node's `justify` (else `A2UIStack` does).
    static func handles(_ node: HzNode, axis: Axis) -> Bool {
        let justify = node.string(for: "justify") ?? "start"
        return axis == .vertical ? justify == "start" : ["start", "center", "end", "spaceBetween"].contains(justify)
    }

    static func gap(_ node: HzNode) -> CGFloat { CGFloat(node.int(for: "gap") ?? 3) * 4 }

    var body: some View {
        let children = node.renderedChildren(for: "children")
        let gap = hz(Self.gap(node))
        Group {
            if axis == .vertical {
                vertical(children, gap: gap)
            } else {
                horizontal(children, gap: gap)
            }
        }
        .a2uiAccessibilityElement(for: node, children: .contain)
    }

    private func vertical(_ children: [HzNode], gap: CGFloat) -> some View {
        let align = node.string(for: "align") ?? "stretch"
        let alignment: HorizontalAlignment = align == "center" ? .center : align == "end" ? .trailing : .leading
        let frame: Alignment = align == "center" ? .center : align == "end" ? .trailing : .leading
        return VStack(alignment: alignment, spacing: gap) {
            ForEach(children, id: \.id) { child in
                HzNodeView(node: child)
                    .frame(maxWidth: align == "stretch" ? .infinity : nil, alignment: .leading)
                    .frame(maxHeight: child.a2uiWeight != nil ? .infinity : nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: frame)
    }

    @ViewBuilder
    private func horizontal(_ children: [HzNode], gap: CGFloat) -> some View {
        let align = node.string(for: "align") ?? "center"
        let justify = node.string(for: "justify") ?? "start"
        let alignment: VerticalAlignment = align == "start" ? .top : align == "end" ? .bottom : .center
        if node.bool(for: "wrap") == true {
            A2UIFlowLayout(spacing: gap) {
                ForEach(children, id: \.id) { HzNodeView(node: $0) }
            }
            .frame(maxWidth: .infinity,
                   alignment: justify == "end" ? .trailing : justify == "center" ? .center : .leading)
        } else if !children.contains(where: { $0.a2uiWeight != nil }) {
            A2UIFlexRow(spacing: gap, justify: justify, alignment: alignment, stretch: align == "stretch") {
                ForEach(children, id: \.id) { HzNodeView(node: $0) }
            }
        } else {
            HStack(alignment: alignment, spacing: justify == "spaceBetween" ? 0 : gap) {
                if justify == "end" || justify == "center" { Spacer(minLength: 0) }
                ForEach(Array(children.enumerated()), id: \.element.id) { index, child in
                    HzNodeView(node: child)
                        .frame(maxWidth: child.a2uiWeight != nil ? .infinity : nil,
                               maxHeight: align == "stretch" ? .infinity : nil)
                        .layoutPriority(child.a2uiWeight ?? 0)
                    if justify == "spaceBetween", index < children.count - 1 { Spacer(minLength: gap) }
                }
                if justify == "center" { Spacer(minLength: 0) }
            }
            .fixedSize(horizontal: false, vertical: align == "stretch")
        }
    }
}

/// `Tray`: HzTray around the children.
struct DesktopTray: View {
    let node: HzNode

    var body: some View {
        HzTray(padding: node.string(for: "padding") == "sm" ? .sm : .md,
               radius: node.string(for: "radius") == "key" ? .key : node.string(for: "radius") == "full" ? .full : .tray) {
            ForEach(node.children(for: "children"), id: \.id) { HzNodeView(node: $0) }
        }
        .a2uiAccessibilityElement(for: node, children: .contain)
    }
}

/// `IconButton`: HzIconButton; `onClick` fires.
struct DesktopIconButton: View {
    let node: HzNode

    var body: some View {
        DesktopIconButton.button(node).disabled(node.a2uiDisabled)
    }

    static func button(_ node: HzNode) -> HzIconButton {
        let variant = node.string(for: "variant").flatMap(HzIconButtonVariant.init(rawValue:)) ?? .ghost
        return HzIconButton(DesktopProps.icon(node.string(for: "icon")) ?? .help, label: node.string(for: "label") ?? "",
                            variant: variant, size: DesktopProps.size(node.string(for: "size")),
                            isSelected: node.bool(for: "selected") ?? false,
                            isLoading: node.bool(for: "loading") ?? false,
                            tooltip: node.bool(for: "tooltip") ?? true) { node.perform("onClick") }
    }
}

/// `ButtonGroup`: HzButtonGroup when every child is a Button or IconButton (attached groups share edges), else
/// the children in a row.
struct DesktopButtonGroup: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode

    var body: some View {
        let children = node.children(for: "children")
        let buttons: [any HzGroupableButton] = children.compactMap { child in
            switch child.type {
            case "IconButton": return DesktopIconButton.button(child)
            case "Button": return DesktopButton.hzButton(child)
            default: return nil
            }
        }
        Group {
            if buttons.count == children.count {
                HzButtonGroup(attached: node.bool(for: "attached") ?? false) {
                    for button in buttons { button }
                }
            } else {
                HStack(spacing: hz(T.Space.s8)) { ForEach(children, id: \.id) { HzNodeView(node: $0) } }
            }
        }
        .a2uiAccessibilityElement(for: node, children: .contain)
    }
}

/// `SegmentedControl`: HzSegmentedControl writing the chosen value.
struct DesktopSegmentedControl: View {
    let node: HzNode
    @State private var local: String?

    var body: some View {
        let options = node.a2uiItems("options").map { option in
            HzSegmentedOption(option["value"]?.stringValue ?? "", label: option["label"]?.stringValue ?? "",
                              icon: DesktopProps.icon(option["icon"]?.stringValue),
                              isDisabled: option["disabled"]?.boolValue ?? false)
        }
        let value = node.a2uiText("value", local: $local, default: options.first?.value ?? "")
        HzSegmentedControl(options, selection: value, size: DesktopProps.size(node.string(for: "size")),
                           label: node.explicitAccessibilityLabel ?? "")
            .disabled(node.a2uiDisabled)
    }
}

/// `Link`: accent (or muted) text opening `href`, with the external-link glyph when `external`.
struct DesktopLink: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzNode
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.openURL) private var openURL
    @State private var hovered = false

    var body: some View {
        let muted = node.bool(for: "muted") ?? false
        Button {
            if let url = URL(string: node.string(for: "href") ?? "") { openURL(url) }
        } label: {
            HStack(spacing: hz(T.Space.s4)) {
                Text(node.string(for: "label") ?? "").underline(hovered)
                if node.bool(for: "external") == true { HzIconView(.externalLink, size: 14) }
            }
            .hzFont(HzDesktopTextStyle(hz.type.md))
            .foregroundStyle(muted ? (hovered ? theme.colors.fg : theme.colors.fgMuted) : theme.colors.accentFg)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .hzCursor(.pointer)
        .accessibilityAddTraits(.isLink)
    }
}
#endif
