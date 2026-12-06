#if os(macOS)
import HorizonCore
import SwiftUI

/// One slider of an `HzParameterPanel` (web `ParameterField`): its range, step, value, readout format and hint.
public struct HzParameterField: Identifiable {
    public let id: String
    public let label: String
    public let range: ClosedRange<Double>
    public let step: Double
    public let value: Double
    public let format: (Double) -> String
    public let hint: String?

    /// - Parameter format: the readout; default one decimal, as the web Slider's.
    public init(_ id: String, label: String, range: ClosedRange<Double>, step: Double, value: Double,
                format: @escaping (Double) -> String = HzSlider.oneDecimal, hint: String? = nil) {
        self.id = id
        self.label = label
        self.range = range
        self.step = step
        self.value = value
        self.format = format
        self.hint = hint
    }
}

/// One switch of an `HzParameterPanel` (web `options` entry).
public struct HzParameterOption: Identifiable, Sendable, Equatable {
    public let id: String
    public let label: String
    public let isOn: Bool

    public init(_ id: String, label: String, isOn: Bool) {
        self.id = id
        self.label = label
        self.isOn = isOn
    }
}

/// A value an `HzParameterPanel` reports: a slider's number or a switch's state.
public enum HzParameterValue: Sendable, Equatable {
    case number(Double)
    case flag(Bool)
}

/// The panel's edits (web `Draft`): a value the user set, remembered with the given value it was set against, so a
/// host that changes the given value wins over the edit.
public struct HzParameterDrafts: Sendable, Equatable {
    private struct Draft<Value: Sendable & Equatable>: Sendable, Equatable { var value: Value; var base: Value }
    private var numbers: [String: Draft<Double>] = [:]
    private var flags: [String: Draft<Bool>] = [:]

    public init() {}

    /// The value field `id` shows when the host gives `given`.
    public func number(_ id: String, given: Double) -> Double {
        numbers[id].flatMap { $0.base == given ? $0.value : nil } ?? given
    }

    public func flag(_ id: String, given: Bool) -> Bool {
        flags[id].flatMap { $0.base == given ? $0.value : nil } ?? given
    }

    public mutating func setNumber(_ id: String, _ value: Double, given: Double) {
        numbers[id] = Draft(value: value, base: given)
    }

    public mutating func setFlag(_ id: String, _ value: Bool, given: Bool) {
        flags[id] = Draft(value: value, base: given)
    }

    /// Forgets every edit: the panel shows the given values again.
    public mutating func reset() {
        numbers = [:]
        flags = [:]
    }

    public var isEmpty: Bool { numbers.isEmpty && flags.isEmpty }
}

/// Generation settings (web `ParameterPanel`): a card (elevation 1, padding 16) titled with the sliders icon (16,
/// muted, 6 from the title) and a ghost small Reset; under it a slider per field, 16 apart: the label (base medium)
/// and its hint (sm muted, right, on the label's baseline) 6 over the slider, whose readout is 80 wide; then the
/// switches (sm) 10 apart under a hairline, 14 below it. Values follow `fields` and `options`; edits show at once and
/// are reported through `onChange`; Reset drops them and calls `onReset`.
public struct HzParameterPanel: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let title: String?
    let fields: [HzParameterField]
    let options: [HzParameterOption]
    let onChange: (String, HzParameterValue) -> Void
    let onReset: () -> Void

    @State private var drafts = HzParameterDrafts()
    @Environment(\.hzDesktopTheme) private var theme

    public init(title: String? = nil, fields: [HzParameterField], options: [HzParameterOption] = [],
                onChange: @escaping (String, HzParameterValue) -> Void = { _, _ in },
                onReset: @escaping () -> Void = {}) {
        self.title = title
        self.fields = fields
        self.options = options
        self.onChange = onChange
        self.onReset = onReset
    }

    /// The readout's width (web `valueClassName="w-20"`): keeps the stacked sliders' tracks the same length.
    static let readoutWidth: CGFloat = 80

    public var body: some View {
        HzCard {
            VStack(alignment: .leading, spacing: hz(T.Space.s16)) {
                ForEach(fields) { field($0) }
                if !options.isEmpty {
                    VStack(alignment: .leading, spacing: hz(T.Space.s10)) {
                        ForEach(options) { option($0) }
                    }
                    .hzAuditTag("parameter.options.content")
                    .padding(.top, hz(14)) // web: pt-3.5
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { theme.colors.line.frame(height: 1) }
                    .hzAuditTag("parameter.options")
                }
            }
        } header: {
            titleRow
        }
        .hzAuditTag("parameter", radius: hz.radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title ?? "Parameters")
    }

    private var titleRow: some View {
        HStack(alignment: .top, spacing: hz(T.Space.s12)) {
            HStack(spacing: hz(T.Space.s6)) {
                HzIconView(.sliders, size: 16).foregroundStyle(theme.colors.fgMuted)
                if let title {
                    Text(title).lineLimit(1)
                        .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                        .foregroundStyle(theme.colors.fg)
                        .accessibilityAddTraits(.isHeader)
                }
            }
            Spacer(minLength: 0)
            HzButton("Reset", variant: .ghost, size: .sm, leading: .undo) {
                drafts.reset()
                onReset()
            }
        }
        .hzAuditTag("parameter.title")
    }

    private func field(_ f: HzParameterField) -> some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
            HStack(alignment: .firstTextBaseline, spacing: hz(T.Space.s12)) {
                Text(f.label).lineLimit(1)
                    .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                    .foregroundStyle(theme.colors.fg)
                    .layoutPriority(1)
                Spacer(minLength: 0)
                if let hint = f.hint {
                    Text(hint).lineLimit(1).truncationMode(.tail)
                        .hzFont(HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(theme.colors.fgMuted)
                }
            }
            HzSlider(value: Binding(get: { drafts.number(f.id, given: f.value) }, set: { v in
                drafts.setNumber(f.id, v, given: f.value)
                onChange(f.id, .number(v))
            }), in: f.range, step: f.step, valueMinWidth: Self.readoutWidth, format: f.format,
                     accessibilityLabel: f.label)
        }
        .hzAuditTag("parameter.field.\(f.id)")
    }

    private func option(_ o: HzParameterOption) -> some View {
        HzSwitch(o.label, isOn: Binding(get: { drafts.flag(o.id, given: o.isOn) }, set: { v in
            drafts.setFlag(o.id, v, given: o.isOn)
            onChange(o.id, .flag(v))
        }), size: .sm)
    }
}
#endif
