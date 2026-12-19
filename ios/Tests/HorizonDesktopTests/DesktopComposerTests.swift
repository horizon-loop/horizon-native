import AppKit
@testable import HorizonDesktop
import SwiftUI
import XCTest

/// Behaviour of the composer family (web `PromptComposer`, `ModelPicker`, `ContextMeter`, `AttachmentChip`,
/// `PermissionPrompt`): sending, the slash and mention popups, attachments, the model list's keyboard, the permission
/// prompt's shortcuts, and the text area's key routing.
@MainActor
final class DesktopComposerTests: XCTestCase {
    private func composer(_ text: String, caret: Int? = nil, attachments: [HzAttachment] = [],
                          busy: Bool = false) -> HzPromptComposerLogic {
        var logic = HzPromptComposerLogic(text: text, caret: caret, attachments: attachments,
                                          commands: HzSlashCommand.demo, mentions: HzMentionItem.demo, isBusy: busy)
        logic.syncNav()
        return logic
    }

    private let enter = HzTextAreaKeyPress(.enter)
    private let shiftEnter = HzTextAreaKeyPress(.enter, shift: true)

    // MARK: Sending

    func testEnterSendsAndShiftEnterIsANewLine() {
        var logic = composer("Fix the rate lookup")
        XCTAssertEqual(logic.key(shiftEnter, model: "apollo-deep"), .ignored, "Shift-Return belongs to the text")
        XCTAssertEqual(logic.text, "Fix the rate lookup")
        let outcome = logic.key(enter, model: "apollo-deep")
        XCTAssertEqual(outcome, .submitted(HzPromptSubmission(text: "Fix the rate lookup", attachments: [],
                                                              model: "apollo-deep")))
        XCTAssertEqual(logic.text, "", "sending clears the text")
        XCTAssertEqual(logic.caret, 0)
    }

    func testSendTrimsAndCarriesAttachments() {
        let chip = HzAttachment(id: "a", name: "RateTable.kt", tokens: 640)
        var logic = composer("  explain\n", attachments: [chip])
        let outcome = logic.key(HzTextAreaKeyPress(.enter, command: true), model: nil)
        XCTAssertEqual(outcome, .submitted(HzPromptSubmission(text: "explain", attachments: [chip], model: nil)))
        XCTAssertTrue(logic.attachments.isEmpty, "sending clears the attachments")
    }

    func testPickedOrDroppedFilesCarryTheirURLAndSkipFolders() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hz-drop-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let notes = dir.appendingPathComponent("notes v2.md")
        try Data(repeating: 0x78, count: 2048).write(to: notes)

        let got = [notes, dir, URL(string: "https://example.com/a.png")!].compactMap(HzAttachment.file)
        XCTAssertEqual(got.count, 1, "the folder and the web URL are skipped")
        XCTAssertEqual(got.first?.url, notes)
        XCTAssertEqual(got.first?.name, "notes v2.md")
        XCTAssertEqual(got.first?.size, "2 KB")
        XCTAssertEqual(got.first?.resolvedKind, .md)
    }

    func testSendIsDisabledWhenEmpty() {
        XCTAssertFalse(composer("").canSend)
        XCTAssertFalse(composer("  \n\t").canSend, "whitespace alone is empty")
        XCTAssertTrue(composer("hi").canSend)
        XCTAssertTrue(composer("", attachments: [HzAttachment(id: "a", name: "a.kt")]).canSend,
                      "an attachment alone can be sent")
        var empty = composer("")
        XCTAssertEqual(empty.key(enter, model: nil), .handled, "Return on an empty composer sends nothing")
        var disabled = composer("hi")
        disabled.isDisabled = true
        XCTAssertFalse(disabled.canSend)
    }

    func testBusyComposerDoesNotSend() {
        var logic = composer("Run the tests", busy: true)
        XCTAssertEqual(logic.key(enter, model: nil), .handled)
        XCTAssertEqual(logic.text, "Run the tests")
    }

    // MARK: Slash commands

    func testSlashOpensFilteredCommandsAtLineStart() {
        XCTAssertEqual(composer("/").slashItems.map(\.name), ["explain", "fix", "test", "refactor", "doc"])
        XCTAssertEqual(composer("/te").slashItems.map(\.name), ["test"])
        XCTAssertEqual(composer("/RE").slashItems.map(\.name), ["refactor"], "case-insensitive")
        XCTAssertEqual(composer("Plan first\n/f").slashItems.map(\.name), ["fix"], "any line's start")
        XCTAssertNil(composer("run /te").trigger, "not mid-line")
        XCTAssertFalse(composer("/zz").isOpen, "no matches, no popup")
        XCTAssertFalse(composer("/test now").isOpen, "a space ends the command")
        let trigger = composer("ab\n/do").trigger
        XCTAssertEqual(trigger, HzComposerTrigger(kind: .slash, query: "do", start: 3, end: 6))
        XCTAssertNil(composer("/te", caret: 0).trigger, "the caret decides, not the text's end")
    }

    func testSlashKeyboardMovesWrapsAndChooses() {
        var logic = composer("/")
        XCTAssertTrue(logic.isOpen)
        XCTAssertEqual(logic.nav.active, 0, "the first row is active on open")
        XCTAssertEqual(logic.key(HzTextAreaKeyPress(.downArrow), model: nil), .handled)
        XCTAssertEqual(logic.nav.active, 1)
        _ = logic.key(HzTextAreaKeyPress(.upArrow), model: nil)
        _ = logic.key(HzTextAreaKeyPress(.upArrow), model: nil)
        XCTAssertEqual(logic.nav.active, 4, "Up from the first row wraps to the last")
        _ = logic.key(HzTextAreaKeyPress(.downArrow), model: nil)
        XCTAssertEqual(logic.nav.active, 0, "Down from the last row wraps to the first")
        _ = logic.key(HzTextAreaKeyPress(.downArrow), model: nil)
        XCTAssertEqual(logic.key(enter, model: nil), .handled, "Return chooses, it does not send")
        XCTAssertEqual(logic.text, "/fix ")
        XCTAssertEqual(logic.caret, 5)
        XCTAssertFalse(logic.isOpen)

        var tabbed = composer("/te")
        XCTAssertEqual(tabbed.key(HzTextAreaKeyPress(.tab), model: nil), .handled, "Tab chooses too")
        XCTAssertEqual(tabbed.text, "/test ")
    }

    func testTypingResetsTheActiveRow() {
        var logic = composer("/")
        _ = logic.key(HzTextAreaKeyPress(.downArrow), model: nil)
        _ = logic.key(HzTextAreaKeyPress(.downArrow), model: nil)
        logic.edit("/r", caret: 2)
        XCTAssertEqual(logic.nav.active, 0, "a new query starts at the first row")
        XCTAssertEqual(logic.slashItems.map(\.name), ["refactor"])
    }

    func testOutsideDismissClosesThePopupUntilTheCaretMoves() {
        var logic = composer("/te")
        logic.dismiss()
        XCTAssertFalse(logic.isOpen)
        XCTAssertEqual(logic.nav.active, -1)
        logic.moveCaret(2)
        XCTAssertTrue(logic.isOpen, "a caret move reopens it")
        XCTAssertEqual(logic.nav.active, 0)
    }

    func testEscapeClosesThePopupUntilTheTextChanges() {
        var logic = composer("/te")
        XCTAssertEqual(logic.key(HzTextAreaKeyPress(.escape), model: nil), .handled)
        XCTAssertFalse(logic.isOpen)
        XCTAssertEqual(logic.key(HzTextAreaKeyPress(.downArrow), model: nil), .ignored,
                       "arrows go back to the text once closed")
        XCTAssertEqual(logic.key(HzTextAreaKeyPress(.escape), model: nil), .ignored)
        logic.edit("/tes", caret: 4)
        XCTAssertTrue(logic.isOpen, "typing reopens it")
        XCTAssertEqual(logic.nav.active, 0)
        _ = logic.key(HzTextAreaKeyPress(.escape), model: nil)
        XCTAssertEqual(logic.key(enter, model: nil), .submitted(HzPromptSubmission(text: "/tes", attachments: [],
                                                                                   model: nil)),
                       "with the popup closed Return sends")
    }

    // MARK: Mentions and attachments

    func testMentionFiltersAndInsertsWithItsChip() {
        var logic = composer("Check @Inv")
        XCTAssertEqual(logic.trigger, HzComposerTrigger(kind: .mention, query: "Inv", start: 6, end: 10))
        XCTAssertEqual(logic.mentionItems.map(\.label), ["InvoiceService.kt", "InvoiceServiceTest.kt"])
        _ = logic.key(HzTextAreaKeyPress(.downArrow), model: nil)
        _ = logic.key(enter, model: nil)
        XCTAssertEqual(logic.text, "Check @InvoiceServiceTest.kt ")
        XCTAssertEqual(logic.caret, logic.text.utf16.count)
        XCTAssertEqual(logic.attachments, [HzAttachment(id: "m-invoice-test", name: "InvoiceServiceTest.kt",
                                                        kind: .kotlin)])
        logic.edit(logic.text + "@InvoiceServiceT", caret: logic.text.utf16.count + 16)
        logic.choose(0)
        XCTAssertEqual(logic.attachments.count, 1, "a chip is added once")
        XCTAssertNil(composer("mail@Inv").trigger, "an at sign inside a word is not a mention")
        XCTAssertEqual(composer("@").mentionItems.count, 8, "a bare at sign offers everything")
    }

    func testMentionButtonInsertsAnAtSign() {
        var logic = composer("Check")
        logic.insertMention()
        XCTAssertEqual(logic.text, "Check @", "a space first after a word")
        XCTAssertEqual(logic.caret, 7)
        XCTAssertTrue(logic.isOpen)
        var spaced = composer("Check ")
        spaced.insertMention()
        XCTAssertEqual(spaced.text, "Check @")
        var empty = composer("")
        empty.insertMention()
        XCTAssertEqual(empty.text, "@")
    }

    func testDetectionUsesUTF16Offsets() {
        let text = "👋 @Rate"
        let logic = composer(text)
        XCTAssertEqual(logic.trigger, HzComposerTrigger(kind: .mention, query: "Rate", start: 3, end: 8))
        var chosen = logic
        chosen.choose(0)
        XCTAssertEqual(chosen.text, "👋 @RateTable.kt ")
    }

    func testRemovingAnAttachmentHandsFocusOn() {
        let a = HzAttachment(id: "a", name: "a.kt"), b = HzAttachment(id: "b", name: "b.kt")
        let c = HzAttachment(id: "c", name: "c.png")
        var logic = composer("", attachments: [a, b, c])
        XCTAssertEqual(logic.remove("b"), "c", "the next chip")
        XCTAssertEqual(logic.attachments.map(\.id), ["a", "c"])
        XCTAssertEqual(logic.remove("c"), "a", "the previous chip when it was the last")
        XCTAssertNil(logic.remove("a"), "the text when none is left")
        XCTAssertTrue(logic.attachments.isEmpty)
        logic.attach([a, a, b])
        XCTAssertEqual(logic.attachments.map(\.id), ["a", "b"], "attaching skips ids already attached")
    }

    func testTokenAndSizeLabels() {
        XCTAssertEqual(hzFormatTokens(840), "840")
        XCTAssertEqual(hzFormatTokens(1850), "1.9k")
        XCTAssertEqual(hzFormatTokens(84_200), "84.2k")
        XCTAssertEqual(hzFormatTokens(200_000), "200k")
        XCTAssertEqual(hzFormatTokens(1_240_000), "1.24M")
        XCTAssertEqual(HzAttachment(id: "1", name: "a.kt", size: "4 KB", tokens: 1850).detail, "1.9k")
        XCTAssertEqual(HzAttachment(id: "1", name: "ledger-export.png", size: "48 KB").detail, "48 KB")
        XCTAssertEqual(HzAttachment(id: "1", name: "ledger-export.png").resolvedKind, .image)
        XCTAssertEqual(HzPromptComposer<EmptyView>.formatSize(49_152), "48 KB")
        XCTAssertEqual(HzPromptComposer<EmptyView>.formatSize(10), "1 KB")
        XCTAssertEqual(HzPromptComposer<EmptyView>.formatSize(1_468_006), "1.4 MB")
    }

    // MARK: Model picker

    func testModelPickerKeyboardAndSelection() {
        let models = HzModelOption.defaults
        let start = HzModelPickerLogic.initialActive(models, selection: "apollo-balanced")
        XCTAssertEqual(start, 1, "the list opens on the chosen model")
        XCTAssertEqual(HzModelPickerLogic.initialActive(models, selection: "gone"), 0)
        XCTAssertEqual(HzModelPickerLogic.keyed(.down, active: 1, models: models).active, 2)
        XCTAssertEqual(HzModelPickerLogic.keyed(.down, active: 2, models: models).active, 0, "wraps")
        XCTAssertEqual(HzModelPickerLogic.keyed(.up, active: 0, models: models).active, 2, "wraps")
        XCTAssertEqual(HzModelPickerLogic.keyed(.home, active: 2, models: models).active, 0)
        XCTAssertEqual(HzModelPickerLogic.keyed(.end, active: 0, models: models).active, 2)
        XCTAssertEqual(HzModelPickerLogic.keyed(.choose, active: 2, models: models).chosen, "apollo-fast")
        XCTAssertNil(HzModelPickerLogic.keyed(.down, active: 0, models: models).chosen, "moving does not choose")
    }

    // MARK: Context meter

    func testContextMeterLevels() {
        XCTAssertEqual(HzContextMeter().percent, 42.1, accuracy: 0.01)
        XCTAssertEqual(HzContextMeter().level, .ok)
        XCTAssertEqual(HzContextMeter(used: 170_000, limit: 200_000).level, .warn)
        XCTAssertEqual(HzContextMeter(used: 194_000, limit: 200_000).level, .full)
        XCTAssertEqual(HzContextMeter(used: 84_200, limit: 200_000).label, "84.2k / 200k tokens")
        XCTAssertEqual(HzContextMeter(used: 500, limit: 0).label, "500 tokens")
        XCTAssertEqual(HzContextMeter(used: 500, limit: 0).parts.map(\.label), ["Used"])
    }

    // MARK: Permission prompt

    func testPermissionPromptShortcuts() {
        typealias L = HzPermissionPromptLogic
        XCTAssertEqual(L.action(.escape, target: .other, noteOpen: false), .startDeny, "Esc opens the denial note")
        XCTAssertEqual(L.action(.escape, target: .note, noteOpen: true), .submitDeny, "a second Esc denies")
        XCTAssertEqual(L.action(.enter, target: .other, noteOpen: false), .decide(.allowOnce))
        XCTAssertEqual(L.action(.enter, command: true, target: .other, noteOpen: false), .decide(.allowAlways))
        XCTAssertEqual(L.action(.enter, control: true, target: .other, noteOpen: false), .decide(.allowAlways))
        XCTAssertEqual(L.action(.enter, command: true, target: .note, noteOpen: true), .submitDeny,
                       "Cmd-Return in the note never grants")
        XCTAssertEqual(L.action(.enter, target: .note, noteOpen: true), .submitDeny)
        XCTAssertNil(L.action(.enter, target: .button, noteOpen: false), "a focused button takes Return itself")
        XCTAssertNil(L.action(.enter, shift: true, target: .other, noteOpen: false))
        XCTAssertNil(L.action(.enter, option: true, target: .other, noteOpen: false))
    }

    /// A prompt in a key window with keyboard focus on it; `press` sends a key down to the window.
    @MainActor private final class HostedPrompt {
        var decisions: [(HzPermissionDecision, String?)] = []
        var window: NSWindow!

        @MainActor init() {
            let prompt = HzPermissionPrompt(onDecision: { [unowned self] in self.decisions.append(($0, $1)) })
            let host = NSHostingView(rootView: prompt.frame(width: 576).hzDesktopTheme(.light))
            window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 576, height: 300), styleMask: [.titled],
                              backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.makeKeyAndOrderFront(nil)
            host.layoutSubtreeIfNeeded()
            window.makeFirstResponder(host)
            // Tab lands on the prompt first: it is the outermost focusable view.
            window.selectKeyView(following: host)
            RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        }

        @MainActor func press(_ code: UInt16, _ chars: String, _ flags: NSEvent.ModifierFlags = []) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                         windowNumber: window.windowNumber, context: nil, characters: chars,
                                         charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!
            window.sendEvent(event)
            RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        }

        @MainActor func close() { window.orderOut(nil) }
    }

    func testPermissionPromptCommandReturnAlwaysAllows() {
        let hosted = HostedPrompt()
        defer { hosted.close() }
        hosted.press(36, "\r", .command)
        XCTAssertEqual(hosted.decisions.map(\.0), [.allowAlways])
        hosted.press(36, "\r")
        XCTAssertEqual(hosted.decisions.count, 1, "decided: the receipt takes no more shortcuts")
    }

    /// A focused control that would act on Return (as a focused button does).
    private final class ReturnTaker: NSView {
        var taken: [NSEvent.ModifierFlags] = []
        override var acceptsFirstResponder: Bool { true }
        override func keyDown(with event: NSEvent) {
            if event.keyCode == 36 { taken.append(event.modifierFlags.intersection([.command, .control])) }
        }
    }

    /// web: the prompt's keydown sees Cmd/Ctrl-Return before a focused button activates. The prompt's chord watch
    /// (on while focus is inside it) takes the chord ahead of the focused control and leaves plain Return to it.
    /// (Buttons cannot take keyboard focus in the headless runner, so a stand-in control holds focus.)
    func testChordIsTakenBeforeTheFocusedControl() {
        let taker = ReturnTaker(frame: NSRect(x: 0, y: 0, width: 100, height: 40))
        let window = NSWindow(contentRect: taker.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = taker
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(taker)
        defer { window.orderOut(nil) }
        func press(_ flags: NSEvent.ModifierFlags) {
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                         windowNumber: window.windowNumber, context: nil, characters: "\r",
                                         charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!
            NSApp.sendEvent(event)
        }
        var chords: [String] = []
        let watch = HzPermissionChordWatch()
        watch.start { command, control, inText in chords.append("\(command)/\(control)/\(inText)") }
        press(.command)
        press(.control)
        press([])
        XCTAssertEqual(chords, ["true/false/false", "false/true/false"], "the chords go to the prompt")
        XCTAssertEqual(taker.taken, [[]], "plain Return stays with the focused control")
        watch.stop()
        press(.command)
        XCTAssertEqual(chords.count, 2, "stopped (focus left the prompt): the chord is the control's again")
        XCTAssertEqual(taker.taken, [[], .command])
    }

    func testCommandReturnInTheNoteDenies() {
        let hosted = HostedPrompt()
        defer { hosted.close() }
        hosted.press(53, "\u{1B}")
        hosted.press(17, "t")
        hosted.press(36, "\r", .command)
        XCTAssertEqual(hosted.decisions.map(\.0), [.deny], "the chord in the note never grants")
        XCTAssertEqual(hosted.decisions.first?.1, "t")
    }

    func testPermissionPromptReturnAllowsOnce() {
        let hosted = HostedPrompt()
        defer { hosted.close() }
        hosted.press(36, "\r")
        XCTAssertEqual(hosted.decisions.map(\.0), [.allowOnce])
    }

    func testPermissionPromptEscapeDeniesWithANote() {
        let hosted = HostedPrompt()
        defer { hosted.close() }
        hosted.press(53, "\u{1B}")
        XCTAssertTrue(hosted.decisions.isEmpty, "the first Escape opens the note")
        for (code, char) in [(32, "u"), (45, "n"), (34, "i"), (17, "t")] as [(UInt16, String)] {
            hosted.press(code, char)
        }
        hosted.press(36, "\r")
        XCTAssertEqual(hosted.decisions.map(\.0), [.deny], "Return in the note denies")
        XCTAssertEqual(hosted.decisions.first?.1, "unit", "with what was typed")
    }

    /// `content` in a key window, focus on its first key view; `press` sends a key down to the window.
    private func host<V: View>(_ content: V, height: CGFloat = 400) -> (NSWindow, (UInt16, String, NSEvent.ModifierFlags) -> Void) {
        let host = NSHostingView(rootView: content.frame(width: 576, height: height, alignment: .bottomLeading)
            .hzOverlayHost().hzDesktopTheme(.light))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 576, height: height), styleMask: [.titled],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.makeKeyAndOrderFront(nil)
        host.layoutSubtreeIfNeeded()
        window.makeFirstResponder(host)
        window.selectKeyView(following: host)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        return (window, { code, chars, flags in
            let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0,
                                         windowNumber: window.windowNumber, context: nil, characters: chars,
                                         charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)!
            window.sendEvent(event)
            RunLoop.main.run(until: Date().addingTimeInterval(0.15))
        })
    }

    /// A picker whose list the test opens (as the trigger does) by posting `open`.
    private struct PickerHarness: View {
        static let open = Notification.Name("DesktopComposerTests.openPicker")
        let selection: Binding<String>
        @State private var isOpen = false

        var body: some View {
            HzModelPicker(selection: selection, isPresented: $isOpen)
                .onReceive(NotificationCenter.default.publisher(for: Self.open)) { _ in isOpen = true }
        }
    }

    func testModelPickerListChoosesFromTheKeyboard() {
        final class Box { var selection = HzModelOption.defaultID }
        let box = Box()
        let harness = PickerHarness(selection: Binding(get: { box.selection }, set: { box.selection = $0 }))
        let (window, press) = host(harness.frame(maxHeight: .infinity, alignment: .top))
        defer { window.orderOut(nil) }
        func open() {
            NotificationCenter.default.post(name: PickerHarness.open, object: nil)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        }
        // Opened, the list takes focus with the chosen tier active.
        open()
        press(125, "\u{F701}", [])
        press(125, "\u{F701}", [])
        press(126, "\u{F700}", [])
        press(36, "\r", [])
        XCTAssertEqual(box.selection, "apollo-balanced", "Down, Down, Up, Return: the second tier")
        open()
        press(119, "\u{F72B}", [])
        press(49, " ", [])
        XCTAssertEqual(box.selection, "apollo-fast", "End then Space")
    }

    func testComposerTextViewRoutesSlashAndSend() {
        final class Box { var text = ""; var sent: [HzPromptSubmission] = [] }
        let box = Box()
        let composer = HzPromptComposer(text: Binding(get: { box.text }, set: { box.text = $0 }),
                                        onSubmit: { box.sent.append($0) })
        let (window, press) = host(composer)
        defer { window.orderOut(nil) }
        let textView = try? XCTUnwrap(Self.find(HzTextAreaNSTextView.self, in: window.contentView))
        XCTAssertNotNil(textView)
        guard let textView else { return }
        window.makeFirstResponder(textView)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        for (code, char) in [(44, "/"), (17, "t"), (14, "e")] as [(UInt16, String)] { press(code, char, []) }
        XCTAssertEqual(box.text, "/te")
        press(36, "\r", [])
        XCTAssertEqual(box.text, "/test ", "Return chooses the command")
        XCTAssertTrue(box.sent.isEmpty)
        press(36, "\r", .shift)
        XCTAssertEqual(box.text, "/test \n", "Shift-Return is a new line")
        press(36, "\r", [])
        XCTAssertEqual(box.sent.map(\.text), ["/test"], "Return sends the trimmed text")
        XCTAssertEqual(box.text, "")
    }

    private static func find<V: NSView>(_ type: V.Type, in view: NSView?) -> V? {
        guard let view else { return nil }
        if let match = view as? V { return match }
        for child in view.subviews { if let match = find(type, in: child) { return match } }
        return nil
    }

    // MARK: Text area

    private func textView(onKey: @escaping (HzTextAreaKeyPress) -> Bool) -> (HzTextAreaNSTextView, () -> String) {
        var text = "hi"
        var caret = 2
        let editor = HzTextAreaEditor(text: Binding(get: { text }, set: { text = $0 }),
                                      caret: Binding(get: { caret }, set: { caret = $0 }),
                                      isFocused: .constant(false), style: HzDesktopTextStyle(T.Typography.md),
                                      isEnabled: true, theme: .light, label: "Message", onKeyPress: onKey)
        let coordinator = editor.makeCoordinator()
        let view = HzTextAreaNSTextView()
        view.delegate = coordinator
        view.coordinator = coordinator
        view.string = "hi"
        view.setSelectedRange(NSRange(location: 2, length: 0))
        objc_setAssociatedObject(view, "coordinator", coordinator, .OBJC_ASSOCIATION_RETAIN)
        return (view, { text })
    }

    private func key(_ code: UInt16, _ chars: String, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                         context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false,
                         keyCode: code)!
    }

    func testTextAreaHandsKeysToItsHostFirst() {
        var seen: [HzTextAreaKeyPress] = []
        // The host takes plain Return (send) and leaves Shift-Return to the text view.
        let (view, text) = textView { press in
            seen.append(press)
            return !press.shift
        }
        view.keyDown(with: key(36, "\r"))
        XCTAssertEqual(view.string, "hi", "a claimed Return inserts nothing")
        view.keyDown(with: key(36, "\r", .shift))
        XCTAssertEqual(view.string, "hi\n", "Shift-Return is a new line")
        XCTAssertEqual(text(), "hi\n", "the binding follows the text view")
        XCTAssertEqual(seen, [HzTextAreaKeyPress(.enter), HzTextAreaKeyPress(.enter, shift: true)])
        view.keyDown(with: key(0, "a"))
        XCTAssertEqual(seen.count, 2, "letters go straight to the text")
        XCTAssertEqual(HzTextAreaNSTextView.key(126), .upArrow)
        XCTAssertEqual(HzTextAreaNSTextView.key(125), .downArrow)
        XCTAssertEqual(HzTextAreaNSTextView.key(53), .escape)
        XCTAssertEqual(HzTextAreaNSTextView.key(48), .tab)
        XCTAssertEqual(HzTextAreaNSTextView.key(76), .enter, "the keypad's Enter too")
    }
}

