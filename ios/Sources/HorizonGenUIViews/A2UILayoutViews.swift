import SwiftUI

// Layout pieces both kits share; the spacing comes from each kit's scale.

/// `Row` (horizontal) and `Column` (vertical): `justify` along the main axis, `align` across it, `weight`ed
/// children grow (CSS flex-grow).
struct A2UIStack: View {
    let node: HzNode
    let axis: Axis
    let spacing: CGFloat

    private var justify: String { node.string(for: "justify") ?? "start" }
    private var align: String { node.string(for: "align") ?? "stretch" }
    private var isDistributed: Bool { ["spaceBetween", "spaceAround", "spaceEvenly"].contains(justify) }
    private var leadingSpacer: Bool { ["end", "center", "spaceAround", "spaceEvenly"].contains(justify) }
    private var trailingSpacer: Bool { ["center", "spaceAround", "spaceEvenly"].contains(justify) }

    var body: some View {
        let children = node.renderedChildren(for: "children")
        let fills = isDistributed || justify == "stretch"
        Group {
            if axis == .horizontal {
                HStack(alignment: vertical, spacing: isDistributed ? 0 : spacing) { content(children) }
                    .frame(maxWidth: fills ? .infinity : nil, alignment: .leading)
            } else {
                VStack(alignment: horizontal, spacing: isDistributed ? 0 : spacing) { content(children) }
                    .frame(maxWidth: .infinity, maxHeight: fills ? .infinity : nil, alignment: frameAlignment)
            }
        }
        .a2uiAccessibilityElement(for: node, children: .contain)
    }

    @ViewBuilder private func content(_ children: [HzNode]) -> some View {
        if leadingSpacer { Spacer(minLength: 0) }
        ForEach(Array(children.enumerated()), id: \.element.id) { index, child in
            let grows = child.a2uiWeight != nil || justify == "stretch"
            Group {
                if axis == .horizontal {
                    HzNodeView(node: child).frame(maxWidth: grows ? .infinity : nil)
                } else {
                    HzNodeView(node: child)
                        .frame(maxWidth: align == "stretch" ? .infinity : nil, alignment: frameAlignment)
                        .frame(maxHeight: grows ? .infinity : nil)
                }
            }
            .layoutPriority(child.a2uiWeight ?? 0)
            if isDistributed, index < children.count - 1 { Spacer(minLength: spacing) }
        }
        if trailingSpacer { Spacer(minLength: 0) }
    }

    private var vertical: VerticalAlignment {
        switch align {
        case "center": return .center
        case "end": return .bottom
        default: return .top
        }
    }

    private var horizontal: HorizontalAlignment {
        switch align {
        case "center": return .center
        case "end": return .trailing
        default: return .leading
        }
    }

    private var frameAlignment: Alignment {
        switch align {
        case "center": return .center
        case "end": return .trailing
        default: return .leading
        }
    }
}

/// `List`: its children stacked (vertical) or in a horizontal scroller.
struct A2UIListView: View {
    let node: HzNode
    let spacing: CGFloat

    var body: some View {
        let children = node.children(for: "children")
        let align = node.string(for: "align") ?? "stretch"
        Group {
            if node.string(for: "direction") == "horizontal" {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: align == "center" ? .center : align == "end" ? .bottom : .top, spacing: spacing) {
                        ForEach(children, id: \.id) { HzNodeView(node: $0) }
                    }
                }
            } else {
                VStack(alignment: align == "center" ? .center : align == "end" ? .trailing : .leading, spacing: spacing) {
                    ForEach(children, id: \.id) { child in
                        HzNodeView(node: child).frame(maxWidth: align == "stretch" ? .infinity : nil,
                                                             alignment: .leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .a2uiAccessibilityElement(for: node, children: .contain)
    }
}

/// `Image` sizes by `variant` (nil width = the container's width).
struct A2UIImageSize {
    let width: CGFloat?
    let height: CGFloat

    init(variant: String) {
        switch variant {
        case "icon": (width, height) = (24, 24)
        case "avatar": (width, height) = (40, 40)
        case "smallFeature": (width, height) = (96, 96)
        case "largeFeature": (width, height) = (nil, 280)
        case "header": (width, height) = (nil, 200)
        default: (width, height) = (nil, 180)
        }
    }

    /// Small images get a small radius; features take the card radius.
    func radius(card: CGFloat) -> CGFloat { height <= 24 ? 4 : height <= 96 ? card / 2 : card }
}

/// `Image.fit` (CSS object-fit).
struct A2UIImageFit: View {
    let image: Image
    let fit: String?

    var body: some View {
        switch fit {
        case "contain", "scaleDown": image.resizable().scaledToFit()
        case "none": image
        case "fill": image.resizable()
        default: image.resizable().scaledToFill()
        }
    }
}

/// Wraps children onto new lines (chips).
struct A2UIFlowLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width.map { min($0, width) } ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].indices.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            let gap: CGFloat = rows[rows.count - 1].indices.isEmpty ? 0 : spacing
            rows[rows.count - 1].indices.append(index)
            rows[rows.count - 1].width += size.width + gap
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
        }
        return rows
    }
}

enum A2UISliderValue {
    /// Whole numbers without decimals, else one decimal (or as many as the step needs, up to two).
    static func format(_ value: Double, step: Double?) -> String {
        if value.rounded() == value, (step ?? 1).rounded() == (step ?? 1) { return String(Int(value)) }
        let decimals = (step.map { $0 < 0.1 } ?? false) ? 2 : 1
        return String(format: "%.\(decimals)f", value)
    }
}

extension A2UIDateValue {
    /// `min` / `max` of a `DateTimeInput` as a closed range (open ends at the distant past / future).
    @MainActor
    static func range(_ node: HzNode) -> ClosedRange<Date> {
        let low = parse(node.string(for: "min")) ?? .distantPast
        let high = parse(node.string(for: "max")) ?? .distantFuture
        return low...max(low, high)
    }
}
