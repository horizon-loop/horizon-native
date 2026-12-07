import Foundation

/// How much work an option is (web `QuestionOption.effort`).
public enum HzQuestionEffort: String, Sendable, CaseIterable {
    case low, medium, high

    /// "Low effort", "Medium effort", "High effort".
    public var label: String {
        switch self {
        case .low: return "Low effort"
        case .medium: return "Medium effort"
        case .high: return "High effort"
        }
    }
}

/// One answer to a Question, or one choice of a DecisionCard (web `QuestionOption`).
public struct HzQuestionOption: Hashable, Sendable, Identifiable {
    public var id: String
    public var label: String
    /// One line: beside the label while the row is closed, above the trade-offs once it is open.
    public var description: String?
    /// Listed under Gains when the row is open.
    public var pros: [String]
    /// Listed under Costs when the row is open.
    public var cons: [String]
    /// Starred as the agent's recommendation.
    public var recommended: Bool
    public var effort: HzQuestionEffort?
    /// A footnote after the effort, e.g. "12 lines in `retry.ts`".
    public var detail: String?

    public init(id: String, label: String, description: String? = nil, pros: [String] = [], cons: [String] = [],
                recommended: Bool = false, effort: HzQuestionEffort? = nil, detail: String? = nil) {
        self.id = id
        self.label = label
        self.description = description
        self.pros = pros
        self.cons = cons
        self.recommended = recommended
        self.effort = effort
        self.detail = detail
    }

    /// Whether the row opens (it has a description, trade-offs, an effort or a footnote).
    public var hasDetails: Bool {
        description?.isEmpty == false || !pros.isEmpty || !cons.isEmpty || effort != nil || detail?.isEmpty == false
    }

    /// The open row's footnote: "Low effort · 12 lines in `retry.ts`".
    public var footnote: String? {
        let parts = [effort?.label, detail].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

/// A Question's lifecycle (web `QuestionStatus`): `sending` shows Send busy and locks the answers; `answered`
/// collapses the question to its answer.
public enum HzQuestionStatus: String, Sendable, CaseIterable { case open, sending, answered }

/// The rules of a Question (web `Question`), shared by both kits.
public enum HzQuestionLogic {
    /// The Other row's value id.
    public static let other = "other"
    /// Tell me more's value id.
    public static let more = "more"
    /// Tell me more's field: its default placeholder and its accessibility label.
    public static let morePlaceholder = "What should the agent explain?"
    /// Send's label when the caller gives none.
    public static let submitLabel = "Send answer"

    /// Whether Tell me more is picked (its field shows and Send reads "Ask").
    public static func isAsking(_ value: [String], allowMore: Bool) -> Bool {
        allowMore && value.contains(more)
    }

    /// Send's label: "Ask" while Tell me more is picked, else `submitLabel` (default "Send answer").
    public static func sendLabel(_ value: [String], allowMore: Bool, submitLabel custom: String?) -> String {
        isAsking(value, allowMore: allowMore) ? "Ask" : (custom ?? submitLabel)
    }

    /// The value after the user picks `id`: single answers replace the value; Tell me more replaces it (and toggles
    /// it off again when several answers are allowed); several answers toggle `id` and drop Tell me more.
    public static func picking(_ id: String, in value: [String], multiple: Bool) -> [String] {
        let picked = value.contains(id)
        if !multiple || id == more { return multiple && picked ? [] : [id] }
        return picked ? value.filter { $0 != id } : value.filter { $0 != more } + [id]
    }

    /// The value after the user types `text` into Other: typing picks Other (nil: the value stays).
    public static func typingOther(_ text: String, in value: [String], multiple: Bool) -> [String]? {
        guard !text.isEmpty, !value.contains(other) else { return nil }
        return multiple ? value.filter { $0 != more } + [other] : [other]
    }

    /// Whether Send is enabled: something is picked, and Other has text when it is picked.
    public static func isReady(_ value: [String], otherText: String) -> Bool {
        !value.isEmpty && (!value.contains(other) || !otherText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    /// The footer's status line: "Sending…", "Tell me more · not sent yet", "Nothing picked yet", "2 picked",
    /// "1 picked · not sent yet".
    public static func statusLine(_ status: HzQuestionStatus, value: [String], multiple: Bool) -> String {
        let count = value.filter { $0 != more }.count
        if status == .sending { return "Sending…" }
        if value.contains(more) { return "Tell me more · not sent yet" }
        if count == 0 { return "Nothing picked yet" }
        return multiple ? "\(count) picked" : "\(count) picked · not sent yet"
    }

    /// The answered badge's text: the picked labels, Other's text, "Tell me more", joined with commas.
    public static func answer(_ options: [HzQuestionOption], value: [String], otherText: String) -> String {
        let trimmed = otherText.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts = options.filter { value.contains($0.id) }.map(\.label)
        if value.contains(other) && !trimmed.isEmpty { parts.append(trimmed) }
        if value.contains(more) { parts.append("Tell me more") }
        return parts.joined(separator: ", ")
    }

    /// The answered header's line: "Answered", "Answered · 1 reply", "Answered · 3 replies".
    public static func answeredLine(replies: Int) -> String {
        replies == 0 ? "Answered" : "Answered · \(replies) \(replies == 1 ? "reply" : "replies")"
    }

    /// The row open at first (single answers only): the first picked option with details, else (nothing picked) the
    /// first recommended one with details.
    public static func initiallyOpen(_ options: [HzQuestionOption], value: [String], multiple: Bool) -> String? {
        guard !multiple else { return nil }
        return options.first { (value.contains($0.id) || (value.isEmpty && $0.recommended)) && $0.hasDetails }?.id
    }

    /// The row open after the user picks `id` in a single-answer question: a row with details opens.
    public static func opening(after id: String, in options: [HzQuestionOption], multiple: Bool,
                               current: String?) -> String? {
        guard !multiple, let option = options.first(where: { $0.id == id }), option.hasDetails else { return current }
        return option.id
    }
}

/// A DecisionCard's rules (web `DecisionCard`): Question's single-answer case.
public enum HzDecisionLogic {
    /// The choice picked at first: the recommended option, else the first.
    public static func initialValue(_ options: [HzQuestionOption]) -> String {
        options.first(where: \.recommended)?.id ?? options.first?.id ?? ""
    }
}
