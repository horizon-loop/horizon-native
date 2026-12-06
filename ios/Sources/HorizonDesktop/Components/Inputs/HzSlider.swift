#if os(macOS)
import HorizonCore
import SwiftUI

/// The fill of a slider's range (web `tone`): the accent, or the AI gradient.
public enum HzSliderTone: String, Sendable, CaseIterable {
    case accent, ai
}

/// Slider with a well track, keycap thumbs and a value bubble while dragging or keyboard-focused (web `Slider`).
/// One value is a single slider, two a range. The 4 track (well, inner shadow) is 16 tall to hit, the range fills
/// from the start (or between the thumbs) in the tone, marks are 4 dots in the strong line colour; thumbs are 14
/// (the thumb gradient and shadow) kept inside the track's ends, growing to 110 % on hover and press. The readout
/// (mono sm, muted, at least 32 wide, right-aligned) follows 12 after the track.
///
/// Pointer: a press on the track moves the nearest thumb there and drags it. Keyboard (Radix): arrows step (Shift:
/// 10 steps), Page Up / Down step 10, Home / End jump to the ends; range thumbs never cross. Disabled through
/// `.disabled(_:)`; `state` shows hover, or the bubble for `focused` / `pressed`.
public struct HzSlider: View {
    @Environment(\.hzDesktopMetrics) private var hz
    @Binding var values: [Double]
    let range: ClosedRange<Double>
    let step: Double
    let showValue: Bool
    let valueMinWidth: CGFloat
    let format: (Double) -> String
    let marks: [Double]
    let tone: HzSliderTone
    let state: HzControlState?
    let label: String?

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @State private var dragging: Int?
    @State private var hoveredThumb: Int?
    @FocusState private var focusedThumb: Int?

    static let thumbSize: CGFloat = 14
    static let height: CGFloat = 16
    private var thumbSide: CGFloat { hz(Self.thumbSize) }
    private var trackHeight: CGFloat { hz(Self.height) }

    public init(values: Binding<[Double]>, in range: ClosedRange<Double> = 0...2, step: Double = 0.1,
                showValue: Bool = true, valueMinWidth: CGFloat = 32, format: @escaping (Double) -> String = HzSlider.oneDecimal,
                marks: [Double] = [], tone: HzSliderTone = .accent, state: HzControlState? = nil,
                accessibilityLabel: String? = nil) {
        self._values = values
        self.range = range
        self.step = step
        self.showValue = showValue
        self.valueMinWidth = valueMinWidth
        self.format = format
        self.marks = marks
        self.tone = tone
        self.state = state
        self.label = accessibilityLabel
    }

    /// A single-value slider.
    public init(value: Binding<Double>, in range: ClosedRange<Double> = 0...2, step: Double = 0.1,
                showValue: Bool = true, valueMinWidth: CGFloat = 32, format: @escaping (Double) -> String = HzSlider.oneDecimal,
                marks: [Double] = [], tone: HzSliderTone = .accent, state: HzControlState? = nil,
                accessibilityLabel: String? = nil) {
        self.init(values: Binding(get: { [value.wrappedValue] }, set: { value.wrappedValue = $0.first ?? 0 }),
                  in: range, step: step, showValue: showValue, valueMinWidth: valueMinWidth, format: format,
                  marks: marks, tone: tone, state: state, accessibilityLabel: accessibilityLabel)
    }

    /// The web's default readout: one decimal.
    public static func oneDecimal(_ v: Double) -> String { String(format: "%.1f", v) }

    private func fraction(_ v: Double) -> CGFloat {
        range.upperBound > range.lowerBound ? CGFloat((v - range.lowerBound) / (range.upperBound - range.lowerBound)) : 0
    }

    public var body: some View {
        HStack(spacing: hz(T.Space.s12)) {
            GeometryReader { proxy in
                track(width: proxy.size.width)
            }
            .frame(height: trackHeight)
            .frame(minWidth: 0, maxWidth: .infinity)
            if showValue {
                Text(values.map(format).joined(separator: " – "))
                    .hzFont(HzDesktopTextStyle(hz.type.sm, family: .mono))
                    .foregroundStyle(theme.colors.fgMuted)
                    .monospacedDigit()
                    .fixedSize()
                    .frame(minWidth: hz(valueMinWidth), alignment: .trailing)
            }
        }
        .frame(minWidth: hz(160)) // web: min-w-40
        .hzDisabledLook(!enabled)
    }

    private func track(width w: CGFloat) -> some View {
        let lo = values.count > 1 ? fraction(values.min() ?? 0) : 0
        let hi = fraction(values.max() ?? 0)
        let rangeFill: HzFill = tone == .ai ? .gradient(theme.aiGradient) : .color(theme.colors.accent)
        return ZStack(alignment: .topLeading) {
            Color.clear.frame(width: w, height: hz(4))
                .hzBoxShadow(theme.shadows.well, fill: .color(theme.colors.well), in: Capsule())
                .offset(y: (trackHeight - hz(4)) / 2)
            Color.clear.frame(width: max(0, (hi - lo) * w), height: hz(4))
                .hzBoxShadow([], fill: rangeFill, in: Capsule())
                .offset(x: lo * w, y: (trackHeight - hz(4)) / 2)
            ForEach(marks, id: \.self) { mark in
                Circle().fill(theme.colors.lineStrong).frame(width: hz(4), height: hz(4))
                    .offset(x: fraction(mark) * w - hz(2), y: (trackHeight - hz(4)) / 2)
            }
            ForEach(values.indices, id: \.self) { i in
                // Radix keeps the thumb inside the track: its centre runs from half a thumb to width − half a thumb.
                thumb(i)
                    .offset(x: thumbSide / 2 + fraction(values[i]) * (w - thumbSide) - thumbSide / 2,
                            y: (trackHeight - thumbSide) / 2)
            }
        }
        .frame(width: w, height: trackHeight, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { drag in
                guard enabled, w > 0 else { return }
                let v = value(at: drag.location.x / w)
                let i = dragging ?? nearest(to: v)
                dragging = i
                set(i, v)
            }
            .onEnded { _ in dragging = nil },
            including: enabled ? .all : .subviews)
    }

    private func thumb(_ i: Int) -> some View {
        let live = enabled && (hoveredThumb == i || dragging == i)
        let grown = live || (enabled && (state == .hover || state == .pressed))
        let keyboard = focusedThumb == i
        let bubble = dragging == i || keyboard || state == .focused || state == .pressed
        return Color.clear
            .frame(width: thumbSide, height: thumbSide)
            .hzBoxShadow(theme.shadows.thumb, fill: .gradient(theme.gradients.thumb), in: Circle())
            .hzFocusRing(keyboard || state == .focused, in: Circle())
            .overlay(alignment: .bottom) {
                if bubble {
                    Text(format(values[i]))
                        .hzFont(HzDesktopTextStyle(hz.type.xs))
                        .foregroundStyle(theme.colors.onInk)
                        .padding(.horizontal, hz(T.Space.s6))
                        .padding(.vertical, hz(T.Space.s2))
                        .hzBoxShadow(theme.shadows.elevation2, fill: theme.inkFill,
                                     in: RoundedRectangle(cornerRadius: hz.radius.chip))
                        .fixedSize()
                        .offset(y: -(thumbSide + hz(T.Space.s6)))
                        .allowsHitTesting(false)
                }
            }
            .scaleEffect(grown ? 1.1 : 1)
            .animation(.timingCurve(0.34, 1.56, 0.64, 1, duration: 0.16), value: grown)
            .onHover { inside in hoveredThumb = inside ? i : (hoveredThumb == i ? nil : hoveredThumb) }
            .focusable(enabled, interactions: .activate)
            .focused($focusedThumb, equals: i)
            .hzFocusScopeItem($focusedThumb, equals: i, isEnabled: enabled)
            .focusEffectDisabled()
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end, .pageUp, .pageDown]) { press in
                guard enabled else { return .ignored }
                let big = step * 10
                let small = press.modifiers.contains(.shift) ? big : step
                switch press.key {
                case .leftArrow, .downArrow: set(i, values[i] - small)
                case .rightArrow, .upArrow: set(i, values[i] + small)
                case .pageDown: set(i, values[i] - big)
                case .pageUp: set(i, values[i] + big)
                case .home: set(i, range.lowerBound)
                default: set(i, range.upperBound)
                }
                return .handled
            }
            .accessibilityElement()
            .accessibilityLabel(values.count > 1 ? "\(label ?? "") \(i == 0 ? "start" : "end")" : label ?? "")
            .accessibilityValue(format(values[i]))
            .accessibilityAdjustableAction { direction in
                set(i, values[i] + (direction == .increment ? step : -step))
            }
    }

    /// The value under a pointer at `t` of the track (Radix maps the whole track width to the range), on a step.
    private func value(at t: CGFloat) -> Double {
        range.lowerBound + Double(min(max(t, 0), 1)) * (range.upperBound - range.lowerBound)
    }

    private func nearest(to v: Double) -> Int {
        values.indices.min { abs(values[$0] - v) < abs(values[$1] - v) } ?? 0
    }

    /// `v` on the nearest step from the range's start, rounded to the step's decimals and kept inside the range
    /// (Radix `Slider`'s value snapping).
    public static func snap(_ v: Double, in range: ClosedRange<Double>, step: Double) -> Double {
        let steps = ((v - range.lowerBound) / step).rounded()
        let decimals = max(0, -Int(floor(log10(step))))
        let scale = pow(10, Double(decimals))
        let snapped = ((range.lowerBound + steps * step) * scale).rounded() / scale
        return min(max(snapped, range.lowerBound), range.upperBound)
    }

    /// Sets thumb `i` to `v` snapped to the step, inside the range and between its neighbours.
    private func set(_ i: Int, _ v: Double) {
        guard values.indices.contains(i) else { return }
        var snapped = Self.snap(v, in: range, step: step)
        if i > 0 { snapped = max(snapped, values[i - 1]) }
        if i < values.count - 1 { snapped = min(snapped, values[i + 1]) }
        var next = values
        next[i] = snapped
        if next != values { values = next }
    }
}
#endif
