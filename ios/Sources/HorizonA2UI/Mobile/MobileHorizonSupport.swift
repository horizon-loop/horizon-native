#if os(iOS)
import A2UICore
import A2UISwiftUI
import HorizonMobile
import JSONSchema
import SwiftUI

// What the HorizonUI component views share on the phone: tones, list props as JSON, the nested-card context, small
// marks (status dots, spinner, lead tiles with HorizonUI icon names) and number formats.

// MARK: - Environment

private struct MobileCardInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

private struct MobileFillButtonsKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Set inside a `Card`: its content padding. Row groups inside bleed to the card's edges instead of drawing a
    /// second card (cards are flat; never depth inside depth).
    var mobileCardInset: CGFloat? {
        get { self[MobileCardInsetKey.self] }
        set { self[MobileCardInsetKey.self] = newValue }
    }

    /// Buttons stretch to share a bar with their siblings (a footer of buttons on the phone).
    var mobileFillButtons: Bool {
        get { self[MobileFillButtonsKey.self] }
        set { self[MobileFillButtonsKey.self] = newValue }
    }
}

// MARK: - Tones

enum MobileTone {
    /// A HorizonUI tone (`accent`, `danger`, `ai`, `warning`, `success`, `neutral`, `info`, `ink`) as a phone tone.
    static func of(_ name: String?, default fallback: HzTone = .neutral) -> HzTone {
        switch name {
        case "accent", "info": return .accent
        case "danger", "error", "failed": return .risk
        case "ai": return .ai
        case "warning": return .warn
        case "success", "ok": return .ok
        case "neutral", "ink": return .neutral
        default: return fallback
        }
    }

    /// The solid colour of a tone (bars, lines, dots).
    static func solid(_ tone: HzTone, _ theme: HzTheme) -> Color {
        switch tone {
        case .neutral: return theme.colors.muted
        case .ok: return theme.colors.ok
        case .risk: return theme.colors.risk
        case .warn: return theme.colors.warn
        case .accent: return theme.colors.accent
        case .ai: return theme.colors.ai2
        }
    }

    /// `cat-1` … `cat-8`: the phone has no categorical palette, so the tone colours stand in.
    static func category(_ name: String?, _ theme: HzTheme) -> Color {
        let palette = [theme.colors.accent, theme.colors.ai2, theme.colors.ok, theme.colors.warn, theme.colors.risk,
                       theme.colors.ai1, theme.colors.ai3, theme.colors.muted]
        guard let name, let index = Int(name.dropFirst(4)), (1...8).contains(index) else { return palette[0] }
        return palette[index - 1]
    }

    /// Status words used across the agent components.
    static func status(_ status: String?) -> HzTone {
        switch status {
        case "done", "success", "ok", "accepted", "online": return .ok
        case "active", "running", "syncing", "acting", "thinking": return .accent
        case "error", "failed", "rejected", "busy", "conflict", "deleted": return .risk
        case "warning", "waiting", "away", "modified": return .warn
        case "ai": return .ai
        default: return .neutral
        }
    }
}

// MARK: - JSON props

extension JSONValue {
    func a2uiString(_ key: String) -> String? {
        guard let value = self[key] else { return nil }
        if let string = value.stringValue { return string }
        if let int = value.intValue { return String(int) }
        if let double = value.doubleValue { return String(double) }
        if let bool = value.boolValue { return String(bool) }
        return nil
    }

    func a2uiDouble(_ key: String) -> Double? { self[key]?.doubleValue }
    func a2uiBool(_ key: String) -> Bool { self[key]?.boolValue ?? false }
    func a2uiList(_ key: String) -> [JSONValue] { self[key]?.arrayValue ?? [] }
    func a2uiStrings(_ key: String) -> [String] { a2uiList(key).compactMap(\.stringValue) }

    /// A copy with `key` set (objects only).
    func a2uiSetting(_ key: String, _ value: JSONValue) -> JSONValue {
        guard case .object(var members) = self else { return self }
        members[key] = value
        return .object(members)
    }
}

@MainActor
extension Node {
    /// A list prop (literal or bound) as JSON items.
    func a2uiList(_ key: String) -> [JSONValue] { a2uiJSON(key)?.arrayValue ?? [] }

    /// A string-list prop (literal or bound).
    func a2uiStrings(_ key: String) -> [String] { a2uiList(key).compactMap(\.stringValue) }

    var a2uiDisabled: Bool { bool(for: "disabled") == true }

    /// A `gap` step (0 1 2 3 4 6 8, 4pt each) on the phone's spacing scale.
    func a2uiGap(default step: Double) -> CGFloat {
        CGFloat(min(max(double(for: "gap") ?? step, 0), 8)) * 4
    }

    /// The node a list item's component-id field names (`content`, `child`): resolved in place, or by id.
    func a2uiItemNode(_ key: String, field: String, index: Int) -> Node? {
        if let array = array(for: key), array.indices.contains(index),
           let dictionary = array[index] as? ResolvedDictionary {
            if let node = dictionary[field] as? Node { return node }
            if let id = Node.resolvedString(dictionary[field]) { return allChildNodes.first { $0.id == id } }
        }
        guard let id = a2uiList(key)[safe: index]?.a2uiString(field) else { return nil }
        return allChildNodes.first { $0.id == id }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

// MARK: - Formats

enum MobileFormat {
    /// A change in percent, signed with one decimal like the web: 12.4 → "+12.4%", −3 → "−3.0%".
    static func delta(_ percent: Double) -> String {
        (percent > 0 ? "+" : percent < 0 ? "\u{2212}" : "") + String(format: "%.1f%%", abs(percent))
    }

    /// Milliseconds as "820ms", "4.1s", "3m 40s".
    static func duration(_ ms: Double) -> String {
        if ms < 1000 { return "\(Int(ms))ms" }
        let seconds = ms / 1000
        if seconds < 60 { return String(format: seconds < 10 ? "%.1fs" : "%.0fs", seconds) }
        let whole = Int(seconds.rounded())
        if whole < 3600 { return "\(whole / 60)m \(whole % 60)s" }
        return "\(whole / 3600)h \((whole % 3600) / 60)m"
    }

    /// Token counts: 1234 → "1.2k", 2_400_000 → "2.4M".
    static func compact(_ value: Double) -> String {
        switch abs(value) {
        case 1_000_000...: return String(format: "%.1fM", value / 1_000_000)
        case 10_000...: return String(format: "%.0fk", value / 1000)
        case 1000...: return String(format: "%.1fk", value / 1000)
        default: return String(Int(value))
        }
    }

    static func currency(_ value: Double, code: String?) -> String {
        // The same form as the catalog's `formatCurrency` ("$0.63"), so amounts on one surface read alike.
        value.formatted(.currency(code: code ?? "USD").precision(.fractionLength(2)).locale(Locale(identifier: "en_US")))
    }

    static func number(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%g", value)
    }
}

// MARK: - Marks

/// A HorizonUI icon name at the kit's stroke: the kit's own `HzIcon` when it has the glyph, else the Lucide outline
/// from `icons.json`.
struct MobileNamedIcon: View {
    @Environment(\.hzMetrics) private var hz
    let name: String
    var size: CGFloat?

    var body: some View {
        let size = self.size ?? hz.size.iconSmall
        if let icon = Self.kit[name] ?? Self.kit[name.prefix(1).uppercased() + name.dropFirst()] {
            HzIconView(icon, size: size)
        } else {
            A2UIIconView(source: .named(name), size: size, strokeWidth: HzTokens.Size.strokeWidth)
                .accessibilityHidden(true)
        }
    }

    /// HorizonUI names the phone kit draws itself.
    static let kit: [String: HzIcon] = [
        "Activity": .activity, "Warning": .alert, "ArrowLeft": .back, "ChevronLeft": .back, "Bell": .bell,
        "Bot": .bot, "Agent": .bot, "GitBranch": .branch, "Check": .check, "Success": .checkCircle,
        "ChevronDown": .chevronDown, "ChevronRight": .chevronRight, "Paperclip": .clip, "Clock": .clock,
        "Eye": .eye, "File": .file, "FileCode": .file, "FileText": .logs, "Filter": .filter, "Settings": .gear,
        "Inbox": .inbox, "Info": .info, "Moon": .moon, "MoreHorizontal": .more, "Pause": .pause, "Plus": .plus,
        "Refresh": .retry, "Rerun": .retry, "Rocket": .rocket, "Loader": .run, "Search": .search, "Send": .send,
        "Shield": .shield, "ShieldCheck": .shieldCheck, "Sparkles": .spark, "Sparkle": .spark, "Terminal": .terminal,
        "Close": .x, "X": .x, "Error": .xCircle,
    ]
}

/// `HzRowLead` with a HorizonUI icon name: the 32pt tinted tile (r10, 18pt icon), or the 44pt header tile (r14).
struct MobileLead: View {
    @Environment(\.hzMetrics) private var hz
    let icon: String
    var tone: HzTone = .neutral
    var large = false
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let (tint, fg) = theme.tone(tone)
        let side = large ? hz.size.leadLarge : hz.size.rowLead
        MobileNamedIcon(name: icon, size: large ? hz.size.icon : hz.size.iconSmall)
            .foregroundStyle(fg)
            .frame(width: side, height: side)
            .background(RoundedRectangle(cornerRadius: large ? hz.radius.leadLarge : hz.radius.rowLead,
                                         style: .circular).fill(tint))
    }
}

/// The kit's busy mark: the `run` arc, turning unless the view is a static snapshot.
struct MobileSpinner: View {
    @Environment(\.hzMetrics) private var hz
    var size: CGFloat?
    @Environment(\.hzStaticRendering) private var isStatic
    @State private var turning = false

    var body: some View {
        let size = self.size ?? hz.size.iconXSmall
        HzIconView(.run, size: size)
            .rotationEffect(.degrees(turning ? 360 : 0))
            .onAppear {
                guard !isStatic else { return }
                withAnimation(.linear(duration: 0.9).repeatForever(autoreverses: false)) { turning = true }
            }
            .accessibilityLabel("Loading")
    }
}

/// A step / item status as a mark: done check circle, active spinner, error cross, skipped dash, pending ring.
struct MobileStatusMark: View {
    @Environment(\.hzMetrics) private var hz
    let status: String?
    var size: CGFloat?
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let size = self.size ?? hz.size.iconSmall
        switch status {
        case "done", "success", "ok", "accepted":
            HzIconView(.checkCircle, size: size).foregroundStyle(theme.colors.okFg)
        case "active", "running", "syncing":
            MobileSpinner(size: size).foregroundStyle(theme.colors.accentText)
        case "error", "failed", "rejected":
            HzIconView(.xCircle, size: size).foregroundStyle(theme.colors.riskFg)
        case "skipped", "denied":
            MobileNamedIcon(name: "Ban", size: size).foregroundStyle(theme.colors.muted)
        case "warning":
            HzIconView(.alert, size: size).foregroundStyle(theme.colors.warnFg)
        default:
            Circle().strokeBorder(theme.colors.muted, lineWidth: 1.5)
                .frame(width: size - 3, height: size - 3).frame(width: size, height: size)
        }
    }
}

/// A tinted status pill (`HzTag` metrics: 24 tall, caption type) with an optional HorizonUI icon or dot; `solid` and
/// `outline` variants for `Badge`.
struct MobilePill: View {
    @Environment(\.hzMetrics) private var hz
    let text: String
    var tone: HzTone = .neutral
    var variant = "soft"
    var icon: String? = nil
    var dot: Color? = nil
    var mono = false
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let (tint, fg) = theme.tone(tone)
        let solid = variant == "solid"
        HStack(spacing: hz(6)) {
            if let dot { Circle().fill(dot).frame(width: hz.size.dot, height: hz.size.dot) }
            if let icon { MobileNamedIcon(name: icon, size: hz(12)) }
            Text(text).hzFont(mono ? .mono(12, line: 16, weight: 500) : hz.type.caption).lineLimit(1)
        }
        .foregroundStyle(solid ? (tone == .neutral ? theme.colors.onInk : theme.colors.accentFg) : fg)
        .padding(.horizontal, hz(10))
        .frame(height: hz.size.tag)
        .background {
            if solid {
                Capsule().fill(tone == .neutral ? theme.colors.fg : MobileTone.solid(tone, theme))
            } else if variant == "outline" {
                Capsule().strokeBorder(fg.opacity(0.5), lineWidth: 1)
            } else {
                Capsule().fill(tint)
            }
        }
        .fixedSize()
    }
}

/// A sunken rounded well (the `HzField` recipe: r14, or a 44pt pill) around custom field content.
struct MobileWell<Content: View>: View {
    @Environment(\.hzMetrics) private var hz
    var pill = false
    var minHeight: CGFloat?
    var padding = EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)
    @ViewBuilder let content: Content
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let minHeight = self.minHeight ?? hz.size.field
        content
            .padding(padding)
            .frame(maxWidth: .infinity, minHeight: pill ? hz.size.fieldPill : minHeight, alignment: .leading)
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

/// A trend line (and optional fading area) over `values`.
struct MobileSparkline: View {
    let values: [Double]
    var color: Color
    var area = false
    var height: CGFloat = 32

    var body: some View {
        GeometryReader { geometry in
            let points = Self.points(values, in: geometry.size)
            ZStack {
                if area, points.count > 1 {
                    Path { path in
                        path.move(to: CGPoint(x: points[0].x, y: geometry.size.height))
                        points.forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: points[points.count - 1].x, y: geometry.size.height))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0)], startPoint: .top,
                                         endPoint: .bottom))
                }
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: first)
                    points.dropFirst().forEach { path.addLine(to: $0) }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }

    static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard values.count > 1, let low = values.min(), let high = values.max() else {
            return values.isEmpty ? [] : [CGPoint(x: 0, y: size.height / 2), CGPoint(x: size.width, y: size.height / 2)]
        }
        let span = high - low
        let inset: CGFloat = 1.5
        return values.enumerated().map { index, value in
            let x = size.width * CGFloat(index) / CGFloat(values.count - 1)
            let fraction = span > 0 ? (value - low) / span : 0.5
            return CGPoint(x: x, y: inset + (size.height - inset * 2) * CGFloat(1 - fraction))
        }
    }
}

/// A sunken capsule track with a tone fill (`fraction` nil: an indeterminate segment that sweeps unless static).
struct MobileProgressTrack: View {
    let fraction: Double?
    var color: Color
    var height: CGFloat = 6
    @Environment(\.hzTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @State private var sweep = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(theme.sunkenFill)
                if let fraction {
                    Capsule().fill(color).frame(width: max(height, width * CGFloat(min(max(fraction, 0), 1))))
                        .opacity(fraction > 0 ? 1 : 0)
                } else {
                    Capsule().fill(color).frame(width: width * 0.3)
                        .offset(x: sweep ? width * 0.7 : 0)
                }
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
        .onAppear {
            guard fraction == nil, !isStatic else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { sweep = true }
        }
    }
}

// MARK: - Row groups

/// Rows in a flat card group (r16, card ring and lit edge) with hairlines between them (inset 16, or 60 after a
/// lead tile). Inside a `Card` the rows bleed to the card's edges between hairlines instead of drawing a second
/// card.
struct MobileRowGroup<Content: View>: View {
    @Environment(\.hzMetrics) private var hz
    var separatorInset: CGFloat = 16
    var edges = true
    @ViewBuilder let content: Content
    @Environment(\.mobileCardInset) private var cardInset
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.card, style: .circular)
        if let cardInset {
            VStack(spacing: 0) {
                if edges { hairline(leading: separatorInset == 0 ? 0 : cardInset) }
                MobileSeparated(inset: separatorInset, trailing: separatorInset == 0 ? 0 : cardInset) { content }
                if edges { hairline(leading: separatorInset == 0 ? 0 : cardInset) }
            }
            .padding(.horizontal, -cardInset)
        } else {
            MobileSeparated(inset: separatorInset) { content }
                .clipShape(shape)
                .hzDepth(theme.depths.card, in: shape)
        }
    }

    private func hairline(leading: CGFloat) -> some View {
        theme.colors.hair.frame(height: 1).padding(.horizontal, leading)
    }
}

/// Stacks `content`'s views with a hairline before every view after the first.
struct MobileSeparated<Content: View>: View {
    let inset: CGFloat
    var trailing: CGFloat = 0
    @ViewBuilder let content: Content

    var body: some View {
        _VariadicView.Tree(Layout(inset: inset, trailing: trailing)) { content }
    }

    private struct Layout: _VariadicView_UnaryViewRoot {
        let inset: CGFloat
        let trailing: CGFloat

        func body(children: _VariadicView.Children) -> some View {
            let first = children.first?.id
            VStack(spacing: 0) {
                ForEach(children) { child in
                    VStack(spacing: 0) {
                        if child.id != first { Hair(inset: inset, trailing: trailing) }
                        child
                    }
                }
            }
        }
    }

    private struct Hair: View {
        let inset: CGFloat
        let trailing: CGFloat
        @Environment(\.hzTheme) private var theme
        var body: some View { theme.colors.hair.frame(height: 1).padding(.leading, inset).padding(.trailing, trailing) }
    }
}

/// `content` in a flat `HzCard`, or as is inside a `Card` (no card in a card).
struct MobileCardIfNeeded<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.mobileCardInset) private var cardInset

    var body: some View {
        if cardInset != nil {
            content.frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HzCard { content }.environment(\.mobileCardInset, 16)
        }
    }
}

/// Muted footnote / caption helpers.
struct MobileCaption: View {
    @Environment(\.hzMetrics) private var hz
    let text: String
    var style: HzTypeStyle?
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let style = self.style ?? hz.type.footnote
        Text(A2UIMarkdownBlock.inline(text, style: style, metrics: hz)).hzFont(style).foregroundStyle(theme.colors.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
