#if os(macOS)
import HorizonCore
import SwiftUI

/// The resolved desktop theme: colours, shadow recipes and gradients for light or dark.
public struct HzDesktopTheme: Sendable {
    public let isDark: Bool
    public let colors: HzDesktopColors
    public let shadows: HzDesktopShadows
    public let gradients: HzDesktopGradients

    public static let light = HzDesktopTheme(isDark: false, colors: HzDesktopTokens.Color.light,
                                             shadows: HzDesktopTokens.Depth.light,
                                             gradients: HzDesktopTokens.Gradient.light)
    public static let dark = HzDesktopTheme(isDark: true, colors: HzDesktopTokens.Color.dark,
                                            shadows: HzDesktopTokens.Depth.dark,
                                            gradients: HzDesktopTokens.Gradient.dark)

    public static func of(_ scheme: ColorScheme) -> HzDesktopTheme { scheme == .dark ? .dark : .light }

    /// `light` or `dark`, as in file names and the web's theme attribute.
    public var name: String { isDark ? "dark" : "light" }
}

private struct HzDesktopThemeKey: EnvironmentKey {
    static let defaultValue = HzDesktopTheme.light
}

extension EnvironmentValues {
    public var hzDesktopTheme: HzDesktopTheme {
        get { self[HzDesktopThemeKey.self] }
        set { self[HzDesktopThemeKey.self] = newValue }
    }
}

extension View {
    /// Pins the desktop theme (and the matching colour scheme) for this subtree.
    public func hzDesktopTheme(_ theme: HzDesktopTheme) -> some View {
        environment(\.hzDesktopTheme, theme).environment(\.colorScheme, theme.isDark ? .dark : .light)
    }

    /// Follows the system colour scheme: dark → `HzDesktopTheme.dark`, light → `HzDesktopTheme.light`.
    public func hzDesktopAutomaticTheme() -> some View { modifier(HzDesktopAutomaticTheme()) }
}

private struct HzDesktopAutomaticTheme: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View { content.environment(\.hzDesktopTheme, .of(scheme)) }
}

/// The web's two densities: `comfortable` (the default; controls 26 / 30 / 36) and `compact` (24 / 26 / 32).
public enum HzDesktopDensity: String, Sendable, CaseIterable {
    case comfortable, compact
}

/// Control and row heights for one density and scale (`HzDesktopTokens.Scale.*.size` / `.sizeCompact`).
public struct HzDesktopSizes: Sendable, Equatable {
    public let controlSm, controlMd, controlLg, field, fieldLg, keySm, key, row, listRow, paletteRow: CGFloat

    init(_ h: HzDesktopHeights) {
        controlSm = h.controlSm
        controlMd = h.controlMd
        controlLg = h.controlLg
        field = h.field
        fieldLg = h.fieldLg
        keySm = h.keySm
        key = h.key
        row = h.row
        listRow = h.listRow
        paletteRow = h.paletteRow
    }

    /// Regular scale, comfortable density.
    public static let comfortable = HzDesktopSizes(HzDesktopTokens.Scale.regular.size)
    /// Regular scale, compact density.
    public static let compact = HzDesktopSizes(HzDesktopTokens.Scale.regular.sizeCompact)

    private static let table: [HzScale: (comfortable: HzDesktopSizes, compact: HzDesktopSizes)] = Dictionary(
        uniqueKeysWithValues: HzScale.allCases.map { scale in
            let tokens = HzDesktopMetrics.of(scale).tokens
            return (scale, (HzDesktopSizes(tokens.size), HzDesktopSizes(tokens.sizeCompact)))
        })

    /// The heights of a density at a scale.
    public static func of(_ density: HzDesktopDensity, scale: HzScale = .regular) -> HzDesktopSizes {
        let sizes = table[scale]!
        return density == .compact ? sizes.compact : sizes.comfortable
    }

    /// The control height for a control size.
    public func control(_ size: HzControlSize) -> CGFloat {
        switch size {
        case .sm: return controlSm
        case .md: return controlMd
        case .lg: return controlLg
        }
    }
}

/// The geometry of one UI scale (`HzScale`, web `HorizonProvider scale`): its spacing unit, radii, type steps and tray
/// padding. Views read it from the environment (`hzDesktopMetrics`) and size every padding, gap, margin, icon box
/// and fixed length with it (`hz(8)`); colours, shadows and motion are the same at every scale.
public struct HzDesktopMetrics: Sendable, Equatable {
    public let scale: HzScale
    public let tokens: HzDesktopScaleTokens

    public static let small = HzDesktopMetrics(scale: .small, tokens: HzDesktopTokens.Scale.small)
    public static let regular = HzDesktopMetrics(scale: .regular, tokens: HzDesktopTokens.Scale.regular)
    public static let large = HzDesktopMetrics(scale: .large, tokens: HzDesktopTokens.Scale.large)

    public static func of(_ scale: HzScale) -> HzDesktopMetrics {
        switch scale {
        case .small: return .small
        case .regular: return .regular
        case .large: return .large
        }
    }

    /// The spacing unit over regular's (web `--spacing`: 3.5px, 4px, 4.5px).
    public var unit: CGFloat { tokens.unit }
    /// Corner radii (web `rounded-hz-*`).
    public var radius: HzDesktopRadii { tokens.radius }
    /// Type steps (web `text-hz-*`).
    public var type: HzDesktopTypeSteps { tokens.type }
    /// Tray and menu padding (web `p-hz-tray-pad`).
    public var trayPad: CGFloat { tokens.trayPad }

    /// A regular-scale length (a padding, gap, margin, icon box or fixed size; the web's multiples of `--spacing`)
    /// at this scale: times `unit`, to the half point. Regular returns it unchanged.
    public func callAsFunction(_ length: CGFloat) -> CGFloat {
        scale == .regular ? length : (length * unit * 2).rounded() / 2
    }

    /// `style` with its type step at this scale, when it is on a regular step (`HzDesktopTokens.Typography`); other
    /// sizes are kept.
    public func callAsFunction(_ style: HzDesktopTextStyle) -> HzDesktopTextStyle {
        guard scale != .regular,
              let step = HzDesktopTokens.Scale.regular.type.all.firstIndex(where: {
                  $0.1.size == style.size && $0.1.lineHeight == style.lineHeight
              }) else { return style }
        let to = type.all[step].1
        return HzDesktopTextStyle(family: style.family, size: to.size, lineHeight: to.lineHeight, weight: style.weight,
                                  tracking: style.tracking, uppercase: style.uppercase)
    }
}

private struct HzDesktopDensityKey: EnvironmentKey {
    static let defaultValue = HzDesktopDensity.comfortable
}

private struct HzDesktopScaleKey: EnvironmentKey {
    static let defaultValue = HzScale.regular
}

extension EnvironmentValues {
    /// The density (`hzDesktopDensity(_:)`; comfortable by default).
    public var hzDesktopDensity: HzDesktopDensity {
        get { self[HzDesktopDensityKey.self] }
        set { self[HzDesktopDensityKey.self] = newValue }
    }

    /// The UI scale (`hzDesktopScale(_:)`; regular by default).
    public var hzDesktopScale: HzScale {
        get { self[HzDesktopScaleKey.self] }
        set { self[HzDesktopScaleKey.self] = newValue }
    }

    /// The control heights of the current density and scale.
    public var hzDesktopSizes: HzDesktopSizes { .of(hzDesktopDensity, scale: hzDesktopScale) }

    /// The geometry of the current scale.
    public var hzDesktopMetrics: HzDesktopMetrics { .of(hzDesktopScale) }
}

extension View {
    /// Sets the density for this subtree (comfortable is the default).
    public func hzDesktopDensity(_ density: HzDesktopDensity) -> some View {
        environment(\.hzDesktopDensity, density)
    }

    /// Sets the UI scale for this subtree (regular is the default; overlays it presents keep it).
    public func hzDesktopScale(_ scale: HzScale) -> some View {
        environment(\.hzDesktopScale, scale)
    }
}
#endif
