#if os(macOS)
import HorizonCore
import SwiftUI

/// Where a tool call is (web `ToolRunData["status"]`).
public enum HzToolRunStatus: String, Sendable, CaseIterable {
    case pending, running, success, error, denied

    /// The spoken status (web `STATUS_TEXT`).
    public var spoken: String {
        switch self {
        case .pending: return "Queued"
        case .running: return "Running"
        case .success: return "Done"
        case .error: return "Failed"
        case .denied: return "Denied"
        }
    }

    /// Still in flight (counts toward "N in progress").
    public var isActive: Bool { self == .pending || self == .running }
}

/// What a tool call's result is (web `resultKind`); it picks the result block's language.
public enum HzToolRunResultKind: String, Sendable, CaseIterable {
    case text, code, diff, json

    /// web `RESULT_LANGUAGE`.
    public var language: String {
        switch self {
        case .text: return "plain"
        case .code: return "kotlin"
        case .diff: return "diff"
        case .json: return "json"
        }
    }
}

/// One argument of a tool call, as shown (web: strings as they are, other values as JSON).
public struct HzToolRunArgument: Sendable, Equatable {
    public var key: String
    public var value: String

    public init(_ key: String, _ value: String) {
        self.key = key
        self.value = value
    }
}

/// One tool invocation an agent made (web `ToolRunData`).
public struct HzToolRunData: Identifiable, Sendable, Equatable {
    public let id: String
    /// e.g. `read_file`, `edit_file`, `bash`, `search`, `web` (picks the icon).
    public var tool: String
    /// The human label, e.g. "Read InvoiceService.kt" (default: the tool).
    public var title: String?
    public var args: [HzToolRunArgument]
    public var result: String?
    public var resultKind: HzToolRunResultKind
    public var status: HzToolRunStatus
    public var durationMs: Int?
    public var error: String?

    public init(id: String, tool: String, title: String? = nil, args: KeyValuePairs<String, String> = [:],
                result: String? = nil, resultKind: HzToolRunResultKind = .text, status: HzToolRunStatus,
                durationMs: Int? = nil, error: String? = nil) {
        self.id = id
        self.tool = tool
        self.title = title
        self.args = args.map { HzToolRunArgument($0.key, $0.value) }
        self.result = result
        self.resultKind = resultKind
        self.status = status
        self.durationMs = durationMs
        self.error = error
    }
}

/// Tool-run labels and counts (web `ToolRun`, `ToolRunGroup`), apart from the views.
public enum HzToolRunLogic {
    /// `340ms` under a second, `4.2s` from one second up (web `formatDuration`).
    public static func formatDuration(_ ms: Int) -> String {
        ms < 1000 ? "\(ms)ms" : String(format: "%.1fs", Double(ms) / 1000)
    }

    /// The tool's glyph (web `TOOL_ICON`), the wrench for unknown tools.
    public static func icon(_ tool: String) -> HzIcon {
        switch tool {
        case "read_file": return .fileText
        case "edit_file": return .edit
        case "bash": return .terminal
        case "search": return .search
        case "web": return .globe
        default: return .tool
        }
    }

    /// Calls still pending or running.
    public static func activeCount(_ calls: [HzToolRunData]) -> Int { calls.filter { $0.status.isActive }.count }

    /// Calls that failed.
    public static func failedCount(_ calls: [HzToolRunData]) -> Int { calls.filter { $0.status == .error }.count }

    /// "Used 1 tool", "Used 3 tools".
    public static func groupLabel(_ calls: [HzToolRunData]) -> String {
        "Used \(calls.count) \(calls.count == 1 ? "tool" : "tools")"
    }

    /// A group opens by default while any call is in flight.
    public static func groupOpensByDefault(_ calls: [HzToolRunData]) -> Bool { activeCount(calls) > 0 }

    /// The row's accessible name: title, status and duration.
    public static func spoken(_ call: HzToolRunData) -> String {
        [call.title ?? call.tool, call.status.spoken, call.durationMs.map(formatDuration)]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

/// One tool call as a raised keycap row (web `ToolRun`): 36 tall, key radius, 10 sideways, the tool glyph, the
/// title (an AI shimmer while running), the status mark, the duration and a chevron that turns when open. Opening
/// it (click, Return or Space) shows the arguments (mono key / value grid), the error and the result in a code block
/// (a diff result tints its lines).
public struct HzToolRun: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let call: HzToolRunData
    let externalOpen: Binding<Bool>?
    let onOpenChange: ((Bool) -> Void)?

    @State private var ownOpen: Bool
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ call: HzToolRunData, open: Binding<Bool>? = nil, defaultOpen: Bool = false,
                onOpenChange: ((Bool) -> Void)? = nil) {
        self.call = call
        self.externalOpen = open
        self.onOpenChange = onOpenChange
        _ownOpen = State(initialValue: defaultOpen)
    }

    private var isOpen: Bool { externalOpen?.wrappedValue ?? ownOpen }

    private var caps: HzDesktopTextStyle { HzDesktopTextStyle.caps(hz.type.xs) }
    private var mono: HzDesktopTextStyle { HzDesktopTextStyle(hz.type.sm, family: .mono) }

    private func toggle() {
        let next = !isOpen
        withAnimation(reduceMotion ? nil : .easeOut(duration: T.Motion.d2)) {
            if let externalOpen { externalOpen.wrappedValue = next } else { ownOpen = next }
        }
        onOpenChange?(next)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
            trigger
            if isOpen { details.transition(.opacity) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private var trigger: some View {
        HzPressable(action: toggle) { interaction in
            HStack(spacing: hz(T.Space.s8)) {
                HzIconView(HzToolRunLogic.icon(call.tool), size: hz(16))
                    .foregroundStyle(theme.colors.fgMuted)
                    .hzAuditTag("toolrun.icon")
                title
                statusMark
                if let ms = call.durationMs {
                    Text(HzToolRunLogic.formatDuration(ms))
                        .font(HzFontRegistry.font(postScriptName: HzDesktopTextStyle(hz.type.sm).postScriptName,
                                                  size: hz.type.sm.size, features: ["tnum"]))
                        .hzFont(HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(theme.colors.fgSubtle)
                        .fixedSize()
                }
                HzIconView(.chevronRight, size: 14)
                    .foregroundStyle(theme.colors.fgSubtle)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .hzAuditTag("toolrun.chevron")
            }
            .padding(.horizontal, hz(T.Space.s10))
            .frame(height: hz(36))
            .frame(maxWidth: .infinity)
            .hzKeycap(hovered: interaction.isHovered, down: interaction.isPressed,
                      in: RoundedRectangle(cornerRadius: hz.radius.key))
            .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.key))
            .hzAuditTag("toolrun.row", radius: hz.radius.key)
        }
        .accessibilityLabel(HzToolRunLogic.spoken(call))
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }

    /// web: `min-w-0 flex-1 truncate`; while running the `hz-ai-shimmer` gradient spans the title's whole flex
    /// width (three times it), so the text shows its first third.
    @ViewBuilder private var title: some View {
        let text = Text(call.title ?? call.tool)
            .hzFont(HzDesktopTextStyle(hz.type.base))
            .lineLimit(1)
            .truncationMode(.tail)
        if call.status == .running {
            let c = theme.colors
            LinearGradient(stops: [
                .init(color: c.fgMuted, location: 0), .init(color: c.aiText1, location: 0.35),
                .init(color: c.aiText2, location: 0.5), .init(color: c.aiText3, location: 0.65),
                .init(color: c.fgMuted, location: 1),
            ], startPoint: .leading, endPoint: UnitPoint(x: 3, y: 0.5))
            .mask(alignment: .leading) { text }
            .frame(maxWidth: .infinity, maxHeight: hz.type.base.lineHeight)
            .hzAuditTag("toolrun.title")
        } else {
            text.foregroundStyle(theme.colors.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hzAuditTag("toolrun.title")
        }
    }

    @ViewBuilder private var statusMark: some View {
        switch call.status {
        case .running: HzSpinner(size: 12, tone: .ai)
        case .success: HzIconView(.check, size: 14).foregroundStyle(HzTone.success.foreground(theme.colors))
        case .error: HzIconView(.error, size: 14).foregroundStyle(HzTone.danger.foreground(theme.colors))
        case .denied: HzIconView(.ban, size: 14).foregroundStyle(HzTone.neutral.foreground(theme.colors))
        case .pending: Circle().fill(theme.colors.fgSubtle).frame(width: hz(6), height: hz(6))
        }
    }

    /// web: `flex-col gap-2.5 px-1 pb-1 pt-1`: Args, the error, Result (or "No details.").
    private var details: some View {
        VStack(alignment: .leading, spacing: hz(T.Space.s10)) {
            if !call.args.isEmpty {
                VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
                    heading("Args")
                    Grid(alignment: .topLeading, horizontalSpacing: hz(T.Space.s12), verticalSpacing: hz(T.Space.s2)) {
                        ForEach(Array(call.args.enumerated()), id: \.offset) { _, arg in
                            GridRow {
                                Text(arg.key).hzFont(mono).foregroundStyle(theme.colors.fgMuted).fixedSize()
                                Text(arg.value).hzFont(mono).foregroundStyle(theme.colors.fg)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Arguments")
            }
            if let error = call.error {
                Text(error)
                    .hzFont(HzDesktopTextStyle(hz.type.sm))
                    .foregroundStyle(theme.colors.dangerFg)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, hz(T.Space.s12))
                    .padding(.vertical, hz(T.Space.s8))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.colors.dangerTint, in: RoundedRectangle(cornerRadius: hz.radius.field))
            }
            if let result = call.result, !result.isEmpty {
                VStack(alignment: .leading, spacing: hz(T.Space.s4)) {
                    heading("Result")
                    HzCodeBlock(code: result, language: call.resultKind.language,
                                variant: call.resultKind == .diff ? .diff : .code, maxHeight: 240, label: "Result")
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Output")
            }
            if call.args.isEmpty && call.error == nil && (call.result ?? "").isEmpty {
                Text("No details.").hzFont(HzDesktopTextStyle(hz.type.sm)).foregroundStyle(theme.colors.fgMuted)
            }
        }
        .padding(hz(T.Space.s4))
        .hzAuditTag("toolrun.details")
    }

    private func heading(_ text: String) -> some View {
        Text(text).hzFont(caps).foregroundStyle(theme.colors.fgSubtle).accessibilityAddTraits(.isHeader)
    }
}

/// "Used N tools" (web `ToolRunGroup`): a 28 tall keycap pill (wrench, sm medium label, a chevron that turns when
/// open), "N in progress" and "N failed" badges beside it, opening to the `HzToolRun` rows 6 apart. Opens by default
/// while a call is in flight.
public struct HzToolRunGroup: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let calls: [HzToolRunData]
    let externalOpen: Binding<Bool>?
    let onOpenChange: ((Bool) -> Void)?

    @State private var ownOpen: Bool
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `defaultOpen` nil: open while any call is pending or running.
    public init(_ calls: [HzToolRunData], open: Binding<Bool>? = nil, defaultOpen: Bool? = nil,
                onOpenChange: ((Bool) -> Void)? = nil) {
        self.calls = calls
        self.externalOpen = open
        self.onOpenChange = onOpenChange
        _ownOpen = State(initialValue: defaultOpen ?? HzToolRunLogic.groupOpensByDefault(calls))
    }

    private var isOpen: Bool { externalOpen?.wrappedValue ?? ownOpen }

    private func toggle() {
        let next = !isOpen
        withAnimation(reduceMotion ? nil : .easeOut(duration: T.Motion.d2)) {
            if let externalOpen { externalOpen.wrappedValue = next } else { ownOpen = next }
        }
        onOpenChange?(next)
    }

    public var body: some View {
        let active = HzToolRunLogic.activeCount(calls), failed = HzToolRunLogic.failedCount(calls)
        VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
            HStack(spacing: hz(T.Space.s6)) {
                HzPressable(action: toggle) { interaction in
                    HStack(spacing: hz(T.Space.s6)) {
                        HzIconView(.tool, size: 14).foregroundStyle(theme.colors.fgMuted)
                            .hzAuditTag("toolgroup.icon")
                        Text(HzToolRunLogic.groupLabel(calls))
                            .hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.medium))
                            .foregroundStyle(theme.colors.fg)
                            .fixedSize()
                        HzIconView(.chevronRight, size: 14).foregroundStyle(theme.colors.fgSubtle)
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                            .hzAuditTag("toolgroup.chevron")
                    }
                    .padding(.leading, hz(T.Space.s10))
                    .padding(.trailing, hz(T.Space.s8))
                    .frame(height: hz(28))
                    .hzKeycap(hovered: interaction.isHovered, down: interaction.isPressed, in: Capsule())
                    .hzFocusRing(interaction.isFocused, in: Capsule())
                    .hzAuditTag("toolgroup.trigger", radius: 14)
                }
                .fixedSize()
                .accessibilityLabel(HzToolRunLogic.groupLabel(calls))
                .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
                if active > 0 { HzBadge("\(active) in progress", tone: .ai, size: .sm) }
                if failed > 0 { HzBadge("\(failed) failed", tone: .danger, size: .sm) }
            }
            if isOpen {
                VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
                    ForEach(calls) { HzToolRun($0) }
                }
                .padding(.top, hz(T.Space.s2))
                .transition(.opacity)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Tool calls")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension HzToolRunData {
    /// The web's `DEMO_TOOL_CALLS`: three finished calls from the InvoiceService → RateTable refactor.
    public static let demo: [HzToolRunData] = [
        HzToolRunData(id: "t1", tool: "read_file", title: "Read InvoiceService.kt",
                      args: ["path": "billing/InvoiceService.kt", "lines": "1-214"],
                      result: "class InvoiceService(\n    private val ledger: Ledger,\n    private val rateTable: "
                          + "RateTable,\n) {\n    fun post(invoice: Invoice): Receipt {",
                      resultKind: .code, status: .success, durationMs: 120),
        HzToolRunData(id: "t2", tool: "edit_file", title: "Edit InvoiceService.kt",
                      args: ["path": "billing/InvoiceService.kt", "replacements": "1"], result: demoEditDiff,
                      resultKind: .diff, status: .success, durationMs: 340),
        HzToolRunData(id: "t3", tool: "bash", title: "./build test --only InvoiceServiceTest",
                      args: ["command": "./build test --only InvoiceServiceTest", "cwd": "billing/"],
                      result: "InvoiceServiceTest\n  posts a ledger entry ........ ok\n  missing rate throws "
                          + "......... ok\n2 passed, 0 failed",
                      status: .success, durationMs: 4200),
    ]

    /// The edit's diff (web `DEMO_EDIT_DIFF`).
    public static let demoEditDiff = """
    @@ InvoiceService.kt
    -    val rate = rates[invoice.currency] ?: defaultRate
    +    val rate = rateTable.lookup(invoice.currency)
    +        ?: throw MissingRateException(invoice.currency)
    """
}
#endif
