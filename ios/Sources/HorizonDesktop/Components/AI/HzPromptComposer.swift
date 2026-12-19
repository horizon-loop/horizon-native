#if os(macOS)
import AppKit
import HorizonCore
import SwiftUI
import UniformTypeIdentifiers

/// The composer's two shapes (web `variant`): `rounded`, a tray with a text well over a toolbar row; `pill`, one
/// compact row.
public enum HzPromptComposerVariant: String, Sendable, CaseIterable { case rounded, pill }

/// The message box (web `PromptComposer`): a raised tray with an auto-growing text well (1 to 10 lines, then it
/// scrolls), attachment chips, the slash-command and @-mention popups, attach and mention buttons, a compact model
/// picker, an optional context meter, the hint "↵ send · ⇧↵ new line" (hidden when the tray is narrower than 416)
/// and the AI-gradient Send button (disabled while there is nothing to send).
///
/// Rounded: 12 inside a 1px clear border (tray radius 16), 10 between chips, well (card radius, 10 / 12 inside) and
/// toolbar (4 between items). Focus inside shows the AI ring and glow on the tray; `busy` keeps them on, turns Send
/// into Stop, pulses the ring and says "Apollo is working…".
///
/// Keyboard (as the web): Return sends, Shift-Return starts a new line. Typing "/" at the start of a line opens the
/// commands filtered by what follows; "@" after a space opens files and symbols. In the popup Up / Down move (and
/// wrap), Return or Tab choose, Escape closes it. Choosing a mention inserts "@Name " and adds its chip; removing a
/// chip hands focus to the next chip, else the previous one, else the text. `state: .focused` draws the focused
/// look statically (mocks, docs).
///
/// Files picked with Attach or dropped on the tray (which shows the AI ring and glow while they hover) become
/// attachments carrying their `HzAttachment.url`; they reach `attachments` and `HzPromptSubmission`.
public struct HzPromptComposer<ContextMeter: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    @Binding var text: String
    @Binding var attachments: [HzAttachment]
    @Binding var model: String
    let models: [HzModelOption]
    let commands: [HzSlashCommand]
    let mentions: [HzMentionItem]
    let busy: Bool
    let variant: HzPromptComposerVariant
    let assistantName: String
    let placeholder: String
    let state: HzControlState?
    let onSubmit: (HzPromptSubmission) -> Void
    let onStop: () -> Void
    let contextMeter: ContextMeter

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.isEnabled) private var enabled
    @Environment(\.hzStaticRendering) private var isStatic
    @State private var caret: Int
    @State private var nav = HzPromptComposerLogic.Nav()
    @State private var textFocused = false
    @State private var trayFrame: CGRect = .zero
    @State private var clicks = HzComposerClickWatch()
    @State private var chipFocus: String?
    @State private var popupID = UUID().uuidString
    @State private var dropTargeted = false

    /// `placeholder` defaults to "Ask <assistantName> to change code, explain, or run a task…". An empty `models`
    /// hides the picker.
    public init(text: Binding<String>, attachments: Binding<[HzAttachment]> = .constant([]),
                model: Binding<String> = .constant(HzModelOption.defaultID),
                models: [HzModelOption] = HzModelOption.defaults, commands: [HzSlashCommand] = HzSlashCommand.demo,
                mentions: [HzMentionItem] = HzMentionItem.demo, busy: Bool = false,
                variant: HzPromptComposerVariant = .rounded, assistantName: String = "Apollo",
                placeholder: String? = nil, state: HzControlState? = nil,
                onSubmit: @escaping (HzPromptSubmission) -> Void = { _ in }, onStop: @escaping () -> Void = {},
                @ViewBuilder contextMeter: () -> ContextMeter) {
        self._text = text
        self._attachments = attachments
        self._model = model
        self.models = models
        self.commands = commands
        self.mentions = mentions
        self.busy = busy
        self.variant = variant
        self.assistantName = assistantName
        self.placeholder = placeholder ?? "Ask \(assistantName) to change code, explain, or run a task…"
        self.state = state
        self.onSubmit = onSubmit
        self.onStop = onStop
        self.contextMeter = contextMeter()
        self._caret = State(initialValue: text.wrappedValue.utf16.count)
        // web: the first row is active as soon as the popup opens (a composer can mount with it open).
        var initial = HzPromptComposerLogic(text: text.wrappedValue, commands: commands, mentions: mentions)
        initial.syncNav()
        self._nav = State(initialValue: initial.nav)
    }

    // MARK: Logic

    private var logic: HzPromptComposerLogic {
        HzPromptComposerLogic(text: text, caret: caret, attachments: attachments, nav: nav, commands: commands,
                              mentions: mentions, isDisabled: !enabled, isBusy: busy)
    }

    /// Runs `change` on the logic and writes back what it changed.
    @discardableResult
    private func update<R>(_ change: (inout HzPromptComposerLogic) -> R) -> R {
        var next = logic
        let result = change(&next)
        if next.text != text { text = next.text }
        if next.attachments != attachments { attachments = next.attachments }
        if next.caret != caret { caret = next.caret }
        if next.nav != nav { nav = next.nav }
        return result
    }

    private var modelID: String? { models.isEmpty ? nil : model }

    private func submit() {
        if let submission = update({ $0.submit(model: modelID) }) { onSubmit(submission) }
    }

    private func remove(_ id: String) {
        let next = update { $0.remove(id) }
        if let next { chipFocus = next } else { textFocused = true }
    }

    private func pickFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        let picked = panel.urls.compactMap(HzAttachment.file)
        update { $0.attach(picked) }
    }

    private func drop(_ urls: [URL]) -> Bool {
        let dropped = urls.compactMap(HzAttachment.file)
        guard enabled, !dropped.isEmpty else { return false }
        update { $0.attach(dropped) }
        return true
    }

    /// The keyboard hint at the toolbar's end.
    static var hint: String { "↵ send · ⇧↵ new line" }

    /// web `formatSize`: "1.4 MB" from a mebibyte, else whole kibibytes (at least 1).
    static func formatSize(_ bytes: Int) -> String {
        bytes >= 1_048_576 ? String(format: "%.1f MB", Double(bytes) / 1_048_576)
            : "\(max(1, Int((Double(bytes) / 1024).rounded()))) KB"
    }

    // MARK: Body

    private var isFocusedLook: Bool { enabled && (textFocused || dropTargeted || state == .focused) }

    public var body: some View {
        let current = logic
        let pill = variant == .pill
        let shape = pill ? AnyInsettableShape(Capsule()) : AnyInsettableShape(RoundedRectangle(cornerRadius: hz.radius.tray))
        let glow = isFocusedLook || busy
        VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
            if pill && !attachments.isEmpty { chips.padding(.horizontal, hz(T.Space.s8)) }
            Group {
                if pill { pillRow } else { roundedTray }
            }
            .padding(1) // web: `border border-transparent`
            .background(GeometryReader { proxy in
                let frame = proxy.frame(in: .global)
                Color.clear
                    .onAppear { trayFrame = frame; clicks.tray = frame }
                    .onChange(of: frame) { _, new in trayFrame = new; clicks.tray = new }
            })
            .hzBoxShadow(glow ? theme.shadows.aiGlow : theme.shadows.tray, fill: .gradient(theme.gradients.tray),
                         in: shape)
            .overlay { Color.clear.hzAIRing(glow, in: shape).padding(1) }
            .hzRingPulse(busy, color: theme.colors.ai2)
            .dropDestination(for: URL.self) { urls, _ in drop(urls) } isTargeted: { dropTargeted = $0 }
            .hzAuditTag("composer", radius: pill ? .infinity : hz.radius.tray)
            .hzDisabledLook(!enabled)
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d1), value: glow)
            .hzOverlay(id: "composer:\(popupID)", isPresented: .constant(current.isOpen),
                       placement: HzOverlayPlacement(.anchored(side: .top, align: .start), offset: hz(T.Space.s8)),
                       modality: .attached) {
                HzComposerPopup(logic: current, choose: { index in
                    update { $0.choose(index) }
                    textFocused = true
                }, hover: { index in nav.active = index }, frame: { clicks.popup = $0 })
            }
            // Radix `onPointerDownOutside`: a click outside the composer and its popup closes the popup.
            .onChange(of: current.isOpen && !isStatic, initial: true) { _, watch in
                if watch { clicks.start { update { $0.dismiss() } } } else { clicks.stop() }
            }
            .onDisappear { clicks.stop() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Message \(assistantName)")
    }

    private var roundedTray: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s10)) {
            if !attachments.isEmpty { chips }
            textArea
                .padding(.vertical, hz(T.Space.s10))
                .padding(.horizontal, hz(T.Space.s12))
                .hzAuditTag("composer.well.content")
                .hzWell(in: RoundedRectangle(cornerRadius: hz.radius.card))
                .contentShape(Rectangle())
                .onTapGesture { if enabled { textFocused = true } }
                .hzAuditTag("composer.well", radius: hz.radius.card)
            HStack(spacing: hz(T.Space.s4)) {
                attachButtons
                picker
                contextMeter
                Group {
                    if busy {
                        HzComposerWorking(text: "\(assistantName) is working…")
                    } else if trayFrame.width > 0 && trayFrame.width - 2 - 2 * hz(T.Space.s12) <= 416 {
                        // web: hidden while the tray's content box is at most 26rem (`@max-[26rem]:hidden`); its
                        // flexible wrapper stays.
                        Color.clear.frame(height: 0)
                    } else {
                        Text(Self.hint)
                            .hzFont(HzDesktopTextStyle(hz.type.xs))
                            .foregroundStyle(theme.colors.fgSubtle)
                            .hzExactWidth(HzDesktopTextStyle(hz.type.xs).width(of: Self.hint))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityHidden(true)
                sendButton
            }
            .hzAuditTag("composer.toolbar")
        }
        .hzAuditTag("composer.content")
        .padding(hz(T.Space.s12))
    }

    private var pillRow: some View {
        HStack(alignment: .bottom, spacing: hz(T.Space.s4)) {
            HStack(spacing: 0) { attachButtons }
            textArea
                .padding(.horizontal, hz(T.Space.s4))
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .center)
            HStack(spacing: hz(T.Space.s2)) {
                picker
                contextMeter
                sendButton
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .hzAuditTag("composer.content")
        .padding(.horizontal, hz(T.Space.s8))
        .padding(.vertical, hz(T.Space.s6))
    }

    private var chips: some View {
        HzComposerFlow(spacing: hz(T.Space.s6)) {
            ForEach(attachments) { attachment in
                HzComposerChip(attachment: attachment, isDisabled: !enabled, focusRequest: $chipFocus) {
                    remove(attachment.id)
                }
            }
        }
        .hzAuditTag("composer.chips")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Attachments")
    }

    private var textArea: some View {
        HzTextArea(placeholder, text: Binding(get: { text }, set: { new in
            update { $0.edit(new, caret: min(caret, new.utf16.count)) }
        }), minRows: 1, maxRows: 10, bare: true, accessibilityLabel: "Message \(assistantName)",
                   caret: Binding(get: { caret }, set: { new in
            // The text view reports the caret after its text: an edit re-detects with both.
            update { $0.moveCaret(new) }
        }), isFocused: $textFocused, onKeyPress: { press in
            let outcome = update { $0.key(press, model: modelID) }
            switch outcome {
            case .ignored: return false
            case .handled: return true
            case .submitted(let submission):
                onSubmit(submission)
                return true
            }
        })
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzAuditTag("composer.text")
    }

    @ViewBuilder private var attachButtons: some View {
        HzIconButton(.paperclip, label: "Attach file", size: .sm, action: pickFiles)
        HzIconButton(.at, label: "Mention file", size: .sm) {
            update { $0.insertMention() }
            textFocused = true
        }
    }

    @ViewBuilder private var picker: some View {
        if !models.isEmpty {
            HzModelPicker(models: models, selection: $model, compact: true)
        }
    }

    @ViewBuilder private var sendButton: some View {
        if busy {
            HzIconButton(.stop, label: "Stop", variant: .ai, size: .sm, action: onStop)
        } else {
            HzIconButton(.arrowUp, label: "Send", variant: .ai, size: .sm, action: submit)
                .disabled(!logic.canSend)
        }
    }
}

extension HzPromptComposer where ContextMeter == EmptyView {
    public init(text: Binding<String>, attachments: Binding<[HzAttachment]> = .constant([]),
                model: Binding<String> = .constant(HzModelOption.defaultID),
                models: [HzModelOption] = HzModelOption.defaults, commands: [HzSlashCommand] = HzSlashCommand.demo,
                mentions: [HzMentionItem] = HzMentionItem.demo, busy: Bool = false,
                variant: HzPromptComposerVariant = .rounded, assistantName: String = "Apollo",
                placeholder: String? = nil, state: HzControlState? = nil,
                onSubmit: @escaping (HzPromptSubmission) -> Void = { _ in }, onStop: @escaping () -> Void = {}) {
        self.init(text: text, attachments: attachments, model: model, models: models, commands: commands,
                  mentions: mentions, busy: busy, variant: variant, assistantName: assistantName,
                  placeholder: placeholder, state: state, onSubmit: onSubmit, onStop: onStop) { EmptyView() }
    }
}

/// An attachment chip that takes focus (its remove button) when `focusRequest` names it.
private struct HzComposerChip: View {
    let attachment: HzAttachment
    let isDisabled: Bool
    @Binding var focusRequest: String?
    let remove: () -> Void
    @State private var scope = HzFocusScope()

    var body: some View {
        HzAttachmentChip(attachment, onRemove: remove, isDisabled: isDisabled)
            .hzFocusScope(scope)
            .onChange(of: focusRequest) { _, request in
                guard request == attachment.id else { return }
                focusRequest = nil
                scope.focusFirst()
            }
    }
}

/// The commands or mentions popup (web `Popover.Content` with `TRAY` and `OPTION` rows): a raised tray (tray radius,
/// 8 inside) as wide as the composer, at most 256 tall (then it scrolls), 36 rows (10 sideways, 8 between parts)
/// whose active one is raised.
private struct HzComposerPopup: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let logic: HzPromptComposerLogic
    let choose: (Int) -> Void
    let hover: (Int) -> Void
    /// Reports the popup's global frame (outside clicks are measured against it).
    let frame: (CGRect) -> Void
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzOverlayAnchorSize) private var anchorSize
    @Environment(\.hzDesktopSizes) private var sizes

    private var isSlash: Bool { logic.trigger?.kind == .slash }

    var body: some View {
        let count = logic.itemCount
        let natural = CGFloat(count) * sizes.listRow
        let maxContent: CGFloat = 256 - 2 * hz(T.Space.s8) // web: max-h-64
        Group {
            if natural > maxContent {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) { rows }
                        .frame(height: maxContent)
                        .onChange(of: logic.nav.active) { _, active in proxy.scrollTo(active) }
                }
            } else {
                rows
            }
        }
        .padding(hz(T.Space.s8))
        .frame(width: anchorSize.width > 0 ? anchorSize.width : nil)
        .hzTray(in: RoundedRectangle(cornerRadius: hz.radius.tray))
        .hzAuditTag("composer.popup", radius: hz.radius.tray)
        .background(GeometryReader { proxy in
            let global = proxy.frame(in: .global)
            Color.clear.onAppear { frame(global) }.onChange(of: global) { _, new in frame(new) }
        })
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isSlash ? "Commands" : "Files and symbols")
    }

    private var rows: some View {
        VStack(spacing: 0) {
            if isSlash {
                ForEach(Array(logic.slashItems.enumerated()), id: \.offset) { index, command in
                    row(index) {
                        HzIconView(command.icon ?? .slash, size: 16).foregroundStyle(theme.colors.fgSubtle)
                        Text("/\(command.name)")
                            .hzFont(HzDesktopTextStyle(hz.type.base, family: .mono))
                            .foregroundStyle(theme.colors.fg)
                            .fixedSize()
                        Text(command.description)
                            .hzFont(HzDesktopTextStyle(hz.type.sm))
                            .foregroundStyle(theme.colors.fgMuted)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 0)
                    }
                }
            } else {
                ForEach(Array(logic.mentionItems.enumerated()), id: \.offset) { index, mention in
                    row(index) {
                        HzFileIcon(mention.kind ?? HzFileKind.from(name: mention.label))
                        Text(mention.label)
                            .hzFont(HzDesktopTextStyle(hz.type.md))
                            .foregroundStyle(theme.colors.fg)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 0)
                        if let detail = mention.detail {
                            Text(detail)
                                .hzFont(HzDesktopTextStyle(hz.type.sm))
                                .foregroundStyle(theme.colors.fgSubtle)
                                .fixedSize()
                        }
                    }
                }
            }
        }
        .hzAuditTag("composer.popup.content")
    }

    private func row<Content: View>(_ index: Int, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: hz(T.Space.s8)) { content() }
            .hzAuditTag("composer.popup.row.\(index).content")
            .padding(.horizontal, hz(T.Space.s10))
            .frame(height: sizes.listRow)
            .background {
                if index == logic.nav.active {
                    Color.clear.hzRaisedHighlight(in: RoundedRectangle(cornerRadius: hz.radius.key))
                }
            }
            .contentShape(Rectangle())
            .onHover { if $0 { hover(index) } }
            .onTapGesture { choose(index) }
            .hzAuditTag("composer.popup.row.\(index)", radius: hz.radius.key)
            .id(index)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(index == logic.nav.active ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { choose(index) }
    }
}

/// Watches pointer-downs in the window while the popup is open: one outside the composer and the popup (window
/// coordinates, top-left origin, as SwiftUI's global space in a window's root hosting view) calls `dismiss`. The
/// click itself goes on to whatever it hit.
@MainActor
final class HzComposerClickWatch {
    var tray: CGRect = .zero
    var popup: CGRect = .zero
    private var monitor: Any?

    func start(_ dismiss: @escaping () -> Void) {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self, let content = event.window?.contentView else { return event }
            let p = content.convert(event.locationInWindow, from: nil)
            let point = CGPoint(x: p.x, y: content.isFlipped ? p.y : content.bounds.height - p.y)
            if !self.tray.contains(point) && !self.popup.contains(point) { dismiss() }
            return event
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

/// "Apollo is working…" in the AI shimmer (web `hz-ai-shimmer`, sm): a sweep from muted ink through the AI text
/// colours, at rest (reduced motion, stills) the gradient's start.
private struct HzComposerWorking: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let text: String
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.hzStaticRendering) private var isStatic

    var body: some View {
        let c = theme.colors
        let gradient = Gradient(stops: [.init(color: c.fgMuted, location: 0), .init(color: c.aiText1, location: 0.35),
                                        .init(color: c.aiText2, location: 0.5), .init(color: c.aiText3, location: 0.65),
                                        .init(color: c.fgMuted, location: 1)])
        let label = Text(text).hzFont(HzDesktopTextStyle(hz.type.sm)).lineLimit(1).truncationMode(.tail)
        if reduceMotion || isStatic {
            label.foregroundStyle(c.fgMuted)
        } else {
            TimelineView(.animation) { context in
                // web: background-size 300%, 2.4s linear sweep.
                let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4) / 2.4
                label.foregroundStyle(LinearGradient(gradient: gradient,
                                                     startPoint: UnitPoint(x: -2 + 3 * (1 - phase), y: 0.5),
                                                     endPoint: UnitPoint(x: 1 + 3 * (1 - phase), y: 0.5)))
            }
        }
    }
}

/// Wraps its children into rows (`flex flex-wrap gap-<spacing>`), each child at its ideal width.
struct HzComposerFlow: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let width = rows.map { $0.width }.max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + CGFloat(max(0, rows.count - 1)) * spacing
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for (index, size) in row.items {
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                                      proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [(Int, CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows = [Row()]
        for (index, subview) in subviews.enumerated() {
            var size = subview.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if !rows[rows.count - 1].items.isEmpty && rows[rows.count - 1].width + spacing + size.width > width + 0.5 {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += (row.items.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.items.append((index, size))
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.items.isEmpty }
    }
}

/// A type-erased insettable shape (the tray is a rounded rectangle or a capsule).
struct AnyInsettableShape: InsettableShape {
    private let build: @Sendable (CGRect, CGFloat) -> Path
    private var amount: CGFloat = 0

    init<S: InsettableShape>(_ shape: S) where S: Sendable {
        build = { rect, inset in shape.inset(by: inset).path(in: rect) }
    }

    func path(in rect: CGRect) -> Path { build(rect, amount) }

    func inset(by amount: CGFloat) -> AnyInsettableShape {
        var copy = self
        copy.amount += amount
        return copy
    }
}
#endif
