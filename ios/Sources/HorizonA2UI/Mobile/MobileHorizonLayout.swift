#if os(iOS)
import A2UICore
import A2UISwiftUI
import HorizonMobile
import JSONSchema
import SwiftUI

// HorizonUI layout and action components on the phone: the shared button bar (Row), Tray, IconButton, ButtonGroup,
// SegmentedControl, Link, FormField.

/// Buttons sharing a bar: equal widths side by side when the widest label fits, else stacked full width with the
/// primary first.
struct MobileButtonBar: View {
    @Environment(\.hzMetrics) private var hz
    let buttons: [Node]

    var body: some View {
        let main = ["primary", "accent", "danger", "ai"]
        MobileEqualBar(spacing: hz.space.sm) {
            ForEach(buttons) { button in
                ComponentNodeView(node: button)
                    .layoutValue(key: MobileStackOrder.self,
                                 value: main.contains(button.string(for: "variant") ?? "") ? 0 : 1)
            }
        }
        .environment(\.mobileFillButtons, true)
    }
}

private struct MobileStackOrder: LayoutValueKey {
    static let defaultValue = 1
}

/// Equal columns when `count × widest ideal width` fits the width, else one full-width row per subview (in
/// `MobileStackOrder`).
private struct MobileEqualBar: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? ideal(subviews)
        if fits(width, subviews) {
            let column = column(width, subviews)
            let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
            return CGSize(width: width, height: height)
        }
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(subviews.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if fits(bounds.width, subviews) {
            let column = column(bounds.width, subviews)
            for (index, subview) in subviews.enumerated() {
                subview.place(at: CGPoint(x: bounds.minX + (column + spacing) * CGFloat(index), y: bounds.minY),
                              proposal: ProposedViewSize(width: column, height: bounds.height))
            }
            return
        }
        var y = bounds.minY
        let ordered = subviews.indices.sorted {
            (subviews[$0][MobileStackOrder.self], $0) < (subviews[$1][MobileStackOrder.self], $1)
        }
        for index in ordered {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            subviews[index].place(at: CGPoint(x: bounds.minX, y: y),
                                  proposal: ProposedViewSize(width: bounds.width, height: size.height))
            y += size.height + spacing
        }
    }

    private func ideal(_ subviews: Subviews) -> CGFloat {
        let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return widest * CGFloat(subviews.count) + spacing * CGFloat(max(subviews.count - 1, 0))
    }

    /// Side by side when the widest button, padding included, fits its column (the Compose `ButtonBar` rule).
    private func fits(_ width: CGFloat, _ subviews: Subviews) -> Bool {
        ideal(subviews) <= width
    }

    private func column(_ width: CGFloat, _ subviews: Subviews) -> CGFloat {
        (width - spacing * CGFloat(max(subviews.count - 1, 0))) / CGFloat(max(subviews.count, 1))
    }
}

/// `Tray`: the raised tray (the screen's one raised strip) holding controls.
struct MobileTray: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.a2uiCatalogs) private var catalogs
    @Environment(\.a2uiDefaultCatalogID) private var defaultCatalogID
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let children = node.renderedChildren(for: "children", in: catalogs, defaultCatalogID: defaultCatalogID)
        let padding: CGFloat = node.string(for: "padding") == "sm" ? 6 : 8
        let content = HStack(spacing: padding == 6 ? 4 : 8) {
            ForEach(children) { ComponentNodeView(node: $0) }
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        Group {
            if node.string(for: "radius") == "key" {
                content.hzDepth(theme.depths.tray,
                                in: RoundedRectangle(cornerRadius: hz.radius.card, style: .circular))
            } else {
                content.hzDepth(theme.depths.tray, in: Capsule())
            }
        }
        .a2uiAccessibilityElement(for: node, children: .contain)
    }
}

/// `IconButton`: the kit's 44pt round icon button (ghost, raised when selected or `secondary`, AI fill) with a
/// HorizonUI icon name.
struct MobileIconButton: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let label = node.string(for: "label") ?? ""
        let variant = node.string(for: "variant") ?? "ghost"
        let selected = node.bool(for: "selected") == true
        let loading = node.bool(for: "loading") == true
        let disabled = node.a2uiDisabled || loading || !node.isValid
        let iconSize: CGFloat = switch node.string(for: "size") {
        case "sm": hz.size.iconXSmall
        case "lg": hz.size.icon
        default: hz.size.iconSmall
        }
        Button { node.a2uiPerform("onClick") } label: {
            Group {
                if loading {
                    MobileSpinner(size: iconSize)
                } else {
                    MobileNamedIcon(name: node.string(for: "icon") ?? "Help", size: iconSize)
                }
            }
            .foregroundStyle(variant == "ai" ? theme.colors.accentFg : theme.colors.fg)
            .frame(width: hz.size.iconButton, height: hz.size.iconButton)
            .background {
                if variant == "ai" {
                    HzDepthPaint(depth: theme.depths.ai, shape: Circle())
                } else if variant == "secondary" || selected {
                    HzDepthPaint(depth: theme.depths.raised, shape: Circle())
                }
            }
        }
        .buttonStyle(HzPressStyle(shape: Circle()))
        .disabled(disabled)
        .opacity(disabled && !loading ? 0.5 : 1)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// `ButtonGroup`: buttons side by side; `attached` sets them in one sunken pill well (the segmented recipe).
struct MobileButtonGroup: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.a2uiCatalogs) private var catalogs
    @Environment(\.a2uiDefaultCatalogID) private var defaultCatalogID
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let children = node.renderedChildren(for: "children", in: catalogs, defaultCatalogID: defaultCatalogID)
        if node.bool(for: "attached") == true {
            HStack(spacing: hz.size.segmentedGap) { ForEach(children) { ComponentNodeView(node: $0) } }
                .padding(hz.size.segmentedPadding)
                .hzDepth(theme.depths.sunken, in: Capsule())
                .accessibilityElement(children: .contain)
        } else {
            HStack(spacing: hz.space.sm) { ForEach(children) { ComponentNodeView(node: $0) } }
                .accessibilityElement(children: .contain)
        }
    }
}

/// `SegmentedControl`: `HzSegmented`; the choice writes the option's value to the bound path.
struct MobileSegmentedControl: View {
    let node: Node
    @State private var fallback = ""

    var body: some View {
        let options = node.a2uiList("options")
        let values = options.map { $0.a2uiString("value") ?? "" }
        let current = node.string(for: "value") ?? fallback
        let selection = Binding<Int>(
            get: { values.firstIndex(of: current) ?? 0 },
            set: { index in
                guard let option = options[safe: index], !option.a2uiBool("disabled") else { return }
                fallback = values[index]
                node.a2uiWrite("value", .string(values[index]))
            })
        HzSegmented(options.map { $0.a2uiString("label") ?? $0.a2uiString("value") ?? "" }, selection: selection,
                    textStyle: node.string(for: "size") == "lg" ? .sans(15, line: 20, weight: 500)
                        : .sans(14, line: 16, weight: 500))
            .disabled(node.a2uiDisabled)
            .opacity(node.a2uiDisabled ? 0.5 : 1)
    }
}

/// `Link`: accent text (muted when `muted`) with a 44pt tap target; external links show an arrow.
struct MobileLink: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.openURL) private var openURL
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let label = node.string(for: "label") ?? ""
        let muted = node.bool(for: "muted") == true
        Button {
            if let url = URL(string: node.string(for: "href") ?? "") { openURL(url) }
        } label: {
            HStack(spacing: hz(4)) {
                Text(label).hzFont(hz.type.bodyStrong).underline(!muted)
                if node.bool(for: "external") == true { MobileNamedIcon(name: "ArrowUpRight", size: hz(14)) }
            }
            .foregroundStyle(muted ? theme.colors.muted : theme.colors.accentText)
            .frame(minHeight: hz.size.minTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isLink)
    }
}

/// `FormField`: label (footnote, muted; risk asterisk when required) over the input, then the hint or the
/// validation message in its tone. Horizontal: the label beside the input.
struct MobileFormField: View {
    @Environment(\.hzMetrics) private var hz
    let node: Node
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let label = node.string(for: "label")
        let horizontal = node.string(for: "orientation") == "horizontal"
        Group {
            if horizontal {
                HStack(alignment: .center, spacing: hz.space.md) {
                    title(label).frame(maxWidth: .infinity, alignment: .leading)
                    input
                }
                .frame(minHeight: hz.size.row)
                footer
            } else {
                VStack(alignment: .leading, spacing: hz.space.sm) {
                    title(label)
                    input
                    footer
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder private func title(_ label: String?) -> some View {
        if let label, !label.isEmpty {
            HStack(spacing: hz(2)) {
                Text(label).foregroundStyle(theme.colors.muted)
                if node.bool(for: "required") == true { Text("*").foregroundStyle(theme.colors.riskFg) }
            }
            .hzFont(hz.type.footnote)
        }
    }

    @ViewBuilder private var input: some View {
        if let child = node.child(for: "child") { ComponentNodeView(node: child) }
    }

    @ViewBuilder private var footer: some View {
        let validation = node.string(for: "validation") ?? "none"
        if let message = node.string(for: "message"), !message.isEmpty, validation != "none" {
            let tone: HzTone = validation == "error" ? .risk : validation == "warning" ? .warn : .ok
            HStack(spacing: hz(6)) {
                MobileNamedIcon(name: validation == "error" ? "Error" : validation == "warning" ? "Warning" : "Check",
                                size: hz(14))
                Text(message).hzFont(hz.type.caption)
            }
            .foregroundStyle(theme.tone(tone).fg)
        } else if let hint = node.string(for: "hint"), !hint.isEmpty {
            MobileCaption(text: hint, style: hz.type.caption)
        }
    }
}
#endif
