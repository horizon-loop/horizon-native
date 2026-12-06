#if os(macOS)
import AppKit
import HorizonCore
import SwiftUI

// Blueprint (web `Blueprint`, "Wells and keys"): an architecture canvas laid out by `HzBlueprintLayout`.

/// The look of a node kind (web `KIND`): the chip's fill and the glyph's colour and icon.
struct HzBlueprintKindLook {
    let fill: Color
    let glyph: Color
    let icon: HzIcon

    init(_ kind: HzBlueprintKind, _ c: HzDesktopColors) {
        switch kind {
        case .agent: (fill, glyph, icon) = (c.ai2.opacity(0.12), c.ai2, .sparkles)
        case .service: (fill, glyph, icon) = (c.infoTint, c.infoFg, .box)
        case .stream: (fill, glyph, icon) = (c.warningTint, c.warningFg, .broadcast)
        case .function: (fill, glyph, icon) = (c.hover2, c.fgMuted, .cpu)
        case .store: (fill, glyph, icon) = (c.successTint, c.successFg, .database)
        case .library: (fill, glyph, icon) = (c.accentTint, c.accentFg, .layers)
        case .external: (fill, glyph, icon) = (.clear, c.fgSubtle, .globe)
        }
    }
}

/// An architecture canvas (web `Blueprint`): groups sink as wells, typed nodes rise as cards and labelled edges join
/// them (solid data, dashed async, dotted dependency). A flow walks the diagram step by step: the current edge
/// animates, past steps stay lit and the next ones are faint.
///
/// Drag to pan, Cmd-scroll or pinch to zoom (0.4–2; the buttons step by 1.2), fit scales down only. Double-click a
/// group (or press its label) to open it and Escape to go back up. With the canvas focused the arrow keys move between
/// nodes and group labels, Return opens or clicks the focused one, + and - zoom and 0 fits. Under 560 wide it shows one
/// level at a time, top to bottom, with a breadcrumb, and puts the step text over Back and Next.
///
/// `flow`, `step` and `level` are controlled when bound.
public struct HzBlueprint: View {
    @Environment(\.hzDesktopMetrics) private var hz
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
    /// The pan and zoom once the reader moved the view; nil fits the level.
    @State private var touched: HzBlueprintView?
    @State private var viewport: CGSize = .zero
    @State private var dragBase: HzBlueprintView?
    @State private var width: CGFloat = 0
    @State private var flowMenuOpen = false
    @State private var showsFullscreen = false
    @State private var focusVid: String?
    @State private var pointer: CGPoint?
    @State private var wheel = HzBlueprintWheelWatch()
    @FocusState private var canvasFocused: Bool
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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

    // MARK: State

    private var flowBinding: Binding<String> {
        externalFlow ?? Binding(get: { ownFlow }, set: { ownFlow = $0 })
    }
    private var stepBinding: Binding<Int> { externalStep ?? Binding(get: { ownStep }, set: { ownStep = $0 }) }
    private var levelBinding: Binding<String> { externalLevel ?? Binding(get: { ownLevel }, set: { ownLevel = $0 }) }
    private var level: String { HzBlueprintLogic.level(levelBinding.wrappedValue, in: diagram.groups) }
    private var narrow: Bool { width > 0 && width < HzBlueprintLogic.narrowBelow }

    private var layout: HzBlueprintLayout {
        HzBlueprintLayout(nodes: diagram.nodes, groups: diagram.groups, edges: diagram.edges, level: level,
                          narrow: narrow, margin: HzBlueprintLogic.margin(narrow: narrow))
    }

    private func setLevel(_ id: String) {
        levelBinding.wrappedValue = id
        touched = nil
        focusVid = nil
    }

    private func up() { if !level.isEmpty { setLevel(HzBlueprintLogic.parent(of: level, in: diagram.groups)) } }

    private func go(_ index: Int, steps: [HzBlueprintStep]) {
        stepBinding.wrappedValue = min(max(0, index), max(steps.count - 1, 0))
    }

    private func currentView(_ layout: HzBlueprintLayout, viewport size: CGSize) -> HzBlueprintView {
        touched ?? HzBlueprintLogic.fit(layout, viewport: size)
    }

    private func zoom(by factor: CGFloat, at point: CGPoint? = nil) {
        let layout = layout
        let size = viewport
        let base = currentView(layout, viewport: size)
        let centre = point ?? CGPoint(x: (size.width > 0 ? size.width : layout.width) / 2, y: size.height / 2)
        touched = HzBlueprintLogic.zoom(base, by: factor, at: centre)
    }

    // MARK: Body

    public var body: some View {
        let layout = layout
        let flow = HzBlueprintLogic.flow(diagram.flows, id: flowBinding.wrappedValue)
        let steps = flow?.steps ?? []
        let index = HzBlueprintLogic.stepIndex(stepBinding.wrappedValue, in: steps)
        let current = steps.isEmpty ? nil : steps[index]
        let canvasHeight = HzBlueprintLogic.canvasHeight(height, narrow: narrow)
        VStack(alignment: .leading, spacing: 0) {
            if narrow { narrowHeader(flow: flow) } else { wideHeader(flow: flow) }
            canvas(layout, steps: steps, index: index, current: current)
                .frame(height: isFullscreen ? nil : canvasHeight)
                .frame(maxHeight: isFullscreen ? .infinity : nil)
            if let current {
                if narrow {
                    narrowSteps(steps, index: index, current: current)
                } else {
                    wideSteps(steps, index: index, current: current)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .clipShape(RoundedRectangle(cornerRadius: isFullscreen ? 0 : hz.radius.card))
        .hzAgentCard()
        .modifier(HzMeasuredWidth(width: $width))
        .overlayPreferenceValue(HzBlueprintZoomKey.self) { anchor in
            // The percent sits in the header but follows the canvas's view; the canvas spans the card, so its fit is
            // measured here too (a still render has no second pass to carry it over).
            GeometryReader { proxy in
                if let anchor {
                    let rect = proxy[anchor]
                    let zoom = touched?.zoom ?? HzBlueprintLogic.fit(layout, viewport: CGSize(
                        width: proxy.size.width, height: isFullscreen ? viewport.height : canvasHeight)).zoom
                    Text(HzBlueprintLogic.percent(zoom))
                        .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                        .foregroundStyle(theme.colors.fgMuted)
                        .fixedSize()
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .accessibilityLabel("Zoom \(HzBlueprintLogic.percent(zoom))")
                }
            }
        }
        .sheet(isPresented: $showsFullscreen) {
            HzBlueprint(diagram, flow: flowBinding, defaultFlow: nil, step: stepBinding, defaultStep: 0,
                        level: levelBinding, defaultLevel: "", height: nil, onNodeClick: onNodeClick,
                        isFullscreen: true)
                .frame(minWidth: hz(960), idealWidth: hz(1200), minHeight: hz(640), idealHeight: hz(800))
                .hzDesktopTheme(theme)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(diagram.title ?? "Blueprint")
    }

    // MARK: Header

    private func wideHeader(flow: HzBlueprintFlow?) -> some View {
        HStack(spacing: hz(T.Space.s10)) {
            VStack(alignment: .leading, spacing: 0) {
                title
                if level.isEmpty {
                    Text(verbatim: HzBlueprintLogic.summary(groups: diagram.groups.count, nodes: diagram.nodes.count))
                        .hzFont(HzDesktopTextStyle(hz.type.xs)).foregroundStyle(theme.colors.fgMuted)
                        .lineLimit(1).truncationMode(.tail)
                } else {
                    breadcrumb
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let flow { flowMenu(flow) }
            HStack(spacing: hz(T.Space.s2)) {
                hzRoundButton(.minus, label: "Zoom out", variant: .ghost,
                              isEnabled: (touched?.zoom ?? 1) > HzBlueprintLogic.minZoom) {
                    zoom(by: 1 / HzBlueprintLogic.zoomStep)
                }
                percentSlot
                hzRoundButton(.plus, label: "Zoom in", variant: .ghost,
                              isEnabled: (touched?.zoom ?? 1) < HzBlueprintLogic.maxZoom) {
                    zoom(by: HzBlueprintLogic.zoomStep)
                }
                hzRoundButton(.scan, label: "Fit to view", variant: .ghost) { touched = nil }
            }
            .padding(.horizontal, hz(T.Space.s2))
            .frame(height: T.Size.controlSm)
            .hzWell(in: Capsule())
            fullscreenButton
        }
        .padding(.horizontal, hz(14))
        .padding(.vertical, hz(T.Space.s12))
    }

    private func narrowHeader(flow: HzBlueprintFlow?) -> some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
            HStack(spacing: hz(T.Space.s8)) {
                title.frame(maxWidth: .infinity, alignment: .leading)
                fullscreenButton
            }
            if !level.isEmpty || flow != nil {
                HStack(spacing: hz(T.Space.s8)) {
                    if !level.isEmpty { breadcrumb }
                    Spacer(minLength: 0)
                    if let flow { flowMenu(flow) }
                }
            }
        }
        .padding(.horizontal, hz(14))
        .padding(.vertical, hz(T.Space.s12))
    }

    private var title: some View {
        Text(verbatim: diagram.title ?? "")
            .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
            .foregroundStyle(theme.colors.fg)
            .lineLimit(1).truncationMode(.tail)
            .accessibilityAddTraits(.isHeader)
    }

    /// Where the header's zoom percent goes (drawn by the card's preference overlay).
    private var percentSlot: some View {
        Color.clear.frame(minWidth: hz(32), maxHeight: .infinity).fixedSize(horizontal: true, vertical: false)
            .anchorPreference(key: HzBlueprintZoomKey.self, value: .bounds) { $0 }
    }

    private var breadcrumb: some View {
        let crumbs = HzBlueprintLogic.crumbs(level, in: diagram.groups)
        let style = HzDesktopTextStyle(hz.type.sm)
        return HStack(spacing: hz(5)) {
            HzRoundIconButton(icon: .chevronLeft, label: "Up one level", size: hz(20), action: up)
                .padding(.leading, -hz(T.Space.s4))
            crumbButton("Overview") { setLevel("") }
            ForEach(Array(crumbs.enumerated()), id: \.element.id) { index, group in
                Text("/").hzFont(style).foregroundStyle(theme.colors.fgSubtle).accessibilityHidden(true)
                if index == crumbs.count - 1 {
                    Text(verbatim: group.label).hzFont(style.weighted(T.Typography.Weight.medium))
                        .foregroundStyle(theme.colors.fg).lineLimit(1)
                        .accessibilityAddTraits(.isSelected)
                } else {
                    crumbButton(group.label) { setLevel(group.id) }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Diagram level")
    }

    private func crumbButton(_ label: String, action: @escaping () -> Void) -> some View {
        HzPressable(action: action) { interaction in
            Text(verbatim: label).hzFont(HzDesktopTextStyle(hz.type.sm))
                .foregroundStyle(interaction.isHovered ? theme.colors.fg : theme.colors.fgMuted)
                .lineLimit(1)
                .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.chip))
        }
        .accessibilityLabel(label)
    }

    private func flowMenu(_ flow: HzBlueprintFlow) -> some View {
        let selection = Binding<String>(get: { flow.id }, set: { id in
            flowBinding.wrappedValue = id
            stepBinding.wrappedValue = 0
        })
        return HzButton(flow.label, variant: .secondary, size: .sm, leading: .play, trailing: .chevronDown) {
            flowMenuOpen.toggle()
        }
        .frame(maxWidth: hz(224))
        .fixedSize()
        .hzDropdownMenu(isPresented: $flowMenuOpen,
                        items: [HzMenuItem(id: "flows", label: "Flows",
                                           kind: .radio(selection: selection,
                                                        options: diagram.flows.map { HzMenuOption($0.id, $0.label) }))],
                        align: .end)
        .accessibilityLabel("Flow: \(flow.label)")
    }

    private var fullscreenButton: some View {
        hzRoundButton(isFullscreen ? .minimize : .maximize, label: isFullscreen ? "Exit full screen" : "Full screen",
                      variant: .secondary) {
            if isFullscreen { NSApp.keyWindow?.sheetParent?.endSheet(NSApp.keyWindow!) } else { showsFullscreen = true }
        }
    }

    // MARK: Canvas

    private func canvas(_ layout: HzBlueprintLayout, steps: [HzBlueprintStep], index: Int,
                        current: HzBlueprintStep?) -> some View {
        let states = HzBlueprintLogic.edgeStates(layout, steps: steps, index: index)
        let lit = HzBlueprintLogic.lit(layout, step: current)
        return GeometryReader { proxy in
            let size = proxy.size
            let view = currentView(layout, viewport: size)
            ZStack(alignment: .topLeading) {
                theme.colors.panel
                HzDotGrid(color: theme.colors.lineStrong.opacity(0.8))
                content(layout, states: states, lit: lit)
                    .scaleEffect(view.zoom, anchor: .topLeading)
                    .offset(x: view.x, y: view.y)
                if !narrow {
                    if !layout.edges.isEmpty { legend(layout, flows: !steps.isEmpty) }
                    if !layout.outline.isEmpty {
                        HzBlueprintMinimap(layout: layout, view: view, viewport: size) { x, y in
                            touched = HzBlueprintView(zoom: view.zoom, x: size.width / 2 - x * view.zoom,
                                                      y: size.height / 2 - y * view.zoom)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(.trailing, hz(T.Space.s12))
                        .padding(.bottom, hz(T.Space.s10))
                    }
                } else {
                    zoomPill
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(hz(T.Space.s10))
                }
            }
            .onChange(of: size, initial: true) { _, new in viewport = new }
            .gesture(DragGesture(minimumDistance: 4)
                .onChanged { drag in
                    let base = dragBase ?? view
                    if dragBase == nil { dragBase = view }
                    touched = HzBlueprintView(zoom: base.zoom, x: base.x + drag.translation.width,
                                              y: base.y + drag.translation.height)
                }
                .onEnded { _ in dragBase = nil })
            .simultaneousGesture(MagnifyGesture()
                .onChanged { magnify in
                    let base = dragBase ?? view
                    if dragBase == nil { dragBase = view }
                    touched = HzBlueprintLogic.zoom(base, by: magnify.magnification, at: magnify.startLocation)
                }
                .onEnded { _ in dragBase = nil })
            .onContinuousHover { phase in
                if case .active(let point) = phase { pointer = point } else { pointer = nil }
            }
            .onChange(of: pointer != nil && !isStatic, initial: true) { _, watching in
                if watching {
                    wheel.start { delta in zoom(by: exp(-delta * 0.0025), at: pointer) }
                } else {
                    wheel.stop()
                }
            }
            .onDisappear { wheel.stop() }
        }
        .clipped()
        .contentShape(Rectangle())
        .focusable(interactions: .edit)
        .focused($canvasFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { press in onKey(press, layout: layout) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(level.isEmpty ? "Diagram"
            : "\(diagram.groups.first { $0.id == level }?.label ?? level), opened")
    }

    private func content(_ layout: HzBlueprintLayout, states: [String: HzBlueprintEdgeState],
                         lit: Set<String>) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(layout.groups.filter { !$0.collapsed }, id: \.vid) { group in
                HzBlueprintGroupWell(group: group, narrow: narrow, focused: canvasFocused && focusVid == group.vid) {
                    setLevel(group.group.id)
                }
                .offset(x: group.box.minX, y: group.box.minY)
            }
            ForEach(layout.edges, id: \.key) { edge in
                HzBlueprintEdgeView(edge: edge, state: states[edge.key] ?? .off,
                                    animated: !reduceMotion && !isStatic)
            }
            ForEach(layout.groups.filter(\.collapsed), id: \.vid) { group in
                HzBlueprintGroupCard(group: group, lit: lit.contains(group.vid),
                                     focused: canvasFocused && focusVid == group.vid) { setLevel(group.group.id) }
                    .offset(x: group.box.minX, y: group.box.minY)
            }
            ForEach(layout.nodes, id: \.vid) { laid in
                HzBlueprintNodeView(laid: laid, lit: lit.contains(laid.vid),
                                    focused: canvasFocused && focusVid == laid.vid) { onNodeClick?(laid.node.id) }
                    .offset(x: laid.box.minX, y: laid.box.minY)
            }
            ForEach(layout.ports, id: \.vid) { port in
                HzBlueprintPortView(port: port).offset(x: port.box.minX, y: port.box.minY)
            }
            ForEach(layout.edges.filter { $0.label != nil }, id: \.key) { edge in
                HzBlueprintChip(text: edge.label!.text, state: states[edge.key] ?? .off)
                    .position(edge.label!.point)
            }
        }
        .frame(width: layout.width, height: layout.height, alignment: .topLeading)
    }

    private func legend(_ layout: HzBlueprintLayout, flows: Bool) -> some View {
        let kinds = Set(layout.edges.map(\.kind))
        return HStack(spacing: hz(T.Space.s12)) {
            if kinds.contains(.data) { legendItem("data", dash: [], color: theme.colors.lineStrong, width: 1.5) }
            if kinds.contains(.async) { legendItem("async", dash: [3, 3], color: theme.colors.lineStrong, width: 1.5) }
            if kinds.contains(.dependency) {
                legendItem("dependency", dash: [2, 2], color: theme.colors.lineStrong, width: 2)
            }
            if flows { legendItem("flow", dash: [], color: theme.colors.accent, width: 2) }
        }
        .hzFont(HzDesktopTextStyle(hz.type.xs))
        .foregroundStyle(theme.colors.fgMuted)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .padding(.leading, hz(14))
        .padding(.bottom, hz(T.Space.s10))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func legendItem(_ label: String, dash: [CGFloat], color: Color, width: CGFloat) -> some View {
        HStack(spacing: hz(5)) {
            Path { path in
                path.move(to: CGPoint(x: 0, y: width / 2))
                path.addLine(to: CGPoint(x: 18, y: width / 2))
            }
            .stroke(color, style: StrokeStyle(lineWidth: width, dash: dash))
            .frame(width: hz(18), height: width)
            Text(label)
        }
    }

    private var zoomPill: some View {
        HStack(spacing: hz(T.Space.s6)) {
            percentSlot.frame(height: hz(26))
            HzRoundIconButton(icon: .scan, label: "Fit to view", size: hz(22)) { touched = nil }
        }
        .padding(.leading, hz(T.Space.s8))
        .padding(.trailing, hz(T.Space.s2))
        .frame(height: hz(26))
        .hzBoxShadow([theme.ring(theme.colors.line)] + theme.shadows.elevation1, fill: .color(theme.colors.surface),
                     in: Capsule())
    }

    // MARK: Keys

    private func onKey(_ press: KeyPress, layout: HzBlueprintLayout) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .control, .option]) else { return .ignored }
        switch press.key {
        case KeyEquivalent("+"), KeyEquivalent("="): zoom(by: HzBlueprintLogic.zoomStep); return .handled
        case KeyEquivalent("-"): zoom(by: 1 / HzBlueprintLogic.zoomStep); return .handled
        case KeyEquivalent("0"): touched = nil; return .handled
        case .escape where !level.isEmpty: up(); return .handled
        case .return, .space:
            guard let vid = focusVid else { return .ignored }
            if vid.hasPrefix("g:") { setLevel(String(vid.dropFirst(2))) }
            if vid.hasPrefix("n:") { onNodeClick?(String(vid.dropFirst(2))) }
            return .handled
        default: break
        }
        let directions: [KeyEquivalent: (CGFloat, CGFloat)] = [.rightArrow: (1, 0), .leftArrow: (-1, 0),
                                                               .downArrow: (0, 1), .upArrow: (0, -1)]
        guard let direction = directions[press.key] else { return .ignored }
        let items = HzBlueprintFocus.items(layout)
        guard let here = items.first(where: { $0.vid == focusVid }) else {
            focusVid = items.first?.vid
            return .handled
        }
        if let next = HzBlueprintFocus.next(from: here, in: items, direction: direction) {
            focusVid = next.vid
            reveal(next.box)
        }
        return .handled
    }

    /// Moves a focused box into the view, 8 from the edges.
    private func reveal(_ box: CGRect) {
        let layout = layout
        let view = currentView(layout, viewport: viewport)
        let width = viewport.width > 0 ? viewport.width : layout.width
        let left = view.x + box.minX * view.zoom, top = view.y + box.minY * view.zoom
        let right = left + box.width * view.zoom, bottom = top + box.height * view.zoom
        let dx = left < 8 ? 8 - left : right > width - 8 ? width - 8 - right : 0
        let dy = top < 8 ? 8 - top : bottom > viewport.height - 8 ? viewport.height - 8 - bottom : 0
        if dx != 0 || dy != 0 { touched = HzBlueprintView(zoom: view.zoom, x: view.x + dx, y: view.y + dy) }
    }

    // MARK: Step bar

    private func dots(_ count: Int, index: Int) -> some View {
        HStack(spacing: hz(T.Space.s4)) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i < index ? theme.colors.accent.opacity(0.5) : i == index ? theme.colors.accent
                        : theme.colors.lineStrong)
                    .frame(width: i == index ? 16 : 6, height: hz(6))
            }
        }
        .accessibilityHidden(true)
    }

    private func stepCount(_ index: Int, of count: Int) -> some View {
        Text("Step \(index + 1) of \(count)")
            .hzFont(HzDesktopTextStyle(hz.type.xs, weight: T.Typography.Weight.semibold))
            .foregroundStyle(theme.colors.accentFg).fixedSize()
    }

    @ViewBuilder private func stepChip(_ current: HzBlueprintStep) -> some View {
        if let chip = HzBlueprintLogic.chip(diagram.edges, step: current) {
            Text(verbatim: chip)
                .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono, weight: T.Typography.Weight.medium))
                .foregroundStyle(theme.colors.accentFg).fixedSize()
                .padding(.horizontal, hz(7))
                .frame(height: hz(18))
                .background(Capsule().fill(theme.colors.accentTint))
        }
    }

    private func wideSteps(_ steps: [HzBlueprintStep], index: Int, current: HzBlueprintStep) -> some View {
        HStack(spacing: hz(T.Space.s10)) {
            hzRoundButton(.chevronLeft, label: "Previous step", variant: .secondary, isEnabled: index > 0) {
                go(index - 1, steps: steps)
            }
            hzRoundButton(.chevronRight, label: "Next step", variant: .secondary, isEnabled: index < steps.count - 1) {
                go(index + 1, steps: steps)
            }
            dots(steps.count, index: index)
            stepCount(index, of: steps.count)
            Text(verbatim: current.text).hzFont(HzDesktopTextStyle(hz.type.sm))
                .foregroundStyle(theme.colors.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.updatesFrequently)
            stepChip(current)
        }
        .padding(.horizontal, hz(14))
        .padding(.vertical, hz(T.Space.s10))
        .hzHairlineTop()
    }

    private func narrowSteps(_ steps: [HzBlueprintStep], index: Int, current: HzBlueprintStep) -> some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
            HStack(spacing: hz(T.Space.s8)) {
                dots(steps.count, index: index)
                stepCount(index, of: steps.count)
                Spacer(minLength: 0)
                stepChip(current)
            }
            HzWrappedText(current.text, style: HzDesktopTextStyle(hz.type.sm)).foregroundStyle(theme.colors.fg)
            HStack(spacing: hz(T.Space.s8)) {
                HzButton("Back", variant: .secondary, size: .lg, fullWidth: true, leading: .chevronLeft) {
                    go(index - 1, steps: steps)
                }
                .disabled(index == 0)
                HzButton("Next", variant: .primary, size: .lg, fullWidth: true, trailing: .chevronRight) {
                    go(index + 1, steps: steps)
                }
                .disabled(index >= steps.count - 1)
            }
        }
        .padding(.horizontal, hz(14))
        .padding(.top, hz(T.Space.s12))
        .padding(.bottom, hz(14))
    }
}

/// Where the header's zoom percent goes (the header's well, or the narrow canvas's pill).
struct HzBlueprintZoomKey: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// The canvas's arrow-key targets (web `focusables`): group labels (a 160 × 28 box at the group's corner; closed
/// groups whole) and nodes.
enum HzBlueprintFocus {
    struct Item {
        let vid: String
        let box: CGRect
    }

    static func items(_ layout: HzBlueprintLayout) -> [Item] {
        layout.groups.map { g in
            Item(vid: g.vid, box: g.collapsed ? g.box : CGRect(x: g.box.minX, y: g.box.minY,
                                                               width: min(g.box.width, 160), height: 28))
        } + layout.nodes.map { Item(vid: $0.vid, box: $0.box) }
    }

    /// The nearest item in `direction`: more than 4 ahead, scored by the distance along plus twice the distance across.
    static func next(from here: Item, in items: [Item], direction: (CGFloat, CGFloat)) -> Item? {
        var best: (Item, CGFloat)?
        for item in items where item.vid != here.vid {
            let dx = item.box.midX - here.box.midX, dy = item.box.midY - here.box.midY
            let along = dx * direction.0 + dy * direction.1
            guard along > 4 else { continue }
            let score = along + abs(dx * direction.1 + dy * direction.0) * 2
            if best == nil || score < best!.1 { best = (item, score) }
        }
        return best?.0
    }
}

/// An open group: a well (depth 1: tray radius, well fill and shadow) or a dashed card (deeper: card radius, 1px
/// dashed line-strong, surface at 45%), its caps label 12 from the left (narrow: right) and 9 from the top. A double
/// click or the label opens it.
private struct HzBlueprintGroupWell: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let group: HzBlueprintLayout.LaidGroup
    let narrow: Bool
    let focused: Bool
    let open: () -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let top = group.depth <= 1
        let shape = RoundedRectangle(cornerRadius: top ? hz.radius.tray : hz.radius.card)
        ZStack(alignment: narrow ? .topTrailing : .topLeading) {
            if top {
                Color.clear.hzWell(in: shape)
            } else {
                shape.fill(theme.colors.surface.opacity(0.45))
                shape.inset(by: 0.5).stroke(theme.colors.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            HzPressable(focusable: false, action: open) { _ in
                HStack(spacing: hz(T.Space.s6)) {
                    Text(verbatim: group.group.label)
                    Text("\(group.count)").fontWeight(.regular).opacity(0.7)
                }
                .hzFont(HzDesktopTextStyle(family: .mono, size: 10, lineHeight: 12, weight: T.Typography.Weight.medium,
                                           tracking: 0.1, uppercase: true))
                .foregroundStyle(theme.colors.fgSubtle)
                .fixedSize()
                .hzFocusRing(focused, in: RoundedRectangle(cornerRadius: hz.radius.chip))
            }
            .accessibilityLabel("Open \(group.group.label), \(HzBlueprintLogic.nodes(group.nodes))")
            .padding(.top, hz(9))
            .padding(.horizontal, hz(T.Space.s12))
        }
        .frame(width: group.box.width, height: group.box.height)
        .contentShape(shape)
        .onTapGesture(count: 2, perform: open)
    }
}

/// A closed group on the narrow overview: a node-sized well card with the label, "N nodes" and a chevron.
private struct HzBlueprintGroupCard: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let group: HzBlueprintLayout.LaidGroup
    let lit: Bool
    let focused: Bool
    let open: () -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        HzPressable(focusable: false, action: open) { interaction in
            HStack(spacing: hz(9)) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: group.group.label)
                        .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                        .foregroundStyle(theme.colors.fg).lineLimit(1)
                    Text(HzBlueprintLogic.nodes(group.nodes)).hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                        .foregroundStyle(theme.colors.fgMuted).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HzIconView(.chevronRight, size: 14).foregroundStyle(theme.colors.fgSubtle)
            }
            .padding(.horizontal, hz(T.Space.s10))
            .frame(width: group.box.width, height: group.box.height)
            .hzBoxShadow(lit ? HzBlueprintNodeView.currentShadows(theme) : theme.shadows.well,
                         fill: .color(interaction.isHovered ? theme.colors.hover : theme.colors.well), in: shape)
            .hzFocusRing(focused, in: shape)
        }
        .accessibilityLabel("Open \(group.group.label), \(HzBlueprintLogic.nodes(group.nodes))")
    }
}

/// A node (web node button): card radius, 10 sideways, 9 between; surface, elevation 1 and a line ring (hover:
/// elevation 2); an external node is transparent inside a dashed line-strong border. The 28 kind chip (key radius, 16
/// glyph), the label (base medium) over the detail (mono xs muted). The current step's nodes: a 2px accent ring, a
/// 6px accent halo at 18% and elevation 2.
struct HzBlueprintNodeView: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let laid: HzBlueprintLayout.LaidNode
    let lit: Bool
    let focused: Bool
    let click: () -> Void
    @Environment(\.hzDesktopTheme) private var theme

    static func currentShadows(_ theme: HzDesktopTheme) -> [HzShadowLayer] {
        [theme.ring(theme.colors.accent, width: 2), theme.ring(theme.colors.accent.opacity(0.18), width: 6)]
            + theme.shadows.elevation2
    }

    var body: some View {
        let node = laid.node
        let look = HzBlueprintKindLook(node.kind, theme.colors)
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        let external = node.kind == .external
        HzPressable(focusable: false, action: click) { interaction in
            HStack(spacing: hz(9)) {
                HzIconView(look.icon, size: 16).foregroundStyle(look.glyph)
                    .frame(width: hz(28), height: hz(28))
                    .background(RoundedRectangle(cornerRadius: hz.radius.key).fill(look.fill))
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: node.label)
                        .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                        .foregroundStyle(theme.colors.fg).lineLimit(1).truncationMode(.tail)
                    if let detail = node.detail {
                        Text(verbatim: detail).hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                            .foregroundStyle(theme.colors.fgMuted).lineLimit(1).truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, hz(T.Space.s10))
            .frame(width: laid.box.width, height: laid.box.height)
            .hzBoxShadow(lit ? Self.currentShadows(theme)
                : external ? [] : [theme.ring(theme.colors.line)]
                    + (interaction.isHovered ? theme.shadows.elevation2 : theme.shadows.elevation1),
                fill: external ? .none : .color(theme.colors.surface), in: shape)
            .overlay {
                if external {
                    shape.inset(by: 0.5).stroke(theme.colors.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .hzFocusRing(focused, in: shape)
        }
        .accessibilityLabel("\(node.kind.label): \(node.label)")
        .accessibilityValue(node.detail ?? "")
    }
}

/// A port for an edge that leaves the open level: a capsule (dashed line-strong border, surface, 10 sideways, xs
/// muted), "from X" after a 12 corner arrow, "to Y".
private struct HzBlueprintPortView: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let port: HzBlueprintLayout.LaidPort
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HStack(spacing: hz(T.Space.s4)) {
            if port.direction == .in { HzIconView(.cornerDownRight, size: 12) }
            Text(verbatim: port.label).hzFont(HzDesktopTextStyle(hz.type.xs)).fixedSize()
        }
        .foregroundStyle(theme.colors.fgMuted)
        .frame(width: port.box.width, height: port.box.height)
        .background(Capsule().fill(theme.colors.surface))
        .overlay { Capsule().inset(by: 0.5).stroke(theme.colors.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }
    }
}

/// An edge: the rounded route with an 8 arrowhead (web marker), 1.5 line-strong, dashed by kind (async 5 5,
/// dependency 1.5 4). In a flow: past accent; current accent 2.25, dashes 6 4 flowing toward the target (still under
/// reduced motion) with an accent glow; next accent at 45%, dashes 4 4.
private struct HzBlueprintEdgeView: View {
    let edge: HzBlueprintLayout.LaidEdge
    let state: HzBlueprintEdgeState
    let animated: Bool
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let c = theme.colors
        let color: Color = switch state {
        case .off: c.lineStrong
        case .past, .current: c.accent
        case .next: c.accent.opacity(0.45)
        }
        let dash: [CGFloat] = switch state {
        case .current: [6, 4]
        case .next: [4, 4]
        default: edge.kind == .async ? [5, 5] : edge.kind == .dependency ? [1.5, 4] : []
        }
        let path = Path(HzBlueprintLayout.roundedPath(edge.points))
        let width: CGFloat = state == .current ? 2.25 : 1.5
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
            arrow.fill(state == .off ? c.lineStrong : c.accent)
        }
        .shadow(color: state == .current ? c.accent.opacity(0.7) : .clear, radius: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// web: marker `M0 0 L8 4 L0 8 Z`, tip on the end point, along the last segment.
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

/// An edge's label chip: 18 high, 6 sideways, chip radius, xs, a 1px ring. Off: surface, muted, line; in a flow:
/// accent text and an accent ring at 35% (current on the accent tint, next at 75% opacity).
private struct HzBlueprintChip: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let text: String
    let state: HzBlueprintEdgeState
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let c = theme.colors
        let off = state == .off
        Text(verbatim: text)
            .hzFont(HzDesktopTextStyle(family: .sans, size: 11, lineHeight: 18))
            .foregroundStyle(off ? c.fgMuted : c.accentFg)
            .fixedSize()
            .padding(.horizontal, hz(T.Space.s6))
            .frame(height: hz(18))
            .hzBoxShadow([theme.ring(off ? c.line : c.accent.opacity(0.35))],
                         fill: .color(state == .current ? c.accentTint : c.surface),
                         in: RoundedRectangle(cornerRadius: hz.radius.chip))
            .opacity(state == .next ? 0.75 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The minimap (web `Minimap`): 104 × 60, control radius, surface at 85%, elevation 1 and a line ring; the level's
/// top items as line-strong blocks at 70% and the visible area as a 1.5 accent frame. A click moves the view there.
private struct HzBlueprintMinimap: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let layout: HzBlueprintLayout
    let view: HzBlueprintView
    let viewport: CGSize
    let jump: (CGFloat, CGFloat) -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let w: CGFloat = 104, h: CGFloat = 60, p: CGFloat = 3
        let s = min((w - p * 2) / layout.width, (h - p * 2) / layout.height)
        let ox = (w - layout.width * s) / 2, oy = (h - layout.height * s) / 2
        let vx = max(0, -view.x / view.zoom), vy = max(0, -view.y / view.zoom)
        let vw = min(layout.width - vx, viewport.width / view.zoom), vh = min(layout.height - vy, viewport.height / view.zoom)
        ZStack(alignment: .topLeading) {
            ForEach(Array(layout.outline.enumerated()), id: \.offset) { _, box in
                theme.colors.lineStrong.opacity(0.7)
                    .frame(width: max(2, box.width * s), height: max(2, box.height * s))
                    .offset(x: ox + box.minX * s, y: oy + box.minY * s)
            }
            RoundedRectangle(cornerRadius: hz.radius.chip)
                .inset(by: 0.75)
                .stroke(theme.colors.accent, lineWidth: 1.5)
                .frame(width: max(6, vw * s) + 2, height: max(6, vh * s) + 2)
                .offset(x: ox + vx * s - 1, y: oy + vy * s - 1)
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .hzBoxShadow([theme.ring(theme.colors.line)] + theme.shadows.elevation1,
                     fill: .color(theme.colors.surface.opacity(0.85)), in: RoundedRectangle(cornerRadius: hz.radius.control))
        .contentShape(Rectangle())
        .onTapGesture { point in jump((point.x - ox) / s, (point.y - oy) / s) }
        .accessibilityHidden(true)
    }
}

/// Watches Cmd- or Ctrl-scroll while the pointer is over the canvas and hands the wheel delta to `zoom` (a plain
/// wheel scrolls the page).
@MainActor
final class HzBlueprintWheelWatch {
    private var monitor: Any?

    func start(_ zoom: @escaping (CGFloat) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard event.modifierFlags.contains(.command) || event.modifierFlags.contains(.control) else { return event }
            zoom(-event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 10))
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
#endif
