#if os(macOS)
import AppKit
import HorizonCore
import SwiftUI

/// One model tier (web `ModelOption`): id, name, provider, a one-line description, the context size label, a badge,
/// and speed / depth on a 1–3 scale.
public struct HzModelOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let provider: String?
    public let description: String?
    public let context: String?
    public let badge: String?
    public let speed: Int?
    public let intelligence: Int?

    public init(id: String, name: String, provider: String? = nil, description: String? = nil, context: String? = nil,
                badge: String? = nil, speed: Int? = nil, intelligence: Int? = nil) {
        self.id = id
        self.name = name
        self.provider = provider
        self.description = description
        self.context = context
        self.badge = badge
        self.speed = speed.map { min(max($0, 1), 3) }
        self.intelligence = intelligence.map { min(max($0, 1), 3) }
    }

    /// The three Apollo tiers (web `DEFAULT_MODELS`).
    public static let defaults: [HzModelOption] = [
        HzModelOption(id: "apollo-deep", name: "Apollo Deep", description: "Hardest refactors and long investigations",
                      context: "200K", badge: "Most capable", speed: 1, intelligence: 3),
        HzModelOption(id: "apollo-balanced", name: "Apollo Balanced", description: "Everyday edits, reviews and tests",
                      context: "200K", speed: 2, intelligence: 2),
        HzModelOption(id: "apollo-fast", name: "Apollo Fast", description: "Quick questions and small fixes",
                      context: "128K", badge: "Fastest", speed: 3, intelligence: 1),
    ]

    /// The tier chosen by default (web `DEFAULT_MODEL_ID`).
    public static let defaultID = "apollo-deep"
}

/// The model list's keyboard (web `ModelList` on `useListNav`): the arrows move the active row and wrap, Home and End
/// jump, Return and Space choose the active row.
public enum HzModelPickerLogic {
    public enum Key: Sendable { case up, down, home, end, choose }

    /// The row active when the list opens: the chosen model, else the first.
    public static func initialActive(_ models: [HzModelOption], selection: String) -> Int {
        max(0, models.firstIndex { $0.id == selection } ?? 0)
    }

    /// The active row after `key`, and the model chosen by it (Return / Space).
    public static func keyed(_ key: Key, active: Int, models: [HzModelOption]) -> (active: Int, chosen: String?) {
        let count = models.count
        guard count > 0 else { return (active, nil) }
        switch key {
        case .down: return (active < 0 ? 0 : (active + 1) % count, nil)
        case .up: return (active < 0 ? count - 1 : (active - 1 + count) % count, nil)
        case .home: return (0, nil)
        case .end: return (count - 1, nil)
        case .choose: return (active, models.indices.contains(active) ? models[active].id : nil)
        }
    }
}

/// Chooses the model tier (web `ModelPicker`): a trigger (a keycap button, or with `compact` a small ghost button for
/// toolbars) naming the chosen model with a chevron, opening a 300 wide popover (6 inside) below it (above when
/// compact) that lists the tiers: name (md medium) with its badge and a check on the chosen one, the description (sm,
/// muted), then the context size and three-dot speed and depth meters (xs, subtle). Rows are 2 apart, 8 / 10 inside;
/// the active row is raised.
///
/// Keyboard: the list takes focus when opened; arrows (wrapping), Home and End move the active row, Return or Space
/// choose it (and close), Escape closes; focus returns to the trigger. `isPresented` controls the list from outside
/// (mocks pin it open); `avoidCollisions: false` keeps its side.
public struct HzModelPicker: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let models: [HzModelOption]
    @Binding var selection: String
    let external: Binding<Bool>?
    let compact: Bool
    let avoidCollisions: Bool
    @Environment(\.isEnabled) private var enabled
    @State private var open = false
    @State private var byKeyboard = false
    /// Set once the picker has rendered: a list opened after that (by the user) takes focus; one pinned open from
    /// the first render (a mock) leaves focus where it is, as Radix.
    @State private var hasAppeared = false

    public init(models: [HzModelOption] = HzModelOption.defaults, selection: Binding<String>,
                isPresented: Binding<Bool>? = nil, compact: Bool = false, avoidCollisions: Bool = true) {
        self.models = models
        self._selection = selection
        self.external = isPresented
        self.compact = compact
        self.avoidCollisions = avoidCollisions
    }

    private var isOpen: Binding<Bool> {
        Binding(get: { external?.wrappedValue ?? open },
                set: { value in
                    if let external { external.wrappedValue = value } else { open = value }
                })
    }

    private var current: HzModelOption? { models.first { $0.id == selection } ?? models.first }

    public var body: some View {
        HzButton(current?.name ?? "Model", variant: compact ? .ghost : .secondary, size: compact ? .sm : .md,
                 trailing: .chevronDown) {
            // A browser shows the list's focus ring only after a keyboard open (`:focus-visible`).
            byKeyboard = NSApp?.currentEvent?.type == .keyDown
            isOpen.wrappedValue.toggle()
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(current?.name ?? "")
        .accessibilityHint("Opens the model list")
        .hzPopover(isPresented: isOpen, side: compact ? .top : .bottom, align: .start, width: 300,
                   padding: hz(T.Space.s6), avoidCollisions: avoidCollisions, accessibilityLabel: "Model") {
            HzModelList(models: models, selection: current?.id ?? "", showsFocusRing: byKeyboard,
                        focusOnAppear: hasAppeared) { id in
                selection = id
                isOpen.wrappedValue = false
            }
        }
        .onAppear { hasAppeared = true }
    }
}

/// The open list: a focusable listbox of model rows.
struct HzModelList: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let models: [HzModelOption]
    let selection: String
    let showsFocusRing: Bool
    let focusOnAppear: Bool
    let choose: (String) -> Void
    @Environment(\.hzDesktopTheme) private var theme
    @State private var active = -1
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
            ForEach(Array(models.enumerated()), id: \.element.id) { index, model in
                HzModelRow(model: model, index: index, isSelected: model.id == selection, isActive: index == active)
                    .hzAuditTag("model.row.\(index)", radius: hz.radius.key)
                    .contentShape(Rectangle())
                    .onHover { if $0 { active = index } }
                    .onTapGesture { choose(model.id) }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(model.id == selection ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { choose(model.id) }
            }
        }
        .hzAuditTag("model.list")
        .focusable(interactions: .edit)
        .focused($focused)
        .hzFocusScopeItem($focused)
        .focusEffectDisabled()
        .hzFocusRing(focused && showsFocusRing, in: RoundedRectangle(cornerRadius: hz.radius.key))
        .onAppear {
            active = HzModelPickerLogic.initialActive(models, selection: selection)
            // Once the overlay is in the window (focus set in the same update is dropped).
            if focusOnAppear { DispatchQueue.main.async { focused = true } }
        }
        .onChange(of: selection) { _, new in active = HzModelPickerLogic.initialActive(models, selection: new) }
        .onKeyPress(keys: [.downArrow, .upArrow, .home, .end, .return, .space]) { press in
            let key: HzModelPickerLogic.Key = switch press.key {
            case .downArrow: .down
            case .upArrow: .up
            case .home: .home
            case .end: .end
            default: .choose
            }
            let result = HzModelPickerLogic.keyed(key, active: active, models: models)
            active = result.active
            if let chosen = result.chosen { choose(chosen) }
            return .handled
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Model")
    }
}

/// One model row (web `OPTION` with `h-auto flex-col items-stretch gap-1 py-2`).
struct HzModelRow: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let model: HzModelOption
    let index: Int
    let isSelected: Bool
    let isActive: Bool
    @Environment(\.hzDesktopTheme) private var theme

    private var xs: HzDesktopTextStyle { HzDesktopTextStyle(hz.type.xs) }

    var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
            HStack(spacing: hz(T.Space.s8)) {
                let nameStyle = HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.medium)
                let nameWidth = nameStyle.width(of: model.name)
                // Chrome's fractional advances keep the badge where the web puts it; a long name truncates.
                if nameWidth <= 180 {
                    Text(model.name).hzFont(nameStyle).foregroundStyle(theme.colors.fg).hzExactWidth(nameWidth)
                } else {
                    Text(model.name).hzFont(nameStyle).foregroundStyle(theme.colors.fg).lineLimit(1)
                }
                if let badge = model.badge { HzBadge(badge, tone: .neutral, size: .sm) }
                Spacer(minLength: 0)
                if isSelected {
                    HzIconView(.check, size: 14).foregroundStyle(theme.colors.fg).accessibilityHidden(true)
                }
            }
            .frame(height: hz.type.md.lineHeight)
            if let description = model.description {
                Text(description)
                    .hzFont(HzDesktopTextStyle(hz.type.sm))
                    .foregroundStyle(theme.colors.fgMuted)
            }
            if model.context != nil || model.speed != nil || model.intelligence != nil {
                HStack(spacing: hz(T.Space.s12)) {
                    if let context = model.context {
                        Text("\(context) context")
                            // hz-tabular
                            .font(HzFontRegistry.font(postScriptName: xs.postScriptName, size: xs.size,
                                                      features: ["tnum"]))
                            .hzFont(xs)
                            .foregroundStyle(theme.colors.fgSubtle)
                            .hzExactWidth(hzTabularWidth("\(context) context", style: xs))
                    }
                    if let speed = model.speed { HzModelMeter(label: "Speed", value: speed) }
                    if let depth = model.intelligence { HzModelMeter(label: "Depth", value: depth) }
                }
            }
        }
        .hzAuditTag("model.row.\(index).content")
        .padding(.vertical, hz(T.Space.s8))
        .padding(.horizontal, hz(T.Space.s10))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if isActive { Color.clear.hzRaisedHighlight(in: RoundedRectangle(cornerRadius: hz.radius.key)) }
        }
    }
}

/// Three dots, `value` filled (web `Meter`): the label xs subtle, 4 before 6pt dots 2 apart, filled muted ink, the
/// rest the groove (neutral: the gradient is reserved for AI activity).
struct HzModelMeter: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let label: String
    let value: Int
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HStack(spacing: hz(T.Space.s4)) {
            Text(label).hzFont(HzDesktopTextStyle(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
                .hzExactWidth(HzDesktopTextStyle(hz.type.xs).width(of: label))
            HStack(spacing: hz(T.Space.s2)) {
                ForEach(1...3, id: \.self) { i in
                    Group {
                        if i <= value {
                            Circle().fill(theme.colors.fgMuted)
                        } else {
                            Color.clear.hzBoxShadow([], fill: .gradient(theme.gradients.groove), in: Circle())
                        }
                    }
                    .frame(width: hz(6), height: hz(6))
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value) of 3")
    }
}
#endif
