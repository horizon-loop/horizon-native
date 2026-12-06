#if os(macOS)
import HorizonCore
import SwiftUI

/// One metric card of an `HzInsightCarousel` (web `Insight`).
public struct HzInsight: Identifiable, Sendable, Equatable {
    public var id: String
    public var title: String
    public var value: String?
    /// Percentage change (`HzDeltaPill`); nil hides it.
    public var delta: Double?
    public var body: String?
    public var series: [Double]
    public var tone: HzTone?

    public init(_ id: String, title: String, value: String? = nil, delta: Double? = nil, body: String? = nil,
                series: [Double] = [], tone: HzTone? = nil) {
        self.id = id
        self.title = title
        self.value = value
        self.delta = delta
        self.body = body
        self.series = series
        self.tone = tone
    }
}

/// The paging of an insight carousel (web `InsightCarousel`): `pageSize` cards a page (at least 1), at least one
/// page, the current page clamped into range.
public struct HzInsightPaging: Sendable, Equatable {
    public let count: Int
    public let pageSize: Int

    public init(count: Int, pageSize: Int) {
        self.count = max(0, count)
        self.pageSize = max(1, pageSize)
    }

    public var pages: Int { max(1, (count + pageSize - 1) / pageSize) }

    /// `page` clamped to the pages there are.
    public func clamp(_ page: Int) -> Int { min(max(0, page), pages - 1) }

    /// The indices of the cards on `page`.
    public func range(_ page: Int) -> Range<Int> {
        let start = clamp(page) * pageSize
        return start..<min(count, start + pageSize)
    }
}

/// Metric cards a page at a time (web `InsightCarousel`): `pageSize` equal columns 12 apart, each a card (padding 16)
/// holding an `HzStat` (label, value, change, trend) and the optional body (sm muted); with more than one page a
/// pager 12 below, centred: previous and next (ghost, 26 square), one dot per page (26 targets; the current one a 16
/// wide ink pill, the others 6 wide), and "Page N of M". Pressing previous on the first page (or next on the last)
/// is disabled; a new page slides up unless motion is reduced.
public struct HzInsightCarousel: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let insights: [HzInsight]
    let pageSize: Int
    let externalPage: Binding<Int>?
    @State private var ownPage: Int
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `page` is controlled when set (zero-based); otherwise the carousel keeps its own, starting at `defaultPage`.
    public init(insights: [HzInsight], pageSize: Int = 3, page: Binding<Int>? = nil, defaultPage: Int = 0) {
        self.insights = insights
        self.pageSize = pageSize
        self.externalPage = page
        _ownPage = State(initialValue: defaultPage)
    }

    private var paging: HzInsightPaging { HzInsightPaging(count: insights.count, pageSize: pageSize) }
    private var at: Int { paging.clamp(externalPage?.wrappedValue ?? ownPage) }

    private func go(_ page: Int) {
        let to = paging.clamp(page)
        guard to != at else { return }
        let apply = { if let externalPage { externalPage.wrappedValue = to } else { ownPage = to } }
        if reduceMotion { apply() } else { withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d3)) { apply() } }
    }

    public var body: some View {
        VStack(spacing: hz(T.Space.s12)) {
            HzEqualColumns(columns: paging.pageSize, spacing: hz(T.Space.s12)) {
                ForEach(insights[paging.range(at)]) { insight in
                    HzCard(title: nil, description: nil) {
                        VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
                            HzStat(label: insight.title, value: insight.value ?? "n/a", delta: insight.delta,
                                   spark: insight.series, tone: insight.tone)
                            if let text = insight.body {
                                HzWrappedText(text, style: HzDesktopTextStyle(hz.type.sm))
                                    .foregroundStyle(theme.colors.fgMuted)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(insight.title)
                }
            }
            .id(at)
            .transition(.asymmetric(insertion: .offset(y: hz(8)).combined(with: .opacity), removal: .identity))
            if paging.pages > 1 { pager }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Insights")
    }

    private var pager: some View {
        HStack(spacing: hz(T.Space.s4)) {
            HzIconButton(.chevronLeft, label: "Previous page", size: .sm, tooltip: false) { go(at - 1) }
                .disabled(at == 0)
            HStack(spacing: 0) {
                ForEach(0..<paging.pages, id: \.self) { n in
                    HzPressable(action: { go(n) }) { interaction in
                        Capsule()
                            .hzBoxShadow([], fill: n == at ? theme.inkFill : .color(theme.colors.lineStrong),
                                         in: Capsule())
                            .frame(width: n == at ? 16 : 6, height: hz(6)) // web: w-4 / w-1.5, h-1.5
                            .frame(width: hz(26), height: hz(26)) // web: size-hz-control-sm
                            .hzFocusRing(interaction.isFocused, in: Circle())
                    }
                    .accessibilityLabel("Go to page \(n + 1)")
                    .accessibilityAddTraits(n == at ? .isSelected : [])
                }
            }
            HzIconButton(.chevronRight, label: "Next page", size: .sm, tooltip: false) { go(at + 1) }
                .disabled(at == paging.pages - 1)
            Text("Page \(at + 1) of \(paging.pages)")
                .font(HzDesktopTextStyle(hz.type.sm).tabularFont)
                .hzFont(HzDesktopTextStyle(hz.type.sm))
                .foregroundStyle(theme.colors.fgMuted)
                .padding(.leading, hz(T.Space.s8))
                .accessibilityAddTraits(.updatesFrequently)
        }
        .frame(maxWidth: .infinity)
    }
}

/// `grid-template-columns: repeat(n, minmax(0, 1fr))` with one row: `columns` equal columns `spacing` apart, every
/// cell as tall as the tallest (grid items stretch).
struct HzEqualColumns: Layout {
    let columns: Int
    let spacing: CGFloat

    private func column(_ width: CGFloat) -> CGFloat {
        max(0, (width - spacing * CGFloat(columns - 1)) / CGFloat(columns))
    }

    private func rowHeight(_ subviews: Subviews, column: CGFloat?) -> CGFloat {
        subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)).height }.max() ?? 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let width = proposal.width else {
            let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
            return CGSize(width: widest * CGFloat(columns) + spacing * CGFloat(columns - 1),
                          height: rowHeight(subviews, column: nil))
        }
        return CGSize(width: width, height: rowHeight(subviews, column: column(width)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let w = column(bounds.width)
        for (i, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(i) * (w + spacing), y: bounds.minY),
                          proposal: ProposedViewSize(width: w, height: bounds.height))
        }
    }
}
#endif
