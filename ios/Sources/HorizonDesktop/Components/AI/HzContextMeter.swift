#if os(macOS)
import HorizonCore
import SwiftUI

/// What context tokens are spent on (web `ContextBreakdown`): a label, a token count, a categorical colour 1–6.
public struct HzContextBreakdown: Identifiable, Hashable, Sendable {
    public let label: String
    public let tokens: Int
    public let category: Int

    public var id: String { label }

    public init(_ label: String, tokens: Int, category: Int) {
        self.label = label
        self.tokens = tokens
        self.category = min(max(category, 1), 6)
    }

    /// The web's demo breakdown (System, Files, Chat, Tools; 84.2k of 200k).
    public static let demo: [HzContextBreakdown] = [
        HzContextBreakdown("System", tokens: 6_000, category: 1),
        HzContextBreakdown("Files", tokens: 52_000, category: 2),
        HzContextBreakdown("Chat", tokens: 22_000, category: 3),
        HzContextBreakdown("Tools", tokens: 4_200, category: 4),
    ]

    func color(_ c: HzDesktopColors) -> Color {
        switch category {
        case 1: return c.cat1
        case 2: return c.cat2
        case 3: return c.cat3
        case 4: return c.cat4
        case 5: return c.cat5
        default: return c.cat6
        }
    }
}

/// How full the context window is (web `levelOf`): warning from 80 %, danger from 95 %.
public enum HzContextLevel: Sendable, Equatable {
    case ok, warn, full

    public init(percent: Double) {
        self = percent >= 95 ? .full : percent >= 80 ? .warn : .ok
    }

    func text(_ c: HzDesktopColors) -> Color {
        switch self {
        case .ok: return c.fgMuted
        case .warn: return c.warningFg
        case .full: return c.dangerFg
        }
    }

    func ring(_ c: HzDesktopColors) -> Color {
        switch self {
        case .ok: return c.ink
        case .warn: return c.warning
        case .full: return c.danger
        }
    }

    var note: String? {
        switch self {
        case .ok: return nil
        case .warn: return "Context is nearly full"
        case .full: return "Almost out of context"
        }
    }
}

/// Context window usage (web `ContextMeter`): "Context" and "used / limit tokens" (sm; the figure muted, warning
/// from 80 %, danger from 95 %) over an 8 tall segmented bar by category (1 apart, on the hover-2 track) and a
/// legend (xs: dot, label, subtle count), 8 between rows.
///
/// `compact`: a 24 tall pill button with a 16 progress ring (stroke 2: ink, warning or danger) and the rounded
/// percentage (sm, tabular), 6 apart and 6 sideways; hovering it (after 400 ms) or focusing it opens the full meter in
/// a 300 wide card above it (16 inside). `isPresented` controls the card (mocks pin it open).
public struct HzContextMeter: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let used: Int
    let limit: Int
    let parts: [HzContextBreakdown]
    let compact: Bool
    let external: Binding<Bool>?
    @Environment(\.hzDesktopTheme) private var theme
    @State private var open = false
    @State private var hovered = false
    @State private var overlayID = UUID().uuidString

    /// The web's demo meter: 84.2k of 200k tokens in four categories (42 %).
    public init(compact: Bool = false, isPresented: Binding<Bool>? = nil) {
        self.init(used: 84_200, limit: 200_000, breakdown: HzContextBreakdown.demo, compact: compact,
                  isPresented: isPresented)
    }

    /// `limit` 0 shows the count alone; without `breakdown` the used tokens draw one "Used" segment.
    public init(used: Int, limit: Int, breakdown: [HzContextBreakdown]? = nil, compact: Bool = false,
                isPresented: Binding<Bool>? = nil) {
        self.used = used
        self.limit = limit
        self.parts = breakdown ?? (used > 0 ? [HzContextBreakdown("Used", tokens: used, category: 1)] : [])
        self.compact = compact
        self.external = isPresented
    }

    /// The share of the limit in percent (0 without a limit).
    public var percent: Double { limit > 0 ? Double(used) / Double(limit) * 100 : 0 }

    public var level: HzContextLevel { HzContextLevel(percent: percent) }

    var label: String {
        limit > 0 ? "\(hzFormatTokens(used)) / \(hzFormatTokens(limit)) tokens" : "\(hzFormatTokens(used)) tokens"
    }

    private var isOpen: Binding<Bool> {
        Binding(get: { external?.wrappedValue ?? open },
                set: { if let external { external.wrappedValue = $0 } else { open = $0 } })
    }

    public var body: some View {
        if compact { compactTrigger } else { full }
    }

    private static func tabular(_ style: HzDesktopTextStyle) -> Font {
        HzFontRegistry.font(postScriptName: style.postScriptName, size: style.size, features: ["tnum"])
    }

    private var full: some View {
        let sm = HzDesktopTextStyle(hz.type.sm)
        let xs = HzDesktopTextStyle(hz.type.xs)
        let scale = Double(limit > 0 ? limit : max(used, 1))
        return VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
            HStack(alignment: .top, spacing: hz(T.Space.s12)) {
                Text("Context").hzFont(sm).foregroundStyle(theme.colors.fgMuted)
                Spacer(minLength: 0)
                Text(label).font(Self.tabular(sm)).hzFont(sm).foregroundStyle(level.text(theme.colors))
            }
            GeometryReader { proxy in
                HStack(spacing: 1) {
                    ForEach(parts) { part in
                        Rectangle().fill(part.color(theme.colors))
                            .frame(width: max(0, min(1, Double(part.tokens) / scale) * proxy.size.width))
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: hz(8))
            .background(theme.colors.hover2)
            .clipShape(Capsule())
            .accessibilityElement()
            .accessibilityLabel("Context window")
            .accessibilityValue(label)
            HStack(spacing: hz(T.Space.s12)) {
                ForEach(parts) { part in
                    HStack(spacing: hz(T.Space.s6)) {
                        Circle().fill(part.color(theme.colors)).frame(width: hz(8), height: hz(8))
                        Text(part.label).hzFont(xs).foregroundStyle(theme.colors.fgMuted)
                        Text(hzFormatTokens(part.tokens)).font(Self.tabular(xs)).hzFont(xs)
                            .foregroundStyle(theme.colors.fgSubtle)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Breakdown")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityHint(level.note ?? "")
    }

    private var compactTrigger: some View {
        let sm = HzDesktopTextStyle(hz.type.sm)
        let pct = Int(percent.rounded())
        return HzPressable(action: { isOpen.wrappedValue.toggle() }) { interaction in
            HStack(spacing: hz(T.Space.s6)) {
                HzContextRing(fraction: min(max(percent / 100, 0), 1), color: level.ring(theme.colors))
                Text("\(pct)%").font(Self.tabular(sm)).hzFont(sm)
            }
            .foregroundStyle(level.text(theme.colors))
            .padding(.horizontal, hz(T.Space.s6))
            .frame(height: hz(24))
            .hzFocusRing(interaction.isFocused, in: Capsule())
            .onChange(of: interaction.isFocused) { _, focused in isOpen.wrappedValue = focused }
        }
        .hzAuditTag("context-meter", radius: 12)
        .accessibilityLabel(limit > 0
            ? "Context \(pct)% used, \(hzFormatTokens(used)) of \(hzFormatTokens(limit)) tokens"
            : "Context \(hzFormatTokens(used)) tokens")
        .onHover { inside in
            hovered = inside
            // Radix HoverCard: opens after 400 ms over the trigger, closes 150 ms after leaving.
            DispatchQueue.main.asyncAfter(deadline: .now() + (inside ? 0.4 : 0.15)) {
                if hovered == inside { isOpen.wrappedValue = inside }
            }
        }
        .hzOverlay(id: "context-meter:\(overlayID)", isPresented: isOpen,
                   placement: HzOverlayPlacement(.anchored(side: .top, align: .start), offset: hz(T.Space.s8)),
                   modality: .passive) {
            HzPopoverPanel(width: 300, padding: hz(T.Space.s16)) { full }
        }
    }
}

/// The progress ring of the compact meter (web `ProgressRing` size 16, stroke 2): the hover-2 track and a round-capped
/// arc from 12 o'clock, clockwise.
struct HzContextRing: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let fraction: Double
    let color: Color
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        ZStack {
            Circle().inset(by: 1).stroke(theme.colors.hover2, lineWidth: 2)
            Circle().inset(by: 1).trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: hz(16), height: hz(16))
        .accessibilityHidden(true)
    }
}
#endif
