#if os(macOS)
import SwiftUI

// In-window overlay layer for menus, popovers, select lists, tooltips and dialogs. A trigger publishes what it wants
// shown (`hzOverlay`), anchored to its own bounds; the nearest `hzOverlayHost()` above it draws every entry on top of
// its content, places it against the anchor (side, alignment, offset; flipped and shifted to stay inside the host
// with `collisionPadding`), and catches clicks outside dismissable entries. The look is HorizonUI's own surfaces,
// not the system's popover chrome. Put one host at the root of a window (the gallery does) and one around any region
// that should contain its overlays (a mock, a stage).

/// Where an overlay sits against its anchor.
public struct HzOverlayPlacement: Sendable, Equatable {
    public enum Side: Sendable, Equatable { case top, bottom, leading, trailing }
    public enum Align: Sendable, Equatable { case start, center, end }

    public enum Kind: Sendable, Equatable {
        /// Next to the anchor on `side`, aligned along it.
        case anchored(side: Side, align: Align)
        /// Top-leading corner at a point in the anchor's coordinate space (context menus open at the pointer).
        case point(CGPoint)
        /// Centred in the host (dialogs).
        case centered
        /// The trailing side of the anchor, top edges `alignOffset` apart (submenus).
        case submenu
    }

    public var kind: Kind
    /// Distance from the anchor (web `sideOffset`).
    public var offset: CGFloat
    /// Shift along the anchor edge (web `alignOffset`).
    public var alignOffset: CGFloat
    /// Space kept from the host's edges when flipping and shifting (web `collisionPadding`).
    public var collisionPadding: CGFloat
    /// Flip and shift to stay inside the host (web `avoidCollisions`).
    public var avoidCollisions: Bool

    public init(_ kind: Kind, offset: CGFloat = 6, alignOffset: CGFloat = 0, collisionPadding: CGFloat = 8,
                avoidCollisions: Bool = true) {
        self.kind = kind
        self.offset = offset
        self.alignOffset = alignOffset
        self.collisionPadding = collisionPadding
        self.avoidCollisions = avoidCollisions
    }

    public static func anchored(_ side: Side, align: Align = .start, offset: CGFloat = 6) -> HzOverlayPlacement {
        HzOverlayPlacement(.anchored(side: side, align: align), offset: offset)
    }

    public static let centered = HzOverlayPlacement(.centered, offset: 0)
}

/// How an entry treats the rest of the host while open.
public enum HzOverlayModality: Sendable, Equatable {
    /// Draws over everything, takes no clicks (tooltips).
    case passive
    /// Clicks outside it dismiss it (and do nothing else), as a Radix popover or modal menu.
    case dismissOnOutsideClick
    /// Takes clicks on itself only: nothing catches clicks around it and nothing outside dismisses it (submenus: the
    /// root menu's layer handles outside clicks, and the parent menu's rows keep their hover).
    case attached
    /// A scrim over the host; clicks on it dismiss only when `dismissible` (dialogs).
    case scrim(dismissible: Bool)

    /// Whether a click outside the entry (on its click catcher or its scrim) dismisses it.
    var dismissesOnOutsideClick: Bool {
        switch self {
        case .dismissOnOutsideClick: return true
        case .scrim(let dismissible): return dismissible
        case .passive, .attached: return false
        }
    }
}

struct HzOverlayEntry: Identifiable {
    let id: String
    let anchor: Anchor<CGRect>
    let placement: HzOverlayPlacement
    let modality: HzOverlayModality
    let dismiss: () -> Void
    let content: AnyView
    let order: Int

    /// A click outside the entry, on the layer its modality puts around it: dismisses it when the modality says so.
    func outsideClick() {
        if modality.dismissesOnOutsideClick { dismiss() }
    }
}

struct HzOverlayKey: PreferenceKey {
    static let defaultValue: [HzOverlayEntry] = []
    static func reduce(value: inout [HzOverlayEntry], nextValue: () -> [HzOverlayEntry]) {
        value.append(contentsOf: nextValue())
    }
}

extension View {
    /// Draws the overlays published below this view (`hzOverlay`) on top of it, inside its bounds.
    public func hzOverlayHost() -> some View {
        modifier(HzOverlayHost())
    }

    /// Shows `content` in the nearest `hzOverlayHost()` while `isPresented`, placed against this view's bounds.
    /// `order` stacks entries of one host (higher on top; dialogs use 100, tooltips 200). Dismissal (outside click
    /// for `.dismissOnOutsideClick`, the scrim for dismissible `.scrim`) sets `isPresented` to false. The content
    /// keeps this view's UI scale (`hzDesktopScale`), wherever the host is.
    public func hzOverlay<Content: View>(id: String, isPresented: Binding<Bool>, placement: HzOverlayPlacement,
                                         modality: HzOverlayModality = .dismissOnOutsideClick, order: Int = 0,
                                         @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(HzOverlayPublisher(id: id, isPresented: isPresented, placement: placement, modality: modality,
                                    order: order, overlay: content))
    }
}

private struct HzOverlayPublisher<Overlay: View>: ViewModifier {
    let id: String
    let isPresented: Binding<Bool>
    let placement: HzOverlayPlacement
    let modality: HzOverlayModality
    let order: Int
    let overlay: () -> Overlay
    @Environment(\.hzDesktopScale) private var scale

    func body(content: Content) -> some View {
        content.anchorPreference(key: HzOverlayKey.self, value: .bounds) { anchor in
            guard isPresented.wrappedValue else { return [] }
            return [HzOverlayEntry(id: id, anchor: anchor, placement: placement, modality: modality,
                                   dismiss: { isPresented.wrappedValue = false },
                                   content: AnyView(overlay().hzDesktopScale(scale)), order: order)]
        }
    }
}

private struct HzOverlayInheritedBoundsKey: EnvironmentKey {
    static let defaultValue: CGRect? = nil
}

extension EnvironmentValues {
    /// Inside an overlay entry: the global frame of the host that draws it, so a host nested in the entry (a select
    /// in a popover) keeps its overlays inside the outer region rather than the entry's own bounds.
    var hzOverlayInheritedBounds: CGRect? {
        get { self[HzOverlayInheritedBoundsKey.self] }
        set { self[HzOverlayInheritedBoundsKey.self] = newValue }
    }
}

private struct HzOverlayAnchorSizeKey: EnvironmentKey {
    static let defaultValue: CGSize = .zero
}

extension EnvironmentValues {
    /// Inside an overlay entry: the size of the view it is anchored to (a select list is at least as wide as its
    /// trigger; a popover arrow points at the trigger's middle).
    public var hzOverlayAnchorSize: CGSize {
        get { self[HzOverlayAnchorSizeKey.self] }
        set { self[HzOverlayAnchorSizeKey.self] = newValue }
    }
    /// Inside an overlay entry: the height left on the roomier side of the anchor, inside the host and its
    /// collision padding (Radix `--radix-*-content-available-height`): long lists cap themselves to it and scroll.
    public var hzOverlayAvailableHeight: CGFloat {
        get { self[HzOverlayAvailableHeightKey.self] }
        set { self[HzOverlayAvailableHeightKey.self] = newValue }
    }
}

private struct HzOverlayAvailableHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = .infinity
}

private struct HzOverlayHost: ViewModifier {
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzOverlayInheritedBounds) private var inherited

    func body(content: Content) -> some View {
        content
            .overlayPreferenceValue(HzOverlayKey.self) { entries in
                GeometryReader { proxy in
                    let global = proxy.frame(in: .global)
                    let own = CGRect(origin: .zero, size: proxy.size)
                    let region = inherited.map { $0.offsetBy(dx: -global.minX, dy: -global.minY) } ?? own
                    ZStack(alignment: .topLeading) {
                        ForEach(entries.sorted { $0.order < $1.order }) { entry in
                            layer(entry, anchor: proxy[entry.anchor], region: region,
                                  regionGlobal: inherited ?? global)
                        }
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                }
            }
            // The entries are drawn here; hosts further up must not draw them again.
            .transformPreference(HzOverlayKey.self) { $0 = [] }
    }

    /// One entry over the host's region (its own bounds, or the outer host's when nested in an entry).
    @ViewBuilder private func layer(_ entry: HzOverlayEntry, anchor: CGRect, region: CGRect,
                                    regionGlobal: CGRect) -> some View {
        ZStack(alignment: .topLeading) {
            switch entry.modality {
            case .passive, .attached:
                EmptyView()
            case .dismissOnOutsideClick:
                Color.clear.contentShape(Rectangle())
                    .onTapGesture { entry.outsideClick() }
            case .scrim:
                theme.colors.scrim
                    .contentShape(Rectangle())
                    .onTapGesture { entry.outsideClick() }
                    .accessibilityHidden(true)
            }
            HzAnchoredLayout(anchor: anchor.offsetBy(dx: -region.minX, dy: -region.minY),
                             bounds: CGRect(origin: .zero, size: region.size), placement: entry.placement) {
                entry.content
                    .hzOverlayHost()
                    .environment(\.hzOverlayInheritedBounds, regionGlobal)
                    .environment(\.hzOverlayAnchorSize, anchor.size)
                    .environment(\.hzOverlayAvailableHeight, availableHeight(anchor, region, entry.placement))
            }
            .allowsHitTesting(entry.modality != .passive)
        }
        .frame(width: region.width, height: region.height, alignment: .topLeading)
        .offset(x: region.minX, y: region.minY)
    }

    private func availableHeight(_ anchor: CGRect, _ region: CGRect, _ placement: HzOverlayPlacement) -> CGFloat {
        let below = region.maxY - anchor.maxY, above = anchor.minY - region.minY
        return max(0, max(below, above) - placement.offset - placement.collisionPadding)
    }
}

/// Places its one child at its ideal size against `anchor` inside `bounds`.
struct HzAnchoredLayout: Layout {
    let anchor: CGRect
    let bounds: CGRect
    let placement: HzOverlayPlacement

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in rect: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let size = child.sizeThatFits(.unspecified)
        let origin = Self.origin(size: size, anchor: anchor, bounds: bounds, placement: placement)
        child.place(at: CGPoint(x: rect.minX + origin.x, y: rect.minY + origin.y), proposal: ProposedViewSize(size))
    }

    /// The top-leading corner of a `size` box placed per `placement` (Radix / floating-ui semantics: flip to the
    /// opposite side when it does not fit, then shift along the edge to stay `collisionPadding` inside).
    static func origin(size: CGSize, anchor: CGRect, bounds: CGRect, placement p: HzOverlayPlacement) -> CGPoint {
        let pad = p.collisionPadding
        let inner = bounds.insetBy(dx: pad, dy: pad)
        var x: CGFloat
        var y: CGFloat
        switch p.kind {
        case .centered:
            return CGPoint(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2)
        case .point(let point):
            x = anchor.minX + point.x
            y = anchor.minY + point.y
            if p.avoidCollisions {
                if x + size.width > inner.maxX { x = max(inner.minX, x - size.width) }
                if y + size.height > inner.maxY { y = max(inner.minY, y - size.height) }
            }
            return CGPoint(x: x, y: y)
        case .submenu:
            x = anchor.maxX + p.offset
            y = anchor.minY + p.alignOffset
            if p.avoidCollisions && x + size.width > inner.maxX { x = anchor.minX - p.offset - size.width }
            if p.avoidCollisions { y = min(max(y, inner.minY), max(inner.minY, inner.maxY - size.height)) }
            return CGPoint(x: x, y: y)
        case .anchored(let side, let align):
            var side = side
            func along(_ start: CGFloat, _ length: CGFloat, _ extent: CGFloat) -> CGFloat {
                switch align {
                case .start: return start + p.alignOffset
                case .center: return start + (length - extent) / 2 + p.alignOffset
                case .end: return start + length - extent - p.alignOffset
                }
            }
            if p.avoidCollisions {
                switch side {
                case .bottom where anchor.maxY + p.offset + size.height > inner.maxY
                    && anchor.minY - p.offset - size.height >= inner.minY: side = .top
                case .top where anchor.minY - p.offset - size.height < inner.minY
                    && anchor.maxY + p.offset + size.height <= inner.maxY: side = .bottom
                case .trailing where anchor.maxX + p.offset + size.width > inner.maxX
                    && anchor.minX - p.offset - size.width >= inner.minX: side = .leading
                case .leading where anchor.minX - p.offset - size.width < inner.minX
                    && anchor.maxX + p.offset + size.width <= inner.maxX: side = .trailing
                default: break
                }
            }
            switch side {
            case .bottom, .top:
                y = side == .bottom ? anchor.maxY + p.offset : anchor.minY - p.offset - size.height
                x = along(anchor.minX, anchor.width, size.width)
                if p.avoidCollisions { x = min(max(x, inner.minX), max(inner.minX, inner.maxX - size.width)) }
            case .leading, .trailing:
                x = side == .trailing ? anchor.maxX + p.offset : anchor.minX - p.offset - size.width
                y = along(anchor.minY, anchor.height, size.height)
                if p.avoidCollisions { y = min(max(y, inner.minY), max(inner.minY, inner.maxY - size.height)) }
            }
            return CGPoint(x: x, y: y)
        }
    }
}
#endif
