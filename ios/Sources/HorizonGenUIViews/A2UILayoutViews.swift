import SwiftUI

// Layout pieces both kits share; the spacing comes from each kit's scale.

/// `Row` (horizontal) and `Column` (vertical): `justify` along the main axis, `align` across it, `weight`ed
/// children grow (CSS flex-grow). A Row without weighted children (and not `stretch`-justified) is the web's flex row
/// (`A2UIFlexRow`: each child at its content's width).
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
            if axis == .horizontal, justify != "stretch", !children.contains(where: { $0.a2uiWeight != nil }) {
                A2UIFlexRow(spacing: spacing, justify: justify, alignment: vertical) {
                    ForEach(children, id: \.id) { HzNodeView(node: $0) }
                }
            } else if axis == .horizontal {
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

/// A `Row` none of whose children has a `weight`, laid out the way the web renderer's row is. There the Row is
/// HorizonUI's `Inline` (`display: flex`, `gap`, `align-items`, `justify-content`). Each child's host element is
/// `display: contents`, so each child is a flex item with CSS's defaults, `flex: 0 1 auto` and `min-width: auto`:
/// - its basis is its max-content width (here its ideal width), so a child that fills the width it is offered
///   (`maxWidth: .infinity`) takes the width of its content, as on the web;
/// - no child grows; the free space goes to `justify` (CSS `justify-content`, with the gap);
/// - children whose bases and gaps overflow the row shrink in proportion to their bases, none below its min-content
///   width (its width when offered none).
/// A start-justified row hugs its children; the other `justify` values take the width offered. `stretch` gives every
/// child the row's height (CSS `align-items: stretch`), else `alignment` places them.
struct A2UIFlexRow: Layout {
    let spacing: CGFloat
    let justify: String
    let alignment: VerticalAlignment
    var stretch = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = measure(proposal.width, subviews)
        let total = sizes.map(\.width).reduce(0, +) + gaps(subviews)
        let width = proposal.width.map { $0.isFinite && justify != "start" && justify != "stretch" ? $0 : min($0, total) }
        return CGSize(width: width ?? total, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = measure(bounds.width, subviews)
        let n = CGFloat(subviews.count)
        let free = max(0, bounds.width - sizes.map(\.width).reduce(0, +) - gaps(subviews))
        let (start, between): (CGFloat, CGFloat) = switch justify {
        case "center": (free / 2, spacing)
        case "end": (free, spacing)
        case "spaceBetween": (0, n > 1 ? spacing + free / (n - 1) : spacing)
        case "spaceAround": (n > 0 ? free / n / 2 : 0, n > 0 ? spacing + free / n : spacing)
        case "spaceEvenly": (free / (n + 1), spacing + free / (n + 1))
        default: (0, spacing)
        }
        var x = bounds.minX + start
        for (subview, size) in zip(subviews, sizes) {
            let y = switch alignment {
            case _ where stretch: bounds.minY
            case .center: bounds.minY + (bounds.height - size.height) / 2
            case .bottom: bounds.maxY - size.height
            default: bounds.minY
            }
            let height = stretch ? bounds.height : size.height
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: size.width, height: height))
            x += size.width + between
        }
    }

    private func gaps(_ subviews: Subviews) -> CGFloat { spacing * CGFloat(max(subviews.count - 1, 0)) }

    /// Each child's size at its flex width in a row [available] wide (nil or infinite: at its basis).
    private func measure(_ available: CGFloat?, _ subviews: Subviews) -> [CGSize] {
        let basis = subviews.map { $0.sizeThatFits(.unspecified).width }
        var widths = basis
        if let available, available.isFinite {
            let floor = subviews.map { $0.sizeThatFits(ProposedViewSize(width: 0, height: nil)).width }
            widths = A2UIFlexRow.shrink(basis: basis, floor: floor, space: max(0, available - gaps(subviews)))
        }
        return zip(subviews, widths).map { subview, width in
            CGSize(width: width, height: subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
        }
    }

    /// CSS flex shrinking for items with `flex-shrink: 1`: items that fit keep their [basis]; otherwise the overflow
    /// is taken from each in proportion to its basis, and an item that would go below its [floor] is frozen there
    /// while the rest share what is left (CSS Flexbox §9.7, Resolving Flexible Lengths).
    static func shrink(basis: [CGFloat], floor: [CGFloat], space: CGFloat) -> [CGFloat] {
        var widths = basis
        guard basis.reduce(0, +) > space else { return widths }
        var frozen = Array(repeating: false, count: basis.count)
        while true {
            let free = space - basis.indices.map { frozen[$0] ? widths[$0] : basis[$0] }.reduce(0, +)
            let scaled = basis.indices.map { frozen[$0] ? 0 : basis[$0] }.reduce(0, +)
            if scaled == 0 || free >= 0 {
                for i in basis.indices where !frozen[i] { widths[i] = basis[i] }
                return widths
            }
            var violated = false
            for i in basis.indices where !frozen[i] {
                let width = basis[i] + free * basis[i] / scaled
                if width < floor[i] {
                    widths[i] = floor[i]
                    frozen[i] = true
                    violated = true
                } else {
                    widths[i] = width
                }
            }
            if !violated { return widths }
        }
    }

    /// A single-line field's ideal width, its basis in a weightless Row, as the web's: an `<input>` is as wide as 20
    /// characters of its font whatever it holds (HTML's default `size`), 166px of the field's `text-hz-md` in
    /// Chromium, so the web well is 190 wide with its 12 + 12 padding, 24 more with a leading icon (16 and the 8 gap)
    /// and 28 with the clear button (20 and the gap). The field still fills the width it is given.
    static func inputBasis(leading: Bool = false, clear: Bool = false) -> CGFloat {
        190 + (leading ? 24 : 0) + (clear ? 28 : 0)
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
