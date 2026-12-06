#if os(macOS)
import HorizonCore
import SwiftUI

/// The tooltip bubble (web `Tooltip` content): tooltip fill, control radius, 10 × 6 padding, text sm in the tooltip
/// foreground, elevation 3; shortcut keys follow 8 apart, mono at 60 %.
public struct HzTooltipBubble: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let text: String
    let shortcut: [String]
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ text: String, shortcut: [String] = []) {
        self.text = text
        self.shortcut = shortcut
    }

    public var body: some View {
        HStack(spacing: hz(T.Space.s8)) {
            Text(text).hzFont(HzDesktopTextStyle(hz.type.sm))
            if !shortcut.isEmpty {
                HStack(spacing: hz(T.Space.s2)) {
                    ForEach(Array(shortcut.enumerated()), id: \.offset) { _, key in
                        Text(key).hzFont(HzDesktopTextStyle(hz.type.sm, family: .mono))
                    }
                }
                .opacity(0.6)
            }
        }
        .foregroundStyle(theme.colors.tooltipFg)
        .fixedSize()
        .padding(.horizontal, hz(T.Space.s10))
        .padding(.vertical, hz(T.Space.s6))
        .hzBoxShadow(theme.shadows.elevation3, fill: .color(theme.colors.tooltip),
                     in: RoundedRectangle(cornerRadius: hz.radius.control))
        .hzAuditTag("tooltip", radius: hz.radius.control)
    }
}

extension View {
    /// A hover and focus label (web `Tooltip`): opens 400 ms after the pointer settles on this view (the web
    /// provider's delay), closes when it leaves or presses. `isPresented` pins it open (mocks) or controls it.
    /// `isEnabled` false masks it (a menu open from the same trigger: the tooltip would draw under it).
    /// Drawn by the nearest `hzOverlayHost()`, `side` of this view, 6 away.
    public func hzTooltip(_ text: String, shortcut: [String] = [], side: HzOverlayPlacement.Side = .top,
                          isPresented: Binding<Bool>? = nil, isEnabled: Bool = true) -> some View {
        modifier(HzTooltipModifier(text: text, shortcut: shortcut, side: side, external: isPresented,
                                   isEnabled: isEnabled))
    }
}

private struct HzTooltipModifier: ViewModifier {
    let text: String
    let shortcut: [String]
    let side: HzOverlayPlacement.Side
    let external: Binding<Bool>?
    let isEnabled: Bool
    @State private var open = false
    @State private var pending: Task<Void, Never>?

    func body(content: Content) -> some View {
        let source = external ?? $open
        let binding = Binding(get: { isEnabled && source.wrappedValue }, set: { source.wrappedValue = $0 })
        content
            .onHover { inside in
                guard external == nil else { return }
                pending?.cancel()
                if inside {
                    pending = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(400))
                        if !Task.isCancelled { open = true }
                    }
                } else {
                    open = false
                }
            }
            .simultaneousGesture(TapGesture().onEnded { if external == nil { pending?.cancel(); open = false } })
            // Masking drops the pending state too, so the tooltip does not pop back when the mask lifts.
            .onChange(of: isEnabled) { _, enabled in
                if !enabled && external == nil { pending?.cancel(); open = false }
            }
            .hzOverlay(id: "tooltip:\(text)", isPresented: binding,
                       placement: HzOverlayPlacement(.anchored(side: side, align: .center), offset: 6),
                       modality: .passive, order: 200) {
                HzTooltipBubble(text, shortcut: shortcut)
            }
    }
}
#endif
