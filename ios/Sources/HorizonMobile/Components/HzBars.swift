#if os(iOS)
import SwiftUI

/// A 44pt nav bar: optional back button, centred title (+ subtitle), trailing icon buttons. Padding 0 8, gap 4.
public struct HzNavBar<Actions: View>: View {
    @Environment(\.hzMetrics) private var hz
    let title: String?
    let subtitle: String?
    let onBack: (() -> Void)?
    let actions: Actions
    @Environment(\.hzTheme) private var theme

    public init(_ title: String? = nil, subtitle: String? = nil, onBack: (() -> Void)? = nil,
                @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.subtitle = subtitle
        self.onBack = onBack
        self.actions = actions()
    }

    public var body: some View {
        HStack(spacing: hz(4)) {
            if let onBack {
                HzIconButton(.back, label: "Back", action: onBack)
            }
            VStack(spacing: 0) {
                if let title {
                    Text(title)
                        .hzFont(subtitle == nil ? hz.type.navTitle : hz.type.navTitleStacked)
                        .foregroundStyle(theme.colors.fg)
                        .accessibilityAddTraits(.isHeader)
                }
                if let subtitle {
                    Text(subtitle).hzFont(hz.type.navSubtitle).foregroundStyle(theme.colors.muted)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            actions
        }
        .padding(.horizontal, hz(8))
        .frame(height: hz.size.navBar)
    }
}

extension HzNavBar where Actions == EmptyView {
    public init(_ title: String? = nil, subtitle: String? = nil, onBack: (() -> Void)? = nil) {
        self.init(title, subtitle: subtitle, onBack: onBack) { EmptyView() }
    }
}

/// One tab of an `HzTabBar`.
public struct HzTabItem: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let icon: HzIcon
    public let badge: String?

    public init(_ title: String, icon: HzIcon, badge: String? = nil) {
        self.id = title
        self.title = title
        self.icon = icon
        self.badge = badge
    }
}

/// The floating tab bar: the screen's one raised tray (64 tall, pill, padding 6, gap 4); the selected tab is the
/// raised thumb (26 = 32 − 6). Place it 16 from the sides and 4 above the bottom safe area.
public struct HzTabBar: View {
    @Environment(\.hzMetrics) private var hz
    let items: [HzTabItem]
    @Binding var selection: Int
    @Environment(\.hzTheme) private var theme
    @Namespace private var thumb

    public init(_ items: [HzTabItem], selection: Binding<Int>) {
        self.items = items
        self._selection = selection
    }

    public var body: some View {
        HStack(spacing: hz.size.tabBarGap) {
            ForEach(items.indices, id: \.self) { i in tab(i) }
        }
        .padding(hz.size.tabBarPadding)
        .frame(height: hz.size.tabBar)
        .hzDepth(theme.depths.tray, in: Capsule())
        .hzAuditTag("tabbar", radius: hz.radius.pill)
    }

    private func tab(_ i: Int) -> some View {
        let item = items[i]
        let on = i == selection
        return Button {
            guard selection != i else { return }
            HzHaptics.selection()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.86)) { selection = i }
        } label: {
            VStack(spacing: hz(3)) {
                HzIconView(item.icon)
                Text(item.title).hzFont(hz.type.tab).lineLimit(1)
            }
            .foregroundStyle(on ? theme.colors.fg : theme.colors.muted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                if let badge = item.badge {
                    // Leading edge 2pt right of the tab's centre, bottom on the centre line (the design's offsets):
                    // hang it off a zero-size point at the centre.
                    Color.clear.frame(width: 0, height: 0).overlay(alignment: .bottomLeading) {
                        Text(badge)
                            .hzFont(hz.type.badge)
                            .foregroundStyle(theme.colors.accentFg)
                            .padding(.horizontal, hz(5))
                            .frame(minWidth: hz.size.badge)
                            .frame(height: hz.size.badge)
                            .background(Capsule().fill(theme.colors.risk))
                            .fixedSize()
                            .offset(x: hz(2))
                            .accessibilityLabel("\(badge) new")
                    }
                }
            }
            .background {
                if on {
                    HzDepthPaint(depth: theme.depths.raised, shape: Capsule())
                        .matchedGeometryEffect(id: "thumb", in: thumb)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(HzPressStyle(shape: Capsule(), tint: !on))
        .hzAuditTag("tabbar.tab.\(i)", radius: hz.radius.pill)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A floating pill tray message (min 52, padding 8 8 8 16, gap 12) with an optional icon and a ghost action.
public struct HzToast: View {
    @Environment(\.hzMetrics) private var hz
    let message: String
    let icon: HzIcon?
    let iconTone: HzTone
    let actionTitle: String?
    let action: () -> Void
    @Environment(\.hzTheme) private var theme

    public init(_ message: String, icon: HzIcon? = nil, iconTone: HzTone = .risk, actionTitle: String? = nil,
                action: @escaping () -> Void = {}) {
        self.message = message
        self.icon = icon
        self.iconTone = iconTone
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        HStack(spacing: hz(12)) {
            if let icon {
                HzIconView(icon, size: hz.size.iconSmall).foregroundStyle(theme.tone(iconTone).fg)
                    .hzAuditTag("toast.icon")
            }
            Text(message)
                .hzFont(hz.type.subheadStrong)
                .foregroundStyle(theme.colors.fg)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hzAuditTag("toast.text")
            if let actionTitle {
                HzButton(actionTitle, variant: .ghost, size: .small, action: action).hzAuditTag("toast.action")
            }
        }
        .padding(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 8))
        .frame(minHeight: hz.size.toast)
        .hzDepth(theme.depths.tray, in: Capsule())
        .hzAuditTag("toast", radius: hz.radius.pill)
        .accessibilityElement(children: .contain)
    }
}

/// The chat composer tray (60 tall, pill, padding 8, gap 4): attach, sunken pill field, send (ghost keys: the
/// field is the tray's one sunken element and nothing else in it is raised).
/// Uniform: 8 all round; keys are 44 circles (22 = 30 − 8).
public struct HzComposer: View {
    @Environment(\.hzMetrics) private var hz
    let placeholder: String
    let text: Binding<String>?
    let onAttach: () -> Void
    let onSend: () -> Void
    @Environment(\.hzTheme) private var theme

    public init(_ placeholder: String, text: Binding<String>? = nil, onAttach: @escaping () -> Void = {},
                onSend: @escaping () -> Void = {}) {
        self.placeholder = placeholder
        self.text = text
        self.onAttach = onAttach
        self.onSend = onSend
    }

    public var body: some View {
        HStack(spacing: hz(4)) {
            HzIconButton(.clip, label: "Attach", action: onAttach)
                .hzAuditTag("composer.attach", radius: hz.radius.pill)
            HzField(placeholder, text: text, shape: .pill)
                .hzAuditTag("composer.field", radius: hz.radius.pill)
            HzIconButton(.send, label: "Send", iconSize: hz.size.iconSmall, action: onSend)
                .hzAuditTag("composer.send", radius: hz.radius.pill)
        }
        .padding(hz.size.composerPadding)
        .frame(height: hz.size.composer)
        .hzDepth(theme.depths.tray, in: Capsule())
        .hzAuditTag("composer", radius: hz.radius.pill)
    }
}

/// The bottom action bar of a pushed screen (68 tall, pill, padding 8, gap 8): two full-width buttons,
/// secondary then primary (26 = 34 − 8).
public struct HzActionBar: View {
    @Environment(\.hzMetrics) private var hz
    let secondary: HzButton
    let primary: HzButton
    @Environment(\.hzTheme) private var theme

    public init(secondary: HzButton, primary: HzButton) {
        var secondary = secondary, primary = primary
        secondary.fullWidth = true
        primary.fullWidth = true
        self.secondary = secondary
        self.primary = primary
    }

    public var body: some View {
        HStack(spacing: hz(8)) {
            secondary.hzAuditTag("actionbar.item.0", radius: hz.radius.pill)
            primary.hzAuditTag("actionbar.item.1", radius: hz.radius.pill)
        }
        .padding(hz.size.actionBarPadding)
        .frame(height: hz.size.actionBar)
        .hzDepth(theme.depths.tray, in: Capsule())
        .hzAuditTag("actionbar", radius: hz.radius.pill)
    }
}
#endif
