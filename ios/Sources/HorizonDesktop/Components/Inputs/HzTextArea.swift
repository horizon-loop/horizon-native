#if os(macOS)
import AppKit
import HorizonCore
import SwiftUI

/// A key the host of a `HzTextArea` may claim before the text view acts on it (web `onKeyDown` on the textarea):
/// the key and the modifiers held. Keys an input method is composing never reach the host (web `isComposing`).
public struct HzTextAreaKeyPress: Sendable, Equatable {
    public enum Key: Sendable, Equatable { case enter, tab, upArrow, downArrow, escape, home, end }

    public let key: Key
    public let shift: Bool
    public let command: Bool
    public let option: Bool
    public let control: Bool

    public init(_ key: Key, shift: Bool = false, command: Bool = false, option: Bool = false, control: Bool = false) {
        self.key = key
        self.shift = shift
        self.command = command
        self.option = option
        self.control = control
    }
}

/// Multi-line text input (web `TextArea`): text md (14 / 20), placeholder subtle, growing with its content from
/// `minRows` to `maxRows` lines of 20 and scrolling beyond. By default it sits in the sunken field well (8 above and
/// below, 12 sideways; hover darkens it, focus lifts it to the surface with the focus glow, a validation colour adds a
/// 2px ring); `bare` drops the well for hosts that draw their own (a prompt composer).
///
/// Editing uses the system text view (caret, selection, input methods, undo, spelling), set in the web's face and
/// line height; a still render (`hzStaticRendering`) draws the same text as HorizonUI text. Tab moves focus as in a
/// browser. `caret` reads and moves the insertion point (UTF-16 offset, as the DOM's `selectionStart`);
/// `isFocused` reads and requests keyboard focus; `onKeyPress` sees Return, Tab, the vertical arrows, Escape, Home
/// and End first and returns `true` to keep the text view from acting on them.
public struct HzTextArea: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let placeholder: String
    @Binding var text: String
    let minRows: Int
    let maxRows: Int
    let bare: Bool
    let mono: Bool
    let state: HzControlState?
    let validation: HzValidation?
    let accessibilityLabel: String?
    let caret: Binding<Int>?
    let isFocused: Binding<Bool>?
    let onKeyPress: ((HzTextAreaKeyPress) -> Bool)?

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzFieldValidation) private var formValidation
    @Environment(\.isEnabled) private var enabled
    @Environment(\.hzStaticRendering) private var isStatic
    @State private var hovered = false
    @State private var focusedHere = false
    @State private var caretHere = 0

    public init(_ placeholder: String = "", text: Binding<String>, minRows: Int = 3, maxRows: Int = 12,
                bare: Bool = false, mono: Bool = false, state: HzControlState? = nil,
                validation: HzValidation? = nil, accessibilityLabel: String? = nil, caret: Binding<Int>? = nil,
                isFocused: Binding<Bool>? = nil, onKeyPress: ((HzTextAreaKeyPress) -> Bool)? = nil) {
        self.placeholder = placeholder
        self._text = text
        self.minRows = max(1, minRows)
        self.maxRows = max(max(1, minRows), maxRows)
        self.bare = bare
        self.mono = mono
        self.state = state
        self.validation = validation
        self.accessibilityLabel = accessibilityLabel
        self.caret = caret
        self.isFocused = isFocused
        self.onKeyPress = onKeyPress
    }

    /// web: `text-hz-md leading-5`.
    var style: HzDesktopTextStyle { HzDesktopTextStyle(hz.type.md, family: mono ? .mono : .sans) }

    private var focusBinding: Binding<Bool> { isFocused ?? $focusedHere }
    private var caretBinding: Binding<Int> { caret ?? $caretHere }

    public var body: some View {
        let field = editor
            .hzAuditTag("textarea.text")
        if bare {
            field
        } else {
            let interaction = HzInteraction(isHovered: enabled && hovered, isFocused: enabled && focusBinding.wrappedValue,
                                            isEnabled: enabled).forcing(state)
            field
                .padding(.vertical, hz(T.Space.s8))
                .padding(.horizontal, hz(T.Space.s12))
                .background { well(interaction) }
                .hzDisabledLook(!enabled)
                .onHover { hovered = $0 }
                .contentShape(Rectangle())
                .onTapGesture { if enabled { focusBinding.wrappedValue = true } }
                .hzAuditTag("textarea", radius: hz.radius.field)
                .animation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d1), value: interaction)
        }
    }

    /// The field well (`hz-field`): the same recipe as `HzFieldWell`, at the text's height.
    private func well(_ interaction: HzInteraction) -> some View {
        let focused = interaction.isFocused
        let fill = focused ? theme.colors.surface
            : interaction.isHovered ? theme.colors.well.hzMix(theme.colors.fg, selfShare: 0.92) : theme.colors.well
        var shadows = focused ? theme.shadows.focus : theme.shadows.well
        if let ring = (validation ?? formValidation).color(theme) { shadows.insert(theme.ring(ring, width: 2), at: 0) }
        return Color.clear.hzBoxShadow(shadows, fill: .color(fill), in: RoundedRectangle(cornerRadius: hz.radius.field))
    }

    private var editor: some View {
        let lines = hz.type.md.lineHeight
        return HzTextAreaLayout(minHeight: CGFloat(minRows) * lines, maxHeight: CGFloat(maxRows) * lines) {
            // Sizes the area: the text laid out in CSS line boxes (a trailing newline still opens a line).
            Text(text.hasSuffix("\n") || text.isEmpty ? text + " " : text)
                .hzFont(style)
                .hidden()
            Text(text.isEmpty ? placeholder : "")
                .hzFont(style)
                .foregroundStyle(theme.colors.fgSubtle)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            if isStatic {
                Text(text)
                    .hzFont(style)
                    .foregroundStyle(theme.colors.fg)
            } else {
                HzTextAreaEditor(text: $text, caret: caretBinding, isFocused: focusBinding, style: style,
                                 isEnabled: enabled, theme: theme, label: accessibilityLabel ?? placeholder,
                                 onKeyPress: onKeyPress)
            }
        }
        .clipped()
        .hzCursor(enabled ? .text : .notAllowed)
    }
}

/// Sizes a text area from its first child (the measuring text, at the offered width) between `minHeight` and
/// `maxHeight`; lays every text child out top-leading at its natural height and the last child (the editor) at the
/// area's exact size, so the editor scrolls once the text passes `maxHeight`.
struct HzTextAreaLayout: Layout {
    let minHeight: CGFloat
    let maxHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let measure = subviews.first else { return .zero }
        let width = proposal.width ?? measure.sizeThatFits(.unspecified).width
        let height = measure.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        return CGSize(width: width, height: min(max(height, minHeight), maxHeight))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, subview) in subviews.enumerated() {
            let last = index == subviews.count - 1
            subview.place(at: bounds.origin, anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: last ? bounds.height : nil))
        }
    }
}

/// The system text view behind a `HzTextArea`.
struct HzTextAreaEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var caret: Int
    @Binding var isFocused: Bool
    let style: HzDesktopTextStyle
    let isEnabled: Bool
    let theme: HzDesktopTheme
    let label: String
    let onKeyPress: ((HzTextAreaKeyPress) -> Bool)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        let view = HzTextAreaNSTextView()
        view.drawsBackground = false
        view.isRichText = false
        view.importsGraphics = false
        view.allowsUndo = true
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.isAutomaticTextReplacementEnabled = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = true
        view.isHorizontallyResizable = false
        view.autoresizingMask = [.width]
        view.delegate = context.coordinator
        view.coordinator = context.coordinator
        scroll.documentView = view
        apply(to: view)
        view.string = text
        context.coordinator.restyle(view)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scroll.documentView as? HzTextAreaNSTextView else { return }
        // Changes made here come from the bindings: the text view must not report them back mid-update.
        context.coordinator.isUpdating = true
        defer { context.coordinator.isUpdating = false }
        apply(to: view)
        if view.string != text {
            view.string = text
            context.coordinator.restyle(view)
        }
        let length = (view.string as NSString).length
        let wanted = min(max(0, caret), length)
        if view.selectedRange().location != wanted && view.selectedRange().length == 0 {
            view.setSelectedRange(NSRange(location: wanted, length: 0))
        }
        let isFirst = view.window?.firstResponder === view
        if isFocused && !isFirst && isEnabled {
            DispatchQueue.main.async { view.window?.makeFirstResponder(view) }
        }
    }

    private func apply(to view: HzTextAreaNSTextView) {
        view.isEditable = isEnabled
        view.isSelectable = isEnabled
        view.insertionPointColor = NSColor(theme.colors.fg)
        view.typingAttributes = attributes
        view.setAccessibilityLabel(label)
    }

    /// The face, colour and CSS line box: every line 20 tall, the baseline where Chrome puts it.
    var attributes: [NSAttributedString.Key: Any] {
        HzDesktopFonts.register()
        let font = NSFont(name: style.postScriptName, size: style.size) ?? .systemFont(ofSize: style.size)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = style.lineHeight
        paragraph.maximumLineHeight = style.lineHeight
        let metrics = HzCSSLineMetrics(style)
        // TextKit sets a fixed-height line's baseline its descent above the bottom; raise it to Chrome's.
        let textKitBaseline = style.lineHeight + font.descender
        return [.font: font, .foregroundColor: NSColor(theme.colors.fg), .paragraphStyle: paragraph,
                .baselineOffset: textKitBaseline - metrics.cssBaseline]
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: HzTextAreaEditor
        var isUpdating = false

        init(_ parent: HzTextAreaEditor) { self.parent = parent }

        func restyle(_ view: NSTextView) {
            guard let storage = view.textStorage else { return }
            storage.setAttributes(parent.attributes, range: NSRange(location: 0, length: storage.length))
        }

        func textDidChange(_ notification: Notification) {
            guard !isUpdating else { return }
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
            parent.caret = view.selectedRange().location
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard !isUpdating else { return }
            guard let view = notification.object as? NSTextView else { return }
            let location = view.selectedRange().location
            if parent.caret != location { parent.caret = location }
        }

        func focusChanged(_ focused: Bool) {
            if parent.isFocused != focused { parent.isFocused = focused }
        }

        func key(_ press: HzTextAreaKeyPress) -> Bool { parent.onKeyPress?(press) ?? false }
    }
}

/// The text view: hands keys to the host first, moves focus on Tab, reports focus.
final class HzTextAreaNSTextView: NSTextView {
    weak var coordinator: HzTextAreaEditor.Coordinator?

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { coordinator?.focusChanged(true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { coordinator?.focusChanged(false) }
        return resigned
    }

    override func keyDown(with event: NSEvent) {
        guard !hasMarkedText(), let key = Self.key(event.keyCode) else { return super.keyDown(with: event) }
        let flags = event.modifierFlags
        let press = HzTextAreaKeyPress(key, shift: flags.contains(.shift), command: flags.contains(.command),
                                       option: flags.contains(.option), control: flags.contains(.control))
        if coordinator?.key(press) == true { return }
        switch key {
        case .tab:
            // A browser textarea leaves on Tab (Shift-Tab goes back).
            if press.shift { window?.selectPreviousKeyView(self) } else { window?.selectNextKeyView(self) }
        case .escape:
            nextResponder?.keyDown(with: event)
        default:
            super.keyDown(with: event)
        }
    }

    static func key(_ code: UInt16) -> HzTextAreaKeyPress.Key? {
        switch code {
        case 36, 76: return .enter
        case 48: return .tab
        case 126: return .upArrow
        case 125: return .downArrow
        case 53: return .escape
        case 115: return .home
        case 119: return .end
        default: return nil
        }
    }
}
#endif
