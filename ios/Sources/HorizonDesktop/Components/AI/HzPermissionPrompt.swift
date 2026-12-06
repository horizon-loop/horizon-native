#if os(macOS)
import AppKit
import HorizonCore
import SwiftUI

/// The answer to a permission prompt (web `PermissionDecision`).
public enum HzPermissionDecision: String, Sendable, CaseIterable {
    case allowOnce = "allow-once", allowAlways = "allow-always", deny
}

/// How risky the action is (web `risk`): the badge's tone and label.
public enum HzPermissionRisk: String, Sendable, CaseIterable {
    case low, medium, high

    var tone: HzTone {
        switch self {
        case .low: return .success
        case .medium: return .warning
        case .high: return .danger
        }
    }

    var label: String {
        switch self {
        case .low: return "Low risk"
        case .medium: return "Medium risk"
        case .high: return "High risk"
        }
    }
}

/// The action asking for permission (web `PermissionAction`): the tool, a one-line summary, the command, the files it
/// touches, its risk.
public struct HzPermissionAction: Hashable, Sendable {
    public let tool: String
    public let summary: String
    public let command: String?
    public let files: [String]
    public let risk: HzPermissionRisk

    public init(tool: String, summary: String, command: String? = nil, files: [String] = [],
                risk: HzPermissionRisk = .low) {
        self.tool = tool
        self.summary = summary
        self.command = command
        self.files = files
        self.risk = risk
    }

    /// The web's demo action: run the InvoiceService tests, medium risk.
    public static let demo = HzPermissionAction(tool: "bash", summary: "Run the InvoiceService tests",
                                                command: "./build test --only InvoiceServiceTest",
                                                files: ["billing/InvoiceServiceTest.kt"], risk: .medium)

    /// The description of the web's demo prompt.
    public static let demoDescription =
        "The run checks the InvoiceService change. Nothing is written outside the workspace."
}

/// The permission prompt's keyboard (web `onKeyDown`), separate from its view so tests reach it.
public enum HzPermissionPromptLogic {
    /// Where the key was pressed: the denial note field, a button, or elsewhere in the prompt.
    public enum Target: Sendable { case note, button, other }

    public enum Key: Sendable { case escape, enter }

    public enum Action: Equatable, Sendable {
        /// Open the denial note (Deny).
        case startDeny
        /// Send the denial with the note.
        case submitDeny
        case decide(HzPermissionDecision)
    }

    /// While pending: Escape opens the denial note, or sends the denial once it is open; Cmd/Ctrl-Return always
    /// allows (in the note it sends the denial, never a grant); Return allows once (in the note it sends the denial;
    /// on a button it is the button's own). Option- or Shift-Return do nothing.
    public static func action(_ key: Key, command: Bool = false, control: Bool = false, option: Bool = false,
                              shift: Bool = false, target: Target, noteOpen: Bool) -> Action? {
        switch key {
        case .escape:
            return noteOpen ? .submitDeny : .startDeny
        case .enter where command || control:
            return target == .note ? .submitDeny : .decide(.allowAlways)
        case .enter where !option && !shift:
            switch target {
            case .note: return .submitDeny
            case .button: return nil
            case .other: return .decide(.allowOnce)
            }
        case .enter:
            return nil
        }
    }
}

/// The approval tray for one risky action (web `PermissionPrompt`): a raised card (card radius, 18 inside, 12 between
/// parts) with the AI ring while pending. The header has an 18 AI shield, the title (md medium) and the risk badge;
/// then the description (base, muted; `nil` leaves its empty row, as the web's empty element); the tool in caps
/// before the summary; the command in a well (`$` subtle, mono sm, scrolls sideways); the files as mono chips; and
/// the buttons Deny (Esc), Allow once (⏎) and Always allow (⌘⏎, accent unless the risk is high) with their keys.
///
/// While pending, with focus inside: Escape opens a note field ("Tell Apollo what to do instead") and a second
/// Escape (or Return in the note, or Send) denies with the note; Return allows once; Cmd-Return always allows. A
/// decision collapses the prompt to a one-line receipt (icon, outcome, command, note). `decided` controls the
/// outcome (nil: pending, deciding for itself); `onDecision` hears every decision once.
public struct HzPermissionPrompt: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let assistantName: String
    let title: String
    let description: String?
    let action: HzPermissionAction
    let decided: HzPermissionDecision?
    let decidedNote: String?
    let onDecision: (HzPermissionDecision, String?) -> Void

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @State private var local: (decision: HzPermissionDecision, note: String?)?
    @State private var noteOpen: Bool
    @State private var note = ""
    /// Set when the user opens the note (Deny, Escape): the note field takes focus then, never when the prompt
    /// starts with the note open (it must not grab focus on mount).
    @State private var noteFocus: HzInitialFocusClaim?
    @FocusState private var rootFocused: Bool
    /// This prompt's id in the focused-value chain: equal to `focusedPrompt` while focus is anywhere inside it.
    @State private var promptID = UUID()
    @FocusedValue(\.hzPermissionPrompt) private var focusedPrompt
    @State private var chord = HzPermissionChordWatch()

    /// The defaults are the web's demo prompt (its action and description); `description: nil` shows none.
    public init(assistantName: String = "Apollo", title: String? = nil,
                description: String? = HzPermissionAction.demoDescription,
                action: HzPermissionAction = .demo, decided: HzPermissionDecision? = nil, decidedNote: String? = nil,
                defaultNoteOpen: Bool = false,
                onDecision: @escaping (HzPermissionDecision, String?) -> Void = { _, _ in }) {
        self.assistantName = assistantName
        self.title = title ?? "\(assistantName) wants to run a command"
        self.description = description
        self.action = action
        self.decided = decided
        self.decidedNote = decidedNote
        self.onDecision = onDecision
        self._noteOpen = State(initialValue: defaultNoteOpen)
    }

    private var decision: HzPermissionDecision? { decided ?? local?.decision }
    private var receiptNote: String? { decided != nil ? decidedNote : local?.note }

    private func decide(_ d: HzPermissionDecision, note n: String? = nil) {
        let refocus = rootFocused
        local = (d, n)
        noteOpen = false
        onDecision(d, n)
        // The buttons go away with the decision: focus stays on the prompt (now the receipt).
        if refocus { rootFocused = true }
    }

    private func startDeny() {
        noteFocus = HzInitialFocusClaim()
        noteOpen = true
    }

    private func submitDeny() {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        decide(.deny, note: trimmed.isEmpty ? nil : trimmed)
    }

    private func perform(_ act: HzPermissionPromptLogic.Action?) -> KeyPress.Result {
        guard let act else { return .ignored }
        switch act {
        case .startDeny: startDeny()
        case .submitDeny: submitDeny()
        case .decide(let d): decide(d)
        }
        return .handled
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        let pending = decision == nil
        VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            if let decision { receipt(decision) } else { prompt }
        }
        .hzAuditTag("permission.content")
        .padding(hz(18)) // web: p-4.5
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzTray(in: shape)
        .hzAIRing(pending, in: shape)
        .hzAuditTag("permission", radius: hz.radius.card)
        .focusable(interactions: .edit)
        .focused($rootFocused)
        .focusEffectDisabled()
        .focusedValue(\.hzPermissionPrompt, promptID)
        .onKeyPress(keys: [.escape, .return], phases: .down) { press in
            guard pending else { return .ignored }
            let m = press.modifiers
            // A focused button takes plain Return itself (it never reaches here); the note sends on Return itself.
            return perform(HzPermissionPromptLogic.action(
                press.key == .escape ? .escape : .enter, command: m.contains(.command), control: m.contains(.control),
                option: m.contains(.option), shift: m.contains(.shift), target: noteOpen ? .note : .other,
                noteOpen: noteOpen))
        }
        // web: the prompt's `onKeyDown` sees Cmd/Ctrl-Return before a focused button activates. SwiftUI hands keys to
        // the focused control first, so while focus is inside, the chord is taken at the window ahead of it.
        .onChange(of: pending && !isStatic && focusedPrompt == promptID, initial: true) { _, watching in
            if watching {
                chord.start { command, control, inText in
                    _ = perform(HzPermissionPromptLogic.action(.enter, command: command, control: control,
                                                               target: inText ? .note : .other, noteOpen: noteOpen))
                }
            } else {
                chord.stop()
            }
        }
        .onDisappear { chord.stop() }
        .onExitCommand { if pending { _ = perform(HzPermissionPromptLogic.action(.escape, target: .other, noteOpen: noteOpen)) } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityValue(decision.map(Self.receiptText) ?? "")
    }

    @ViewBuilder private var prompt: some View {
        HStack(alignment: .top, spacing: hz(T.Space.s8)) {
            HzIconView(.shield, size: 18)
                .foregroundStyle(theme.colors.ai2)
                .padding(.top, hz(T.Space.s2))
                .accessibilityHidden(true)
            // web: `text-balance`, not greedy wrapping; whole-line text keeps Chrome's fractional advances.
            Text(title).hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.medium))
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(theme.colors.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            HzBadge(action.risk.label, tone: action.risk.tone, size: .sm)
        }
        .hzAuditTag("permission.header")
        Group {
            if let description {
                Text(description).hzFont(HzDesktopTextStyle(hz.type.base))
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(theme.colors.fgMuted)
            } else {
                Color.clear.frame(height: 0) // web: the description element stays, empty
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
            // One base line box: the caps tool name (xs) sits on the summary's baseline.
            HStack(alignment: .top, spacing: hz(T.Space.s8)) {
                Text(action.tool)
                    .hzFont(.caps(hz.type.xs))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .hzExactWidth(HzDesktopTextStyle.caps(hz.type.xs).width(of: action.tool))
                    .offset(y: HzCSSLineMetrics(HzDesktopTextStyle(hz.type.base)).cssBaseline
                        - HzCSSLineMetrics(.caps(hz.type.xs)).cssBaseline)
                Text(action.summary)
                    .hzFont(HzDesktopTextStyle(hz.type.base))
                    .foregroundStyle(theme.colors.fg)
            }
            .hzAuditTag("permission.summary")
            if let command = action.command { commandWell(command) }
            if !action.files.isEmpty {
                HzComposerFlow(spacing: hz(T.Space.s6)) {
                    ForEach(action.files, id: \.self) { file in
                        Text(file)
                            .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                            .foregroundStyle(theme.colors.fgMuted)
                            .lineLimit(1)
                            .padding(.horizontal, hz(T.Space.s8))
                            .frame(height: hz(22))
                            .background(theme.colors.hover2, in: RoundedRectangle(cornerRadius: hz.radius.chip))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Files: \(action.files.joined(separator: ", "))")
            }
        }
        if noteOpen {
            HStack(spacing: hz(T.Space.s8)) {
                HzTextField("Tell \(assistantName) what to do instead", text: $note, size: .sm, onSubmit: submitDeny)
                    .environment(\.hzInitialFocus, noteFocus)
                HzButton("Send", variant: .secondary, size: .sm, action: submitDeny)
            }
        }
        HStack(spacing: hz(T.Space.s8)) {
            Spacer(minLength: 0)
            HzButton("Deny", variant: .secondary, action: startDeny, leading: { EmptyView() },
                     trailing: { HzKbd(["Esc"]) })
                .accessibilityHint("Escape")
            HzButton("Allow once", variant: .secondary, action: { decide(.allowOnce) }, leading: { EmptyView() },
                     trailing: { HzKbd(["⏎"]) })
                .accessibilityHint("Return")
            HzButton("Always allow", variant: action.risk == .high ? .secondary : .accent,
                     action: { decide(.allowAlways) }, leading: { EmptyView() }, trailing: { HzKbd(["⌘⏎"]) })
                .accessibilityHint("Command Return")
        }
        .hzAuditTag("permission.actions")
    }

    private func commandWell(_ command: String) -> some View {
        let mono = HzDesktopTextStyle(hz.type.sm, family: .mono)
        let line = HStack(alignment: .top, spacing: hz(T.Space.s8)) {
            Text("$").hzFont(mono).foregroundStyle(theme.colors.fgSubtle).hzExactWidth(mono.width(of: "$"))
                .accessibilityHidden(true)
            Text(command).hzFont(mono).foregroundStyle(theme.colors.fg).fixedSize()
        }
        .hzAuditTag("permission.command.content")
        .padding(.horizontal, hz(T.Space.s12))
        .padding(.vertical, hz(T.Space.s8))
        return Group {
            // A still render cannot draw the system scroll view; the line is the same, clipped.
            if isStatic {
                line.frame(maxWidth: .infinity, alignment: .leading).clipped()
            } else {
                ScrollView(.horizontal) { line }.scrollIndicators(.never)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzWell(in: RoundedRectangle(cornerRadius: hz.radius.field))
        .hzAuditTag("permission.command", radius: hz.radius.field)
        .fixedSize(horizontal: false, vertical: true)
    }

    private static func receiptText(_ d: HzPermissionDecision) -> String {
        switch d {
        case .allowOnce: return "Allowed once"
        case .allowAlways: return "Always allowed"
        case .deny: return "Denied"
        }
    }

    private func receipt(_ d: HzPermissionDecision) -> some View {
        HStack(spacing: hz(T.Space.s8)) {
            Group {
                switch d {
                case .allowOnce: HzIconView(.check, size: 16).foregroundStyle(theme.colors.successFg)
                case .allowAlways: HzIconView(.shieldCheck, size: 16).foregroundStyle(theme.colors.successFg)
                case .deny: HzIconView(.ban, size: 16).foregroundStyle(theme.colors.fgMuted)
                }
            }
            .accessibilityHidden(true)
            Text(Self.receiptText(d))
                .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                .foregroundStyle(theme.colors.fg)
                .fixedSize()
            if let command = action.command {
                Text(command)
                    .hzFont(HzDesktopTextStyle(hz.type.sm, family: .mono))
                    .foregroundStyle(theme.colors.fgMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let receiptNote {
                Text(receiptNote)
                    .hzFont(HzDesktopTextStyle(hz.type.sm))
                    .foregroundStyle(theme.colors.fgMuted)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .frame(minHeight: hz(24))
        .hzAuditTag("permission.receipt")
    }
}

private struct HzPermissionPromptFocusKey: FocusedValueKey {
    typealias Value = UUID
}

extension FocusedValues {
    /// The permission prompt focus is inside (its id).
    var hzPermissionPrompt: UUID? {
        get { self[HzPermissionPromptFocusKey.self] }
        set { self[HzPermissionPromptFocusKey.self] = newValue }
    }
}

/// Takes Cmd- or Ctrl-Return in the window before the focused control does (a button would activate itself) and
/// hands it to the prompt, which owns the chord while focus is inside it; `inText` says the key came from a text
/// field (the denial note). Keys an input method is composing pass.
@MainActor
final class HzPermissionChordWatch {
    private var monitor: Any?

    func start(_ chord: @escaping (_ command: Bool, _ control: Bool, _ inText: Bool) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags
            let responder = event.window?.firstResponder
            guard [36, 76].contains(event.keyCode), flags.contains(.command) || flags.contains(.control),
                  (responder as? NSTextInputClient)?.hasMarkedText() != true else { return event }
            chord(flags.contains(.command), flags.contains(.control), responder is NSText)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}
#endif
