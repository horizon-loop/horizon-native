#if os(macOS)
import HorizonCore
import SwiftUI

/// One step of an `HzBreadcrumbs` path (web `BreadcrumbItem`): a label, an optional 14pt icon, an optional action.
public struct HzBreadcrumbItem: Identifiable {
    public let id: String
    public let label: String
    public let icon: HzIcon?
    public let action: (() -> Void)?

    public init(_ label: String, id: String? = nil, icon: HzIcon? = nil, action: (() -> Void)? = nil) {
        self.id = id ?? label
        self.label = label
        self.icon = icon
        self.action = action
    }
}

/// The path to the current location (web `Breadcrumbs`): crumbs 24 tall, 6 sideways, 6 between icon and label,
/// after 14pt subtle chevrons, 2 apart. Crumbs with an action are buttons (muted, tinting on hover); `md` shows the
/// last crumb (the current page) medium in the foreground, `sm` keeps every crumb in one muted style. Paths longer
/// than `maxItems` fold their middle into a "More path segments" menu, keeping the first crumb and the last
/// `maxItems − 2`.
public struct HzBreadcrumbs: View {
    @Environment(\.hzDesktopMetrics) private var hz
    public enum Size: String, Sendable, CaseIterable { case sm, md }

    let items: [HzBreadcrumbItem]
    let maxItems: Int
    let size: Size
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ items: [HzBreadcrumbItem], maxItems: Int = 4, size: Size = .md) {
        self.items = items
        self.maxItems = maxItems
        self.size = size
    }

    private enum Slot { case item(HzBreadcrumbItem, last: Bool), more([HzBreadcrumbItem]) }

    private var slots: [Slot] {
        let tail = max(1, maxItems - 2)
        guard items.count > maxItems && items.count > tail + 1 else {
            return items.enumerated().map { .item($0.element, last: $0.offset == items.count - 1) }
        }
        return [.item(items[0], last: false), .more(Array(items[1..<(items.count - tail)]))]
            + items.suffix(tail).enumerated().map { .item($0.element, last: $0.offset == tail - 1) }
    }

    public var body: some View {
        HStack(spacing: hz(T.Space.s2)) {
            ForEach(Array(slots.enumerated()), id: \.offset) { index, slot in
                if index > 0 {
                    HzIconView(.chevronRight, size: 14).foregroundStyle(theme.colors.fgSubtle)
                }
                switch slot {
                case let .item(item, last): crumb(item, last: last)
                case let .more(hidden):
                    HzDropdownMenu(items: hidden.map { item in
                        .item(item.id, item.label, icon: item.icon) { item.action?() }
                    }) { toggle in
                        HzIconButton(.moreHorizontal, label: "More path segments", size: .sm, tooltip: false,
                                     action: toggle)
                    }
                }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Breadcrumb")
    }

    @ViewBuilder private func crumb(_ item: HzBreadcrumbItem, last: Bool) -> some View {
        let style = HzDesktopTextStyle(size == .sm ? hz.type.sm : hz.type.base,
                                       weight: last && size == .md ? T.Typography.Weight.medium
                                           : T.Typography.Weight.regular)
        let iconWidth: CGFloat = item.icon == nil ? 0 : 14 + hz(T.Space.s6)
        let fits = style.width(of: item.label) + iconWidth + 2 * hz(T.Space.s6) <= 192 // web: max-w-48
        let content = HStack(spacing: hz(T.Space.s6)) {
            if let icon = item.icon { HzIconView(icon, size: 14) }
            if fits {
                HzLabel(item.label, style)
            } else {
                Text(item.label).hzFont(style).lineLimit(1).truncationMode(.tail)
            }
        }
        .padding(.horizontal, hz(T.Space.s6))
        .frame(maxWidth: fits ? nil : hz(192))
        .frame(height: hz(24))
        if last {
            content
                .foregroundStyle(size == .sm ? theme.colors.fgMuted : theme.colors.fg)
                .accessibilityAddTraits(.isStaticText)
                .accessibilityValue("current page")
        } else if let action = item.action {
            HzPressable(action: action) { interaction in
                content
                    .foregroundStyle(interaction.isHovered ? theme.colors.fg : theme.colors.fgMuted)
                    .background(RoundedRectangle(cornerRadius: hz.radius.chip)
                        .fill(interaction.isHovered ? theme.colors.hover2 : .clear))
                    .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.chip))
            }
            .accessibilityLabel(item.label)
        } else {
            content.foregroundStyle(theme.colors.fgMuted)
        }
    }
}
#endif
