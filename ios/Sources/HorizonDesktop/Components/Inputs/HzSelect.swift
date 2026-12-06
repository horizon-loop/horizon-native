#if os(macOS)
import HorizonCore
import SwiftUI

/// One choice of a `HzSelect` (web `SelectOption`): its value, label, optional icon (16, subtle), description
/// (sm, subtle, after the label), disabled, and group (options of a group follow its caps label; ungrouped first).
public struct HzSelectOption: Identifiable, Hashable, Sendable {
    public let value: String
    public let label: String
    public let icon: HzIcon?
    public let description: String?
    public let isDisabled: Bool
    public let group: String?

    public var id: String { value }

    public init(_ value: String, label: String, icon: HzIcon? = nil, description: String? = nil,
                isDisabled: Bool = false, group: String? = nil) {
        self.value = value
        self.label = label
        self.icon = icon
        self.description = description
        self.isDisabled = isDisabled
        self.group = group
    }
}

/// Single choice from a list (web `Select`): the trigger is a field well (like `HzTextField`) showing the chosen
/// label or the placeholder (subtle) and a 16 chevron; the list opens 6 below in a raised tray (`hz-tray`, tray
/// radius, 8 inside) at least as wide as the trigger, with 36 rows (10 sideways, icon, label, description, a 14 check
/// on the chosen one) whose highlight is a raised keycap.
///
/// Keyboard (Radix): on the trigger Space, Return or the arrows open the list and letters pick by typeahead; in the
/// list the arrows, Home and End move the highlight over enabled rows, Return or Space choose, letters jump by
/// typeahead, Escape closes and focus returns to the trigger. Reads validation from `HzFormField`; disabled through
/// `.disabled(_:)`. `isPresented` controls the list from outside (mocks pin it open).
public struct HzSelect: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let options: [HzSelectOption]
    @Binding var selection: String
    let placeholder: String
    let size: HzControlSize
    let state: HzControlState?
    let validation: HzValidation?
    let external: Binding<Bool>?
    let label: String?

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzFieldValidation) private var formValidation
    @Environment(\.isEnabled) private var enabled
    @State private var open = false
    @State private var hovered = false
    @State private var highlighted: String?
    @State private var typeahead = HzTypeahead()
    @State private var overlayID = UUID().uuidString
    @FocusState private var triggerFocused: Bool

    public init(_ options: [HzSelectOption], selection: Binding<String>, placeholder: String = "",
                size: HzControlSize = .md, state: HzControlState? = nil, validation: HzValidation? = nil,
                isPresented: Binding<Bool>? = nil, accessibilityLabel: String? = nil) {
        self.options = options
        self._selection = selection
        self.placeholder = placeholder
        self.size = size
        self.state = state
        self.validation = validation
        self.external = isPresented
        self.label = accessibilityLabel
    }

    private var isOpen: Binding<Bool> {
        Binding(get: { external?.wrappedValue ?? open },
                set: { value in
                    if let external { external.wrappedValue = value } else { open = value }
                    if !value { highlighted = nil }
                })
    }

    private var current: HzSelectOption? { options.first { $0.value == selection } }

    public var body: some View {
        let interaction = HzInteraction(isHovered: enabled && hovered, isFocused: enabled && triggerFocused,
                                        isEnabled: enabled).forcing(state)
        HzFieldWell(size: size, interaction: interaction, validation: validation ?? formValidation) {
            Text(current?.label ?? placeholder)
                .hzFont(HzDesktopTextStyle(hz.type.md))
                .foregroundStyle(current == nil ? theme.colors.fgSubtle : theme.colors.fg)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hzAuditTag("select.value")
            HzIconView(.chevronDown, size: 16)
                .foregroundStyle(theme.colors.fgSubtle)
                .hzAuditTag("select.chevron")
        }
        .hzAuditTag("select", radius: hz.radius.field)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .hzCursor(enabled ? .arrow : .notAllowed)
        .onTapGesture { if enabled { isOpen.wrappedValue.toggle() } }
        .focusable(enabled, interactions: .activate)
        .focused($triggerFocused)
        .hzFocusScopeItem($triggerFocused, isField: true)
        .focusEffectDisabled()
        .onKeyPress(keys: [.space, .return, .downArrow, .upArrow]) { _ in
            guard enabled, !isOpen.wrappedValue else { return .ignored }
            highlighted = current?.isDisabled == false ? current?.value : options.first { !$0.isDisabled }?.value
            isOpen.wrappedValue = true
            return .handled
        }
        .onKeyPress(phases: .down) { press in
            guard enabled, !isOpen.wrappedValue, Self.isTypeahead(press) else { return .ignored }
            if let match = typeahead.match(press.characters, in: options, after: selection) { selection = match }
            return .handled
        }
        .hzOverlay(id: "select:\(overlayID)", isPresented: isOpen, placement: .anchored(.bottom, align: .start)) {
            HzSelectList(options: options, selection: selection, highlighted: $highlighted, pick: { value in
                selection = value
                isOpen.wrappedValue = false
                triggerFocused = true
            }, close: {
                isOpen.wrappedValue = false
                triggerFocused = true
            })
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(label ?? placeholder)
        .accessibilityValue(current?.label ?? "")
        .accessibilityAction { if enabled { isOpen.wrappedValue.toggle() } }
    }

    static func isTypeahead(_ press: KeyPress) -> Bool {
        press.modifiers.isDisjoint(with: [.command, .control, .option])
            && press.characters.count == 1
            && press.characters.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) }
    }
}

/// The open list of a select: a raised tray of option rows and group labels.
struct HzSelectList: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let options: [HzSelectOption]
    let selection: String
    @Binding var highlighted: String?
    let pick: (String) -> Void
    let close: () -> Void

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzOverlayAnchorSize) private var anchorSize
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzOverlayAvailableHeight) private var availableHeight
    @State private var typeahead = HzTypeahead()
    @FocusState private var focused: Bool

    /// Ungrouped options first, then each group in first-seen order.
    private var groups: [(name: String?, options: [HzSelectOption])] {
        var out: [(name: String?, options: [HzSelectOption])] = []
        for option in options {
            if let i = out.firstIndex(where: { $0.name == option.group }) {
                out[i].options.append(option)
            } else {
                out.append((option.group, [option]))
            }
        }
        return out.filter { $0.name == nil } + out.filter { $0.name != nil }
    }

    private var ordered: [HzSelectOption] { groups.flatMap(\.options) }

    /// The list's natural height: rows, group labels (caps line + 8 + 4) and the tray's 8 on each side.
    private var naturalHeight: CGFloat {
        let labels = groups.filter { $0.name != nil }.count
        return CGFloat(options.count) * sizes.listRow + CGFloat(labels) * (hz.type.xs.lineHeight + 12) + 16
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                if let name = group.name {
                    Text(name)
                        .hzFont(.caps(hz.type.xs))
                        .foregroundStyle(theme.colors.fgSubtle)
                        .padding(.horizontal, hz(T.Space.s10))
                        .padding(.top, hz(T.Space.s8))
                        .padding(.bottom, hz(T.Space.s4))
                        .accessibilityAddTraits(.isHeader)
                }
                ForEach(group.options) { option in row(option).id(option.value) }
            }
        }
        .hzAuditTag("select.list.content")
    }

    var body: some View {
        HzMinWidthLayout(minWidth: anchorSize.width) {
            if naturalHeight > availableHeight {
                // web: max-h = the available height; the list scrolls and the highlight stays in view.
                ScrollViewReader { proxy in
                    ScrollView(.vertical) { rows }
                        .fixedSize(horizontal: true, vertical: false)
                        .scrollIndicators(.automatic)
                        .frame(height: max(sizes.listRow, availableHeight - 16))
                        .onAppear { proxy.scrollTo(highlighted ?? selection, anchor: .center) }
                        .onChange(of: highlighted) { _, value in
                            if let value { proxy.scrollTo(value) }
                        }
                }
                .padding(hz(T.Space.s8))
            } else {
                rows.padding(hz(T.Space.s8))
            }
        }
        .hzTray(in: RoundedRectangle(cornerRadius: hz.radius.tray))
        .hzAuditTag("select.list", radius: hz.radius.tray)
        .focusable(interactions: .edit)
        .focused($focused)
        .focusEffectDisabled()
        .onAppear { focused = true }
        .onKeyPress(keys: [.downArrow, .upArrow, .home, .end, .return, .space, .tab]) { press in
            handle(press.key)
        }
        .onKeyPress(phases: .down) { press in
            guard HzSelect.isTypeahead(press) else { return .ignored }
            if let match = typeahead.match(press.characters, in: ordered, after: highlighted ?? selection) {
                highlighted = match
            }
            return .handled
        }
        .onExitCommand(perform: close)
        .accessibilityElement(children: .contain)
    }

    private func handle(_ key: KeyEquivalent) -> KeyPress.Result {
        let enabled = ordered.filter { !$0.isDisabled }.map(\.value)
        guard !enabled.isEmpty else { return .handled }
        let index = highlighted.flatMap { enabled.firstIndex(of: $0) }
        switch key {
        case .downArrow:
            highlighted = index.map { enabled[min($0 + 1, enabled.count - 1)] }
                ?? (enabled.contains(selection) ? selection : enabled.first)
        case .upArrow:
            highlighted = index.map { enabled[max($0 - 1, 0)] }
                ?? (enabled.contains(selection) ? selection : enabled.last)
        case .home: highlighted = enabled.first
        case .end: highlighted = enabled.last
        case .return, .space: if let highlighted { pick(highlighted) }
        default: break // Tab stays in the list, as Radix's.
        }
        return .handled
    }

    private func row(_ option: HzSelectOption) -> some View {
        let isHighlighted = highlighted == option.value && !option.isDisabled
        let isSelected = option.value == selection
        return HStack(spacing: hz(T.Space.s8)) {
            if let icon = option.icon {
                HzIconView(icon, size: 16).foregroundStyle(theme.colors.fgSubtle)
            }
            Text(option.label).hzFont(HzDesktopTextStyle(hz.type.md)).lineLimit(1)
            if let description = option.description {
                Text(description).hzFont(HzDesktopTextStyle(hz.type.sm)).foregroundStyle(theme.colors.fgSubtle)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if isSelected {
                HzIconView(.check, size: 14).foregroundStyle(theme.colors.fg)
            }
        }
        .foregroundStyle(theme.colors.fg)
        .padding(.horizontal, hz(T.Space.s10))
        .frame(height: sizes.listRow)
        .background {
            if isHighlighted {
                Color.clear.hzRaisedHighlight(in: RoundedRectangle(cornerRadius: hz.radius.key))
            }
        }
        .contentShape(Rectangle())
        .hzDisabledLook(option.isDisabled)
        .onHover { inside in
            guard !option.isDisabled else { return }
            if inside { highlighted = option.value } else if highlighted == option.value { highlighted = nil }
        }
        .onTapGesture { if !option.isDisabled { pick(option.value) } }
        .hzCursor(option.isDisabled ? .notAllowed : .arrow)
        .hzAuditTag("select.row.\(option.value)", radius: hz.radius.key)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Lays its one child out at its ideal width, but at least `minWidth`, so rows stretch to the wider of the two.
struct HzMinWidthLayout: Layout {
    let minWidth: CGFloat

    private func width(_ subviews: Subviews, _ proposal: ProposedViewSize) -> CGFloat {
        let ideal = subviews.first?.sizeThatFits(.unspecified).width ?? 0
        return max(ideal, minWidth, proposal.width ?? 0)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = width(subviews, ProposedViewSize(width: nil, height: nil))
        let h = subviews.first?.sizeThatFits(ProposedViewSize(width: w, height: nil)).height ?? 0
        return CGSize(width: w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// Typeahead over option labels (Radix): characters typed within a second form a prefix; one key repeated cycles
/// through the options starting with it, from the one after `after`. Disabled options are skipped.
struct HzTypeahead {
    private var buffer = ""
    private var last = Date.distantPast

    mutating func match(_ characters: String, in options: [HzSelectOption], after current: String?) -> String? {
        let now = Date()
        if now.timeIntervalSince(last) > 1 { buffer = "" }
        last = now
        buffer += characters.lowercased()
        let repeated = buffer.count > 1 && Set(buffer).count == 1
        let search = repeated ? String(buffer.prefix(1)) : buffer
        let enabled = options.filter { !$0.isDisabled }
        let start = enabled.firstIndex { $0.value == current }.map { $0 + (repeated || buffer.count == 1 ? 1 : 0) } ?? 0
        let rotated = Array(enabled[min(start, enabled.count)...] + enabled[..<min(start, enabled.count)])
        return rotated.first { $0.label.lowercased().hasPrefix(search) }?.value
    }
}
#endif
