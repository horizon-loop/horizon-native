#if os(iOS)
import SwiftUI

public enum HzButtonVariant: Sendable, CaseIterable {
    case primary, secondary, ghost, danger, accent, ai
}

public enum HzButtonSize: Sendable {
    /// 52pt, 24 side padding, 600 16.
    case regular
    /// 36pt, 16 side padding, 600 14.
    case small
}

/// A pill button: primary (ink), secondary (raised), ghost, danger, accent, ai (gradient). Optional leading icon.
public struct HzButton: View {
    @Environment(\.hzMetrics) private var hz
    let title: String
    let variant: HzButtonVariant
    let size: HzButtonSize
    let icon: HzIcon?
    var fullWidth: Bool
    let action: () -> Void
    @Environment(\.hzTheme) private var theme

    public init(_ title: String, variant: HzButtonVariant = .primary, size: HzButtonSize = .regular,
                icon: HzIcon? = nil, fullWidth: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.variant = variant
        self.size = size
        self.icon = icon
        self.fullWidth = fullWidth
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: size == .regular ? 8 : 6) {
                if let icon {
                    HzIconView(icon, size: size == .regular ? hz.size.iconSmall : hz.size.iconXSmall)
                }
                Text(title)
                    .hzFont(size == .regular ? hz.type.headline : hz.type.buttonSmall)
                    .lineLimit(1)
            }
            .hzAuditTag("button.content")
            .foregroundStyle(foreground)
            // Full-width buttons share a bar with a sibling: 12 keeps long labels off the ends.
            .padding(.horizontal, fullWidth ? 12 : (size == .regular ? 24 : 16))
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .frame(height: size == .regular ? hz.size.button : hz.size.buttonSmall)
            .background { if let depth { HzDepthPaint(depth: depth, shape: Capsule()) } }
            .hzAuditTag("button", radius: hz.radius.pill)
        }
        .buttonStyle(HzPressStyle(shape: Capsule()))
    }

    private var depth: HzDepth? {
        switch variant {
        case .primary: return theme.depths.ink
        case .secondary: return theme.depths.raised
        case .ghost: return nil
        case .danger: return theme.depths.danger
        case .accent: return theme.depths.accent
        case .ai: return theme.depths.ai
        }
    }

    private var foreground: Color {
        switch variant {
        case .primary: return theme.colors.onInk
        case .secondary, .ghost: return theme.colors.fg
        case .danger, .accent, .ai: return theme.colors.accentFg
        }
    }
}

/// A 44pt round icon button: ghost, or raised when `isOn`. `variant` paints a filled circle instead (send).
public struct HzIconButton: View {
    @Environment(\.hzMetrics) private var hz
    let icon: HzIcon
    let label: String
    let isOn: Bool
    let fill: HzButtonVariant?
    let iconSize: CGFloat?
    let action: () -> Void
    @Environment(\.hzTheme) private var theme

    public init(_ icon: HzIcon, label: String, isOn: Bool = false, fill: HzButtonVariant? = nil,
                iconSize: CGFloat? = nil, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.isOn = isOn
        self.fill = fill
        self.iconSize = iconSize
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HzIconView(icon, size: iconSize)
                .foregroundStyle(fill.map { $0 == .secondary || $0 == .ghost ? theme.colors.fg : theme.colors.accentFg }
                    ?? theme.colors.fg)
                .frame(width: hz.size.iconButton, height: hz.size.iconButton)
                .background { if let depth { HzDepthPaint(depth: depth, shape: Circle()) } }
        }
        .buttonStyle(HzPressStyle(shape: Circle()))
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private var depth: HzDepth? {
        switch fill {
        case .ai: return theme.depths.ai
        case .accent: return theme.depths.accent
        case .primary: return theme.depths.ink
        case .danger: return theme.depths.danger
        case .secondary: return theme.depths.raised
        case .ghost, nil: return isOn ? theme.depths.raised : nil
        }
    }
}
#endif
