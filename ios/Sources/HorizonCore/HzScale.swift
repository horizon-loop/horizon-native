import Foundation

/// The whole-UI size (web `HorizonProvider scale`, after macOS control sizes). `regular` is the default; `small` and
/// `large` change geometry only: spacing, control and row heights, radii and some type steps. Colours, depth and
/// motion are the same at every scale.
public enum HzScale: String, Sendable, CaseIterable {
    case small, regular, large
}
