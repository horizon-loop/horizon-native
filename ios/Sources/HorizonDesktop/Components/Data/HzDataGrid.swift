#if os(macOS)
import HorizonCore
import SwiftUI

/// Row height of a grid (web `density`): `comfortable` is a list row (`sizes.listRow`), `compact` a dense row
/// (`sizes.row`).
public enum HzDataGridDensity: String, Sendable, CaseIterable { case comfortable, compact }

/// One column of an `HzDataGrid` (web `Column`).
///
/// `value` is the cell's sortable value (web `accessor`); `text` the text the cell shows (default: the value's
/// text); `cell` a custom view instead of the text. Text cells are base (13) on one truncated line; `mono` cells
/// are mono sm; right-aligned sans cells use tabular figures.
public struct HzDataGridColumn<Row>: Identifiable {
    public let key: String
    public let header: String
    public let width: CGFloat?
    public let minWidth: CGFloat?
    public let align: HzColumnAlign
    public let sortable: Bool
    public let mono: Bool
    let value: ((Row) -> HzGridValue)?
    let text: ((Row) -> String)?
    let cell: ((Row) -> AnyView)?

    public var id: String { key }

    /// A text column. `sortable` needs a `value`.
    public init(_ key: String, header: String, width: CGFloat? = nil, minWidth: CGFloat? = nil,
                align: HzColumnAlign = .left, sortable: Bool = false, mono: Bool = false,
                value: ((Row) -> HzGridValue)? = nil, text: ((Row) -> String)? = nil) {
        self.key = key
        self.header = header
        self.width = width
        self.minWidth = minWidth
        self.align = align
        self.sortable = sortable && value != nil
        self.mono = mono
        self.value = value
        self.text = text
        self.cell = nil
    }

    /// A column whose cells are custom views (web `render`). `value` still sorts it and names the row for
    /// assistive technology.
    public init<Cell: View>(_ key: String, header: String, width: CGFloat? = nil, minWidth: CGFloat? = nil,
                            align: HzColumnAlign = .left, sortable: Bool = false, mono: Bool = false,
                            value: ((Row) -> HzGridValue)? = nil, @ViewBuilder cell: @escaping (Row) -> Cell) {
        self.key = key
        self.header = header
        self.width = width
        self.minWidth = minWidth
        self.align = align
        self.sortable = sortable && value != nil
        self.mono = mono
        self.value = value
        self.text = nil
        self.cell = { AnyView(cell($0)) }
    }

    /// The text the column shows (or stands for) in `row` (web `cellText`).
    public func cellText(_ row: Row) -> String { text?(row) ?? value?(row).text ?? "" }

    var spec: HzDataGridLayout.Spec { HzDataGridLayout.Spec(width: width, minWidth: minWidth) }
}

/// Data grid (web `DataGrid`): a card-radius box with a hairline border on the surface; a 32 header of caps labels
/// (panel at 90 %, hairline below) that stays put while the rows scroll; rows `density` tall with a hairline below,
/// hover tint, the `selected` fill when picked; cells 12 sideways.
///
/// Sortable headers are buttons cycling ascending → descending → unsorted with an arrow (shown at 60 % on hover);
/// `selectable` adds a 40 checkbox column whose header box selects all (mixed over a partial selection);
/// `resizableColumns` puts an 8 wide drag handle on each header's right edge (arrows resize by 8; never under 60
/// or the column's `minWidth`). Columns without a width share the free space (`minmax(minWidth, 1fr)`); a grid
/// narrower than its columns' minimums scrolls sideways. Rows are built lazily (only those on screen); `maxHeight`
/// caps the grid and scrolls the rows.
///
/// Keyboard: the rows are one Tab stop; Up/Down, Home/End, Page Up/Page Down move the focused row (clamped), Space
/// toggles its selection, Return activates it. A click activates the row (`onRowActivate`).
public struct HzDataGrid<Row: Identifiable>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let columns: [HzDataGridColumn<Row>]
    let rows: [Row]
    let externalSort: Binding<HzSortState?>?
    let selectable: Bool
    let externalSelection: Binding<Set<Row.ID>>?
    let resizableColumns: Bool
    let stickyHeader: Bool
    let density: HzDataGridDensity
    let maxHeight: CGFloat?
    let loading: Bool
    let label: String?
    let emptyState: AnyView
    let onRowActivate: ((Row) -> Void)?

    @State private var ownSort: HzSortState?
    @State private var ownSelection: Set<Row.ID>
    /// Widths the user dragged columns to, by key.
    @State private var resized: [String: CGFloat] = [:]
    /// The row keyboard focus is on.
    @State private var cursor: Row.ID?
    @State private var keyboardFocus = false
    @State private var clickFocus = false
    @State private var availableWidth: CGFloat?
    @State private var viewport: CGFloat = 0
    @FocusState private var rowsFocused: Bool
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzDesktopSizes) private var sizes
    @Environment(\.hzStaticRendering) private var isStatic

    /// The header height (web `h-8`).
    static var headerHeight: CGFloat { 32 }

    /// - Parameters:
    ///   - sort / selection: controlled state; when nil the grid keeps its own, starting at `defaultSort` /
    ///     `defaultSelection`.
    ///   - stickyHeader: the header stays while the rows scroll (default); false scrolls it with them.
    ///   - maxHeight: the grid's tallest (border included); the rows scroll past it.
    ///   - loading: six skeleton rows instead of the rows.
    ///   - emptyState: shown when there are no rows (sm, muted); nil shows the compact "No results" state.
    public init(columns: [HzDataGridColumn<Row>], rows: [Row], sort: Binding<HzSortState?>? = nil,
                defaultSort: HzSortState? = nil, selectable: Bool = false, selection: Binding<Set<Row.ID>>? = nil,
                defaultSelection: Set<Row.ID> = [], resizableColumns: Bool = false, stickyHeader: Bool = true,
                density: HzDataGridDensity = .comfortable, maxHeight: CGFloat? = nil, loading: Bool = false,
                emptyState: String? = nil, accessibilityLabel: String? = nil,
                onRowActivate: ((Row) -> Void)? = nil) {
        self.init(columns: columns, rows: rows, sort: sort, defaultSort: defaultSort, selectable: selectable,
                  selection: selection, defaultSelection: defaultSelection, resizableColumns: resizableColumns,
                  stickyHeader: stickyHeader, density: density, maxHeight: maxHeight, loading: loading,
                  accessibilityLabel: accessibilityLabel, onRowActivate: onRowActivate) {
            if let emptyState { HzDataGridEmptyText(emptyState) } else { HzDataGridNoResults() }
        }
    }

    /// A grid with a custom empty state (web `emptyState` node).
    public init<Empty: View>(columns: [HzDataGridColumn<Row>], rows: [Row], sort: Binding<HzSortState?>? = nil,
                             defaultSort: HzSortState? = nil, selectable: Bool = false,
                             selection: Binding<Set<Row.ID>>? = nil, defaultSelection: Set<Row.ID> = [],
                             resizableColumns: Bool = false, stickyHeader: Bool = true,
                             density: HzDataGridDensity = .comfortable, maxHeight: CGFloat? = nil,
                             loading: Bool = false, accessibilityLabel: String? = nil,
                             onRowActivate: ((Row) -> Void)? = nil, @ViewBuilder emptyState: () -> Empty) {
        self.columns = columns
        self.rows = rows
        self.externalSort = sort
        self.selectable = selectable
        self.externalSelection = selection
        self.resizableColumns = resizableColumns
        self.stickyHeader = stickyHeader
        self.density = density
        self.maxHeight = maxHeight
        self.loading = loading
        self.label = accessibilityLabel
        self.emptyState = AnyView(emptyState())
        self.onRowActivate = onRowActivate
        _ownSort = State(initialValue: defaultSort)
        _ownSelection = State(initialValue: defaultSelection)
    }

    // MARK: State

    private var sort: HzSortState? { externalSort?.wrappedValue ?? ownSort }
    private func setSort(_ value: HzSortState?) {
        if let externalSort { externalSort.wrappedValue = value } else { ownSort = value }
    }

    private var selection: Set<Row.ID> { externalSelection?.wrappedValue ?? ownSelection }
    private func setSelection(_ value: Set<Row.ID>) {
        if let externalSelection { externalSelection.wrappedValue = value } else { ownSelection = value }
    }

    private var rowHeight: CGFloat { density == .compact ? sizes.row : sizes.listRow }

    private var specs: [HzDataGridLayout.Spec] {
        columns.map { HzDataGridLayout.Spec(width: resized[$0.key] ?? $0.width, minWidth: $0.minWidth) }
    }

    private var sortedRows: [Row] {
        HzDataGridLogic.sorted(rows, by: sort, value: sort.flatMap { s in columns.first { $0.key == s.key }?.value })
    }

    /// The column widths on screen (for resizing from where the column is).
    private var currentWidths: [CGFloat] {
        let minTotal = HzDataGridLayout.minimumWidth(specs, selectable: selectable)
        let inner = max((availableWidth ?? 0) - 2, minTotal) - (selectable ? HzDataGridLayout.selectColumn : 0)
        return HzDataGridLayout.columnWidths(specs, available: inner)
    }

    // MARK: Body

    public var body: some View {
        let sorted = sortedRows
        let minTotal = HzDataGridLayout.minimumWidth(specs, selectable: selectable)
        let overflows = !isStatic && (availableWidth.map { $0 - 2 < minTotal } ?? false)
        let content = VStack(alignment: .leading, spacing: 0) {
            if stickyHeader || loading || sorted.isEmpty { header }
            if loading {
                skeleton
            } else if sorted.isEmpty {
                // web: the empty row spans the viewport, not the scrolled column width
                emptyRow.frame(width: overflows ? availableWidth.map { $0 - 2 } : nil)
            } else {
                rowsRegion(sorted)
            }
        }
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        return Group {
            if overflows {
                ScrollView(.horizontal) { content.frame(width: minTotal) }
                    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            } else {
                content
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: hz.radius.card - 1))
        .padding(1)
        .background(theme.colors.surface, in: shape)
        .overlay { shape.strokeBorder(theme.colors.line, lineWidth: 1) }
        .onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { availableWidth = $0 })
        .hzAuditTag("datagrid", radius: hz.radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label ?? "")
        .accessibilityValue(loading ? "loading" : "\(rows.count) rows")
    }

    // MARK: Header

    private var header: some View {
        let ids = rows.map(\.id)
        let all = HzDataGridLogic.selectAllState(rows: ids, selected: selection)
        let widths = currentWidths
        return HzDataGridRowLayout(specs: specs, selectable: selectable) {
            if selectable {
                HzCheckbox(checked: Binding(get: { all },
                                            set: { _ in setSelection(HzDataGridLogic.toggledAll(rows: ids,
                                                                                                selected: selection)) }))
                    .disabled(loading || rows.isEmpty)
                    .accessibilityLabel("Select all rows")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .hzAuditTag("datagrid.selectall")
            }
            ForEach(Array(columns.enumerated()), id: \.element.key) { index, column in
                headerCell(column, width: widths[index])
            }
        }
        .frame(height: hz(Self.headerHeight))
        .background { Rectangle().fill(theme.colors.panel.opacity(0.9)) }
        .overlay(alignment: .bottom) { theme.colors.line.frame(height: 1) }
        .hzAuditTag("datagrid.header")
    }

    private func headerCell(_ column: HzDataGridColumn<Row>, width: CGFloat) -> some View {
        let active = sort?.key == column.key
        return Group {
            if column.sortable {
                HzPressable(action: { setSort(HzDataGridLogic.nextSort(sort, clicking: column.key)) }) { interaction in
                    HzDataGridSortLabel(title: column.header, active: active, descending: active && sort?.direction == .desc,
                                        interaction: interaction)
                }
                .padding(.horizontal, -hz(T.Space.s6)) // web: -mx-1.5 (the button's padding hangs outside the cell's)
                .accessibilityLabel(column.header)
                .accessibilityValue(active ? (sort?.direction == .asc ? "sorted ascending" : "sorted descending") : "")
            } else {
                Text(column.header)
                    .hzFont(.caps(hz.type.xs))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .lineLimit(1)
            }
        }
        .hzAuditTag("datagrid.header.\(column.key).label")
        .padding(.horizontal, hz(T.Space.s12))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: column.align.frame)
        .overlay(alignment: .trailing) {
            if resizableColumns {
                HzDataGridResizeHandle(title: column.header, width: width, minWidth: column.minWidth) { new in
                    resized[column.key] = new
                }
            }
        }
        .hzAuditTag("datagrid.header.\(column.key)")
    }

    // MARK: Rows

    private func rowsRegion(_ sorted: [Row]) -> some View {
        let total = CGFloat(sorted.count) * rowHeight + (stickyHeader ? 0 : hz(Self.headerHeight))
        let cap = maxHeight.map { $0 - 2 - (stickyHeader ? hz(Self.headerHeight) : 0) } ?? .infinity
        let height = max(0, min(total, cap))
        let ids = sorted.map(\.id)
        let stop = HzListNavigation.tabStop(focused: cursor, selected: nil, in: ids)
        return Group {
            if isStatic {
                // Still renders (ImageRenderer) cannot draw an NSScrollView: the rows that fit, clipped.
                let shown = HzDataGridLayout.visibleRows(offset: 0, viewport: height, rowHeight: rowHeight,
                                                         count: sorted.count)
                VStack(spacing: 0) {
                    ForEach(sorted[shown]) { rowView($0, ring: false) }
                }
                .frame(height: height, alignment: .top)
                .clipped()
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 0) {
                            if !stickyHeader { header }
                            ForEach(sorted) { row in
                                rowView(row, ring: rowsFocused && keyboardFocus && stop == row.id).id(row.id)
                            }
                        }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: cursor) { _, id in
                        if let id, keyboardFocus { proxy.scrollTo(id) }
                    }
                }
                .frame(minHeight: 0, idealHeight: height, maxHeight: height)
                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { viewport = $0 })
            }
        }
        .focusable(!isStatic, interactions: .edit)
        .focused($rowsFocused)
        .hzFocusScopeItem($rowsFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { handleKey($0, sorted) }
        .onChange(of: rowsFocused) { _, focused in
            keyboardFocus = focused && !clickFocus
            clickFocus = false
        }
    }

    private func rowView(_ row: Row, ring: Bool) -> some View {
        HzDataGridRowView(
            columns: columns, specs: specs, selectable: selectable, row: row,
            isSelected: selection.contains(row.id), ring: ring, height: rowHeight, animated: !isStatic,
            onToggle: {
                cursor = row.id
                setSelection(HzDataGridLogic.toggled(row.id, in: selection))
            },
            onClick: {
                if !rowsFocused { clickFocus = true }
                keyboardFocus = false
                rowsFocused = true
                cursor = row.id
                onRowActivate?(row)
            })
    }

    private func handleKey(_ press: KeyPress, _ sorted: [Row]) -> KeyPress.Result {
        if press.modifiers.contains(.command) || press.modifiers.contains(.control) || press.modifiers.contains(.option) {
            return .ignored
        }
        let ids = sorted.map(\.id)
        let stop = HzListNavigation.tabStop(focused: cursor, selected: nil, in: ids)
        if let key = HzListKey(press.key) {
            let page = HzDataGridLayout.pageSize(viewport: viewport, rowHeight: rowHeight)
            guard let to = HzListNavigation.target(key, from: stop, in: ids, page: page) else { return .ignored }
            keyboardFocus = true
            cursor = to
            return .handled
        }
        guard let stop, let row = sorted.first(where: { $0.id == stop }) else { return .ignored }
        switch press.key {
        case .return:
            keyboardFocus = true
            onRowActivate?(row)
            return .handled
        case .space:
            keyboardFocus = true
            if selectable { setSelection(HzDataGridLogic.toggled(stop, in: selection)) }
            return .handled
        default:
            return .ignored
        }
    }

    // MARK: Empty and loading

    private var emptyRow: some View {
        emptyState
            .frame(maxWidth: .infinity)
            .hzAuditTag("datagrid.empty.content")
            .padding(.horizontal, hz(T.Space.s12))
            .padding(.vertical, hz(T.Space.s24))
            .frame(maxWidth: .infinity, minHeight: HzDesktopSizes.comfortable.listRow)
            .hzAuditTag("datagrid.empty")
    }

    private var skeleton: some View {
        let fractions: [CGFloat] = [0.66, 0.5, 0.75, 0.33, 0.5] // web: SKELETON_W
        return VStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { i in
                HzDataGridRowLayout(specs: specs, selectable: selectable) {
                    if selectable { Color.clear }
                    ForEach(Array(columns.enumerated()), id: \.element.key) { j, column in
                        HzSkeletonBar(fraction: fractions[(i + j) % fractions.count])
                            .padding(.horizontal, hz(T.Space.s12))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(height: rowHeight)
                .overlay(alignment: .bottom) { theme.colors.line.frame(height: 1) }
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Parts

/// A grid row's cells side by side at the column widths (`HzDataGridLayout`): the row reports the width it is
/// offered and lays its cells out at least at the columns' minimum total (the overflow scrolls or clips).
struct HzDataGridRowLayout: Layout {
    let specs: [HzDataGridLayout.Spec]
    let selectable: Bool

    private func widths(_ width: CGFloat) -> [CGFloat] {
        let minTotal = HzDataGridLayout.minimumWidth(specs, selectable: selectable)
        let select = selectable ? HzDataGridLayout.selectColumn : 0
        let columns = HzDataGridLayout.columnWidths(specs, available: max(width, minTotal) - select)
        return (selectable ? [select] : []) + columns
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? HzDataGridLayout.minimumWidth(specs, selectable: selectable)
        if let height = proposal.height { return CGSize(width: width, height: height) }
        let height = zip(subviews, widths(width))
            .map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths(bounds.width)) {
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width
        }
    }
}

/// A sortable header's button face: caps label and the 12 arrow 4 after it, 6 × 2 padding, chip radius; the
/// active column and hover show the label in the foreground; the arrow points up ascending, down descending.
private struct HzDataGridSortLabel: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let title: String
    let active: Bool
    let descending: Bool
    let interaction: HzInteraction
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HStack(spacing: hz(T.Space.s4)) {
            Text(title).hzFont(.caps(hz.type.xs)).lineLimit(1)
            HzIconView(.arrowUp, size: 12)
                .opacity(active ? 1 : interaction.isHovered ? 0.6 : 0)
                .rotationEffect(.degrees(descending ? 180 : 0))
        }
        .foregroundStyle(active || interaction.isHovered ? theme.colors.fg : theme.colors.fgSubtle)
        .padding(.horizontal, hz(T.Space.s6))
        .padding(.vertical, hz(T.Space.s2))
        .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.chip))
        .animation(.easeOut(duration: T.Motion.d1), value: interaction)
        .animation(.easeOut(duration: T.Motion.d2), value: descending)
    }
}

/// A column's resize handle (web `role="separator"`): 8 wide on the header's right edge, 4 in from top and bottom,
/// a strong hairline down its middle, the hover tint under the pointer. Drag resizes; focused, Left/Right step 8.
private struct HzDataGridResizeHandle: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let title: String
    let width: CGFloat
    let minWidth: CGFloat?
    let onResize: (CGFloat) -> Void

    @State private var hovered = false
    @State private var start: CGFloat?
    @FocusState private var focused: Bool
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.chip)
        ZStack {
            shape.fill(hovered || start != nil ? theme.colors.hover : .clear)
            theme.colors.lineStrong.frame(width: 1)
        }
        .frame(width: hz(T.Space.s8))
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .hzCursor(.resizeLeftRight)
        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .onChanged { drag in
                let from = start ?? width
                start = from
                onResize(HzDataGridLayout.resized(from, by: drag.translation.width, minWidth: minWidth))
            }
            .onEnded { _ in start = nil })
        .focusable(interactions: .activate)
        .focused($focused)
        .hzFocusScopeItem($focused)
        .focusEffectDisabled()
        .hzFocusRing(focused, in: shape)
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            let step = press.key == .rightArrow ? HzDataGridLayout.keyStep : -HzDataGridLayout.keyStep
            onResize(HzDataGridLayout.resized(width, by: step, minWidth: minWidth))
            return .handled
        }
        .hzAuditTag("datagrid.resize")
        .accessibilityElement()
        .accessibilityLabel("Resize \(title)")
        .accessibilityValue("\(Int(width))")
        .accessibilityAdjustableAction { direction in
            let step = direction == .increment ? HzDataGridLayout.keyStep : -HzDataGridLayout.keyStep
            onResize(HzDataGridLayout.resized(width, by: step, minWidth: minWidth))
        }
        .padding(.vertical, hz(T.Space.s4)) // web: inset-y-1
    }
}

/// One data row: the checkbox cell (a click toggles the row, it is not a Tab stop) and the column cells, the
/// hover tint or the selected fill, a hairline below, the focus ring when it holds keyboard focus.
private struct HzDataGridRowView<Row: Identifiable>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let columns: [HzDataGridColumn<Row>]
    let specs: [HzDataGridLayout.Spec]
    let selectable: Bool
    let row: Row
    let isSelected: Bool
    let ring: Bool
    let height: CGFloat
    let animated: Bool
    let onToggle: () -> Void
    let onClick: () -> Void

    @State private var hovered = false
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HzDataGridRowLayout(specs: specs, selectable: selectable) {
            if selectable {
                HzPressable(focusable: false, action: onToggle) { interaction in
                    HzCheckboxBox(checked: isSelected ? .checked : .unchecked, interaction: interaction)
                        .padding(.top, 1) // web: the checkbox's mt-px
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture {} // web: the cell stops the click (no row activation)
                .accessibilityLabel("Select \(columns.first?.cellText(row) ?? "row")")
                .accessibilityValue(isSelected ? "checked" : "unchecked")
            }
            ForEach(columns) { column in cell(column) }
        }
        .foregroundStyle(theme.colors.fg)
        .frame(height: height)
        .background { Rectangle().fill(isSelected ? theme.colors.selected : hovered ? theme.colors.hover : .clear) }
        .overlay(alignment: .bottom) { theme.colors.line.frame(height: 1) }
        .hzAuditTag("datagrid.row")
        .hzFocusRing(ring, in: Rectangle())
        .zIndex(ring ? 1 : 0)
        .animation(animated ? .easeOut(duration: T.Motion.d1) : nil, value: hovered)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .onTapGesture(perform: onClick)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private func cell(_ column: HzDataGridColumn<Row>) -> some View {
        Group {
            if let cell = column.cell {
                cell(row).font(HzDesktopTextStyle(hz.type.base).font)
            } else if column.mono {
                Text(column.cellText(row))
                    .hzFont(HzDesktopTextStyle(hz.type.sm, family: .mono))
                    .lineLimit(1)
            } else if column.align == .right {
                let style = HzDesktopTextStyle(hz.type.base)
                Text(column.cellText(row))
                    // web: hz-tabular (the Text's own font wins over the style's)
                    .font(HzFontRegistry.font(postScriptName: style.postScriptName, size: style.size, features: ["tnum"]))
                    .hzFont(style)
                    .lineLimit(1)
            } else {
                Text(column.cellText(row))
                    .hzFont(HzDesktopTextStyle(hz.type.base))
                    .lineLimit(1)
            }
        }
        .hzAuditTag("datagrid.cell.\(column.key).content")
        .padding(.horizontal, hz(T.Space.s12))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: column.align.frame)
        .hzAuditTag("datagrid.cell.\(column.key)")
    }
}

/// A text empty state (web `emptyState` string): sm, muted, centred.
struct HzDataGridEmptyText: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let text: String
    @Environment(\.hzDesktopTheme) private var theme

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).hzFont(HzDesktopTextStyle(hz.type.sm))
            .foregroundStyle(theme.colors.fgMuted)
            .multilineTextAlignment(.center)
    }
}

/// The default empty state (web `EmptyState size="sm"` with the search icon, "No results"): a 40 hover-2 tile with
/// the 20 icon, the title (md semibold) 8 below, 16 × 24 padding.
struct HzDataGridNoResults: View {
    @Environment(\.hzDesktopMetrics) private var hz
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        VStack(spacing: hz(T.Space.s8)) {
            HzIconView(.search, size: 20)
                .foregroundStyle(theme.colors.fgMuted)
                .frame(width: hz(40), height: hz(40))
                .background(theme.colors.hover2, in: RoundedRectangle(cornerRadius: hz.radius.card))
                .accessibilityHidden(true)
            Text("No results")
                .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                .foregroundStyle(theme.colors.fg)
        }
        .padding(.horizontal, hz(T.Space.s16))
        .padding(.vertical, hz(T.Space.s24))
    }
}

/// A loading placeholder bar (web `Skeleton`, 10 tall, chip radius): `fraction` of the width, a hover-2 → pressed
/// sweep that loops (at rest in stills and with Reduce Motion).
struct HzSkeletonBar: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let fraction: CGFloat
    @State private var phase: CGFloat = 0
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width * fraction
            // web: a 200 % wide gradient (hover-2, pressed, hover-2) whose position sweeps.
            LinearGradient(colors: [theme.colors.hover2, theme.colors.pressed, theme.colors.hover2],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: width * 2)
                .offset(x: -width * phase)
                .frame(width: width, alignment: .leading)
                .clipShape(RoundedRectangle(cornerRadius: hz.radius.chip))
        }
        .frame(height: hz(10))
        .onAppear {
            guard !isStatic && !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { phase = 1 }
        }
    }
}
#endif
