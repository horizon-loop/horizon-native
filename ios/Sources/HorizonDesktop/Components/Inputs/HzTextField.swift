#if os(macOS)
import HorizonCore
import SwiftUI

/// A field's validation ring (web `Validation`).
public enum HzValidation: String, Sendable, CaseIterable {
    case none, error, warning, success

    func color(_ theme: HzDesktopTheme) -> Color? {
        switch self {
        case .none: return nil
        case .error: return theme.colors.danger
        case .warning: return theme.colors.warning
        case .success: return theme.colors.success
        }
    }
}

private struct HzFieldValidationKey: EnvironmentKey {
    static let defaultValue = HzValidation.none
}

extension EnvironmentValues {
    /// The surrounding `HzFormField`'s validation; fields without their own use it.
    public var hzFieldValidation: HzValidation {
        get { self[HzFieldValidationKey.self] }
        set { self[HzFieldValidationKey.self] = newValue }
    }
}

/// The outline of a field's well: `field` is `rounded-hz-field`, `pill` the web's `className="rounded-full"` (Compose
/// `shape = CircleShape`). The fill, well shadow, validation ring and focus glow all follow it.
public enum HzFieldShape: Sendable {
    case field, pill

    /// The corner radius for a well `height` high.
    func radius(_ field: CGFloat, height: CGFloat) -> CGFloat {
        self == .pill ? height / 2 : field
    }
}

/// The sunken field well every text input shares (web `hz-field` + `WELL_BASE`): well fill and inner shadow, the
/// field radius (8), 12 sideways; hovered it darkens toward the foreground (92 % well), focused it lifts to the
/// surface with the focus glow; a validation colour adds a 2px ring. Heights: sm 26, md 34 (`field`), lg 40. `shape`
/// `.pill` rounds the well fully (web `rounded-full`).
public struct HzFieldWell<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let size: HzControlSize
    let interaction: HzInteraction
    let validation: HzValidation
    let shape: HzFieldShape
    let content: Content
    /// Sideways padding: 12, or 10 for the agent fields (`HzTextField.agentField()`).
    let inset: CGFloat
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes

    public init(size: HzControlSize = .md, interaction: HzInteraction, validation: HzValidation = .none,
                shape: HzFieldShape = .field, @ViewBuilder content: () -> Content) {
        self.init(size: size, interaction: interaction, validation: validation, shape: shape, inset: T.Space.s12,
                  content: content)
    }

    init(size: HzControlSize, interaction: HzInteraction, validation: HzValidation, shape: HzFieldShape = .field,
         inset: CGFloat, @ViewBuilder content: () -> Content) {
        self.size = size
        self.interaction = interaction
        self.validation = validation
        self.shape = shape
        self.inset = inset
        self.content = content()
    }

    public static func height(_ size: HzControlSize, _ sizes: HzDesktopSizes) -> CGFloat {
        switch size {
        case .sm: return sizes.controlSm
        case .md: return sizes.field
        case .lg: return sizes.fieldLg
        }
    }

    public var body: some View {
        let height = Self.height(size, sizes)
        let well = RoundedRectangle(cornerRadius: shape.radius(hz.radius.field, height: height))
        let focused = interaction.isFocused
        let fill = focused ? theme.colors.surface
            : interaction.isHovered ? theme.colors.well.hzMix(theme.colors.fg, selfShare: 0.92) : theme.colors.well
        var shadows = focused ? theme.shadows.focus : theme.shadows.well
        if let ring = validation.color(theme) { shadows.insert(theme.ring(ring, width: 2), at: 0) }
        return HStack(spacing: hz(T.Space.s8)) { content }
            .padding(.horizontal, hz(inset))
            .frame(height: height)
            .hzBoxShadow(shadows, fill: .color(fill), in: well)
            .foregroundStyle(theme.colors.fg)
            .hzDisabledLook(!interaction.isEnabled)
            .animation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d1), value: interaction)
    }
}

/// Single-line text input in a sunken well (web `TextField`): text md, placeholder subtle, optional leading icon
/// (16, subtle), a clear button while filled, trailing content, mono text. Reads validation from `HzFormField`.
/// `shape: .pill` gives the web's `rounded-full` well (Compose `shape = CircleShape`), focus glow included.
///
/// Editing uses the system text field (caret, selection, input methods, undo); at rest the value is drawn as
/// HorizonUI text, so focus, hover and the static `state` look are the web's.
public struct HzTextField<Trailing: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let placeholder: String
    @Binding var text: String
    let size: HzControlSize
    let state: HzControlState?
    let validation: HzValidation?
    let leading: HzIcon?
    let clearable: Bool
    let mono: Bool
    let shape: HzFieldShape
    let onSubmit: () -> Void
    let trailing: Trailing
    /// The agent components' fields (web `hz-field … px-2.5 text-hz-base`): 13px text, 10 sideways.
    private var agent = false

    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzFieldValidation) private var formValidation
    @Environment(\.isEnabled) private var enabled
    @Environment(\.hzInitialFocus) private var initialFocus
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzStaticRendering) private var isStatic
    @FocusState private var focused: Bool

    public init(_ placeholder: String = "", text: Binding<String>, size: HzControlSize = .md,
                state: HzControlState? = nil, validation: HzValidation? = nil, leading: HzIcon? = nil,
                clearable: Bool = false, mono: Bool = false, shape: HzFieldShape = .field,
                onSubmit: @escaping () -> Void = {}, @ViewBuilder trailing: () -> Trailing) {
        self.placeholder = placeholder
        self._text = text
        self.size = size
        self.state = state
        self.validation = validation
        self.leading = leading
        self.clearable = clearable
        self.mono = mono
        self.shape = shape
        self.onSubmit = onSubmit
        self.trailing = trailing()
    }

    /// This field as the agent components draw theirs (Question's Other and Tell me more): 13px text, 10 sideways.
    func agentField() -> Self {
        var field = self
        field.agent = true
        return field
    }

    private var style: HzDesktopTextStyle {
        HzDesktopTextStyle(agent ? hz.type.base : hz.type.md, family: mono ? .mono : .sans)
    }

    public var body: some View {
        HzHoverable(state: state, cursor: .text) { hover in
            let interaction = HzInteraction(isHovered: hover.isHovered,
                                            isFocused: hover.isFocused || (focused && enabled),
                                            isEnabled: hover.isEnabled)
            HzFieldWell(size: size, interaction: interaction, validation: validation ?? formValidation,
                        shape: shape, inset: agent ? T.Space.s10 : T.Space.s12) {
                if let leading {
                    HzIconView(leading, size: 16).foregroundStyle(theme.colors.fgSubtle)
                        .hzAuditTag("field.leading")
                }
                editor.frame(maxWidth: .infinity, alignment: .leading)
                    .hzAuditTag("field.text")
                if clearable && !text.isEmpty && enabled {
                    clearButton
                }
                trailing
            }
            .contentShape(Rectangle())
            .onTapGesture { focused = true }
            .hzAuditTag("field", radius: shape.radius(hz.radius.field, height: HzFieldWell<EmptyView>.height(size, sizes)))
        }
        // A dialog hands initial focus to its first field.
        .onAppear { if !isStatic && enabled && initialFocus?.claim() == true { focused = true } }
    }

    private var editor: some View {
        ZStack(alignment: .leading) {
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .font(style.font)
                .focused($focused)
                .hzFocusScopeItem($focused, isField: true, isEnabled: enabled)
                .focusEffectDisabled()
                .onSubmit(onSubmit)
                .opacity(focused ? 1 : 0)
                .accessibilityLabel(placeholder)
            if !focused || text.isEmpty {
                Text(text.isEmpty ? placeholder : text)
                    .hzFont(style)
                    .foregroundStyle(text.isEmpty ? theme.colors.fgSubtle : theme.colors.fg)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private var clearButton: some View {
        HzPressable(action: {
            text = ""
            focused = true
        }) { interaction in
            HzIconView(.close, size: 12)
                .foregroundStyle(interaction.isHovered ? theme.colors.fg : theme.colors.fgSubtle)
                .frame(width: hz(20), height: hz(20))
                .background(Circle().fill(interaction.isHovered ? theme.colors.hover : .clear))
                .hzFocusRing(interaction.isFocused, in: Circle())
        }
        .accessibilityLabel("Clear")
    }
}

extension HzTextField where Trailing == EmptyView {
    public init(_ placeholder: String = "", text: Binding<String>, size: HzControlSize = .md,
                state: HzControlState? = nil, validation: HzValidation? = nil, leading: HzIcon? = nil,
                clearable: Bool = false, mono: Bool = false, shape: HzFieldShape = .field,
                onSubmit: @escaping () -> Void = {}) {
        self.init(placeholder, text: text, size: size, state: state, validation: validation, leading: leading,
                  clearable: clearable, mono: mono, shape: shape, onSubmit: onSubmit) { EmptyView() }
    }
}

/// Label, hint and validation message around an input (web `FormField`): the label sm medium, a red `*` when
/// required, the hint xs subtle, the message xs in the validation tone with its icon; 6 between parts. Horizontal
/// puts the label in a 144 column, 12 from the field.
public struct HzFormField<Content: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    public enum Orientation: Sendable { case vertical, horizontal }

    let label: String?
    let hint: String?
    let message: String?
    let validation: HzValidation
    let isRequired: Bool
    let orientation: Orientation
    let content: Content
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ label: String? = nil, hint: String? = nil, message: String? = nil, validation: HzValidation = .none,
                isRequired: Bool = false, orientation: Orientation = .vertical, @ViewBuilder content: () -> Content) {
        self.label = label
        self.hint = hint
        self.message = message
        self.validation = validation
        self.isRequired = isRequired
        self.orientation = orientation
        self.content = content()
    }

    public var body: some View {
        Group {
            if orientation == .horizontal {
                HStack(alignment: .top, spacing: hz(T.Space.s12)) {
                    if label != nil { labelBlock.frame(width: hz(144), alignment: .leading).padding(.top, hz(T.Space.s8)) }
                    fieldColumn
                }
            } else {
                VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
                    if label != nil { labelBlock }
                    fieldColumn
                }
            }
        }
        .environment(\.hzFieldValidation, validation)
    }

    private var labelBlock: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
            if let label {
                (Text(label) + (isRequired ? Text(" *").foregroundColor(theme.colors.danger) : Text("")))
                    .hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.medium))
                    .foregroundStyle(theme.colors.fg)
            }
            if let hint { hintText(hint) }
        }
    }

    private var fieldColumn: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
            content
            if label == nil, let hint { hintText(hint) }
            if let message {
                HStack(spacing: hz(T.Space.s4)) {
                    if let icon = messageIcon { HzIconView(icon, size: 12) }
                    Text(message).hzFont(HzDesktopTextStyle(hz.type.xs))
                }
                .foregroundStyle(messageColor)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func hintText(_ hint: String) -> some View {
        Text(hint).hzFont(HzDesktopTextStyle(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
    }

    private var messageIcon: HzIcon? {
        switch validation {
        case .none: return nil
        case .error: return .error
        case .warning: return .warning
        case .success: return .success
        }
    }

    private var messageColor: Color {
        switch validation {
        case .none: return theme.colors.fgMuted
        case .error: return theme.colors.dangerFg
        case .warning: return theme.colors.warningFg
        case .success: return theme.colors.successFg
        }
    }
}
#endif
