#if os(macOS)
import HorizonCore
import SwiftUI

/// A checkbox's value (web `CheckedState`): off, on, or the mixed state of a parent over a partial selection.
public enum HzCheckedState: Sendable, Equatable {
    case unchecked, checked, indeterminate

    /// Checked or indeterminate: the box wears the ink fill.
    public var isOn: Bool { self != .unchecked }

    /// What a click makes of it (Radix: indeterminate turns checked).
    public var toggled: HzCheckedState { self == .checked ? .unchecked : .checked }
}

/// Checkbox with a well box that turns to ink when checked; the mark draws in (web `Checkbox`). The box is 16 with
/// the chip radius, 1 below the label's top (web `mt-px`), 8 from a md label; a description follows 2 below in sm
/// subtle. Off: the well with a strong hairline ring, hover darkens it toward the foreground (88 % well); on: the ink
/// fill, hover brightens it (110 %); pressed shrinks the box to 90 %; keyboard focus draws the focus ring. A click
/// anywhere on the row, Space or Return toggles. Disabled through `.disabled(_:)`.
public struct HzCheckbox: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let title: String?
    @Binding var checked: HzCheckedState
    let description: String?
    let state: HzControlState?
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ title: String? = nil, checked: Binding<HzCheckedState>, description: String? = nil,
                state: HzControlState? = nil) {
        self.title = title
        self._checked = checked
        self.description = description
        self.state = state
    }

    /// A two-state checkbox over a `Bool`.
    public init(_ title: String? = nil, isOn: Binding<Bool>, description: String? = nil,
                state: HzControlState? = nil) {
        self.init(title, checked: Binding(get: { isOn.wrappedValue ? .checked : .unchecked },
                                          set: { isOn.wrappedValue = $0.isOn }),
                  description: description, state: state)
    }

    public var body: some View {
        HzPressable(state: state, action: { checked = checked.toggled }) { interaction in
            HStack(alignment: .top, spacing: hz(T.Space.s8)) {
                HzCheckboxBox(checked: checked, interaction: interaction)
                    .padding(.top, 1) // web: mt-px
                if title != nil || description != nil {
                    VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
                        if let title {
                            Text(title).hzFont(HzDesktopTextStyle(hz.type.md)).foregroundStyle(theme.colors.fg)
                                .hzAuditTag("checkbox.label")
                        }
                        if let description {
                            HzWrappedText(description, style: HzDesktopTextStyle(hz.type.sm))
                                .foregroundStyle(theme.colors.fgSubtle)
                        }
                    }
                }
            }
            .hzDisabledLook(!interaction.isEnabled)
            .hzAuditTag("checkbox")
        }
        .accessibilityLabel(title ?? "")
        .accessibilityValue(checked == .indeterminate ? "mixed" : checked.isOn ? "checked" : "unchecked")
    }
}

/// The 16 box of a checkbox, for rows that manage their own interaction (a grid's select column).
public struct HzCheckboxBox: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let checked: HzCheckedState
    let interaction: HzInteraction
    @Environment(\.hzDesktopTheme) private var theme

    public init(checked: HzCheckedState, interaction: HzInteraction = HzInteraction()) {
        self.checked = checked
        self.interaction = interaction
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.chip)
        let on = checked.isOn
        let k = on && interaction.isHovered ? 1.1 : 1
        let shadows = on ? theme.shadows.fill.hzBrightness(k) : [theme.ring(theme.colors.lineStrong)] + theme.shadows.well
        let fill: HzFill = on ? theme.inkFill.hzBrightness(k)
            : .color(interaction.isHovered ? theme.colors.well.hzMix(theme.colors.fg, selfShare: 0.88) : theme.colors.well)
        ZStack {
            HzCheckMark(progress: checked == .checked ? 1 : 0, indeterminate: false)
            HzCheckMark(progress: checked == .indeterminate ? 1 : 0, indeterminate: true)
        }
        .foregroundStyle(theme.colors.onInk.hzBrightness(k))
        .frame(width: hz(12), height: hz(12))
        .hzAuditTag("checkbox.mark")
        .frame(width: hz(16), height: hz(16))
        .hzBoxShadow(shadows, fill: fill, in: shape)
        .hzAuditTag("checkbox.box", radius: hz.radius.chip)
        .hzFocusRing(interaction.isFocused, in: shape)
        .scaleEffect(interaction.isPressed ? 0.9 : 1)
        .animation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d1), value: interaction)
        .animation(.easeOut(duration: T.Motion.d2), value: checked)
    }
}

/// The checkbox mark (web: a 16 viewBox path at 12, stroke 2, drawn in through its dash offset).
private struct HzCheckMark: View {
    var progress: CGFloat
    let indeterminate: Bool

    var body: some View {
        MarkShape(indeterminate: indeterminate)
            .trim(from: 0, to: progress)
            .stroke(style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
    }

    struct MarkShape: Shape {
        let indeterminate: Bool

        func path(in rect: CGRect) -> Path {
            let s = rect.width / 16
            func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * s, y: rect.minY + y * s) }
            var path = Path()
            if indeterminate {
                path.move(to: p(4, 8))
                path.addLine(to: p(12, 8))
            } else {
                path.move(to: p(3.5, 8.5))
                path.addLine(to: p(6.5, 11.5))
                path.addLine(to: p(12.5, 4.5))
            }
            return path
        }
    }
}
#endif
