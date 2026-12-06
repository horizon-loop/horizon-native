#if os(macOS)
import SwiftUI
#if canImport(AppKit)
import AppKit
#endif

extension View {
    /// Opens a tray menu of `items` from this view while `isPresented` (web `DropdownMenu` content): `side` of
    /// this view (default below), `align`ed along it (default start), 6 away, flipped and shifted to stay in the
    /// nearest `hzOverlayHost()`. Opened from the keyboard (Return, Space, or Down while this view has focus) the
    /// first row starts highlighted; from a click nothing is. Escape or choosing a row with the keyboard returns
    /// focus to this view; a click outside closes the menu. Use it to hang a menu on any control (a split button's
    /// chevron); `HzDropdownMenu` adds the default trigger.
    public func hzDropdownMenu(isPresented: Binding<Bool>, items: [HzMenuItem],
                               side: HzOverlayPlacement.Side = .bottom,
                               align: HzOverlayPlacement.Align = .start) -> some View {
        modifier(HzDropdownMenuModifier(isPresented: isPresented, items: items, side: side, align: align))
    }
}

private struct HzDropdownMenuModifier: ViewModifier {
    @Environment(\.hzDesktopMetrics) private var hz
    let isPresented: Binding<Bool>
    let items: [HzMenuItem]
    let side: HzOverlayPlacement.Side
    let align: HzOverlayPlacement.Align

    @Environment(\.hzStaticRendering) private var isStatic
    @State private var overlayID = UUID().uuidString
    @FocusState private var triggerFocused: Bool

    func body(content: Content) -> some View {
        content
            .focused($triggerFocused)
            .onKeyPress(.downArrow) {
                guard !isPresented.wrappedValue else { return .ignored }
                isPresented.wrappedValue = true
                return .handled
            }
            .hzOverlay(id: "dropdown-menu:\(overlayID)", isPresented: isPresented,
                       placement: HzOverlayPlacement(.anchored(side: side, align: align), offset: hz(T.Space.s6)),
                       modality: .dismissOnOutsideClick) {
                HzMenuPanel(items: items) { byKeyboard in
                    isPresented.wrappedValue = false
                    if byKeyboard && !isStatic { triggerFocused = true }
                }
            }
    }
}

/// A tray menu opened from a trigger (web `DropdownMenu`, see `hzDropdownMenu`). The default trigger is a ghost
/// "More actions" icon button with a tooltip above it (never shown while the menu is open).
public struct HzDropdownMenu<Trigger: View>: View {
    let items: [HzMenuItem]
    let external: Binding<Bool>?
    let side: HzOverlayPlacement.Side
    let align: HzOverlayPlacement.Align
    let trigger: ((_ toggle: @escaping () -> Void) -> Trigger)?

    @State private var internalOpen = false

    /// A menu opened by a custom trigger: build it with the `toggle` action (for example
    /// `{ toggle in HzButton("Options", action: toggle) }`). `isPresented` controls it (mocks pin it open).
    public init(items: [HzMenuItem], isPresented: Binding<Bool>? = nil, side: HzOverlayPlacement.Side = .bottom,
                align: HzOverlayPlacement.Align = .start,
                @ViewBuilder trigger: @escaping (_ toggle: @escaping () -> Void) -> Trigger) {
        self.items = items
        self.external = isPresented
        self.side = side
        self.align = align
        self.trigger = trigger
    }

    public var body: some View {
        let isOpen = external ?? $internalOpen
        let toggle = { isOpen.wrappedValue.toggle() }
        Group {
            if let trigger {
                trigger(toggle)
            } else {
                HzIconButton(.moreVertical, label: "More actions", tooltip: false, action: toggle)
                    .hzTooltip("More actions", side: .top, isEnabled: !isOpen.wrappedValue)
            }
        }
        .hzDropdownMenu(isPresented: isOpen, items: items, side: side, align: align)
    }
}

extension HzDropdownMenu where Trigger == EmptyView {
    /// A menu behind the default trigger: a ghost "More actions" icon button.
    public init(items: [HzMenuItem], isPresented: Binding<Bool>? = nil, side: HzOverlayPlacement.Side = .bottom,
                align: HzOverlayPlacement.Align = .start) {
        self.items = items
        self.external = isPresented
        self.side = side
        self.align = align
        self.trigger = nil
    }
}

// MARK: Context menu

extension View {
    /// The tray menu opened at the pointer by a right-click or Control-click on this view (web `ContextMenu`), or
    /// from the keyboard with Shift-F10 while focus is inside it (at its top-leading corner). `isPresented` and
    /// `location` (in this view's coordinates) control it, so mocks can pin it open at a point.
    public func hzContextMenu(_ items: [HzMenuItem], isPresented: Binding<Bool>? = nil,
                              location: Binding<CGPoint>? = nil) -> some View {
        modifier(HzContextMenuModifier(items: items, externalOpen: isPresented, externalLocation: location))
    }
}

private struct HzContextMenuModifier: ViewModifier {
    @Environment(\.hzDesktopMetrics) private var hz
    let items: [HzMenuItem]
    let externalOpen: Binding<Bool>?
    let externalLocation: Binding<CGPoint>?

    @Environment(\.hzStaticRendering) private var isStatic
    @State private var internalOpen = false
    @State private var internalLocation = CGPoint.zero
    @State private var overlayID = UUID().uuidString

    func body(content: Content) -> some View {
        let isOpen = externalOpen ?? $internalOpen
        let location = externalLocation ?? $internalLocation
        content
            .overlay {
                #if canImport(AppKit)
                if !isStatic {
                    HzSecondaryClickCatcher { point in
                        location.wrappedValue = point
                        isOpen.wrappedValue = true
                    }
                }
                #endif
            }
            .onKeyPress(phases: .down) { press in
                // Shift-F10, the keyboard's context-menu command.
                guard press.key.character == Character(UnicodeScalar(0xF70D)!), press.modifiers.contains(.shift)
                else { return .ignored }
                location.wrappedValue = .zero
                isOpen.wrappedValue = true
                return .handled
            }
            .hzOverlay(id: "context-menu:\(overlayID)", isPresented: isOpen,
                       // web: Radix ContextMenu content sits 2 right of the pointer (its sideOffset), top at it.
                       placement: HzOverlayPlacement(.point(CGPoint(x: location.wrappedValue.x + hz(T.Space.s2),
                                                                    y: location.wrappedValue.y))),
                       modality: .dismissOnOutsideClick) {
                HzMenuPanel(items: items) { _ in isOpen.wrappedValue = false }
            }
    }
}

#if canImport(AppKit)
/// A transparent AppKit layer that takes only secondary clicks (right button, or Control with the left) and reports
/// where they landed, in its own top-left-origin coordinates; every other event passes through to SwiftUI below.
private struct HzSecondaryClickCatcher: NSViewRepresentable {
    let onClick: (CGPoint) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onClick = onClick
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) { view.onClick = onClick }

    final class CatcherView: NSView {
        var onClick: ((CGPoint) -> Void)?

        override var isFlipped: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let secondary = event.type == .rightMouseDown
                || (event.type == .leftMouseDown && event.modifierFlags.contains(.control))
            return secondary ? super.hitTest(point) : nil
        }

        override func rightMouseDown(with event: NSEvent) { report(event) }

        override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.control) { report(event) } else { super.mouseDown(with: event) }
        }

        private func report(_ event: NSEvent) {
            onClick?(convert(event.locationInWindow, from: nil))
        }
    }
}
#endif
#endif
