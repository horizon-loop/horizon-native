#if os(macOS)
import HorizonCore
import SwiftUI

/// Dialog widths (web `Dialog` `size`): 400, 520, 680, 880.
public enum HzDialogSize: String, Sendable, CaseIterable {
    case sm, md, lg, xl

    public var width: CGFloat {
        switch self {
        case .sm: return 400
        case .md: return 520
        case .lg: return 680
        case .xl: return 880
        }
    }
}

/// Hands initial keyboard focus to the first field that asks for it (web Dialog `onOpenAutoFocus`: the first real
/// field, never the close button). A container publishes one with `hzInitialFocus`; fields call `claim()` when they
/// appear and focus themselves when it returns true.
@MainActor
public final class HzInitialFocusClaim {
    private var taken = false

    public init() {}

    /// True for the first caller only.
    public func claim() -> Bool {
        guard !taken else { return false }
        taken = true
        return true
    }
}

private struct HzInitialFocusKey: EnvironmentKey {
    static let defaultValue: HzInitialFocusClaim? = nil
}

extension EnvironmentValues {
    /// The initial-focus claim of the enclosing dialog, if any.
    public var hzInitialFocus: HzInitialFocusClaim? {
        get { self[HzInitialFocusKey.self] }
        set { self[HzInitialFocusKey.self] = newValue }
    }
}

/// The dialog panel (web `Dialog` content): dialog fill, elevation 4, window radius, the size's width. Header 20 in
/// (12 below): title lg semibold, description md muted 4 under it, a small ghost close button when dismissible; body
/// 20 sideways and below, text md; footer bar on the panel colour with a hairline on top, 16 in, its actions at the
/// trailing end 8 apart.
public struct HzDialogPanel<Content: View, Footer: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let title: String?
    let description: String?
    let size: HzDialogSize
    let isDismissible: Bool
    let onClose: () -> Void
    let content: Content
    let footer: Footer

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @State private var focusClaim = HzInitialFocusClaim()
    @State private var focusScope = HzFocusScope()
    @FocusState private var panelFocused: Bool

    public init(title: String? = nil, description: String? = nil, size: HzDialogSize = .md,
                isDismissible: Bool = true, onClose: @escaping () -> Void = {}, @ViewBuilder content: () -> Content,
                @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.description = description
        self.size = size
        self.isDismissible = isDismissible
        self.onClose = onClose
        self.content = content()
        self.footer = footer()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.window)
        VStack(alignment: .leading, spacing: 0) {
            header
            content
                .foregroundStyle(theme.colors.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hzAuditTag("dialog.body.content")
                .padding(.horizontal, hz(T.Space.s20))
                .padding(.bottom, hz(T.Space.s20))
                .hzAuditTag("dialog.body")
            if Footer.self != EmptyView.self {
                HStack(spacing: hz(T.Space.s8)) {
                    footer
                }
                .hzAuditTag("dialog.footer.content")
                .padding(hz(T.Space.s16))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .hzBoxShadow([theme.hairline(dy: 1)], fill: .color(theme.colors.panel), in: Rectangle())
                .hzAuditTag("dialog.footer")
            }
        }
        .frame(width: size.width)
        .environment(\.hzInitialFocus, focusClaim)
        .clipShape(shape)
        .hzBoxShadow(theme.shadows.elevation4, fill: .color(theme.colors.dialog), in: shape)
        .hzAuditTag("dialog", radius: hz.radius.window)
        .focusable(interactions: .edit)
        .focused($panelFocused)
        .focusEffectDisabled()
        .focusSection()
        // Tab and Shift-Tab cycle through the dialog's controls and never leave it (Radix FocusScope `trapped`).
        .hzFocusScope(focusScope, trapsTab: true)
        .onExitCommand { if isDismissible { onClose() } }
        .onAppear {
            guard !isStatic else { return }
            // Fields claim focus as they appear; without one the panel itself takes it.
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
            }
        }
        .hzAuditTag("dialog.header.content")
        .padding(.horizontal, hz(T.Space.s20))
        .padding(.top, hz(T.Space.s20))
        .padding(.bottom, hz(T.Space.s12))
        .hzAuditTag("dialog.header")
    }
}

extension HzDialogPanel where Footer == EmptyView {
    public init(title: String? = nil, description: String? = nil, size: HzDialogSize = .md,
                isDismissible: Bool = true, onClose: @escaping () -> Void = {}, @ViewBuilder content: () -> Content) {
        self.init(title: title, description: description, size: size, isDismissible: isDismissible,
                  onClose: onClose, content: content, footer: { EmptyView() })
    }
}

extension View {
    /// A modal dialog (web `Dialog`) centred in the nearest `hzOverlayHost()` over its scrim while `isPresented`.
    /// Dismissible (default): the close button, Escape and a click on the scrim close it; otherwise only the
    /// footer's actions do (set `isPresented` false from them). The view this is attached to is blurred 2pt while
    /// open (the scrim's backdrop blur), so attach it to the region the dialog covers. Initial focus goes to the
    /// first text field, otherwise to the panel.
    public func hzDialog<Content: View, Footer: View>(
        isPresented: Binding<Bool>, title: String? = nil, description: String? = nil, size: HzDialogSize = .md,
        isDismissible: Bool = true, @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder footer: @escaping () -> Footer
    ) -> some View {
        modifier(HzDialogModifier(isPresented: isPresented, isDismissible: isDismissible) {
            HzDialogPanel(title: title, description: description, size: size, isDismissible: isDismissible,
                          onClose: { isPresented.wrappedValue = false }, content: content, footer: footer)
        })
    }

    /// A dialog without a footer bar.
    public func hzDialog<Content: View>(
        isPresented: Binding<Bool>, title: String? = nil, description: String? = nil, size: HzDialogSize = .md,
        isDismissible: Bool = true, @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        hzDialog(isPresented: isPresented, title: title, description: description, size: size,
                 isDismissible: isDismissible, content: content, footer: { EmptyView() })
    }
}

private struct HzDialogModifier<Panel: View>: ViewModifier {
    let isPresented: Binding<Bool>
    let isDismissible: Bool
    let panel: () -> Panel
    @State private var overlayID = UUID().uuidString
    /// The covered region's controls: focus returns to the one that had it when the dialog opened.
    @State private var openerScope = HzFocusScope()

    func body(content: Content) -> some View {
        content
            .hzFocusScope(openerScope)
            .blur(radius: isPresented.wrappedValue ? 2 : 0) // web: the scrim's backdrop-blur-[2px]
            .onChange(of: isPresented.wrappedValue) { _, open in
                if !open { DispatchQueue.main.async { openerScope.restoreLast() } }
            }
            .hzOverlay(id: "dialog:\(overlayID)", isPresented: isPresented, placement: .centered,
                       modality: .scrim(dismissible: isDismissible), order: 100, content: panel)
    }
}
#endif
