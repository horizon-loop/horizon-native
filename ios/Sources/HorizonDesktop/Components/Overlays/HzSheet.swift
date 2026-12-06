#if os(macOS)
import HorizonCore
import SwiftUI

/// The edge a sheet slides in from (web `Sheet` `side`).
public enum HzSheetSide: String, Sendable, CaseIterable { case right, left, bottom }

/// Where a sheet's panel sits in the region it covers.
public enum HzSheetLayout {
    /// The panel's frame in a `region`-sized cover: full height against the side edge at `width` (never wider than
    /// the region, web `max-w-full`), or full width along the bottom at its own `height`, at most 85 % of the region
    /// (web `max-h-[85vh]`).
    public static func panelFrame(side: HzSheetSide, width: CGFloat, height: CGFloat, in region: CGSize) -> CGRect {
        switch side {
        case .right:
            let w = min(width, region.width)
            return CGRect(x: region.width - w, y: 0, width: w, height: region.height)
        case .left:
            return CGRect(x: 0, y: 0, width: min(width, region.width), height: region.height)
        case .bottom:
            let h = min(height, region.height * 0.85)
            return CGRect(x: 0, y: region.height - h, width: region.width, height: h)
        }
    }
}

/// The sheet panel (web `Sheet` content on `DialogShell`): dialog fill, elevation 4, the window radius on the corners
/// away from its edge. Header 20 in (12 below): title lg semibold, description md muted 4 under it, a small ghost
/// close button when dismissible; the body scrolls, 20 sideways and below, text md; an optional footer bar on the
/// panel colour with a hairline on top, 16 in, its actions trailing 8 apart.
public struct HzSheetPanel<Content: View, Footer: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let side: HzSheetSide
    let title: String?
    let description: String?
    let isDismissible: Bool
    let onClose: () -> Void
    let content: Content
    let footer: Footer

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @State private var focusClaim = HzInitialFocusClaim()
    @State private var focusScope = HzFocusScope()
    @FocusState private var panelFocused: Bool

    public init(side: HzSheetSide = .right, title: String? = nil, description: String? = nil,
                isDismissible: Bool = true, onClose: @escaping () -> Void = {}, @ViewBuilder content: () -> Content,
                @ViewBuilder footer: () -> Footer) {
        self.side = side
        self.title = title
        self.description = description
        self.isDismissible = isDismissible
        self.onClose = onClose
        self.content = content()
        self.footer = footer()
    }

    private var shape: UnevenRoundedRectangle {
        let r = hz.radius.window
        switch side {
        case .right: return UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r)
        case .left: return UnevenRoundedRectangle(bottomTrailingRadius: r, topTrailingRadius: r)
        case .bottom: return UnevenRoundedRectangle(topLeadingRadius: r, topTrailingRadius: r)
        }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            HzScrollArea {
                content
                    .hzFont(HzDesktopTextStyle(hz.type.md))
                    .foregroundStyle(theme.colors.fg)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .hzAuditTag("sheet.body.content")
                    .padding(.horizontal, hz(T.Space.s20))
                    .padding(.bottom, hz(T.Space.s20))
                    .hzAuditTag("sheet.body")
            }
            .frame(maxHeight: side == .bottom ? nil : .infinity)
            if Footer.self != EmptyView.self {
                HStack(spacing: hz(T.Space.s8)) { footer }
                    .padding(hz(T.Space.s16))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .hzBoxShadow([theme.hairline(dy: 1)], fill: .color(theme.colors.panel), in: Rectangle())
                    .hzAuditTag("sheet.footer")
            }
        }
        .environment(\.hzInitialFocus, focusClaim)
        .clipShape(shape)
        .hzBoxShadow(theme.shadows.elevation4, fill: .color(theme.colors.dialog), in: shape)
        .hzAuditTag("sheet", radius: hz.radius.window)
        .focusable(interactions: .edit)
        .focused($panelFocused)
        .focusEffectDisabled()
        .focusSection()
        // Tab and Shift-Tab stay inside the sheet (Radix FocusScope `trapped`).
        .hzFocusScope(focusScope, trapsTab: true)
        .onExitCommand { if isDismissible { onClose() } }
        .onAppear {
            guard !isStatic else { return }
            Task { @MainActor in if focusClaim.claim() { panelFocused = true } }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityLabel(title ?? "Dialog")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: hz(T.Space.s12)) {
            VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
                if let title {
                    HzWrappedText(title, style: HzDesktopTextStyle(hz.type.lg,
                                                                   weight: T.Typography.Weight.semibold))
                        .foregroundStyle(theme.colors.fg)
                        .accessibilityAddTraits(.isHeader)
                }
                if let description {
                    HzWrappedText(description, style: HzDesktopTextStyle(hz.type.md))
                        .foregroundStyle(theme.colors.fgMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if isDismissible {
                HzIconButton(.close, label: "Close", size: .sm, tooltip: false, action: onClose)
                    .hzAuditTag("sheet.close")
            }
        }
        .hzAuditTag("sheet.header.content")
        .padding(.horizontal, hz(T.Space.s20))
        .padding(.top, hz(T.Space.s20))
        .padding(.bottom, hz(T.Space.s12))
        .hzAuditTag("sheet.header")
    }
}

extension HzSheetPanel where Footer == EmptyView {
    public init(side: HzSheetSide = .right, title: String? = nil, description: String? = nil,
                isDismissible: Bool = true, onClose: @escaping () -> Void = {}, @ViewBuilder content: () -> Content) {
        self.init(side: side, title: title, description: description, isDismissible: isDismissible,
                  onClose: onClose, content: content, footer: { EmptyView() })
    }
}

extension View {
    /// A modal sheet (web `Sheet`) over the region this view covers, sliding in from `side` while `isPresented`:
    /// full height at `width` for left and right (default 420), its own height for bottom. Shown in the nearest
    /// `hzOverlayHost()` over its scrim; attach it to the view that fills that host (a window, a mock). Dismissible
    /// (default): the close button, Escape and a click on the scrim close it. The covered view is blurred 2pt while
    /// open (the scrim's backdrop blur); focus returns to the control that opened it.
    public func hzSheet<Content: View, Footer: View>(
        isPresented: Binding<Bool>, side: HzSheetSide = .right, width: CGFloat = 420, title: String? = nil,
        description: String? = nil, isDismissible: Bool = true, @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder footer: @escaping () -> Footer
    ) -> some View {
        modifier(HzSheetModifier(isPresented: isPresented, side: side, width: width, isDismissible: isDismissible) {
            HzSheetPanel(side: side, title: title, description: description, isDismissible: isDismissible,
                         onClose: { isPresented.wrappedValue = false }, content: content, footer: footer)
        })
    }

    /// A sheet without a footer bar.
    public func hzSheet<Content: View>(
        isPresented: Binding<Bool>, side: HzSheetSide = .right, width: CGFloat = 420, title: String? = nil,
        description: String? = nil, isDismissible: Bool = true, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        hzSheet(isPresented: isPresented, side: side, width: width, title: title, description: description,
                isDismissible: isDismissible, content: content, footer: { EmptyView() })
    }
}

private struct HzSheetModifier<Panel: View>: ViewModifier {
    let isPresented: Binding<Bool>
    let side: HzSheetSide
    let width: CGFloat
    let isDismissible: Bool
    let panel: () -> Panel
    @State private var overlayID = UUID().uuidString
    @State private var region: CGSize = .zero
    @State private var openerScope = HzFocusScope()
    @Environment(\.hzStaticRendering) private var isStatic

    func body(content: Content) -> some View {
        content
            .hzFocusScope(openerScope)
            .blur(radius: isPresented.wrappedValue ? 2 : 0) // web: the scrim's backdrop-blur-[2px]
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { region = $0 }
            .onChange(of: isPresented.wrappedValue) { _, open in
                if !open { DispatchQueue.main.async { openerScope.restoreLast() } }
            }
            // Centred over a region-sized cover: the panel sits against its edge, the rest of the cover lets clicks
            // through to the scrim.
            .hzOverlay(id: "sheet:\(overlayID)", isPresented: isPresented, placement: .centered,
                       modality: .scrim(dismissible: isDismissible), order: 100) {
                HzSheetCover(side: side, width: width, region: region, isStatic: isStatic, panel: panel)
            }
    }
}

/// The region-sized layer holding the panel against its edge; it slides in from that edge (web `hz-slide-*`).
private struct HzSheetCover<Panel: View>: View {
    let side: HzSheetSide
    let width: CGFloat
    let region: CGSize
    let isStatic: Bool
    let panel: () -> Panel
    @State private var shown = false

    var body: some View {
        let frame = HzSheetLayout.panelFrame(side: side, width: width, height: region.height, in: region)
        let alignment: Alignment = side == .right ? .trailing : side == .left ? .leading : .bottom
        let hidden: CGSize = side == .right ? CGSize(width: frame.width, height: 0)
            : side == .left ? CGSize(width: -frame.width, height: 0) : CGSize(width: 0, height: region.height)
        panel()
            .frame(width: side == .bottom ? region.width : frame.width,
                   height: side == .bottom ? nil : region.height)
            .frame(maxHeight: side == .bottom ? region.height * 0.85 : nil, alignment: .bottom)
            .fixedSize(horizontal: false, vertical: side == .bottom)
            .offset(isStatic || shown ? .zero : hidden)
            .frame(width: region.width, height: region.height, alignment: alignment)
            .onAppear {
                guard !isStatic else { return }
                // web: hz-slide-in-*, --hz-dur-3 on --hz-ease-out.
                withAnimation(T.Motion.out.animation(duration: T.Motion.d3)) { shown = true }
            }
    }
}
#endif
