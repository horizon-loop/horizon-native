#if os(macOS)
import HorizonCore
import HorizonDesktop
import SwiftUI

// TextField, Select, Checkbox, RadioGroup, Switch, Slider, Popover (sections inputs-text, inputs-select, inputs-choice,
// inputs-advanced, overlays-popover): the playground's `sections/inputs.tsx` and `sections/overlays.tsx`.

/// The playground's `SDKS`.
private let sdks: [HzSelectOption] = [
    HzSelectOption("runtime-21", label: "Runtime 21", icon: .cpu, description: "LTS"),
    HzSelectOption("runtime-17", label: "Runtime 17", icon: .cpu, description: "LTS"),
    HzSelectOption("native-image", label: "Native image", icon: .zap, group: "Native"),
    HzSelectOption("native-preview", label: "Native preview", icon: .zap, isDisabled: true, group: "Native"),
]

/// The web Select's demo options (`DEFAULT_OPTIONS`, also the playground's `SDK_OPTIONS`).
private let defaultOptions: [HzSelectOption] = [
    HzSelectOption("runtime-21", label: "Runtime 21 · LTS"),
    HzSelectOption("runtime-17", label: "Runtime 17 · LTS"),
    HzSelectOption("native-image", label: "Native image"),
    HzSelectOption("native-preview", label: "Native preview", isDisabled: true),
]

extension DesktopStories {
    @MainActor static var inputStories: [DesktopStory] {
        [
            DesktopStory("text-field", section: "inputs-text", width: 392, height: 502) {
                SpecimenFrame("TextField") { TextFieldSamples() }
            },
            // `className="rounded-full"` on the web: a pill well, focus glow included; lg is the taller size.
            DesktopStory("search-field-pill", section: "inputs-text", width: 392, height: 330) {
                SpecimenFrame("SearchField, pill") { PillSearchSamples() }
            },
            DesktopStory("select-open", section: "inputs-select", width: 392, height: 340) {
                SpecimenFrame("Select (open)") {
                    SelectSample(options: sdks, value: "runtime-17", open: true)
                        .frame(minHeight: 230, alignment: .top)
                }
            },
            DesktopStory("select-states", section: "inputs-select", width: 392, height: 372) {
                SpecimenFrame("Select states") {
                    VStack(alignment: .leading, spacing: T.Space.s16) {
                        SelectSample(options: sdks, value: "runtime-17")
                        SelectSample(options: defaultOptions, value: "", placeholder: "Choose a runtime")
                        SelectSample(options: defaultOptions, value: "runtime-21", size: .sm)
                        SelectSample(options: defaultOptions, value: "runtime-21", size: .lg)
                        SelectSample(options: defaultOptions, value: "runtime-21", validation: .error)
                        SelectSample(options: defaultOptions, value: "runtime-21").disabled(true)
                    }
                }
            },
            DesktopStory("checkbox", section: "inputs-choice", width: 392, height: 348) {
                SpecimenFrame("Checkbox") { CheckboxSamples() }
            },
            DesktopStory("radio-group", section: "inputs-choice", width: 392, height: 348) {
                SpecimenFrame("RadioGroup") { RadioSamples() }
            },
            DesktopStory("switch", section: "inputs-choice", width: 392, height: 348) {
                SpecimenFrame("Switch") { SwitchSamples() }
            },
            DesktopStory("slider", section: "inputs-advanced", width: 392, height: 310) {
                SpecimenFrame("Slider") { SliderSamples() }
            },
            DesktopStory("popover", section: "overlays-popover", width: 1176, height: 312) {
                ThemeBlockFrame { PopoverSamples() }
            },
        ]
    }
}

/// The playground's `Fields`.
private struct TextFieldSamples: View {
    @State private var values = ["feature/rate-table", "", "hover", "focused", "disabled", "clearable",
                                 "src/lib/cn.ts", "small", "large"]

    var body: some View {
        VStack(alignment: .leading, spacing: T.Space.s16) {
            HzTextField(text: $values[0])
            HzTextField("Project name", text: $values[1])
            HzTextField(text: $values[2], state: .hover)
            HzTextField(text: $values[3], state: .focused)
            HzTextField(text: $values[4]).disabled(true)
            HzTextField(text: $values[5], clearable: true)
            HzTextField(text: $values[6], mono: true)
            HzTextField(text: $values[7], size: .sm)
            HzTextField(text: $values[8], size: .lg)
        }
    }
}

/// The pill search fields: empty with a shortcut, filled, focused, and lg.
private struct PillSearchSamples: View {
    @State private var values = ["", "night shift", "", ""]

    var body: some View {
        VStack(alignment: .leading, spacing: T.Space.s16) {
            HzSearchField("Search shifts", text: $values[0], shortcut: ["⌘", "K"], shape: .pill)
            HzSearchField(text: $values[1], shape: .pill)
            HzSearchField("Search people", text: $values[2], state: .focused, shape: .pill)
            HzSearchField("Search everything", text: $values[3], size: .lg, shape: .pill)
        }
    }
}

/// One select with its own selection and open state (live in the gallery).
private struct SelectSample: View {
    let options: [HzSelectOption]
    var placeholder = ""
    var size: HzControlSize = .md
    var validation: HzValidation?
    @State private var value: String
    @State private var open: Bool

    init(options: [HzSelectOption], value: String, placeholder: String = "", size: HzControlSize = .md,
         validation: HzValidation? = nil, open: Bool = false) {
        self.options = options
        self.placeholder = placeholder
        self.size = size
        self.validation = validation
        self._value = State(initialValue: value)
        self._open = State(initialValue: open)
    }

    var body: some View {
        HzSelect(options, selection: $value, placeholder: placeholder, size: size, validation: validation,
                 isPresented: $open)
    }
}

/// The playground's `Checks`.
private struct CheckboxSamples: View {
    @State private var values: [HzCheckedState] = [.unchecked, .checked, .indeterminate, .unchecked, .checked,
                                                   .unchecked, .unchecked, .checked]

    var body: some View {
        VStack(alignment: .leading, spacing: T.Space.s12) {
            HzCheckbox("Optimize imports on the fly", checked: $values[0])
            HzCheckbox("Format on save", checked: $values[1], description: "Runs the formatter before every commit")
            HzCheckbox("Select all modules", checked: $values[2])
            HzCheckbox("Hover", checked: $values[3], state: .hover)
            HzCheckbox("Focused", checked: $values[4], state: .focused)
            HzCheckbox("Pressed", checked: $values[5], state: .pressed)
            HzCheckbox("Disabled", checked: $values[6]).disabled(true)
            HzCheckbox("Disabled checked", checked: $values[7]).disabled(true)
        }
    }
}

/// The playground's `Radios`.
private struct RadioSamples: View {
    @State private var values = ["merge", "b", "a", "merge"]

    var body: some View {
        VStack(alignment: .leading, spacing: T.Space.s16) {
            HzRadioGroup([
                HzRadioOption("merge", label: "Merge", description: "Keep every commit and add a merge commit"),
                HzRadioOption("rebase", label: "Rebase", description: "Replay commits on top of the target branch"),
                HzRadioOption("squash", label: "Squash and merge", description: "Combine all commits into one"),
            ], selection: $values[0], label: "Merge strategy")
            HzRadioGroup([
                HzRadioOption("a", label: "Tabs"), HzRadioOption("b", label: "Split"),
                HzRadioOption("c", label: "Stacked", isDisabled: true),
            ], selection: $values[1], orientation: .horizontal, label: "Layout")
            HzRadioGroup([
                HzRadioOption("a", label: "Focused", state: .focused),
                HzRadioOption("b", label: "Hover", state: .hover),
                HzRadioOption("c", label: "Pressed", state: .pressed),
            ], selection: $values[2], orientation: .horizontal, label: "States")
            HzRadioGroup([HzRadioOption("merge", label: "Merge"), HzRadioOption("rebase", label: "Rebase")],
                         selection: $values[3], label: "Disabled")
                .disabled(true)
        }
    }
}

/// The playground's `Switches`.
private struct SwitchSamples: View {
    @State private var values = [false, true, true, false, false, true]

    var body: some View {
        VStack(alignment: .leading, spacing: T.Space.s12) {
            HzSwitch("Auto-save", isOn: $values[0])
            HzSwitch("Power save mode", isOn: $values[1])
            HzSwitch("Compact", isOn: $values[2], size: .sm)
            HzSwitch("Compact off", isOn: $values[3], size: .sm)
            HzSwitch("Disabled", isOn: $values[4]).disabled(true)
            HzSwitch("Disabled on", isOn: $values[5]).disabled(true)
        }
    }
}

/// The playground's `Sliders`.
private struct SliderSamples: View {
    @State private var temperature = 0.7
    @State private var range: [Double] = [20, 80]
    @State private var tone = 1.2
    @State private var steps = 50.0
    @State private var pressed = 0.7
    @State private var disabled = 0.7

    var body: some View {
        let integer: (Double) -> String = { String(Int($0.rounded())) }
        VStack(alignment: .leading, spacing: T.Space.s24) {
            HzSlider(value: $temperature, accessibilityLabel: "Temperature")
            HzSlider(values: $range, in: 0...100, step: 1, format: integer, accessibilityLabel: "Range")
            HzSlider(value: $tone, tone: .ai, accessibilityLabel: "Tone")
            HzSlider(value: $steps, in: 0...100, step: 25, format: integer, marks: [0, 25, 50, 75, 100],
                     accessibilityLabel: "Steps")
            HzSlider(value: $pressed, state: .pressed, accessibilityLabel: "Pressed")
                .padding(.top, T.Space.s24)
            HzSlider(value: $disabled, accessibilityLabel: "Disabled").disabled(true)
        }
    }
}

/// The playground's `PopoverSpecimens`: two columns 32 apart, each a caption 12 above a trigger with its popover
/// open on the right (the first with the web's demo content, the second with an arrow, centred).
private struct PopoverSamples: View {
    @State private var first = true
    @State private var second = true
    @State private var status = "open"
    @State private var assigned = true
    @State private var path = "src/components"
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HStack(alignment: .top, spacing: T.Space.s32) {
            column("No arrow") {
                HzIconButton(.filter, label: "Filter", variant: .secondary) { first.toggle() }
                    .hzPopover(isPresented: $first, side: .trailing) {
                        VStack(alignment: .leading, spacing: T.Space.s12) {
                            HzFormField("Status") {
                                HzSelect([HzSelectOption("open", label: "Open"),
                                          HzSelectOption("closed", label: "Closed")], selection: $status)
                            }
                            HzCheckbox("Assigned to me", isOn: $assigned)
                            HStack(spacing: T.Space.s8) {
                                Spacer(minLength: 0)
                                HzButton("Reset", variant: .ghost, size: .sm)
                                HzButton("Apply", variant: .primary, size: .sm)
                            }
                        }
                    }
            }
            column("Arrow, align center") {
                HzButton("Filter", variant: .secondary, leading: .filter) { second.toggle() }
                    .hzPopover(isPresented: $second, side: .trailing, align: .center, arrow: true) {
                        HzFormField("Search in") { HzTextField(text: $path) }
                    }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 280, alignment: .topLeading)
    }

    private func column<Trigger: View>(_ caption: String, @ViewBuilder trigger: () -> Trigger) -> some View {
        VStack(alignment: .leading, spacing: T.Space.s12) {
            Text(caption).hzFont(HzDesktopTextStyle(T.Typography.xs)).foregroundStyle(theme.colors.fgSubtle)
            trigger()
        }
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
}
#endif
