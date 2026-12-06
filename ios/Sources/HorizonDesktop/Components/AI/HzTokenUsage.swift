#if os(macOS)
import HorizonCore
import SwiftUI

/// The number formats of a token usage card (web `formatTokens`, `money`).
public enum HzTokenFormat {
    /// Under 1000 as is; thousands with one decimal ("182k", "1.5k"); millions with two ("1.24M").
    public static func tokens(_ n: Double) -> String {
        if abs(n) < 1000 { return String(Int(n.rounded())) }
        let k = (n / 1000 * 10).rounded() / 10
        if abs(k) < 1000 { return "\(trimmed(k))k" }
        return "\(trimmed((n / 1_000_000 * 100).rounded() / 100))M"
    }

    /// `value` in `currency` the way `Intl.NumberFormat("en-US", { style: "currency" })` prints it ("$18.42"); an
    /// unknown code falls back to "CODE 0.00".
    public static func money(_ value: Double, currency: String) -> String {
        let code = currency.uppercased()
        guard Locale.commonISOCurrencyCodes.contains(code) else { return "\(currency) \(String(format: "%.2f", value))" }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        return formatter.string(from: NSNumber(value: value)) ?? "\(currency) \(String(format: "%.2f", value))"
    }

    /// JS number printing for the rounded values above: no trailing zeros ("1.5", "182", "1.24").
    private static func trimmed(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(v)
    }
}

/// Spend and token totals for a period (web `TokenUsage`): a card (at most 384 wide) titled "Token usage" with the
/// period as its description; the cost (caps label, 2xl semibold tabular, 4 apart); a budget bar when `budget` > 0
/// (ink, warning from 80 %) under the web ProgressBar's row of "Budget $50.00" (sm muted) and the spent percent (sm
/// subtle tabular), 6 apart; input / output / cached in three columns 8 apart (caps label, md medium tabular, 2
/// apart); a fluid 36 tall neutral trend of `history` when it has two or more days. Missing values show "—".
public struct HzTokenUsage: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let input: Double?
    let output: Double?
    let cached: Double?
    let cost: Double?
    let currency: String
    let period: String?
    let history: [Double]
    let budget: Double
    @Environment(\.hzDesktopTheme) private var theme

    public init(input: Double? = nil, output: Double? = nil, cached: Double? = nil, cost: Double? = nil,
                currency: String = "USD", period: String? = nil, history: [Double] = [], budget: Double = 0) {
        self.input = input
        self.output = output
        self.cached = cached
        self.cost = cost
        self.currency = currency
        self.period = period
        self.history = history
        self.budget = budget
    }

    /// The share of the budget spent; 0 without a budget or a cost.
    public static func budgetRatio(cost: Double?, budget: Double) -> Double {
        guard budget > 0, let cost else { return 0 }
        return cost / budget
    }

    /// The budget bar's row (web ProgressBar `label` and value): "Budget $2.00" and the spent share rounded like the
    /// web (the cost clamped to the budget); nil without a budget.
    public static func budgetCaption(cost: Double?, budget: Double, currency: String) -> (label: String, percent: String)? {
        guard budget > 0 else { return nil }
        let spent = min(max(cost ?? 0, 0), budget)
        return ("Budget \(HzTokenFormat.money(budget, currency: currency))", "\(Int((spent / budget * 100).rounded()))%")
    }

    public var body: some View {
        let caps = HzDesktopTextStyle.caps(hz.type.xs)
        let costStyle = HzDesktopTextStyle(hz.type.xxl, weight: T.Typography.Weight.semibold)
        let figure = HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.medium)
        let ratio = Self.budgetRatio(cost: cost, budget: budget)
        HzCard(title: "Token usage", description: period) {
            VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
                VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
                    Text("Cost").hzFont(caps).foregroundStyle(theme.colors.fgSubtle)
                    Text(cost.map { HzTokenFormat.money($0, currency: currency) } ?? "—")
                        .font(costStyle.tabularFont).hzFont(costStyle)
                        .foregroundStyle(theme.colors.fg)
                }
                .accessibilityElement(children: .combine)
                if let caption = Self.budgetCaption(cost: cost, budget: budget, currency: currency) {
                    VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
                        HStack(alignment: .firstTextBaseline, spacing: hz(T.Space.s12)) {
                            Text(caption.label).foregroundStyle(theme.colors.fgMuted)
                            Spacer(minLength: 0)
                            Text(caption.percent).monospacedDigit().foregroundStyle(theme.colors.fgSubtle)
                        }
                        .hzFont(HzDesktopTextStyle(hz.type.sm))
                        HzProgressBar(value: cost ?? 0, total: budget, tone: ratio >= 0.8 ? .warning : .neutral,
                                      label: caption.label)
                    }
                }
                HzEqualColumns(columns: 3, spacing: hz(T.Space.s8)) {
                    ForEach([("Input", input), ("Output", output), ("Cached", cached)], id: \.0) { label, n in
                        VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
                            Text(label).hzFont(caps).foregroundStyle(theme.colors.fgSubtle)
                            Text(n.map(HzTokenFormat.tokens) ?? "—")
                                .font(figure.tabularFont).hzFont(figure)
                                .foregroundStyle(theme.colors.fg)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    }
                }
                .hzAuditTag("tokens.stats")
                if history.count > 1 {
                    HzSparkline(history, width: .fill, height: 36, tone: .neutral,
                                label: "Token usage over the last \(history.count) days")
                }
            }
        }
        .frame(maxWidth: hz(384)) // web: max-w-sm
    }
}
#endif
