#if os(macOS)
import HorizonCore
import SwiftUI

/// Inner padding of a card (web `padding`): none 0, sm 12, md 16, lg 24.
public enum HzCardPadding: String, Sendable, CaseIterable {
    case none, sm, md, lg

    var value: CGFloat {
        switch self {
        case .none: return 0
        case .sm: return T.Space.s12
        case .md: return T.Space.s16
        case .lg: return T.Space.s24
        }
    }
}

/// A surface that groups related content (web `Card`): elevation 0 (a hairline ring) to 4, card radius, children 12
/// apart; an optional header slot, a title row (title md semibold, description sm muted, actions on the right), the
/// content, and a footer under a hairline. `interactive` cards lift one level and 1px on hover, sink back while
/// pressed, take keyboard focus (focus ring) and run `action` on click, Return or Space; `.disabled()` dims them.
public struct HzCard<Content: View, Actions: View, Header: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let title: String?
    let description: String?
    let elevation: HzElevation
    let interactive: Bool
    let state: HzControlState?
    let padding: HzCardPadding
    let footer: String?
    let action: () -> Void
    let content: Content
    let actions: Actions
    let header: Header

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    public init(title: String? = nil, description: String? = nil, elevation: HzElevation = .card,
                interactive: Bool = false, state: HzControlState? = nil, padding: HzCardPadding = .md,
                footer: String? = nil, action: @escaping () -> Void = {},
                @ViewBuilder content: () -> Content,
                @ViewBuilder actions: () -> Actions = { EmptyView() },
                @ViewBuilder header: () -> Header = { EmptyView() }) {
        self.title = title
        self.description = description
        self.elevation = elevation
        self.interactive = interactive
        self.state = state
        self.padding = padding
        self.footer = footer
        self.action = action
        self.content = content()
        self.actions = actions()
        self.header = header()
    }

    private var hasActions: Bool { Actions.self != EmptyView.self }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: hz.radius.card) }

    public var body: some View {
        if interactive {
            HzPressable(state: state, cursor: .pointer, action: action) { interaction in
                card(interaction)
            }
            .accessibilityLabel(title ?? "")
        } else {
            card(HzInteraction())
        }
    }

    private func card(_ interaction: HzInteraction) -> some View {
        let lifted = interactive && interaction.isEnabled && interaction.isHovered && !interaction.isPressed
        let level = lifted ? elevation.lifted : elevation
        let shadows = lifted && elevation == .flat ? theme.shadows.elevation1 : level.shadows(theme)
        return VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            if Header.self != EmptyView.self { header }
            if title != nil || description != nil || hasActions {
                HStack(alignment: .top, spacing: hz(T.Space.s12)) {
                    VStack(alignment: .leading, spacing: 0) {
                        if let title {
                            Text(title).lineLimit(1)
                                .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                                .foregroundStyle(theme.colors.fg)
                        }
                        if let description {
                            Text(description).lineLimit(1)
                                .hzFont(HzDesktopTextStyle(hz.type.sm))
                                .foregroundStyle(theme.colors.fgMuted)
                        }
                    }
                    Spacer(minLength: 0)
                    if hasActions {
                        HStack(spacing: hz(T.Space.s4)) { actions }.fixedSize()
                    }
                }
                .hzAuditTag("card.title")
            }
            content.frame(maxWidth: .infinity, alignment: .leading).hzAuditTag("card.content")
            if let footer {
                Text(footer).lineLimit(1)
                    .hzFont(HzDesktopTextStyle(hz.type.sm))
                    .foregroundStyle(theme.colors.fgMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, padding == .lg ? hz(T.Space.s16) : hz(T.Space.s12))
                    .padding(.bottom, padding == .none ? hz(T.Space.s16) : 0)
                    .padding(.horizontal, padding == .none ? hz(T.Space.s16) : hz(padding.value))
                    .overlay(alignment: .top) { theme.colors.line.frame(height: 1) }
                    .padding(.horizontal, -hz(padding.value))
                    .padding(.top, hz(T.Space.s4))
            }
        }
        .padding(hz(padding.value))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .hzBoxShadow(shadows, fill: .color(level.fill(theme)), in: shape)
        .hzAuditTag("card", radius: hz.radius.card)
        .opacity(interactive && interaction.isPressed ? 0.9 : 1)
        .offset(y: lifted ? -1 : 0)
        .hzFocusRing(interactive && interaction.isFocused, in: shape)
        .hzDisabledLook(interactive && !isEnabled)
        .animation(.easeOut(duration: 0.15), value: interaction)
    }
}
#endif
