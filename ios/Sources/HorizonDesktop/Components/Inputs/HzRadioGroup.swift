#if os(macOS)
import HorizonCore
import SwiftUI

/// One choice of an `HzRadioGroup` (web `RadioOption`; `state` is the web `Radio` `state` prop, for specimens).
public struct HzRadioOption: Identifiable, Sendable, Equatable {
    public let value: String
    public let label: String
    public let description: String?
    public let isDisabled: Bool
    public let state: HzControlState?
    public var id: String { value }

    public init(_ value: String, label: String, description: String? = nil, isDisabled: Bool = false,
                state: HzControlState? = nil) {
        self.value = value
        self.label = label
        self.description = description
        self.isDisabled = isDisabled
        self.state = state
    }
}

/// Exclusive choice (web `inputs/RadioGroup.tsx`): one radio row per option, stacked 12 apart (`.vertical`) or
/// wrapping 24 across and 12 down (`.horizontal`).
///
/// A radio is a 16 circle 1 below the row's top beside its label (md, `fg`) and optional description (sm,
/// `fg-subtle`, 2 under the label), 8 apart. Off it is the well with a `line-strong` hairline, on the ink fill with a
/// 6 `on-ink` dot that springs in over 180ms; hover (circle or label) darkens the off well 12 % toward `fg` and
/// brightens the ink fill 10 %, press scales the circle to 90 %, keyboard focus rings it, as `HzCheckbox`.
///
/// The group is one Tab stop (the checked radio, else the first); every arrow key moves between the enabled radios
/// and selects the one it lands on (Radix), Space or Return selects the focused one. `.disabled(true)` (or an
/// option's `isDisabled`) fades it to 45 % with the not-allowed cursor.
public struct HzRadioGroup: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let options: [HzRadioOption]
    @Binding var selection: String?
    let orientation: Axis
    let label: String?
    @State private var roving: HzRovingFocus

    public init(_ options: [HzRadioOption], selection: Binding<String?>, orientation: Axis = .vertical,
                label: String? = nil) {
        self.options = options
        self._selection = selection
        self.orientation = orientation
        self.label = label
        _roving = State(initialValue: HzRovingFocus(axis: orientation, loops: true, allArrows: true))
    }

    /// A group over a non-optional value.
    public init(_ options: [HzRadioOption], selection: Binding<String>, orientation: Axis = .vertical,
                label: String? = nil) {
        self.init(options, selection: Binding<String?>(get: { selection.wrappedValue },
                                                       set: { if let value = $0 { selection.wrappedValue = value } }),
                  orientation: orientation, label: label)
    }

    public var body: some View {
        Group {
            if orientation == .horizontal {
                HzChipFlow(spacing: hz(T.Space.s24), lineSpacing: hz(T.Space.s12)) { radios }
            } else {
                VStack(alignment: .leading, spacing: hz(T.Space.s12)) { radios }
            }
        }
        .hzRovingFocus(roving)
        .onAppear {
            roving.onMove = { [options, _selection] id in
                guard let value = id as? String, options.contains(where: { $0.value == value && !$0.isDisabled })
                else { return }
                _selection.wrappedValue = value
            }
        }
        .onChange(of: selection, initial: true) { _, value in roving.prefer(value) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label ?? "")
        .hzAuditTag("radiogroup")
    }

    private var radios: some View {
        ForEach(options) { option in
            HzRadio(option: option, isSelected: option.value == selection) {
                if selection != option.value { selection = option.value }
            }
        }
    }
}

/// One radio row of an `HzRadioGroup`.
private struct HzRadio: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let option: HzRadioOption
    let isSelected: Bool
    let select: () -> Void
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HzPressable(isEnabled: !option.isDisabled, state: option.state, rovingID: option.value, action: select) {
            interaction in
            HStack(alignment: .top, spacing: hz(T.Space.s8)) {
                HzRadioCircle(isSelected: isSelected, interaction: interaction, animated: option.state == nil)
                    .padding(.top, 1) // web: mt-px
                VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
                    HzWrappedText(option.label, style: HzDesktopTextStyle(hz.type.md))
                        .foregroundStyle(theme.colors.fg)
                        .hzAuditTag("radio.label")
                    if let description = option.description, !description.isEmpty {
                        HzWrappedText(description, style: HzDesktopTextStyle(hz.type.sm))
                            .foregroundStyle(theme.colors.fgSubtle)
                    }
                }
            }
            .hzDisabledLook(!interaction.isEnabled)
            .hzAuditTag("radio")
        }
        .accessibilityLabel(option.label)
        .accessibilityValue(isSelected ? "selected" : "not selected")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The 16 circle of a radio: the ringed well off, the ink fill with a 6 dot on.
struct HzRadioCircle: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let isSelected: Bool
    let interaction: HzInteraction
    var animated = true
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let k = isSelected && interaction.isHovered ? 1.1 : 1
        let shadows = isSelected ? theme.shadows.fill.hzBrightness(k)
            : [theme.ring(theme.colors.lineStrong)] + theme.shadows.well
        let fill: HzFill = isSelected ? theme.inkFill.hzBrightness(k)
            : .color(interaction.isHovered ? theme.colors.well.hzMix(theme.colors.fg, selfShare: 0.88) : theme.colors.well)
        let motion = animated && !reduceMotion
        Circle().fill(theme.colors.onInk.hzBrightness(k))
            .frame(width: hz(6), height: hz(6))
            .hzAuditTag("radio.dot", radius: 3)
            .scaleEffect(isSelected ? 1 : 0)
            .animation(motion ? .timingCurve(0.34, 1.56, 0.64, 1, duration: T.Motion.d2) : nil, value: isSelected)
            .frame(width: hz(16), height: hz(16))
            .hzBoxShadow(shadows, fill: fill, in: Circle())
            .hzAuditTag("radio.circle", radius: 8)
            .hzFocusRing(interaction.isFocused, in: Circle())
            .scaleEffect(interaction.isPressed ? 0.9 : 1)
            .animation(motion ? .timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d1) : nil, value: interaction)
    }
}
#endif
