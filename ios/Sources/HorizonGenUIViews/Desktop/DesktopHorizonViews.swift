#if os(macOS)
import HorizonDesktop
import SwiftUI

// The HorizonUI catalog components drawn with HorizonDesktop. Where the kit has a counterpart the view maps the A2UI
// props onto it; the rest are composed from kit primitives and listed in `horizonSubstitutes`.

extension DesktopViews {
    static let horizon: [String: HzViewBuilder] = [
        // Layout and actions (DesktopHorizonLayoutViews.swift)
        "Tray": { AnyView(DesktopTray(node: $0)) },
        "IconButton": { AnyView(DesktopIconButton(node: $0)) },
        "ButtonGroup": { AnyView(DesktopButtonGroup(node: $0)) },
        "SegmentedControl": { AnyView(DesktopSegmentedControl(node: $0)) },
        "Link": { AnyView(DesktopLink(node: $0)) },
        // Inputs (DesktopHorizonInputViews.swift); failing checks show under them like the web's A2UI `Field`.
        "FormField": { AnyView(DesktopFormField(node: $0)) },
        "TextArea": { node in AnyView(DesktopCheckField(node: node) { DesktopTextArea(node: node) }) },
        "NumberField": { node in AnyView(DesktopCheckField(node: node) { DesktopNumberField(node: node) }) },
        "RadioGroup": { node in AnyView(DesktopCheckField(node: node) { DesktopRadioGroup(node: node) }) },
        "Switch": { node in AnyView(DesktopCheckField(node: node) { DesktopSwitch(node: node) }) },
        "Select": { node in AnyView(DesktopCheckField(node: node) { DesktopSelect(node: node) }) },
        "TagInput": { node in AnyView(DesktopCheckField(node: node) { DesktopTagInput(node: node) }) },
        "FileDrop": { AnyView(DesktopFileDrop(node: $0)) },
        // Data (DesktopHorizonDataViews.swift)
        "Badge": { AnyView(DesktopBadge(node: $0)) },
        "Tag": { AnyView(DesktopTag(node: $0)) },
        "ResourceChip": { AnyView(DesktopResourceChip(node: $0)) },
        "Avatar": { AnyView(DesktopAvatar(node: $0)) },
        "AvatarStack": { AnyView(DesktopAvatarStack(node: $0)) },
        "StatusPill": { AnyView(DesktopStatusPill(node: $0)) },
        "DeltaPill": { AnyView(DesktopDeltaPill(node: $0)) },
        "Stat": { AnyView(DesktopStat(node: $0)) },
        "Sparkline": { AnyView(DesktopSparkline(node: $0)) },
        "PropertyGrid": { AnyView(DesktopPropertyGrid(node: $0)) },
        "Timeline": { AnyView(DesktopTimeline(node: $0)) },
        "Tree": { AnyView(DesktopTree(node: $0)) },
        "ResourceTable": { AnyView(DesktopResourceTable(node: $0)) },
        "DataGrid": { AnyView(DesktopDataGrid(node: $0)) },
        // Feedback and disclosure (DesktopHorizonFeedbackViews.swift)
        "Banner": { AnyView(DesktopBanner(node: $0)) },
        "InlineAlert": { AnyView(DesktopInlineAlert(node: $0)) },
        "ProgressBar": { AnyView(DesktopProgressBar(node: $0)) },
        "ProgressSteps": { AnyView(DesktopProgressSteps(node: $0)) },
        "EmptyState": { AnyView(DesktopEmptyState(node: $0)) },
        "ErrorCard": { AnyView(DesktopErrorCard(node: $0)) },
        "Accordion": { AnyView(DesktopAccordion(node: $0)) },
        "Stepper": { AnyView(DesktopStepper(node: $0)) },
        // Agent work (DesktopHorizonAIViews.swift)
        "Markdown": { AnyView(DesktopMarkdown(node: $0)) },
        "CodeBlock": { AnyView(DesktopCodeBlock(node: $0)) },
        "ToolRun": { AnyView(DesktopToolRun(node: $0)) },
        "PlanChecklist": { AnyView(DesktopPlanChecklist(node: $0)) },
        "PermissionPrompt": { AnyView(DesktopPermissionPrompt(node: $0)) },
        "DiffReview": { AnyView(DesktopDiffReview(node: $0)) },
        // The agent components (A2UIAgentViews.swift): the kit's own Blueprint, Question, ReviewFinding, DecisionCard.
        "Blueprint": { AnyView(A2UIBlueprint(node: $0)) },
        "Question": { AnyView(A2UIQuestion(node: $0)) },
        "ReviewFinding": { AnyView(A2UIReviewFinding(node: $0)) },
        "DecisionCard": { AnyView(A2UIDecisionCard(node: $0)) },
        "AgentStatus": { AnyView(DesktopAgentStatus(node: $0)) },
        "TokenUsage": { AnyView(DesktopTokenUsage(node: $0)) },
        "WorkflowGraph": { AnyView(DesktopWorkflowGraph(node: $0)) },
        "InsightCarousel": { AnyView(DesktopInsightCarousel(node: $0)) },
    ]

    static let horizonSubstitutes: [String: String] = [
        "Link": "accent text with an HzIconView external-link glyph (no HorizonDesktop link view)",
        "NumberField": "HzTextField with the unit and stepper chevrons as its trailing content",
        "TagInput": "removable tag chips and a bare text field in an HzFieldWell look; suggestions as small HzButtons",
        "FileDrop": "a dashed drop zone with an NSOpenPanel browse and an accent progress line",
        "Tag": "a hover-2 capsule with a categorical dot and HzIconView glyphs",
        "ResourceChip": "a keycap (hzKeycap) chip with a categorical monogram",
        "Avatar": "HzAvatar; `src` loads into an AsyncImage over the initials",
        "AvatarStack": "overlapping HzAvatars with a +N counter",
        "PropertyGrid": "key/value rows with caps group headers (collapsible) on HorizonDesktop row metrics",
        "Timeline": "status nodes on a 1px rail, composed from tokens",
        "ResourceTable": "HzDataGrid (compact) with an HzStatusDot status column",
        "Banner": "a tone-tinted strip with an HzIconButton dismiss",
        "InlineAlert": "a tone-tinted, ringed callout composed from tokens",
        "ProgressBar": "HzProgressBar with the web label / percent row above it",
        "ProgressSteps": "numbered nodes and success-filled connectors composed from tokens (HzSpinner for active)",
        "EmptyState": "a centred icon tile, title, description and actions",
        "ErrorCard": "HzCard with a danger title, a collapsible stack trace well and HzButtons",
        "Accordion": "disclosure rows (plain hairlines or HzCard-like surfaces) composed from tokens",
        "Stepper": "ProgressSteps-style nodes, a hover-2 step panel and HzButtons Back / Next / Finish",
    ]
}

private typealias T = HzDesktopTokens

// MARK: - Prop helpers shared by the HorizonUI views

enum DesktopProps {
    /// Basic Catalog icon names that HorizonDesktop spells differently.
    private static let aliases: [String: HzIcon] = [
        "add": .plus, "delete": .trash, "moreHoriz": .moreHorizontal, "moreVert": .moreVertical,
        "lockOpen": .unlock, "visibility": .eye, "visibilityOff": .eyeOff, "notifications": .bell,
        "notificationsOff": .bellOff, "person": .user, "accountCircle": .user, "calendarToday": .calendar,
        "event": .calendar, "attachFile": .paperclip, "arrowBack": .arrowLeft, "arrowForward": .arrowRight,
        "favorite": .star, "photo": .image,
    ]

    /// A HorizonUI icon name (`GitBranch`, or `gitBranch`) or a Basic Catalog name as an `HzIcon`.
    static func icon(_ name: String?) -> HzIcon? {
        guard let name = name?.trimmingCharacters(in: .whitespaces), let first = name.first else { return nil }
        return HzIcon(rawValue: first.lowercased() + name.dropFirst()) ?? aliases[name]
    }

    static func tone(_ value: String?) -> HzTone? {
        value == "ink" ? .neutral : value.flatMap(HzTone.init(rawValue:))
    }

    static func size(_ value: String?, default fallback: HzControlSize = .md) -> HzControlSize {
        value.flatMap(HzControlSize.init(rawValue:)) ?? fallback
    }

    /// `cat-1` ... `cat-8`.
    static func category(_ value: String?, _ colors: HzDesktopColors) -> Color {
        let all = [colors.cat1, colors.cat2, colors.cat3, colors.cat4, colors.cat5, colors.cat6, colors.cat7, colors.cat8]
        let index = value.flatMap { Int($0.dropFirst(4)) } ?? 2
        return all[min(max(index, 1), 8) - 1]
    }

    static func numbers(_ json: HzJSON?) -> [Double] { json?.arrayValue?.compactMap(\.doubleValue) ?? [] }

    static func strings(_ json: HzJSON?) -> [String] { json?.arrayValue?.compactMap(\.stringValue) ?? [] }

    /// A JSON value as the web shows a non-string argument.
    static func display(_ json: HzJSON) -> String {
        switch json {
        case .string(let string): return string
        case .integer(let int): return String(int)
        case .number(let number): return number.rounded() == number ? String(Int(number)) : String(number)
        case .boolean(let bool): return String(bool)
        case .null: return "null"
        case .array(let items): return "[" + items.map(display).joined(separator: ", ") + "]"
        case .object(let members): return "{" + members.map { "\"\($0.key)\": \(display($0.value))" }.joined(separator: ", ") + "}"
        }
    }
}

@MainActor
extension HzNodeProps {
    /// The value of an input prop: the data model's when bound (writes go there), else the literal, with the
    /// user's edits kept in `local`.
    func a2uiValue<Value>(_ key: String, local: Binding<Value?>, default fallback: Value,
                          read: @escaping (HzNode) -> Value?, json: @escaping (Value) -> HzJSON) -> Binding<Value> {
        let bound = isBound(key)
        return Binding(
            get: { bound ? (read(self) ?? fallback) : (local.wrappedValue ?? read(self) ?? fallback) },
            set: { value in
                if !self.write(key, json(value)) { local.wrappedValue = value }
            })
    }

    func a2uiBool(_ key: String, local: Binding<Bool?>, default fallback: Bool = false) -> Binding<Bool> {
        a2uiValue(key, local: local, default: fallback, read: { $0.bool(for: key) }, json: HzJSON.boolean)
    }

    func a2uiText(_ key: String, local: Binding<String?>, default fallback: String = "") -> Binding<String> {
        a2uiValue(key, local: local, default: fallback, read: { $0.string(for: key) }, json: HzJSON.string)
    }

    func a2uiNumber(_ key: String, local: Binding<Double?>, default fallback: Double = 0) -> Binding<Double> {
        a2uiValue(key, local: local, default: fallback, read: { $0.double(for: key) }, json: HzJSON.number)
    }

    func a2uiStrings(_ key: String, local: Binding<[String]?>) -> Binding<[String]> {
        a2uiValue(key, local: local, default: [], read: { node in node.json(key)?.arrayValue?.compactMap(\.stringValue) },
                  json: { .array($0.map(HzJSON.string)) })
    }

    /// A list prop (literal or bound) as JSON objects.
    func a2uiItems(_ key: String) -> [HzJSON] { json(key)?.arrayValue ?? [] }

    /// `disabled` (literal or bound).
    var a2uiDisabled: Bool { bool(for: "disabled") ?? false }
}

/// A HorizonUI icon name drawn with HorizonDesktop's outline when it has one, else the A2UI icon table.
struct DesktopGlyph: View {
    let name: String
    var size: CGFloat = 16
    var strokeWidth: CGFloat = 1.6

    var body: some View {
        if let icon = DesktopProps.icon(name) {
            HzIconView(icon, size: size, strokeWidth: strokeWidth)
        } else {
            A2UIIconView(source: .named(name), size: size, strokeWidth: strokeWidth)
        }
    }
}

/// The web's A2UI `Field`: an input with failing checks gets an HzFormField showing their messages (error).
struct DesktopCheckField<Content: View>: View {
    let node: HzNode
    @ViewBuilder let content: Content

    var body: some View {
        let errors = node.isValid ? [] : node.validationErrors
        if errors.isEmpty {
            content
        } else {
            HzFormField(message: errors.joined(separator: " "), validation: .error) { content }
        }
    }
}
#endif
