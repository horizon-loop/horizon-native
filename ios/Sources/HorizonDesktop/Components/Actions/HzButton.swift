#if os(macOS)
import HorizonCore
import SwiftUI

/// Visual weight of a button (web `ButtonVariant`). `secondary` is the keycap default; `ai` is reserved for actions
/// that invoke an AI.
public enum HzButtonVariant: String, Sendable, CaseIterable {
    case primary, accent, secondary, soft, ghost, danger, ai
}

/// The primary action control (web `Button`): a pill of the control height with a medium label, optional leading
/// and trailing content, the variant's fill and its hover / pressed / focused / disabled / loading looks.
///
/// Sizes: sm 26 tall, 12 sideways, text sm, icons 14; md 30, 14, base, 16; lg 36, 18, md, 16. Icon ↔ label 6.
public struct HzButton: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let title: String?
    let variant: HzButtonVariant
    let size: HzControlSize
    let state: HzControlState?
    let isLoading: Bool
    let fullWidth: Bool
    let leading: AnyView?
    let trailing: AnyView?
    let shape: HzButtonShape
    let isSelected: Bool
    /// Set by `HzButtonGroup` / `HzSplitButton` (environment values do not reach builder children one by one).
    var position: HzButtonGroupPosition?
    let action: () -> Void
    /// The foreground at rest (not hovered or pressed), replacing the variant's (web: a `text-hz-*` class on a
    /// ghost icon button, like the run control's danger Stop).
    var restTint: Color?

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes

    /// A text button with optional icons before and after the label.
    public init(_ title: String, variant: HzButtonVariant = .secondary, size: HzControlSize = .md,
                state: HzControlState? = nil, isLoading: Bool = false, fullWidth: Bool = false,
                leading: HzIcon? = nil, trailing: HzIcon? = nil, action: @escaping () -> Void = {}) {
        self.init(title, variant: variant, size: size, state: state, isLoading: isLoading, fullWidth: fullWidth,
                  leadingView: leading.map { AnyView(HzButtonIcon($0, size: size)) },
                  trailingView: trailing.map { AnyView(HzButtonIcon($0, size: size)) }, action: action)
    }

    /// A text button with arbitrary leading and trailing content (a `HzKbd` shortcut, a custom glyph).
    public init<Leading: View, Trailing: View>(
        _ title: String, variant: HzButtonVariant = .secondary, size: HzControlSize = .md,
        state: HzControlState? = nil, isLoading: Bool = false, fullWidth: Bool = false,
        action: @escaping () -> Void = {}, @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(title, variant: variant, size: size, state: state, isLoading: isLoading, fullWidth: fullWidth,
                  leadingView: Leading.self == EmptyView.self ? nil : AnyView(leading()),
                  trailingView: Trailing.self == EmptyView.self ? nil : AnyView(trailing()), action: action)
    }

    init(_ title: String?, variant: HzButtonVariant, size: HzControlSize, state: HzControlState?, isLoading: Bool,
         fullWidth: Bool, leadingView: AnyView?, trailingView: AnyView?, shape: HzButtonShape = .pill,
         isSelected: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.variant = variant
        self.size = size
        self.state = state
        self.isLoading = isLoading
        self.fullWidth = fullWidth
        self.leading = leadingView
        self.trailing = trailingView
        self.shape = shape
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        let shape = effectiveShape
        return HzPressable(state: state, cursor: isLoading ? .progress : .arrow,
                           action: { if !isLoading { action() } }) { interaction in
            let look = tinted(HzButtonLook(variant: variant, theme: theme, interaction: interaction,
                                           selected: isSelected), interaction)
            let height = sizes.control(size)
            let outline = shape.shape(height: height, hz)
            content(look: look, shape: shape)
                .frame(width: shape.isSquare ? height : nil, height: height)
                .frame(maxWidth: fullWidth ? .infinity : nil)
                .hzAuditTag("button", radius: shape.isPill ? height / 2 : hz.radius.control)
                .hzBoxShadow(look.shadows, fill: look.fill, in: outline)
                .overlay { if look.selectedAIRing { aiRing(outline) } }
                .hzFocusRing(interaction.isFocused, in: outline)
                .opacity(look.opacity)
                .scaleEffect(look.scale)
                .offset(y: look.sink)
                .hzDisabledLook(!interaction.isEnabled)
                .animation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d1), value: interaction)
                // web: `[&>*:hover]:z-10 [&>*:focus-visible]:z-10` in attached groups (the ring overlaps a neighbour).
                .zIndex(interaction.isHovered || interaction.isFocused ? 1 : 0)
        }
        .accessibilityLabel(title ?? "")
    }

    private func tinted(_ look: HzButtonLook, _ interaction: HzInteraction) -> HzButtonLook {
        guard let restTint, !interaction.isHovered && !interaction.isPressed else { return look }
        var out = look
        out.foreground = restTint
        return out
    }

    /// The outline, squared toward its neighbours inside an attached `HzButtonGroup` or a split button.
    private var effectiveShape: HzButtonShape {
        guard let position else { return shape }
        var joined = shape
        joined.squaredLeading = !position.isFirst
        joined.squaredTrailing = !position.isLast
        return joined
    }

    @ViewBuilder private func content(look: HzButtonLook, shape: HzButtonShape) -> some View {
        let style = hz(HzButtonMetrics.textStyle(size))
        let pad = shape.isSquare ? 0 : hz(HzButtonMetrics.padding(size))
        // web: in an attached group every labelled button but the last moves 1px of padding from its start to its
        // end, so the next button's ring (overlapping by 1) leaves the label centred between its hairlines.
        let trim: CGFloat = !shape.isSquare && position.map { $0.trims && !$0.isLast } == true ? 1 : 0
        HStack(spacing: hz(T.Space.s6)) {
            if isLoading {
                // web: Spinner asks for 12 / 14, but the size's `[&_svg]:size-*` wins: 14 (sm), 16 (md, lg).
                HzSpinner(size: size == .sm ? 14 : 16)
            } else if let leading {
                leading
            }
            if let title {
                Text(title).hzFont(style).lineLimit(1).hzExactWidth(style.width(of: title))
                    .hzAuditTag("button.label")
            }
            if let trailing { trailing }
        }
        .hzAuditTag("button.content")
        .foregroundStyle(look.foreground)
        .padding(.leading, pad - trim)
        .padding(.trailing, pad + trim)
        .fixedSize(horizontal: !fullWidth, vertical: false)
    }

    /// `ring-2 ring-hz-ai-2 ring-offset-1 ring-offset-hz-surface`: a surface gap then a 2px AI ring.
    private func aiRing(_ outline: HzButtonOutline) -> some View {
        ZStack {
            outline.inset(by: -0.5).stroke(theme.colors.surface, lineWidth: 1)
            outline.inset(by: -2).stroke(theme.colors.ai2, lineWidth: 2)
        }
        .allowsHitTesting(false)
    }
}

/// A leading or trailing icon at the button's icon size (sm 14, md and lg 16).
struct HzButtonIcon: View {
    let icon: HzIcon
    let size: HzControlSize
    init(_ icon: HzIcon, size: HzControlSize) {
        self.icon = icon
        self.size = size
    }
    var body: some View { HzIconView(icon, size: size == .sm ? 14 : 16) }
}

enum HzButtonMetrics {
    static func textStyle(_ size: HzControlSize) -> HzDesktopTextStyle {
        switch size {
        case .sm: return HzDesktopTextStyle(T.Typography.sm, weight: T.Typography.Weight.medium)
        case .md: return HzDesktopTextStyle(T.Typography.base, weight: T.Typography.Weight.medium)
        case .lg: return HzDesktopTextStyle(T.Typography.md, weight: T.Typography.Weight.medium)
        }
    }

    /// `px-3` / `px-3.5` / `px-[18px]`.
    static func padding(_ size: HzControlSize) -> CGFloat {
        switch size {
        case .sm: return T.Space.s12
        case .md: return 14 // web: px-3.5 (P6: ≥ 0.4 × 30)
        case .lg: return 18 // web: px-[18px] (P6: ≥ 0.4 × 36)
        }
    }
}

/// A button's outline: a pill, or the control radius (8) for square icon buttons; `squaredLeading` /
/// `squaredTrailing` square one side (split buttons, attached groups).
struct HzButtonShape: Equatable {
    /// Width equals height (icon-only, no padding).
    var isSquare: Bool
    /// Pill corners (half the height) rather than the control radius (8).
    var isPill: Bool
    var squaredLeading = false
    var squaredTrailing = false

    static let pill = HzButtonShape(isSquare: false, isPill: true)
    static let square = HzButtonShape(isSquare: true, isPill: false)

    func shape(height: CGFloat, _ hz: HzDesktopMetrics) -> HzButtonOutline {
        HzButtonOutline(radius: isPill ? height / 2 : hz.radius.control, squaredLeading: squaredLeading,
                        squaredTrailing: squaredTrailing)
    }
}

/// A rounded rectangle whose leading or trailing corners can be square (`rounded-l-none`, `rounded-r-none`).
struct HzButtonOutline: InsettableShape {
    var radius: CGFloat
    var squaredLeading = false
    var squaredTrailing = false
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r = max(0, min(radius - insetAmount, min(rect.width, rect.height) / 2 + max(0, -insetAmount)))
        let box = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let leadingR = squaredLeading ? max(0, -insetAmount) : r
        let trailingR = squaredTrailing ? max(0, -insetAmount) : r
        return UnevenRoundedRectangle(topLeadingRadius: leadingR, bottomLeadingRadius: leadingR,
                                      bottomTrailingRadius: trailingR, topTrailingRadius: trailingR,
                                      style: .circular).path(in: box)
    }

    func inset(by amount: CGFloat) -> HzButtonOutline {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// The paint of one button state (web `VARIANT`, `STATE`, `hz-key`, `SELECTED_GHOST`).
struct HzButtonLook {
    var fill: HzFill = .none
    var shadows: [HzShadowLayer] = []
    var foreground: Color
    var opacity: Double = 1
    var scale: CGFloat = 1
    var sink: CGFloat = 0
    var selectedAIRing = false

    init(variant: HzButtonVariant, theme: HzDesktopTheme, interaction i: HzInteraction, selected: Bool = false) {
        let c = theme.colors
        let hover = i.isHovered && !i.isPressed
        let pressed = i.isPressed
        foreground = c.fg
        switch variant {
        case .primary:
            fill = theme.inkFill
            shadows = theme.shadows.fill
            foreground = c.onInk
            opacity = pressed ? 0.8 : hover ? 0.9 : 1
        case .accent, .danger:
            let k = pressed ? 0.9 : hover ? 0.95 : 1
            fill = (variant == .accent ? theme.accentFill : .color(c.dangerSolid)).hzBrightness(k)
            shadows = theme.shadows.fill.hzBrightness(k)
            foreground = c.fgOnAccent.hzBrightness(k)
        case .secondary:
            let down = pressed || selected
            fill = down ? .color(c.keyDown) : hover ? theme.keyHoverFill : theme.keyFill
            shadows = down ? theme.shadows.keyDown : theme.shadows.key
            sink = down ? 1 : 0
        case .soft:
            fill = .color(hover || pressed ? c.pressed : c.hover2)
        case .ghost:
            if selected {
                fill = .color(c.keyDown)
                shadows = theme.shadows.keyDown
            } else {
                fill = pressed ? .color(c.pressed) : hover ? .color(c.hover) : .none
                foreground = hover || pressed ? c.fg : c.fgMuted
            }
        case .ai:
            let k = pressed ? 0.95 : hover ? 1.1 : 1
            fill = .gradient(theme.aiGradient.hzBrightness(k))
            shadows = theme.shadows.aiFill.hzBrightness(k)
            foreground = c.fgOnAccent.hzBrightness(k)
            selectedAIRing = selected
        }
        if pressed && variant != .secondary { scale = 0.97 }
    }
}

/// Indeterminate 270° arc (web `Spinner`): a 20 % track and a quarter arc, stroke 2 in a 16 viewBox, in the current
/// foreground; turns every 0.8s unless motion is reduced (at rest the arc runs from 12 to 3 o'clock).
public struct HzSpinner: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let size: CGFloat
    let tone: Tone
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.hzStaticRendering) private var isStatic

    /// `current` inherits the foreground; `accent` and `ai` colour it.
    public enum Tone: Sendable { case current, accent, ai }

    public init(size: CGFloat = 14, tone: Tone = .current) {
        self.size = size
        self.tone = tone
    }

    public var body: some View {
        Group {
            if reduceMotion || isStatic {
                arc(angle: .zero)
            } else {
                TimelineView(.animation) { context in
                    let t = context.date.timeIntervalSinceReferenceDate
                    arc(angle: .degrees(t.truncatingRemainder(dividingBy: 0.8) / 0.8 * 360))
                }
            }
        }
        .frame(width: hz(size), height: hz(size))
        .accessibilityHidden(true)
    }

    @ViewBuilder private func arc(angle: Angle) -> some View {
        let unit = hz(size) / 16
        let style = StrokeStyle(lineWidth: 2 * unit, lineCap: .round)
        let rings = ZStack {
            Circle().inset(by: 2 * unit).stroke(lineWidth: 2 * unit).opacity(0.2)
            Circle().inset(by: 2 * unit).trim(from: 0.75, to: 1).stroke(style: style)
                .rotationEffect(angle)
        }
        if let color { rings.foregroundStyle(color) } else { rings }
    }

    /// The tone's colour; `nil` keeps the inherited foreground.
    private var color: AnyShapeStyle? {
        switch tone {
        case .current: return nil
        case .accent: return AnyShapeStyle(theme.colors.accent)
        case .ai: return AnyShapeStyle(theme.colors.ai2)
        }
    }
}
#endif
