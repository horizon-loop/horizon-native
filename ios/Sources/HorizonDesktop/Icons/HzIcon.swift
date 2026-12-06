#if os(macOS)
import HorizonCore
import SwiftUI

extension HzIcon {
    /// The icon's outline in a 24×24 box.
    public var cgPath: CGPath { HzIconCache.shared.path(for: self) }
}

private final class HzIconCache: @unchecked Sendable {
    static let shared = HzIconCache()
    private let lock = NSLock()
    private var paths: [HzIcon: CGPath] = [:]

    func path(for icon: HzIcon) -> CGPath {
        lock.lock()
        defer { lock.unlock() }
        if let path = paths[icon] { return path }
        let path = CGMutablePath()
        for element in icon.elements { HzSVGPath.parse(element, into: path) }
        paths[icon] = path
        return path
    }
}

/// An icon outline in a 24×24 viewBox scaled to the shape's rect.
public struct HzIconShape: Shape {
    public let icon: HzIcon

    public init(_ icon: HzIcon) { self.icon = icon }

    public func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale)
        return Path(icon.cgPath).applying(transform)
    }
}

/// A Lucide icon stroked in the current foreground style, as the web's `Icons.*`: `size` square, stroke 1.6 in
/// viewBox units (scaled with the icon, `absoluteStrokeWidth` off), round caps and joins.
public struct HzIconView: View {
    let icon: HzIcon
    let size: CGFloat
    let strokeWidth: CGFloat
    @Environment(\.hzDesktopMetrics) private var hz

    /// `size` defaults to the web's 16 (regular points: the icon box follows the UI scale); `strokeWidth` is in
    /// viewBox units (web default 1.6).
    public init(_ icon: HzIcon, size: CGFloat = 16, strokeWidth: CGFloat = 1.6) {
        self.icon = icon
        self.size = size
        self.strokeWidth = strokeWidth
    }

    public var body: some View {
        let size = hz(self.size)
        return HzPointSnap {
            HzIconShape(icon)
                .stroke(style: StrokeStyle(lineWidth: strokeWidth * size / 24, lineCap: .round, lineJoin: .round))
                .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }
}

/// Draws its child at its own size with the origin rounded to whole points, as Chrome paints an inline SVG (an
/// icon centred at 7.5 lands on 8).
struct HzPointSnap: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.minX.rounded(), y: bounds.minY.rounded()),
                              proposal: ProposedViewSize(bounds.size))
    }
}
#endif
