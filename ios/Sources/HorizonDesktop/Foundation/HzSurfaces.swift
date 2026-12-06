#if os(macOS)
import HorizonCore
import SwiftUI

typealias T = HzDesktopTokens

// The web's surface and tactile recipes (`tactile.css`, `utilities.css`) as modifiers. Every one paints with
// `hzBoxShadow`, so outer shadows never show through a translucent fill (CSS knocks them out under the box too).

/// The elevation scale: 0 flat (a hairline ring), 1 card, 2 raised, 3 popover, 4 dialog.
public enum HzElevation: Int, Sendable, CaseIterable {
    case flat = 0, card, raised, popover, dialog

    /// The surface colour of the level (`bg-hz-surface` / `raised` / `overlay` / `dialog`).
    public func fill(_ theme: HzDesktopTheme) -> Color {
        switch self {
        case .flat, .card: return theme.colors.surface
        case .raised: return theme.colors.raised
        case .popover: return theme.colors.overlay
        case .dialog: return theme.colors.dialog
        }
    }

    /// The level's shadow (`ring-1 ring-hz-line` for flat, `shadow-hz-1…4`).
    public func shadows(_ theme: HzDesktopTheme) -> [HzShadowLayer] {
        switch self {
        case .flat: return [theme.ring(theme.colors.line)]
        case .card: return theme.shadows.elevation1
        case .raised: return theme.shadows.elevation2
        case .popover: return theme.shadows.elevation3
        case .dialog: return theme.shadows.elevation4
        }
    }

    /// One level up, as an interactive card lifts on hover (4 stays 4).
    public var lifted: HzElevation { HzElevation(rawValue: min(rawValue + 1, 4)) ?? .dialog }
}

extension View {
    /// Paints a surface of `level` behind this view in `shape` (fill and shadow, no padding).
    public func hzSurface<S: InsettableShape>(_ level: HzElevation, in shape: S) -> some View {
        modifier(HzThemed { theme, content in
            content.hzBoxShadow(level.shadows(theme), fill: .color(level.fill(theme)), in: shape)
        })
    }

    /// Paints a surface of `level` behind this view with the card radius (12 at regular).
    public func hzSurface(_ level: HzElevation) -> some View {
        modifier(HzThemed { theme, hz, content in
            content.hzBoxShadow(level.shadows(theme), fill: .color(level.fill(theme)),
                                in: RoundedRectangle(cornerRadius: hz.radius.card))
        })
    }

    /// `hz-tray`: the raised tray gradient and shadow.
    public func hzTray<S: InsettableShape>(in shape: S) -> some View {
        modifier(HzThemed { theme, content in
            content.hzBoxShadow(theme.shadows.tray, fill: .gradient(theme.gradients.tray), in: shape)
        })
    }

    /// `hz-well`: the sunken well (rest look of choice controls, segmented tracks, search pills).
    public func hzWell<S: InsettableShape>(in shape: S) -> some View {
        modifier(HzThemed { theme, content in
            content.hzBoxShadow(theme.shadows.well, fill: .color(theme.colors.well), in: shape)
        })
    }

    /// `hz-key` (a keycap): rest gradient and shadow; hovered tints the face; `down` (pressed or toggled on) sinks:
    /// the key-down colour, the inner shadow and 1px lower.
    public func hzKeycap<S: InsettableShape>(hovered: Bool = false, down: Bool = false, in shape: S) -> some View {
        modifier(HzThemed { theme, content in
            content
                .hzBoxShadow(down ? theme.shadows.keyDown : theme.shadows.key,
                             fill: down ? .color(theme.colors.keyDown) : hovered ? theme.keyHoverFill : theme.keyFill,
                             in: shape)
                .offset(y: down ? 1 : 0)
        })
    }

    /// `bg-hz-key shadow-hz-key` without hover or press: the raised highlight of a list, tab strip or thumb.
    public func hzRaisedHighlight<S: InsettableShape>(in shape: S) -> some View {
        modifier(HzThemed { theme, content in
            content.hzBoxShadow(theme.shadows.key, fill: theme.keyFill, in: shape)
        })
    }

    /// The web's `hz-focus-ring`: a 2px focus-ring outline 1px outside `shape` (the outline follows the corners)
    /// while `visible`.
    public func hzFocusRing<S: InsettableShape>(_ visible: Bool, in shape: S) -> some View {
        modifier(HzThemed { theme, content in
            content.overlay {
                if visible {
                    shape.inset(by: -2).stroke(theme.colors.focusRing, lineWidth: 2).allowsHitTesting(false)
                }
            }
        })
    }
}

/// Reads the desktop theme (and the scale's metrics) for a modifier closure.
struct HzThemed<Output: View>: ViewModifier {
    let build: (HzDesktopTheme, HzDesktopMetrics, AnyView) -> Output
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopMetrics) private var hz

    init(_ build: @escaping (HzDesktopTheme, AnyView) -> Output) { self.build = { theme, _, content in build(theme, content) } }

    init(_ build: @escaping (HzDesktopTheme, HzDesktopMetrics, AnyView) -> Output) { self.build = build }

    func body(content: Content) -> some View { build(theme, hz, AnyView(content)) }
}

// MARK: Tactile parts

/// Raised tactile container for toolbars, action bars and palettes (web `Tray`): items in a row, `padding` sm 6 /
/// md the tray padding (8; small 4) on every side, gap 8, radius `key` (card 12), `tray` (16) or `full` (a pill).
/// Lengths are regular-scale points; the tray scales them with the UI scale.
public struct HzTray<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let padding: HzTrayPadding
    let radius: HzTrayRadius
    let spacing: CGFloat
    let content: Content

    public init(padding: HzTrayPadding = .md, radius: HzTrayRadius = .tray, spacing: CGFloat = HzDesktopTokens.Space.s8,
                @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.radius = radius
        self.spacing = spacing
        self.content = content()
    }

    var inset: CGFloat { padding == .sm ? hz(T.Space.s6) : hz.trayPad }

    public var body: some View {
        HStack(spacing: hz(spacing)) { content }
            .padding(inset)
            .hzTray(in: HzTrayShape(radius: radius, metrics: hz))
            .hzAuditTag("tray", radius: radius == .full ? .infinity : radius == .key ? hz.radius.card : hz.radius.tray)
    }
}

/// A tray's edge padding: `sm` 6, `md` the scale's tray padding (8; small 4).
public enum HzTrayPadding: Sendable, Equatable { case sm, md }

/// A tray's corners: `key` (the card radius 12), `tray` (16), `full` (a pill).
public enum HzTrayRadius: Sendable, Equatable { case key, tray, full }

/// The tray's outline for a `HzTrayRadius`, with the radii of `metrics`' scale.
public struct HzTrayShape: InsettableShape {
    let radius: HzTrayRadius
    let metrics: HzDesktopMetrics
    var insetAmount: CGFloat = 0

    public init(radius: HzTrayRadius, metrics: HzDesktopMetrics = .regular) {
        self.radius = radius
        self.metrics = metrics
    }

    public func path(in rect: CGRect) -> Path {
        let r: CGFloat
        switch radius {
        case .key: r = metrics.radius.card
        case .tray: r = metrics.radius.tray
        case .full: r = min(rect.width, rect.height) / 2 + insetAmount
        }
        return RoundedRectangle(cornerRadius: max(0, r - insetAmount), style: .circular)
            .path(in: rect.insetBy(dx: insetAmount, dy: insetAmount))
    }

    public func inset(by amount: CGFloat) -> HzTrayShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }
}

/// Separator between groups inside a tray (web `Groove`): vertical 1 × 18, horizontal full width × 1.
public struct HzGroove: View {
    public enum Orientation: Sendable { case vertical, horizontal }
    let orientation: Orientation
    let length: CGFloat
    @Environment(\.hzDesktopTheme) private var theme

    /// `length` is a vertical groove's height (web default h-[18px]; the title bar's is h-4, 16).
    public init(_ orientation: Orientation = .vertical, length: CGFloat = 18) {
        self.orientation = orientation
        self.length = length
    }

    public var body: some View {
        Group {
            if orientation == .vertical {
                Color.clear.frame(width: 1, height: length)
                    .hzBoxShadow([], fill: .gradient(theme.gradients.groove), in: Capsule())
            } else {
                Color.clear.frame(maxWidth: .infinity).frame(height: 1)
                    .hzBoxShadow([], fill: .gradient(theme.gradients.groove), in: Rectangle())
            }
        }
        .accessibilityHidden(true)
    }
}

/// Keyboard shortcut drawn as keycaps (web `Kbd`): each key mono xs, muted, on the keycap recipe with the chip
/// radius; `sm` 18 tall (4 sideways), `md` 26 (6), 2 apart.
public struct HzKbd: View {
    @Environment(\.hzDesktopMetrics) private var hz
    public enum Size: Sendable { case sm, md }
    let keys: [String]
    let size: Size
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ keys: [String], size: Size = .sm) {
        self.keys = keys
        self.size = size
    }

    public var body: some View {
        HStack(spacing: hz(T.Space.s2)) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                let height: CGFloat = hz(size == .sm ? 18 : 26)
                Text(key)
                    .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                    .foregroundStyle(theme.colors.fgMuted)
                    .padding(.horizontal, size == .sm ? hz(T.Space.s4) : hz(T.Space.s6))
                    .frame(minWidth: height, minHeight: height, maxHeight: height)
                    .hzBoxShadow(theme.shadows.key, fill: theme.keyFill,
                                 in: RoundedRectangle(cornerRadius: hz.radius.chip))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys.joined(separator: " "))
    }
}
#endif
