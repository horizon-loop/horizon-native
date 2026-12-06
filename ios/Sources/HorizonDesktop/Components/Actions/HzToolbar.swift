#if os(macOS)
import HorizonCore
import SwiftUI

/// Key sizes (web `Key` `size`): `sm` 30 with 15 icons, `md` 40 with 18 icons.
public enum HzKeySize: String, Sendable, CaseIterable { case sm, md }

/// Key outline: `square` (key radius 8) or `round` (a circle, the toolbar default).
public enum HzKeyShape: String, Sendable, CaseIterable { case square, round }

/// Key surface: `raised` keycap (pressed and toggled-on keys sink) or `ghost` (no surface at rest, hover and press
/// tint in place, a toggled-on key is raised: the toolbar default, HorizonUI 1.1).
public enum HzKeyLook: String, Sendable, CaseIterable { case raised, ghost }

/// Key icon colour.
public enum HzKeyTone: String, Sendable, CaseIterable { case `default`, ai, danger }

/// A key's pulsing live dot, top right: the live colour or the AI colour.
public enum HzKeyLive: String, Sendable { case live, ai }

/// What a toolbar tells its keys (web `ToolbarContext`).
struct HzToolbarContext {
    var size: HzKeySize
}

private struct HzToolbarContextKey: EnvironmentKey {
    static let defaultValue: HzToolbarContext? = nil
}

extension EnvironmentValues {
    var hzToolbar: HzToolbarContext? {
        get { self[HzToolbarContextKey.self] }
        set { self[HzToolbarContextKey.self] = newValue }
    }
}

/// The tactile toolbar key (web `Key`): an icon on a keycap (or, in a toolbar, a ghost key) with a tooltip and an
/// optional live dot. A key with `isOn` is a toggle. Inside an `HzToolbar` it defaults to round, ghost and the
/// toolbar's size, and arrow keys move between the toolbar's keys.
public struct HzKey: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let icon: HzIcon
    let label: String
    let isOn: Binding<Bool>?
    let live: HzKeyLive?
    let size: HzKeySize?
    let shape: HzKeyShape?
    let look: HzKeyLook?
    let tone: HzKeyTone
    let state: HzControlState?
    let action: () -> Void

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzToolbar) private var toolbar
    @State private var id = UUID()

    public init(_ icon: HzIcon, label: String, isOn: Binding<Bool>? = nil, live: HzKeyLive? = nil,
                size: HzKeySize? = nil, shape: HzKeyShape? = nil, look: HzKeyLook? = nil, tone: HzKeyTone = .default,
                state: HzControlState? = nil, action: @escaping () -> Void = {}) {
        self.icon = icon
        self.label = label
        self.isOn = isOn
        self.live = live
        self.size = size
        self.shape = shape
        self.look = look
        self.tone = tone
        self.state = state
        self.action = action
    }

    public var body: some View {
        let size = self.size ?? toolbar?.size ?? .md
        let shape = self.shape ?? (toolbar != nil ? .round : .square)
        let look = self.look ?? (toolbar != nil ? .ghost : .raised)
        let side = size == .sm ? sizes.keySm : sizes.key
        let on = isOn?.wrappedValue ?? false
        HzPressable(state: state, rovingID: toolbar != nil ? id : nil, action: {
            isOn?.wrappedValue.toggle()
            action()
        }) { interaction in
            let outline = HzKeyOutline(shape: shape, radius: hz.radius.key)
            // A toggle key's pressed look is its on state; a plain key sinks while held.
            let down = isOn != nil ? on : interaction.isPressed
            let hovered = interaction.isHovered && !interaction.isPressed && !(look == .raised && down)
            HzIconView(icon, size: size == .sm ? 15 : 18)
                .foregroundStyle(toneColor)
                .frame(width: side, height: side)
                .background { surface(look: look, down: down, pressed: interaction.isPressed, hovered: hovered,
                                      outline: outline) }
                .overlay(alignment: .topTrailing) { if let live { HzLiveDot(live).padding(hz(4)) } }
                .offset(y: look == .raised && down ? 1 : 0)
                .hzFocusRing(interaction.isFocused, in: outline)
                .hzDisabledLook(!interaction.isEnabled)
                .animation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d1), value: interaction)
                .hzAuditTag("key", radius: shape == .round ? side / 2 : hz.radius.key)
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
        .hzTooltip(label, side: .bottom)
    }

    @ViewBuilder private func surface(look: HzKeyLook, down: Bool, pressed: Bool, hovered: Bool,
                                      outline: HzKeyOutline) -> some View {
        switch look {
        case .raised:
            Color.clear.hzBoxShadow(down ? theme.shadows.keyDown : theme.shadows.key,
                                    fill: down ? .color(theme.colors.keyDown)
                                        : hovered ? theme.keyHoverFill : theme.keyFill,
                                    in: outline)
        case .ghost:
            if isOn != nil && down {
                Color.clear.hzBoxShadow(theme.shadows.key, fill: hovered ? theme.keyHoverFill : theme.keyFill,
                                        in: outline)
            } else {
                outline.fill(pressed ? theme.colors.pressed : hovered ? theme.colors.hover : .clear)
            }
        }
    }

    private var toneColor: Color {
        switch tone {
        case .default: return theme.colors.fg
        case .ai: return theme.colors.ai2
        case .danger: return theme.colors.danger
        }
    }
}

/// A key's outline: a circle or the key radius.
struct HzKeyOutline: InsettableShape {
    let shape: HzKeyShape
    /// The key radius of the UI scale.
    var radius: CGFloat
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: insetAmount, dy: insetAmount)
        switch shape {
        case .round: return Capsule().path(in: box)
        case .square: return RoundedRectangle(cornerRadius: max(0, radius - insetAmount)).path(in: box)
        }
    }

    func inset(by amount: CGFloat) -> HzKeyOutline {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// The pulsing live dot (web `hz-live-dot`, `hz-live-dot-ai`): 7 across, a 2px halo at 25 % and an 8px glow at 60 %;
/// it pulses (opacity and scale) every 2s unless motion is reduced.
public struct HzLiveDot: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let kind: HzKeyLive
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.hzStaticRendering) private var isStatic

    public init(_ kind: HzKeyLive = .live) { self.kind = kind }

    public var body: some View {
        let color = kind == .ai ? theme.colors.ai2 : theme.colors.live
        let dot = Color.clear.frame(width: hz(7), height: hz(7))
            .hzBoxShadow([HzShadowLayer(x: 0, y: 0, blur: 0, spread: 2, color: color.opacity(0.25)),
                          HzShadowLayer(x: 0, y: 0, blur: 8, color: color.opacity(0.6))],
                         fill: .color(color), in: Circle())
            .accessibilityHidden(true)
        if reduceMotion || isStatic {
            dot
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2
                let k = (1 - cos(t * 2 * .pi)) / 2 // 0 at the ends, 1 halfway (web keyframes 0/100 % rest, 50 % peak)
                dot.opacity(1 - 0.5 * k).scaleEffect(1 - 0.2 * k)
            }
        }
    }
}

/// A toolbar on a raised pill tray (web `Toolbar`): keys default to round ghosts of the toolbar's size, the tray
/// pads 8 (sm 6) on every side, keys 4 apart (`spacing`), arrow keys move between them, one Tab stop.
public struct HzToolbar<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let size: HzKeySize
    let spacing: CGFloat
    let label: String
    let content: Content
    @State private var roving = HzRovingFocus(axis: .horizontal)

    public init(_ label: String = "Tools", size: HzKeySize = .md, spacing: CGFloat = HzDesktopTokens.Space.s4,
                @ViewBuilder content: () -> Content) {
        self.label = label
        self.size = size
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        HzTray(padding: size == .sm ? .sm : .md, radius: .full, spacing: spacing) { content }
            .fixedSize()
            .environment(\.hzToolbar, HzToolbarContext(size: size))
            .hzRovingFocus(roving)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
    }
}

/// One-line divider between key groups (web `ToolbarSeparator`): a vertical groove with 4 clear on each side beyond
/// the toolbar gap.
public struct HzToolbarSeparator: View {
    @Environment(\.hzDesktopMetrics) private var hz
    public init() {}
    public var body: some View { HzGroove(.vertical).padding(.horizontal, hz(T.Space.s4)) }
}

/// The search well pill with a shortcut keycap (web `ToolbarSearch`): well, pill, 14 before the icon and 6 after the
/// shortcut, icon ↔ text 10, text md subtle, the key height of the toolbar (40, sm 30), `width` wide. Clicking (or
/// Return / Space) runs `onOpen` (a command palette).
public struct HzToolbarSearch: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let placeholder: String
    let shortcut: [String]
    let width: CGFloat
    let onOpen: () -> Void
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzToolbar) private var toolbar
    @State private var id = UUID()

    public init(_ placeholder: String = "Search", shortcut: [String] = [], width: CGFloat = 230,
                onOpen: @escaping () -> Void = {}) {
        self.placeholder = placeholder
        self.shortcut = shortcut
        self.width = width
        self.onOpen = onOpen
    }

    public var body: some View {
        let height = toolbar?.size == .sm ? sizes.keySm : sizes.key
        HzPressable(rovingID: toolbar != nil ? id : nil, action: onOpen) { interaction in
            HStack(spacing: hz(T.Space.s10)) {
                HzIconView(.search, size: 16)
                Text(placeholder).hzFont(HzDesktopTextStyle(hz.type.md)).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HzKbd(shortcut)
            }
            .foregroundStyle(theme.colors.fgSubtle)
            .padding(.leading, hz(14)) // web: pl-3.5, the pill's curve needs more room than its end (P6 optical)
            .padding(.trailing, hz(T.Space.s6))
            .frame(width: hz(width), height: height)
            .hzWell(in: Capsule())
            .hzFocusRing(interaction.isFocused, in: Capsule())
            .hzDisabledLook(!interaction.isEnabled)
            .hzAuditTag("search", radius: height / 2)
        }
        .accessibilityLabel(placeholder)
    }
}
#endif
