#if os(iOS)
import HorizonCore
import SwiftUI

/// The resolved Horizon theme: colours and depth recipes for dark or light.
public struct HzTheme: Sendable {
    public let isDark: Bool
    public let colors: HzColors
    public let depths: HzDepths

    public static let dark = HzTheme(isDark: true, colors: HzTokens.darkColors, depths: HzTokens.darkDepths)
    public static let light = HzTheme(isDark: false, colors: HzTokens.lightColors, depths: HzTokens.lightDepths)

    public static func of(_ scheme: ColorScheme) -> HzTheme { scheme == .dark ? .dark : .light }

    /// The flat colour of the sunken fill (progress tracks, wells without the recipe's shadows).
    public var sunkenFill: Color { depths.sunken.fill[0] }
}

private struct HzThemeKey: EnvironmentKey {
    static let defaultValue = HzTheme.dark
}

extension EnvironmentValues {
    public var hzTheme: HzTheme {
        get { self[HzThemeKey.self] }
        set { self[HzThemeKey.self] = newValue }
    }
}

extension View {
    /// Pins the Horizon theme (and the matching colour scheme) for this subtree.
    public func hzTheme(_ theme: HzTheme) -> some View {
        environment(\.hzTheme, theme).environment(\.colorScheme, theme.isDark ? .dark : .light)
    }

    /// Follows the system colour scheme: dark → `HzTheme.dark`, light → `HzTheme.light`.
    public func hzAutomaticTheme() -> some View { modifier(HzAutomaticTheme()) }
}

private struct HzAutomaticTheme: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View { content.environment(\.hzTheme, .of(scheme)) }
}

extension HzDepth {
    /// The same recipe painted with another fill (e.g. the knob colour on the raised shadow).
    public func withFill(_ colors: [Color], stops: [CGFloat]? = nil, horizontal: Bool = false) -> HzDepth {
        HzDepth(fill: colors, stops: stops ?? HzDepth.evenStops(colors.count), horizontal: horizontal, ring: ring,
                innerRing: innerRing, litEdge: litEdge, inner: inner, drops: drops)
    }

    /// This recipe's shadows with `other`'s fill (e.g. the raised fill on the flat card shadow).
    public func withFill(of other: HzDepth) -> HzDepth {
        withFill(other.fill, stops: other.stops, horizontal: other.horizontal)
    }

    /// Only the fill, no rings, edges or shadows.
    public var fillOnly: HzDepth {
        HzDepth(fill: fill, stops: stops, horizontal: horizontal, ring: nil, innerRing: nil, litEdge: nil, inner: [],
                drops: [])
    }

    static func evenStops(_ n: Int) -> [CGFloat] {
        n <= 1 ? [0] : (0..<n).map { CGFloat($0) / CGFloat(n - 1) }
    }
}

/// The geometry of one UI scale (`HzScale`, web `HorizonProvider scale`) on the phone tokens: spacing, sizes (touch
/// targets never below `minTarget`), radii and type. Views read it from the environment (`hzMetrics`) and size their
/// own lengths with it (`hz(8)`); colours, depth and motion are the same at every scale.
public struct HzMetrics: Sendable {
    public let scale: HzScale
    public let tokens: HzScaleTokens

    public static let small = HzMetrics(scale: .small, tokens: HzTokens.Scale.small)
    public static let regular = HzMetrics(scale: .regular, tokens: HzTokens.Scale.regular)
    public static let large = HzMetrics(scale: .large, tokens: HzTokens.Scale.large)

    public static func of(_ scale: HzScale) -> HzMetrics {
        switch scale {
        case .small: return .small
        case .regular: return .regular
        case .large: return .large
        }
    }

    /// The spacing unit over regular's (0.875, 1, 1.125).
    public var unit: CGFloat { tokens.unit }
    public var space: HzSpaceSet { tokens.space }
    public var size: HzSizeSet { tokens.size }
    public var radius: HzRadiusSet { tokens.radius }
    public var type: HzTypeSet { tokens.type }

    /// A regular-scale length (a padding, gap or fixed size) at this scale: times `unit`, to the whole point.
    public func callAsFunction(_ length: CGFloat) -> CGFloat {
        scale == .regular ? length : (length * unit).rounded()
    }
}

private struct HzScaleKey: EnvironmentKey {
    static let defaultValue = HzScale.regular
}

extension EnvironmentValues {
    /// The UI scale (`hzScale(_:)`; regular by default).
    public var hzScale: HzScale {
        get { self[HzScaleKey.self] }
        set { self[HzScaleKey.self] = newValue }
    }

    /// The geometry of the current scale.
    public var hzMetrics: HzMetrics { .of(hzScale) }
}

extension View {
    /// Sets the UI scale for this subtree (regular is the default).
    public func hzScale(_ scale: HzScale) -> some View { environment(\.hzScale, scale) }
}
#endif
