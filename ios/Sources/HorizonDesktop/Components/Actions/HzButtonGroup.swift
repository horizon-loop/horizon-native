#if os(macOS)
import HorizonCore
import SwiftUI

/// Where a button sits in an attached run (`HzButtonGroup(attached: true)`, `HzSplitButton`): it squares the corners
/// that meet a neighbour; `trims` moves 1pt of padding from start to end (the ButtonGroup rule).
public struct HzButtonGroupPosition: Sendable, Equatable {
    public var isFirst: Bool
    public var isLast: Bool
    public var trims: Bool

    public init(isFirst: Bool, isLast: Bool, trims: Bool = true) {
        self.isFirst = isFirst
        self.isLast = isLast
        self.trims = trims
    }
}

/// A button that can sit in an `HzButtonGroup` (`HzButton`, `HzIconButton`, `HzToggleButton`).
public protocol HzGroupableButton: View {
    /// This button placed at `position` of an attached run.
    func grouped(_ position: HzButtonGroupPosition) -> Self
}

extension HzButton: HzGroupableButton {
    public func grouped(_ position: HzButtonGroupPosition) -> HzButton {
        var copy = self
        copy.position = position
        return copy
    }
}

/// Collects the buttons of an `HzButtonGroup`.
@resultBuilder
public enum HzButtonGroupBuilder {
    public static func buildExpression(_ button: some HzGroupableButton) -> [any HzGroupableButton] { [button] }
    public static func buildBlock(_ parts: [any HzGroupableButton]...) -> [any HzGroupableButton] {
        parts.flatMap { $0 }
    }
    public static func buildOptional(_ part: [any HzGroupableButton]?) -> [any HzGroupableButton] { part ?? [] }
    public static func buildEither(first: [any HzGroupableButton]) -> [any HzGroupableButton] { first }
    public static func buildEither(second: [any HzGroupableButton]) -> [any HzGroupableButton] { second }
    public static func buildArray(_ parts: [[any HzGroupableButton]]) -> [any HzGroupableButton] {
        parts.flatMap { $0 }
    }
}

/// Groups related buttons (web `ButtonGroup`): 8 apart, or `attached` into one segmented bar where each button
/// overlaps its predecessor by 1 (the rings share a hairline), the inner corners are square, every labelled button
/// but the last moves 1pt of padding from its start to its end, and the hovered or focused button draws on top.
public struct HzButtonGroup: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let attached: Bool
    let buttons: [any HzGroupableButton]

    public init(attached: Bool = false, @HzButtonGroupBuilder buttons: () -> [any HzGroupableButton]) {
        self.attached = attached
        self.buttons = buttons()
    }

    public var body: some View {
        HStack(spacing: attached ? -1 : hz(T.Space.s8)) {
            ForEach(Array(buttons.enumerated()), id: \.offset) { index, button in
                if attached {
                    AnyView(button.grouped(HzButtonGroupPosition(isFirst: index == 0,
                                                                 isLast: index == buttons.count - 1)))
                } else {
                    AnyView(button)
                }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .contain)
    }
}

/// A button that stays on (web `ToggleButton`): a ghost button that is sunken (key-down) while on.
public struct HzToggleButton: View {
    let title: String
    @Binding var isOn: Bool
    let size: HzControlSize
    let state: HzControlState?
    let leading: HzIcon?
    var position: HzButtonGroupPosition?

    public init(_ title: String, isOn: Binding<Bool>, size: HzControlSize = .md, state: HzControlState? = nil,
                leading: HzIcon? = nil) {
        self.title = title
        self._isOn = isOn
        self.size = size
        self.state = state
        self.leading = leading
    }

    public var body: some View {
        HzButton(title, variant: .ghost, size: size, state: state, isLoading: false, fullWidth: false,
                 leadingView: leading.map { AnyView(HzButtonIcon($0, size: size)) }, trailingView: nil,
                 isSelected: isOn) { isOn.toggle() }
            .placed(position)
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

extension HzToggleButton: HzGroupableButton {
    public func grouped(_ position: HzButtonGroupPosition) -> HzToggleButton {
        var copy = self
        copy.position = position
        return copy
    }
}

extension HzButton {
    /// This button at `position`, or as is.
    func placed(_ position: HzButtonGroupPosition?) -> HzButton {
        position.map { grouped($0) } ?? self
    }
}

/// One option of a segmented control.
public struct HzSegmentedOption<Value: Hashable>: Identifiable {
    public let value: Value
    public let label: String
    public let icon: HzIcon?
    public let isDisabled: Bool

    public var id: Value { value }

    public init(_ value: Value, label: String, icon: HzIcon? = nil, isDisabled: Bool = false) {
        self.value = value
        self.label = label
        self.icon = icon
        self.isDisabled = isDisabled
    }
}

/// Exclusive choice in a pill well with a raised keycap that slides to the selection (web `SegmentedControl`): the
/// well pads 3 on every side; items sm 20 / md 24 / lg 30 tall, 10 / 12 / 16 sideways, text xs / sm / base medium,
/// icons 12 / 14 / 16, 6 from the label. Arrows move focus between items, Return or Space selects. The static
/// `state` acts on the thumb (hover, pressed) or focuses the current item. `fillsWidth` stretches the well across
/// the offered width with the items at its start (web: the control as a stretched item of a flex column, as in a
/// `FormField`).
public struct HzSegmentedControl<Value: Hashable>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let options: [HzSegmentedOption<Value>]
    @Binding var selection: Value
    let size: HzControlSize
    let state: HzControlState?
    let label: String
    let fillsWidth: Bool

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Namespace private var thumb
    @State private var roving = HzRovingFocus(axis: .horizontal)

    public init(_ options: [HzSegmentedOption<Value>], selection: Binding<Value>, size: HzControlSize = .md,
                state: HzControlState? = nil, label: String = "", fillsWidth: Bool = false) {
        self.options = options
        self._selection = selection
        self.size = size
        self.state = state
        self.label = label
        self.fillsWidth = fillsWidth
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { option in item(option) }
            if fillsWidth { Spacer(minLength: 0) }
        }
        .padding(hz(3)) // web: p-[3px], the segmented track's edge (padding rules P1 table)
        .hzWell(in: Capsule())
        .hzAuditTag("segmented", radius: .infinity)
        .fixedSize(horizontal: !fillsWidth, vertical: true)
        .hzRovingFocus(roving)
        .onAppear { roving.adopt(selection) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private func item(_ option: HzSegmentedOption<Value>) -> some View {
        let selected = option.value == selection
        return HzPressable(isEnabled: !option.isDisabled, state: selected && state == .focused ? .focused : nil,
                           rovingID: option.value,
                           action: { withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d3)) {
                               selection = option.value
                           } }) { interaction in
            HStack(spacing: hz(T.Space.s6)) {
                if let icon = option.icon { HzIconView(icon, size: iconSize) }
                Text(option.label).hzFont(textStyle).lineLimit(1)
                    .hzExactWidth(textStyle.width(of: option.label))
            }
            .foregroundStyle(selected || interaction.isHovered ? theme.colors.fg : theme.colors.fgMuted)
            .padding(.horizontal, padding)
            .frame(height: hz(height))
            .background {
                if selected { thumbView.matchedGeometryEffect(id: "thumb", in: thumb) }
            }
            .hzFocusRing(interaction.isFocused, in: Capsule())
            .hzDisabledLook(!interaction.isEnabled)
            .hzAuditTag("segmented.item.\(options.firstIndex { $0.value == option.value } ?? 0)", radius: .infinity)
        }
        .accessibilityLabel(option.label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// The raised key under the selection; static hover tints it, static pressed sinks it, disabled dims it.
    private var thumbView: some View {
        let down = state == .pressed
        return Color.clear
            .hzBoxShadow(down ? theme.shadows.keyDown : theme.shadows.key,
                         fill: down ? .color(theme.colors.keyDown)
                             : state == .hover ? theme.keyHoverFill : theme.keyFill,
                         in: Capsule())
            .hzDisabledLook(!enabled)
    }

    private var height: CGFloat {
        switch size {
        case .sm: return 20
        case .md: return 24
        case .lg: return 30 // web: h-[30px]
        }
    }

    private var padding: CGFloat {
        switch size {
        case .sm: return hz(T.Space.s10)
        case .md: return hz(T.Space.s12)
        case .lg: return hz(T.Space.s16)
        }
    }

    private var iconSize: CGFloat {
        switch size {
        case .sm: return 12
        case .md: return 14
        case .lg: return 16
        }
    }

    private var textStyle: HzDesktopTextStyle {
        let weight = T.Typography.Weight.medium
        switch size {
        case .sm: return HzDesktopTextStyle(hz.type.xs, weight: weight)
        case .md: return HzDesktopTextStyle(hz.type.sm, weight: weight)
        case .lg: return HzDesktopTextStyle(hz.type.base, weight: weight)
        }
    }
}
#endif
