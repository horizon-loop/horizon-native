#if os(macOS)
import HorizonCore
import SwiftUI

/// One step of a workflow (web `FlowNode`).
public struct HzFlowNode: Identifiable, Sendable, Equatable {
    public enum Kind: String, Sendable, CaseIterable {
        case trigger, agent, tool, condition, output

        var icon: HzIcon {
            switch self {
            case .trigger: return .zap
            case .agent: return .sparkles
            case .tool: return .tool
            case .condition: return .gitBranch
            case .output: return .flag
            }
        }

        var label: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
    }

    public enum Status: String, Sendable, CaseIterable {
        case idle, running, done, error

        /// web: FLOW_STATUS_TEXT.
        public var label: String {
            switch self {
            case .idle: return "Not started"
            case .running: return "Running"
            case .done: return "Done"
            case .error: return "Failed"
            }
        }

        var dot: HzStatusDotStatus {
            switch self {
            case .idle: return .idle
            case .running: return .ai
            case .done: return .success
            case .error: return .error
            }
        }
    }

    public var id: String
    public var label: String
    public var kind: Kind
    public var status: Status
    public var detail: String?

    public init(_ id: String, label: String, kind: Kind = .tool, status: Status = .idle, detail: String? = nil) {
        self.id = id
        self.label = label
        self.kind = kind
        self.status = status
        self.detail = detail
    }
}

/// A connection between two workflow steps (web `FlowEdge`), optionally labelled ("yes", "no").
public struct HzFlowEdge: Sendable, Equatable {
    public var from: String
    public var to: String
    public var label: String?

    public init(from: String, to: String, label: String? = nil) {
        self.from = from
        self.to = to
        self.label = label
    }
}

/// The layered layout of a workflow graph (web `layoutFlow`). Cycles are broken by dropping DFS back edges; a node's
/// rank is the longest path reaching it; each rank is centred on a shared axis and ordered by the mean position of
/// its predecessors. Edges are elbows between adjacent ranks; edges that skip ranks (or run backwards) travel in a
/// lane beside the graph so they never cross a node. "u" runs along the ranks (the flow), "v" across them.
public struct HzWorkflowLayout: Sendable, Equatable {
    public enum Direction: String, Sendable, CaseIterable { case vertical, horizontal }

    public struct Placed: Sendable, Equatable {
        public let id: String
        public let rank: Int
        public let index: Int
        public let u: CGFloat
        public let v: CGFloat
        /// Top-leading corner of the node.
        public let origin: CGPoint
    }

    public struct Edge: Sendable, Equatable {
        public let edge: HzFlowEdge
        /// The elbow's corner points, before rounding.
        public let points: [CGPoint]
        /// Centre of the label chip, for labelled edges.
        public let label: CGPoint?
    }

    public static let nodeSize = CGSize(width: 212, height: 64)
    static let pad: CGFloat = 28
    /// The connectors' corner radius.
    public static let corner: CGFloat = 10
    static let laneGap: CGFloat = 18
    static let laneStep: CGFloat = 10
    static let labelRoom: CGFloat = 12
    static let siblingGap: CGFloat = 28
    static func rankGap(_ d: Direction) -> CGFloat { d == .vertical ? 60 : 80 }

    public let placed: [String: Placed]
    /// Node ids per rank, in visual order.
    public let rows: [[String]]
    public let edges: [Edge]
    /// Followers and predecessors of each node, in visual order.
    public let next: [String: [String]]
    public let prev: [String: [String]]
    public let size: CGSize

    public init(nodes: [HzFlowNode], edges allEdges: [HzFlowEdge], direction: Direction) {
        let ids = Set(nodes.map(\.id))
        let valid = allEdges.filter { ids.contains($0.from) && ids.contains($0.to) && $0.from != $0.to }

        var out: [String: [String]] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, []) })
        for e in valid { out[e.from]!.append(e.to) }
        var state: [String: Int] = [:]
        var post: [String] = []
        var fwd: [String: [String]] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, []) })
        func visit(_ id: String) {
            state[id] = 1
            for t in out[id]! {
                if state[t] == 1 { continue } // back edge: closes a cycle
                fwd[id]!.append(t)
                if state[t] == nil { visit(t) }
            }
            state[id] = 2
            post.append(id)
        }
        for n in nodes where state[n.id] == nil { visit(n.id) }

        var rank: [String: Int] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, 0) })
        for id in post.reversed() { for t in fwd[id]! { rank[t] = max(rank[t]!, rank[id]! + 1) } }
        var preds: [String: [String]] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, []) })
        for n in nodes { for t in fwd[n.id]! { preds[t]!.append(n.id) } }

        let rankCount = nodes.isEmpty ? 0 : (rank.values.max() ?? 0) + 1
        var rows: [[String]] = Array(repeating: [], count: rankCount)
        for n in nodes { rows[rank[n.id]!].append(n.id) }

        let node = Self.nodeSize
        let uSize = direction == .vertical ? node.height : node.width
        let vSize = direction == .vertical ? node.width : node.height
        let gap = Self.rankGap(direction)
        func rowSpan(_ n: Int) -> CGFloat { CGFloat(n) * vSize + CGFloat(max(0, n - 1)) * Self.siblingGap }
        let laneCount = valid.filter { rank[$0.to]! != rank[$0.from]! + 1 }.count
        // Lane edges leave and re-enter half a gap beyond the first and last rank: the flow axis gets that much room
        // plus the label chip.
        let u0 = laneCount > 0 ? Self.pad + gap / 2 + Self.labelRoom : Self.pad
        let widest = rows.map { rowSpan($0.count) }.max() ?? 0
        func centre(_ row: [String]) -> [String: CGFloat] {
            Dictionary(uniqueKeysWithValues: row.enumerated().map { i, id in
                (id, Self.pad + (widest - rowSpan(row.count)) / 2 + CGFloat(i) * (vSize + Self.siblingGap))
            })
        }
        var v: [String: CGFloat] = [:]
        for row in rows { v.merge(centre(row)) { $1 } }
        if rows.count > 1 {
            for r in 1..<rows.count {
                func bary(_ id: String) -> CGFloat {
                    let p = preds[id]!
                    if p.isEmpty { return v[id]! }
                    let sum: CGFloat = p.reduce(0) { $0 + v[$1]! }
                    return sum / CGFloat(p.count)
                }
                let keyed: [(id: String, i: Int, b: CGFloat)] = rows[r].enumerated().map { ($1, $0, bary($1)) }
                let sorted = keyed.sorted { a, b in a.b != b.b ? a.b < b.b : a.i < b.i }
                rows[r] = sorted.map(\.id)
                v.merge(centre(rows[r])) { $1 }
            }
        }

        func xy(_ u: CGFloat, _ cv: CGFloat) -> CGPoint { direction == .vertical ? CGPoint(x: cv, y: u) : CGPoint(x: u, y: cv) }
        var placed: [String: Placed] = [:]
        for (r, row) in rows.enumerated() {
            for (index, id) in row.enumerated() {
                let u = u0 + CGFloat(r) * (uSize + gap)
                placed[id] = Placed(id: id, rank: r, index: index, u: u, v: v[id]!, origin: xy(u, v[id]!))
            }
        }

        let laneBase = Self.pad + widest + Self.laneGap
        var lane = 0
        // Labels sit by the target; when several labelled edges enter one node each moves onto its own run.
        var labelledInto: [String: Int] = [:]
        for e in valid where e.label != nil { labelledInto[e.to, default: 0] += 1 }
        self.edges = valid.map { edge in
            let a = placed[edge.from]!, b = placed[edge.to]!
            let s = (a.u + uSize, a.v + vSize / 2)
            let t = (b.u, b.v + vSize / 2)
            let adjacent = b.rank == a.rank + 1
            let mid = s.0 + gap / 2, pre = t.0 - gap / 2
            var pts: [(CGFloat, CGFloat)]
            if adjacent {
                pts = s.1 == t.1 ? [s, t] : [s, (mid, s.1), (mid, t.1), t]
            } else {
                let lv = laneBase + CGFloat(lane) * Self.laneStep
                lane += 1
                pts = [s, (mid, s.1), (mid, lv), (pre, lv), (pre, t.1), t]
            }
            let crowded = (labelledInto[edge.to] ?? 0) > 1
            let labelAt = !crowded ? xy(t.0 - gap / 4, t.1)
                : adjacent ? xy(s.0 + gap / 4, s.1) : xy((mid + pre) / 2, pts[2].1)
            return Edge(edge: edge, points: pts.map { xy($0.0, $0.1) }, label: edge.label == nil ? nil : labelAt)
        }

        var next: [String: [String]] = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, []) })
        var prev = next
        for e in valid {
            next[e.from]!.append(e.to)
            prev[e.to]!.append(e.from)
        }
        func order(_ a: String, _ b: String) -> Bool {
            let pa = placed[a]!, pb = placed[b]!
            return pa.rank != pb.rank ? pa.rank < pb.rank : pa.index < pb.index
        }
        self.next = next.mapValues { $0.sorted(by: order) }
        self.prev = prev.mapValues { $0.sorted(by: order) }

        let ranksSpan = CGFloat(rankCount) * uSize + CGFloat(max(0, rankCount - 1)) * gap
        let lanes = laneCount > 0 ? Self.laneGap + CGFloat(laneCount) * Self.laneStep : 0
        let corner = xy(u0 * 2 + ranksSpan, Self.pad * 2 + widest + lanes)
        self.size = CGSize(width: corner.x, height: corner.y)
        self.placed = placed
        self.rows = rows
    }

    /// The nodes in visual (focus) order.
    public var visual: [String] { rows.flatMap { $0 } }

    /// Rounded polyline (web `roundedPath`): each interior corner becomes a quadratic curve starting and ending `r`
    /// (or half a segment) away from it.
    public static func roundedPath(_ points: [CGPoint], radius r: CGFloat = corner) -> Path {
        var pts: [CGPoint] = []
        for p in points where pts.last != p { pts.append(p) }
        var path = Path()
        guard pts.count >= 2 else { return path }
        path.move(to: pts[0])
        for i in 1..<(pts.count - 1) {
            let a = pts[i - 1], b = pts[i], c = pts[i + 1]
            let la = hypot(a.x - b.x, a.y - b.y), lc = hypot(c.x - b.x, c.y - b.y)
            let k = min(r, la / 2, lc / 2)
            path.addLine(to: CGPoint(x: b.x + (a.x - b.x) / la * k, y: b.y + (a.y - b.y) / la * k))
            path.addQuadCurve(to: CGPoint(x: b.x + (c.x - b.x) / lc * k, y: b.y + (c.y - b.y) / lc * k), control: b)
        }
        path.addLine(to: pts[pts.count - 1])
        return path
    }

    /// Where an arrow key moves focus from `id` (web `WorkflowGraph` keyboard): ahead / back follow the first
    /// follower / predecessor (else the nearest node of the next / previous rank), before / after move within the
    /// rank. Ahead is Down in a vertical graph and Right in a horizontal one; before / after are the cross axis.
    public enum Move: Sendable, Equatable {
        case ahead, back, before, after

        /// The move an arrow key makes in a graph flowing in `direction`; nil for other keys.
        public init?(key: KeyEquivalent, direction: Direction) {
            let vertical = direction == .vertical
            switch key {
            case vertical ? .downArrow : .rightArrow: self = .ahead
            case vertical ? .upArrow : .leftArrow: self = .back
            case vertical ? .rightArrow : .downArrow: self = .after
            case vertical ? .leftArrow : .upArrow: self = .before
            default: return nil
            }
        }
    }

    public func target(from id: String, _ move: Move) -> String? {
        guard let here = placed[id] else { return nil }
        let row = rows[here.rank]
        func nearest(_ rank: Int) -> String? {
            guard rank >= 0, rank < rows.count, let first = rows[rank].first else { return nil }
            return rows[rank].reduce(first) { best, c in
                abs(placed[c]!.v - here.v) < abs(placed[best]!.v - here.v) ? c : best
            }
        }
        switch move {
        case .ahead: return next[id]?.first ?? nearest(here.rank + 1)
        case .back: return prev[id]?.first ?? nearest(here.rank - 1)
        case .after: return here.index + 1 < row.count ? row[here.index + 1] : nil
        case .before: return here.index > 0 ? row[here.index - 1] : nil
        }
    }
}

/// A flow diagram (web `WorkflowGraph`): nodes ranked by the longest path through the edges (`HzWorkflowLayout`),
/// joined by rounded elbow connectors (1.5, line-strong, arrowheads); edges into a running node are dashed in the AI
/// hue and flow. Each node is a 212 × 64 card button: a 32 kind chip (tinted per kind), label (base medium) over the
/// detail (sm muted), a status dot 12 from the top; running nodes carry the AI ring and glow. The graph is centred
/// in a dotted card-radius well (ring line, 16pt dot grid) and scrolls sideways when wider. Arrow keys move focus
/// along the graph (Tab enters at one node); Return or Space runs `onNodeClick`.
public struct HzWorkflowGraph: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let nodes: [HzFlowNode]
    let edges: [HzFlowEdge]
    let direction: HzWorkflowLayout.Direction
    let onNodeClick: ((String) -> Void)?
    /// The node Tab lands on (the last focused one, else the first in visual order).
    @State private var tabStop: String?
    @FocusState private var focused: String?
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(nodes: [HzFlowNode], edges: [HzFlowEdge], direction: HzWorkflowLayout.Direction = .vertical,
                onNodeClick: ((String) -> Void)? = nil) {
        self.nodes = nodes
        self.edges = edges
        self.direction = direction
        self.onNodeClick = onNodeClick
    }

    public var body: some View {
        let layout = HzWorkflowLayout(nodes: nodes, edges: edges, direction: direction)
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        GeometryReader { proxy in
            // web: the drawing is centred (`mx-auto`) and scrolls sideways when wider than the well.
            let content = canvas(layout)
                .frame(width: max(proxy.size.width, layout.size.width), height: layout.size.height)
            if isStatic || layout.size.width <= proxy.size.width {
                content.frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
            } else {
                ScrollView(.horizontal) { content }.scrollIndicators(.automatic)
            }
        }
        .frame(height: layout.size.height)
        .background { HzDotGrid(color: theme.colors.lineStrong.opacity(0.8)) }
        .background(theme.colors.surface)
        .clipShape(shape)
        .hzBoxShadow([theme.ring(theme.colors.line)], fill: .none, in: shape)
        .onChange(of: focused) { _, id in if let id { tabStop = id } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Workflow")
    }

    private func canvas(_ layout: HzWorkflowLayout) -> some View {
        let byId = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        let stop = tabStop.flatMap { layout.placed[$0] == nil ? nil : $0 } ?? layout.visual.first
        return ZStack(alignment: .topLeading) {
            ForEach(Array(layout.edges.enumerated()), id: \.offset) { _, e in
                HzFlowEdgeView(points: e.points, flowing: byId[e.edge.to]?.status == .running,
                               animated: !isStatic && !reduceMotion)
            }
            ForEach(Array(layout.edges.enumerated()), id: \.offset) { _, e in
                if let label = e.edge.label, let at = e.label {
                    Text(label)
                        .hzFont(HzDesktopTextStyle(hz.type.xs))
                        .foregroundStyle(theme.colors.fgMuted)
                        .padding(.horizontal, hz(T.Space.s6))
                        .hzBoxShadow([theme.ring(theme.colors.line)], fill: .color(theme.colors.surface),
                                     in: RoundedRectangle(cornerRadius: hz.radius.chip))
                        .fixedSize()
                        .position(at)
                        .accessibilityHidden(true)
                }
            }
            ForEach(layout.visual, id: \.self) { id in
                if let node = byId[id], let p = layout.placed[id] {
                    HzFlowNodeView(node: node, isFocused: focused == id)
                        .focusable(stop == id, interactions: .activate)
                        .focused($focused, equals: id)
                        .hzFocusScopeItem($focused, equals: id, isEnabled: stop == id)
                        .focusEffectDisabled()
                        .onKeyPress(phases: .down) { press in
                            if press.key == .return || press.key == .space {
                                onNodeClick?(id)
                                return .handled
                            }
                            guard press.modifiers.isDisjoint(with: [.command, .control, .option]),
                                  let move = HzWorkflowLayout.Move(key: press.key, direction: direction)
                            else { return .ignored }
                            if let target = layout.target(from: id, move) {
                                tabStop = target
                                // The target becomes focusable in this update; focus it once that has applied.
                                DispatchQueue.main.async { focused = target }
                            }
                            return .handled
                        }
                        .onTapGesture {
                            tabStop = id
                            onNodeClick?(id)
                        }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint(followers(id, layout, byId))
                        .accessibilityAction { onNodeClick?(id) }
                        .offset(x: p.origin.x, y: p.origin.y)
                }
            }
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }

    private func followers(_ id: String, _ layout: HzWorkflowLayout, _ byId: [String: HzFlowNode]) -> String {
        let names = (layout.next[id] ?? []).map { t in
            let label = edges.first { $0.from == id && $0.to == t }?.label
            return (byId[t]?.label ?? t) + (label.map { " (\($0))" } ?? "")
        }
        return names.isEmpty ? "No next steps" : "Next: " + names.joined(separator: ", ")
    }
}

/// `hz-grid-bg`: a 1pt-radius dot every 16pt, centred in each tile from the top-leading corner.
struct HzDotGrid: View {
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

/// One connector: the rounded elbow and an 8pt arrowhead at its end, line-strong, or dashed 4 6 in the AI hue
/// flowing toward the target when it runs into a running node.
struct HzFlowEdgeView: View {
    let points: [CGPoint]
    let flowing: Bool
    let animated: Bool
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let color = flowing ? theme.colors.ai2 : theme.colors.lineStrong
        let path = HzWorkflowLayout.roundedPath(points)
        ZStack(alignment: .topLeading) {
            if flowing && animated {
                TimelineView(.animation) { context in
                    // web: hz-animate-flow moves the dashes one period (10) toward the target.
                    let phase = -CGFloat(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.6) / 0.6) * 10
                    path.stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 6], dashPhase: phase))
                }
            } else {
                path.stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: flowing ? [4, 6] : []))
            }
            arrow.fill(color)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// web: marker `M0 0 L8 4 L0 8 Z`, tip on the end point, oriented along the last segment.
    private var arrow: Path {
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

/// One workflow node (web `WorkflowGraph` node button), drawn; `HzWorkflowGraph` makes it focusable and clickable.
struct HzFlowNodeView: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: HzFlowNode
    let isFocused: Bool
    @State private var hovered = false
    @Environment(\.hzDesktopTheme) private var theme

    private func chip(_ c: HzDesktopColors) -> (fill: Color, glyph: Color) {
        switch node.kind {
        case .trigger: return (c.hover2, c.fgMuted)
        case .agent: return (c.ai2.opacity(0.1), c.ai2)
        case .tool: return (c.infoTint, c.infoFg)
        case .condition: return (c.warningTint, c.warningFg)
        case .output: return (c.successTint, c.successFg)
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        let c = theme.colors
        let tint = chip(c)
        let lift = hovered ? theme.shadows.elevation2 : theme.shadows.elevation1
        let shadows: [HzShadowLayer] = {
            switch node.status {
            case .running: return theme.shadows.aiGlow
            case .error: return [theme.ring(c.danger)] + lift
            case .idle, .done: return [theme.ring(c.line)] + lift
            }
        }()
        HStack(alignment: .center, spacing: hz(T.Space.s10)) {
            HzIconView(node.kind.icon, size: 16)
                .foregroundStyle(tint.glyph)
                .frame(width: hz(32), height: hz(32))
                .background(tint.fill, in: RoundedRectangle(cornerRadius: hz.radius.key))
                .hzAuditTag("flow.node.chip", radius: hz.radius.key)
            VStack(alignment: .leading, spacing: 0) {
                Text(node.label).lineLimit(1).truncationMode(.tail)
                    .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                    .foregroundStyle(c.fg)
                if let detail = node.detail {
                    Text(detail).lineLimit(1).truncationMode(.tail)
                        .hzFont(HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(c.fgMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .hzAuditTag("flow.node.text")
            HzStatusDot(node.status.dot)
                .hzAuditTag("flow.node.dot")
                // web: `self-start pt-3` around an inline 8pt dot sitting on the base line box's baseline.
                .padding(.top, hz(T.Space.s12) + HzCSSLineMetrics(HzDesktopTextStyle(hz.type.base)).cssBaseline - 8)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, hz(T.Space.s12))
        .frame(width: HzWorkflowLayout.nodeSize.width, height: HzWorkflowLayout.nodeSize.height)
        .hzBoxShadow(shadows, fill: .color(c.surface), in: shape)
        .hzAIRing(node.status == .running, in: shape)
        .hzAuditTag("flow.node", radius: hz.radius.card)
        .hzFocusRing(isFocused, in: shape)
        .contentShape(shape)
        .onHover { inside in withAnimation(.easeOut(duration: T.Motion.d1)) { hovered = inside } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(node.kind.label): \(node.label)")
        .accessibilityValue([node.detail, node.status.label].compactMap { $0 }.joined(separator: ", "))
    }
}
#endif
