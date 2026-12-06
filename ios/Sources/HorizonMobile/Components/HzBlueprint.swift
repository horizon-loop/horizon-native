#if os(iOS)
import HorizonCore
import SwiftUI

/// An architecture canvas (web `Blueprint`, its narrow layout): one level at a time, top to bottom. Groups sink as
/// wells (the overview shows top-level groups as closed cards; tap one to open it), typed nodes rise as cards and
/// labelled edges join them (solid data, dashed async, dotted dependency); edges that leave the open level end at
/// "from X" / "to Y" ports. A flow walks the diagram: the current edge flows, past steps stay lit, the next are faint.
///
/// Drag to pan, pinch to zoom (0.4–2), the pill's button fits; the breadcrumb goes back up. Under the canvas: the
/// step dots and count, the step's text, Back and Next. The full-screen button opens it over everything.
/// `flow`, `step` and `level` are controlled when bound.
public struct HzBlueprint: View {
    @Environment(\.hzMetrics) private var hz
    let diagram: HzBlueprintDiagram
    let externalFlow: Binding<String>?
    let externalStep: Binding<Int>?
    let externalLevel: Binding<String>?
    let height: CGFloat?
    let onNodeClick: ((String) -> Void)?
    let isFullscreen: Bool

    @State private var ownFlow: String
    @State private var ownStep: Int
    @State private var ownLevel: String
    @State private var touched: HzBlueprintView?
    @State private var gestureBase: HzBlueprintView?
    @State private var showsFullscreen = false
    @Environment(\.hzTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    public init(_ diagram: HzBlueprintDiagram, flow: Binding<String>? = nil, defaultFlow: String? = nil,
                step: Binding<Int>? = nil, defaultStep: Int = 0, level: Binding<String>? = nil,
                defaultLevel: String = "", height: CGFloat? = nil, onNodeClick: ((String) -> Void)? = nil) {
        self.init(diagram, flow: flow, defaultFlow: defaultFlow, step: step, defaultStep: defaultStep, level: level,
                  defaultLevel: defaultLevel, height: height, onNodeClick: onNodeClick, isFullscreen: false)
    }

    init(_ diagram: HzBlueprintDiagram, flow: Binding<String>?, defaultFlow: String?, step: Binding<Int>?,
         defaultStep: Int, level: Binding<String>?, defaultLevel: String, height: CGFloat?,
         onNodeClick: ((String) -> Void)?, isFullscreen: Bool) {
        self.diagram = diagram
        self.externalFlow = flow
        self.externalStep = step
        self.externalLevel = level
        self.height = height
        self.onNodeClick = onNodeClick
        self.isFullscreen = isFullscreen
        _ownFlow = State(initialValue: defaultFlow ?? diagram.flows.first?.id ?? "")
        _ownStep = State(initialValue: defaultStep)
        _ownLevel = State(initialValue: defaultLevel)
    }

    private var flowBinding: Binding<String> { externalFlow ?? Binding(get: { ownFlow }, set: { ownFlow = $0 }) }
    private var stepBinding: Binding<Int> { externalStep ?? Binding(get: { ownStep }, set: { ownStep = $0 }) }
    private var levelBinding: Binding<String> { externalLevel ?? Binding(get: { ownLevel }, set: { ownLevel = $0 }) }
    private var level: String { HzBlueprintLogic.level(levelBinding.wrappedValue, in: diagram.groups) }

    private var layout: HzBlueprintLayout {
        HzBlueprintLayout(nodes: diagram.nodes, groups: diagram.groups, edges: diagram.edges, level: level,
                          narrow: true, margin: HzBlueprintLogic.margin(narrow: true))
    }

    private func setLevel(_ id: String) {
        levelBinding.wrappedValue = id
        touched = nil
    }

    private func go(_ index: Int, steps: [HzBlueprintStep]) {
        HzHaptics.selection()
        stepBinding.wrappedValue = min(max(0, index), max(steps.count - 1, 0))
    }

    public var body: some View {
        let layout = layout
        let flow = HzBlueprintLogic.flow(diagram.flows, id: flowBinding.wrappedValue)
        let steps = flow?.steps ?? []
        let index = HzBlueprintLogic.stepIndex(stepBinding.wrappedValue, in: steps)
        let current = steps.isEmpty ? nil : steps[index]
        VStack(alignment: .leading, spacing: 0) {
            header(flow: flow)
            canvas(layout, steps: steps, index: index, current: current)
                .frame(height: isFullscreen ? nil : HzBlueprintLogic.canvasHeight(height, narrow: true))
                .frame(maxHeight: isFullscreen ? .infinity : nil)
            if let current { stepBar(steps, index: index, current: current) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(RoundedRectangle(cornerRadius: isFullscreen ? 0 : 12))
        .hzAgentCard()
        .fullScreenCover(isPresented: $showsFullscreen) {
            HzBlueprint(diagram, flow: flowBinding, defaultFlow: nil, step: stepBinding, defaultStep: 0,
                        level: levelBinding, defaultLevel: "", height: nil, onNodeClick: onNodeClick, isFullscreen: true)
                .hzTheme(theme)
                .background(theme.colors.card)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(diagram.title ?? "Blueprint")
    }

    // MARK: Header

    private func header(flow: HzBlueprintFlow?) -> some View {
        VStack(alignment: .leading, spacing: hz(8)) {
            HStack(spacing: hz(8)) {
                Text(verbatim: diagram.title ?? "").hzFont(HzAgentType.md.weighted(600))
                    .foregroundStyle(theme.colors.fg).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                keycap(isFullscreen ? .minimize : .maximize, label: isFullscreen ? "Exit full screen" : "Full screen") {
                    if isFullscreen { dismiss() } else { showsFullscreen = true }
                }
            }
            if !level.isEmpty || flow != nil {
                HStack(spacing: hz(8)) {
                    if !level.isEmpty { breadcrumb }
                    Spacer(minLength: 0)
                    if let flow { flowMenu(flow) }
                }
            }
        }
        .padding(.horizontal, hz(14))
        .padding(.vertical, hz(12))
    }

    /// A 26 round raised key with a 14 icon (web secondary `sm` round button), with a 44 target.
    private func keycap(_ icon: HzIcon, label: String, enabled: Bool = true,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HzIconView(icon, size: hz(14)).foregroundStyle(theme.colors.fg)
                .frame(width: hz(26), height: hz(26))
                .background { HzDepthPaint(depth: theme.depths.raised, shape: Circle()) }
                .contentShape(Rectangle().inset(by: -9))
        }
        .buttonStyle(HzPressStyle(shape: Circle()))
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityLabel(label)
    }

    private var breadcrumb: some View {
        let crumbs = HzBlueprintLogic.crumbs(level, in: diagram.groups)
        return HStack(spacing: hz(5)) {
            HzAgentIconButton(icon: .chevronLeft, label: "Up one level", size: hz(20)) {
                setLevel(HzBlueprintLogic.parent(of: level, in: diagram.groups))
            }
            .padding(.leading, hz(-4))
            Button("Overview") { setLevel("") }
                .buttonStyle(.plain).hzFont(HzAgentType.sm).foregroundStyle(theme.colors.muted)
            ForEach(Array(crumbs.enumerated()), id: \.element.id) { index, group in
                Text("/").hzFont(HzAgentType.sm).foregroundStyle(theme.colors.subtle).accessibilityHidden(true)
                if index == crumbs.count - 1 {
                    Text(verbatim: group.label).hzFont(HzAgentType.sm.weighted(500)).foregroundStyle(theme.colors.fg)
                        .lineLimit(1)
                } else {
                    Button(group.label) { setLevel(group.id) }
                        .buttonStyle(.plain).hzFont(HzAgentType.sm).foregroundStyle(theme.colors.muted).lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Diagram level")
    }

    @ViewBuilder private func flowMenu(_ flow: HzBlueprintFlow) -> some View {
        let label = HStack(spacing: hz(6)) {
            HzIconView(.play, size: hz(14))
            Text(verbatim: flow.label).hzFont(HzAgentType.sm.weighted(500)).lineLimit(1)
            HzIconView(.chevronDown, size: hz(14))
        }
        .foregroundStyle(theme.colors.fg)
        .padding(.horizontal, hz(12))
        .frame(height: hz(26))
        .background { HzDepthPaint(depth: theme.depths.raised, shape: Capsule()) }
        .frame(maxWidth: hz(224))
        .contentShape(Rectangle().inset(by: -9))
        if isStatic {
            label // an offscreen render cannot draw a UIKit menu button; its label stands in
        } else {
            Menu {
                Picker("Flow", selection: Binding(get: { flow.id }, set: { id in
                    flowBinding.wrappedValue = id
                    stepBinding.wrappedValue = 0
                })) {
                    ForEach(diagram.flows) { Text($0.label).tag($0.id) }
                }
            } label: {
                label
            }
            .accessibilityLabel("Flow: \(flow.label)")
        }
    }

    // MARK: Canvas

    private func canvas(_ layout: HzBlueprintLayout, steps: [HzBlueprintStep], index: Int,
                        current: HzBlueprintStep?) -> some View {
        let states = HzBlueprintLogic.edgeStates(layout, steps: steps, index: index)
        let lit = HzBlueprintLogic.lit(layout, step: current)
        return GeometryReader { proxy in
            let size = proxy.size
            let view = touched ?? HzBlueprintLogic.fit(layout, viewport: size)
            ZStack(alignment: .topLeading) {
                theme.colors.bg
                HzBlueprintDots(color: theme.colors.grab.opacity(0.8))
                content(layout, states: states, lit: lit)
                    .scaleEffect(view.zoom, anchor: .topLeading)
                    .offset(x: view.x, y: view.y)
                HStack(spacing: hz(6)) {
                    Text(HzBlueprintLogic.percent(view.zoom)).hzFont(.mono(11, line: 14))
                        .foregroundStyle(theme.colors.muted).frame(minWidth: hz(32))
                    HzAgentIconButton(icon: .scan, label: "Fit to view", size: hz(22), color: theme.colors.muted) {
                        touched = nil
                    }
                }
                .padding(.leading, hz(8))
                .padding(.trailing, hz(2))
                .frame(height: hz(26))
                .background { HzDepthPaint(depth: theme.depths.raised, shape: Capsule()) }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(hz(10))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4)
                .onChanged { drag in
                    let base = gestureBase ?? view
                    if gestureBase == nil { gestureBase = view }
                    touched = HzBlueprintView(zoom: base.zoom, x: base.x + drag.translation.width,
                                              y: base.y + drag.translation.height)
                }
                .onEnded { _ in gestureBase = nil })
            .simultaneousGesture(MagnifyGesture()
                .onChanged { magnify in
                    let base = gestureBase ?? view
                    if gestureBase == nil { gestureBase = view }
                    touched = HzBlueprintLogic.zoom(base, by: magnify.magnification, at: magnify.startLocation)
                }
                .onEnded { _ in gestureBase = nil })
        }
        .clipped()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(level.isEmpty ? "Diagram"
            : "\(diagram.groups.first { $0.id == level }?.label ?? level), opened")
    }

    private func content(_ layout: HzBlueprintLayout, states: [String: HzBlueprintEdgeState],
                         lit: Set<String>) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(layout.groups.filter { !$0.collapsed }, id: \.vid) { group in
                groupWell(group).offset(x: group.box.minX, y: group.box.minY)
            }
            ForEach(layout.edges, id: \.key) { edge in
                HzBlueprintEdgeView(edge: edge, state: states[edge.key] ?? .off, animated: !reduceMotion && !isStatic)
            }
            ForEach(layout.groups.filter(\.collapsed), id: \.vid) { group in
                groupCard(group, lit: lit.contains(group.vid)).offset(x: group.box.minX, y: group.box.minY)
            }
            ForEach(layout.nodes, id: \.vid) { laid in
                HzBlueprintNodeView(laid: laid, lit: lit.contains(laid.vid)) { onNodeClick?(laid.node.id) }
                    .offset(x: laid.box.minX, y: laid.box.minY)
            }
            ForEach(layout.ports, id: \.vid) { port in
                HStack(spacing: hz(4)) {
                    if port.direction == .in { HzIconView(.cornerDownRight, size: hz(12)) }
                    Text(verbatim: port.label).hzFont(HzAgentType.xs).fixedSize()
                }
                .foregroundStyle(theme.colors.muted)
                .frame(width: port.box.width, height: port.box.height)
                .background(Capsule().fill(theme.colors.card))
                .overlay { Capsule().strokeBorder(theme.colors.grab, style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }
                .offset(x: port.box.minX, y: port.box.minY)
            }
            ForEach(layout.edges.filter { $0.label != nil }, id: \.key) { edge in
                HzBlueprintChip(text: edge.label!.text, state: states[edge.key] ?? .off).position(edge.label!.point)
            }
        }
        .frame(width: layout.width, height: layout.height, alignment: .topLeading)
    }

    /// An open group: a sunken well (top level, 16 radius) or a dashed card (deeper: 12 radius, dashed, card at 45%),
    /// its caps label at the top right. Tapping the label opens the group.
    private func groupWell(_ group: HzBlueprintLayout.LaidGroup) -> some View {
        let top = group.depth <= 1
        let shape = RoundedRectangle(cornerRadius: top ? 16 : 12)
        return ZStack(alignment: .topTrailing) {
            if top {
                HzDepthPaint(depth: theme.depths.sunken, shape: shape)
            } else {
                shape.fill(theme.colors.card.opacity(0.45))
                shape.strokeBorder(theme.colors.grab, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            Button { setLevel(group.group.id) } label: {
                HStack(spacing: hz(6)) {
                    Text(verbatim: group.group.label)
                    Text("\(group.count)").opacity(0.7)
                }
                .hzFont(HzTypeStyle(family: .mono, size: 10, lineHeight: 12, weight: 500, tracking: 1, uppercase: true))
                .foregroundStyle(theme.colors.subtle)
                .contentShape(Rectangle().inset(by: -8))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(group.group.label), \(HzBlueprintLogic.nodes(group.nodes))")
            .padding(.top, hz(9))
            .padding(.horizontal, hz(12))
        }
        .frame(width: group.box.width, height: group.box.height)
    }

    /// A closed group on the overview: a node-sized sunken card with the label, "N nodes" and a chevron.
    private func groupCard(_ group: HzBlueprintLayout.LaidGroup, lit: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: hz(12))
        return Button { setLevel(group.group.id) } label: {
            HStack(spacing: hz(9)) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: group.group.label).hzFont(HzAgentType.base.weighted(500))
                        .foregroundStyle(theme.colors.fg).lineLimit(1)
                    Text(HzBlueprintLogic.nodes(group.nodes)).hzFont(.mono(11, line: 14))
                        .foregroundStyle(theme.colors.muted).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HzIconView(.chevronRight, size: hz(14)).foregroundStyle(theme.colors.subtle)
            }
            .padding(.horizontal, hz(10))
            .frame(width: group.box.width, height: group.box.height)
            .background { HzDepthPaint(depth: theme.depths.sunken, shape: shape) }
            .modifier(HzBlueprintCurrent(lit: lit))
        }
        .buttonStyle(HzPressStyle(shape: shape))
        .accessibilityLabel("Open \(group.group.label), \(HzBlueprintLogic.nodes(group.nodes))")
    }

    // MARK: Step bar

    private func stepBar(_ steps: [HzBlueprintStep], index: Int, current: HzBlueprintStep) -> some View {
        VStack(alignment: .leading, spacing: hz(8)) {
            HStack(spacing: hz(8)) {
                HStack(spacing: hz(4)) {
                    ForEach(0..<steps.count, id: \.self) { i in
                        Capsule()
                            .fill(i < index ? theme.colors.accent.opacity(0.5) : i == index ? theme.colors.accent
                                : theme.colors.grab)
                            .frame(width: i == index ? 16 : 6, height: hz(6))
                    }
                }
                .accessibilityHidden(true)
                Text("Step \(index + 1) of \(steps.count)").hzFont(HzAgentType.xs.weighted(600))
                    .foregroundStyle(theme.colors.accentText)
                Spacer(minLength: 0)
                if let chip = HzBlueprintLogic.chip(diagram.edges, step: current) {
                    Text(verbatim: chip).hzFont(.mono(11, line: 14, weight: 500)).foregroundStyle(theme.colors.accentText)
                        .padding(.horizontal, hz(7))
                        .frame(height: hz(18))
                        .background(Capsule().fill(theme.colors.accentTint))
                }
            }
            Text(verbatim: current.text).hzFont(HzAgentType.sm).foregroundStyle(theme.colors.fg)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.updatesFrequently)
            HStack(spacing: hz(8)) {
                HzAgentButton("Back", variant: .secondary, icon: .chevronLeft, fullWidth: true) {
                    go(index - 1, steps: steps)
                }
                .disabled(index == 0)
                HzAgentButton("Next", variant: .primary, icon: .chevronRight, trailing: true, fullWidth: true) {
                    go(index + 1, steps: steps)
                }
                .disabled(index >= steps.count - 1)
            }
        }
        .padding(.horizontal, hz(14))
        .padding(.top, hz(12))
        .padding(.bottom, hz(14))
    }
}

/// The current step's ring: a 2 accent ring and a 6 accent halo at 18%.
private struct HzBlueprintCurrent: ViewModifier {
    @Environment(\.hzMetrics) private var hz
    let lit: Bool
    @Environment(\.hzTheme) private var theme

    func body(content: Content) -> some View {
        content
            .background {
                if lit { RoundedRectangle(cornerRadius: hz(18)).fill(theme.colors.accent.opacity(0.18)).padding(hz(-6)) }
            }
            .overlay {
                if lit { RoundedRectangle(cornerRadius: hz(14)).strokeBorder(theme.colors.accent, lineWidth: 2).padding(hz(-2)) }
            }
    }
}

/// A node: 12 radius, 10 sideways, 9 between, raised; an external node is clear inside a dashed border. The 28 kind
/// chip (8 radius, 16 glyph), the label (13 medium) over the detail (mono 11 muted).
private struct HzBlueprintNodeView: View {
    @Environment(\.hzMetrics) private var hz
    let laid: HzBlueprintLayout.LaidNode
    let lit: Bool
    let click: () -> Void
    @Environment(\.hzTheme) private var theme

    private var look: (fill: Color, glyph: Color, icon: HzIcon) {
        let c = theme.colors
        switch laid.node.kind {
        case .agent: return (c.ai2.opacity(0.12), c.ai2, .sparkles)
        case .service: return (c.accentTint, c.accentText, .box)
        case .stream: return (c.warnTint, c.warnFg, .broadcast)
        case .function: return (c.press, c.muted, .cpu)
        case .store: return (c.okTint, c.okFg, .database)
        case .library: return (c.accentTint, c.accentText, .layers)
        case .external: return (.clear, c.subtle, .globe)
        }
    }

    var body: some View {
        let node = laid.node
        let shape = RoundedRectangle(cornerRadius: hz(12))
        let look = look
        Button(action: click) {
            HStack(spacing: hz(9)) {
                HzIconView(look.icon, size: hz(16)).foregroundStyle(look.glyph)
                    .frame(width: hz(28), height: hz(28))
                    .background(RoundedRectangle(cornerRadius: hz(8)).fill(look.fill))
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: node.label).hzFont(HzAgentType.base.weighted(500)).foregroundStyle(theme.colors.fg)
                        .lineLimit(1)
                    if let detail = node.detail {
                        Text(verbatim: detail).hzFont(.mono(11, line: 14)).foregroundStyle(theme.colors.muted).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, hz(10))
            .frame(width: laid.box.width, height: laid.box.height)
            .background {
                if node.kind == .external {
                    shape.strokeBorder(theme.colors.grab, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                } else {
                    HzDepthPaint(depth: theme.depths.raised, shape: shape)
                }
            }
            .modifier(HzBlueprintCurrent(lit: lit))
        }
        .buttonStyle(HzPressStyle(shape: shape))
        .accessibilityLabel("\(node.kind.label): \(node.label)")
        .accessibilityValue(node.detail ?? "")
    }
}

/// An edge (web path): the rounded route and an 8 arrowhead, 1.5 grab, dashed by kind; in a flow: past accent, current
/// accent 2.25 with flowing 6 4 dashes, next accent at 45% with 4 4 dashes.
private struct HzBlueprintEdgeView: View {
    let edge: HzBlueprintLayout.LaidEdge
    let state: HzBlueprintEdgeState
    let animated: Bool
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let c = theme.colors
        let color: Color = switch state {
        case .off: c.grab
        case .past, .current: c.accent
        case .next: c.accent.opacity(0.45)
        }
        let dash: [CGFloat] = switch state {
        case .current: [6, 4]
        case .next: [4, 4]
        default: edge.kind == .async ? [5, 5] : edge.kind == .dependency ? [1.5, 4] : []
        }
        let width: CGFloat = state == .current ? 2.25 : 1.5
        let path = Path(HzBlueprintLayout.roundedPath(edge.points))
        ZStack(alignment: .topLeading) {
            if state == .current && animated {
                TimelineView(.animation) { context in
                    let phase = -CGFloat(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.8)
                        / 0.8) * 10
                    path.stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round,
                                                          dash: dash, dashPhase: phase))
                }
            } else {
                path.stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
            }
            arrow.fill(state == .off ? c.grab : c.accent)
        }
        .shadow(color: state == .current ? c.accent.opacity(0.7) : .clear, radius: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var arrow: Path {
        let points = edge.points
        guard points.count >= 2, let end = points.last else { return Path() }
        var from = points[points.count - 2]
        for p in points.reversed() where p != end { from = p; break }
        let angle = atan2(end.y - from.y, end.x - from.x)
        var head = Path()
        head.move(to: CGPoint(x: 0, y: -4))
        head.addLine(to: CGPoint(x: 8, y: 0))
        head.addLine(to: CGPoint(x: 0, y: 4))
        head.closeSubpath()
        return head.applying(CGAffineTransform(translationX: -8, y: 0)
            .concatenating(CGAffineTransform(rotationAngle: angle))
            .concatenating(CGAffineTransform(translationX: end.x, y: end.y)))
    }
}

/// An edge's label chip: 18 high, 6 sideways, 6 radius, 11 text, a 1pt ring; in a flow accent text and an accent
/// ring at 35% (current on the accent tint, next at 75%).
private struct HzBlueprintChip: View {
    @Environment(\.hzMetrics) private var hz
    let text: String
    let state: HzBlueprintEdgeState
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let c = theme.colors
        let off = state == .off
        let shape = RoundedRectangle(cornerRadius: hz(6))
        Text(verbatim: text).hzFont(.sans(11, line: 18))
            .foregroundStyle(off ? c.muted : c.accentText)
            .fixedSize()
            .padding(.horizontal, hz(6))
            .frame(height: hz(18))
            .background(shape.fill(state == .current ? c.accentTint : c.card))
            .overlay(shape.strokeBorder(off ? c.hair : c.accent.opacity(0.35), lineWidth: 1))
            .opacity(state == .next ? 0.75 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The canvas dots (web `hz-grid-bg`): a 1pt-radius dot every 16, centred in each tile.
private struct HzBlueprintDots: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            var dots = Path()
            var y: CGFloat = 8
            while y < size.height + 1 {
                var x: CGFloat = 8
                while x < size.width + 1 {
                    dots.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                    x += 16
                }
                y += 16
            }
            context.fill(dots, with: .color(color))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif
