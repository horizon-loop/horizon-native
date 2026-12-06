#if os(macOS)
import AppKit
import HorizonCore
import SwiftUI

// ReviewFinding (web `ReviewFinding`, "Finding card").

/// A finding's severity badge (web `SeverityBadge`): 18 high, 7 sideways, full radius, xs medium, an 11 icon.
/// Blocker: danger fill, on-fill text, alert; major: warning tint, triangle; minor: info tint, info; nit: hover-2,
/// muted, minus.
struct HzSeverityBadge: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let severity: HzFindingSeverity
    var width: CGFloat?
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let c = theme.colors
        let (fill, fg, icon): (Color, Color, HzIcon) = {
            switch severity {
            case .blocker: return (c.danger, c.onFill, .error)
            case .major: return (c.warningTint, c.warningFg, .warning)
            case .minor: return (c.infoTint, c.infoFg, .info)
            case .nit: return (c.hover2, c.fgMuted, .minus)
            }
        }()
        HStack(spacing: hz(T.Space.s4)) {
            HzIconView(icon, size: 11)
            Text(severity.label).hzFont(HzDesktopTextStyle(hz.type.xs, weight: T.Typography.Weight.medium))
                .fixedSize()
        }
        .foregroundStyle(fg)
        .padding(.horizontal, hz(7))
        .frame(width: width, height: hz(18))
        .background(Capsule().fill(fill))
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// The finding's location (web `Location`): 22 high, 8 sideways, chip radius, hover-2, mono sm accent text after a
/// 12 file icon.
struct HzFindingLocation: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let finding: HzFinding
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HStack(spacing: hz(5)) {
            HzIconView(.fileCode, size: 12)
            Text(verbatim: "\(finding.file):\(HzReviewFindingLogic.span(finding))")
                .hzFont(HzDesktopTextStyle(hz.type.sm, family: .mono))
                .lineLimit(1).truncationMode(.tail)
        }
        .foregroundStyle(theme.colors.accentFg)
        .padding(.horizontal, hz(T.Space.s8))
        .frame(height: hz(22))
        .background(RoundedRectangle(cornerRadius: hz.radius.chip).fill(theme.colors.hover2))
    }
}

/// A code block of the card (web `BLOCK`): inset, line-soft ring, card radius, clipped; a 32 panel header (12 in,
/// 6 at the end, 8 apart) over a line-soft hairline; then the body, 6 above and below, scrolling sideways.
struct HzFindingCodeBlock<Header: View, Rows: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    @ViewBuilder let header: Header
    @ViewBuilder let rows: Rows
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: hz(T.Space.s8)) { header }
                .padding(.leading, hz(T.Space.s12))
                .padding(.trailing, hz(T.Space.s6))
                .frame(maxWidth: .infinity, minHeight: hz(32), maxHeight: hz(32), alignment: .leading)
                .background(theme.colors.panel)
                .overlay(alignment: .bottom) { theme.colors.lineSoft.frame(height: 1) }
            HzDiffSideScroll { VStack(alignment: .leading, spacing: 0) { rows } }
                .padding(.vertical, hz(T.Space.s6))
        }
        .clipShape(shape)
        .hzBoxShadow([theme.ring(theme.colors.lineSoft)], fill: .color(theme.colors.inset), in: shape)
    }
}

/// A line number (web `NUM`): mono xs subtle, tabular, right-aligned in `width` with `trailing` room after it.
private struct HzFindingNumber: View {
    let number: Int?
    let width: CGFloat
    let trailing: CGFloat
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        HzTabularText(number.map(String.init) ?? "", HzDesktopTextStyle(family: .mono, size: 11, lineHeight: 20))
            .foregroundStyle(theme.colors.fgSubtle)
            .padding(.trailing, trailing)
            .frame(width: width, alignment: .trailing)
            .accessibilityHidden(true)
    }
}

/// One code review finding, ready to act on (web `ReviewFinding`): the severity, the title and file:line, the excerpt
/// with the flagged lines tinted, the reasoning, the suggested fix as a diff, Apply fix / Reply / Dismiss and the
/// replies. The review's other findings collapse into a list under it; choosing one opens it in the card. A resolved
/// or dismissed finding collapses, struck through, with Reopen.
///
/// The user's Apply fix, Dismiss and Reopen show at once and hold until the finding's `status` changes; a reply shows
/// at once and stays until its `replies` change. `active` is controlled when bound (default: the first unsettled
/// finding).
public struct HzReviewFinding: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let findings: [HzFinding]
    let externalActive: Binding<String>?
    let applyHint: String?
    let disabled: Bool
    let onApplyFix: ((String) -> Void)?
    let onReply: ((String, String) -> Void)?
    let onDismiss: ((String) -> Void)?
    let onReopen: ((String) -> Void)?

    @State private var ownActive: String?
    @State private var local: [String: HzReviewFindingLogic.LocalStatus] = [:]
    @State private var echo: [String: HzThreadEcho] = [:]
    @State private var replying = false
    @State private var copied = false
    @State private var width: CGFloat = 0
    @Environment(\.hzDesktopTheme) private var theme

    public init(findings: [HzFinding], active: Binding<String>? = nil, defaultActive: String? = nil,
                applyHint: String? = nil, disabled: Bool = false, onApplyFix: ((String) -> Void)? = nil,
                onReply: ((String, String) -> Void)? = nil, onDismiss: ((String) -> Void)? = nil,
                onReopen: ((String) -> Void)? = nil) {
        self.findings = findings
        self.externalActive = active
        self.applyHint = applyHint
        self.disabled = disabled
        self.onApplyFix = onApplyFix
        self.onReply = onReply
        self.onDismiss = onDismiss
        self.onReopen = onReopen
        _ownActive = State(initialValue: defaultActive)
    }

    private var narrow: Bool { width > 0 && width < 512 }
    private func status(_ finding: HzFinding) -> HzFindingStatus { HzReviewFindingLogic.status(of: finding, local: local) }

    private var current: HzFinding? {
        let id = externalActive?.wrappedValue ?? ownActive
        return findings.first { $0.id == id } ?? HzReviewFindingLogic.firstActive(findings, local: local)
    }

    private func set(_ id: String, _ status: HzFindingStatus, announce: String) {
        local[id] = .init(base: findings.first { $0.id == id }?.status, status: status)
        AccessibilityNotification.Announcement(announce).post()
    }

    private func open(_ id: String) {
        replying = false
        if let externalActive { externalActive.wrappedValue = id } else { ownActive = id }
    }

    public var body: some View {
        if let finding = current {
            let others = findings.filter { $0.id != finding.id }
            VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
                if status(finding).isSettled { settledCard(finding) } else { card(finding) }
                if !others.isEmpty { othersCard(others) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(HzMeasuredWidth(width: $width))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Review findings")
        }
    }

    // MARK: The open finding

    private func card(_ f: HzFinding) -> some View {
        let state = status(f)
        let found = HzReviewFindingLogic.found(f)
        let replies = HzThreadEcho.shown(f.replies, echo: echo[f.id])
        return VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            HStack(alignment: .top, spacing: hz(T.Space.s10)) {
                HzSeverityBadge(severity: f.severity).padding(.top, 1)
                VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
                    HzWrappedText(f.title, style: HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                        .foregroundStyle(theme.colors.fg)
                        .accessibilityAddTraits(.isHeader)
                    if !found.isEmpty {
                        Text(verbatim: found).hzFont(HzDesktopTextStyle(hz.type.xs))
                            .foregroundStyle(theme.colors.fgSubtle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if !narrow {
                    HzFindingLocation(finding: f)
                        .frame(maxWidth: width > 0 ? width * 0.45 : nil, alignment: .trailing)
                        .fixedSize(horizontal: width == 0, vertical: false)
                }
            }
            .hzAuditTag("finding.header")
            if narrow { HzFindingLocation(finding: f) }
            if f.code != nil { excerpt(f) }
            if let reasoning = f.reasoning {
                HzAgentText(text: reasoning, style: HzDesktopTextStyle(family: .sans, size: 13, lineHeight: 19))
            }
            if !f.fix.isEmpty { fix(f) }
            actions(f, state: state)
            if !replies.isEmpty || replying {
                HzThreadSection {
                    if !replies.isEmpty { HzThreadMessages(replies) }
                    if replying {
                        HzReplyField(placeholder: "Reply to the reviewer…", label: "Reply to: \(f.title)",
                                     disabled: disabled, autoFocus: true,
                                     onSend: { text in
                                         echo[f.id] = HzThreadEcho.adding(text, to: f.replies, echo: echo[f.id])
                                         onReply?(f.id, text)
                                     },
                                     onCancel: { replying = false })
                    }
                }
            }
        }
        .hzAuditTag("finding.content")
        .padding(narrow ? 14 : hz(T.Space.s16))
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzAgentCard()
        .hzAuditTag("finding", radius: hz.radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(f.title)
    }

    private func excerpt(_ f: HzFinding) -> some View {
        let (start, texts) = HzReviewFindingLogic.excerpt(f)
        let lines = HzSyntax.highlight(f.code ?? "", language: HzCodeLanguage.of(fileName: f.file))
        let name = HzReviewFindingLogic.baseName(f.file)
        let tint = flagTint(f.severity)
        return HzFindingCodeBlock {
            HzIconView(.fileCode, size: 14).foregroundStyle(theme.colors.fgMuted)
            Text(verbatim: name).hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.medium))
                .foregroundStyle(theme.colors.fg).lineLimit(1).truncationMode(.tail)
            if let tag = HzReviewFindingLogic.languageTag(f.file) {
                Text(verbatim: tag).hzFont(.caps(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle).fixedSize()
            }
            Spacer(minLength: 0)
            Text(verbatim: "lines \(start)–\(start + texts.count - 1)").hzFont(HzDesktopTextStyle(hz.type.xs))
                .foregroundStyle(theme.colors.fgSubtle).fixedSize()
        } rows: {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                let number = start + index
                let flagged = HzReviewFindingLogic.isFlagged(number, in: f)
                HStack(spacing: 0) {
                    HzFindingNumber(number: number, width: narrow ? 30 : 40, trailing: narrow ? 8 : 12)
                    HzDiffText(line: line).padding(.trailing, hz(T.Space.s12))
                }
                .frame(maxWidth: .infinity, minHeight: hz(20), alignment: .leading)
                .background(flagged ? tint : .clear)
                .accessibilityElement(children: .combine)
                .accessibilityLabel((flagged ? "Flagged: " : "") + line.text)
            }
        }
        .accessibilityLabel("\(name), lines \(start) to \(start + texts.count - 1)")
    }

    private func flagTint(_ severity: HzFindingSeverity) -> Color {
        switch severity {
        case .blocker: return theme.colors.danger.opacity(0.11)
        case .major: return theme.colors.warning.opacity(0.12)
        case .minor: return theme.colors.info.opacity(0.11)
        case .nit: return theme.colors.hover2
        }
    }

    private func fix(_ f: HzFinding) -> some View {
        let rows = HzReviewFindingLogic.fixRows(f)
        let language = HzCodeLanguage.of(fileName: f.file)
        let added = rows.filter { $0.sign == .add }.count, removed = rows.filter { $0.sign == .remove }.count
        let mono = HzDesktopTextStyle(hz.type.xs, family: .mono, weight: T.Typography.Weight.medium)
        return HzFindingCodeBlock {
            HzIconView(.wand, size: 14).foregroundStyle(theme.colors.ai2)
            Text("Suggested fix").hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.medium))
                .foregroundStyle(theme.colors.fg).fixedSize()
            HStack(spacing: mono.spaceWidth) {
                Text(verbatim: "+\(added)").foregroundStyle(theme.colors.successFg)
                Text(verbatim: "−\(removed)").foregroundStyle(theme.colors.dangerFg)
            }
            .hzFont(mono).fixedSize()
            Spacer(minLength: 0)
            hzRoundButton(copied ? .check : .copy, label: copied ? "Copied" : "Copy fix", variant: .ghost) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(HzReviewFindingLogic.fixedText(rows), forType: .string)
                copied = true
                AccessibilityNotification.Announcement("Copied").post()
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            }
        } rows: {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                let numberWidth: CGFloat = narrow ? 30 : 34
                let line = Self.fixLine(row, language: language)
                HStack(spacing: 0) {
                    HzFindingNumber(number: row.oldNumber, width: numberWidth, trailing: 8)
                    HzFindingNumber(number: row.newNumber, width: numberWidth, trailing: 8)
                    Text(row.sign == .add ? "+" : row.sign == .remove ? "−" : "")
                        .hzFont(HzDesktopTextStyle(family: .mono, size: 12, lineHeight: 20))
                        .foregroundStyle(row.sign == .add ? theme.colors.successFg : theme.colors.dangerFg)
                        .frame(width: hz(16))
                        .accessibilityHidden(true)
                    HzDiffText(line: line).padding(.trailing, hz(T.Space.s12))
                }
                .frame(maxWidth: .infinity, minHeight: hz(20), alignment: .leading)
                .background(row.sign == .add ? theme.colors.successTint
                    : row.sign == .remove ? theme.colors.dangerTint : .clear)
            }
        }
        .accessibilityLabel("Suggested fix")
    }

    /// A fix row's text, highlighted, marked added or removed (removals are struck after their indentation).
    static func fixLine(_ row: HzReviewFindingLogic.FixRow, language: HzCodeLanguage) -> HzCodeLine {
        var line = HzSyntax.highlight(row.text, language: language).first ?? HzCodeLine([HzCodeToken(row.text)])
        line.diff = row.sign == .add ? .add : row.sign == .remove ? .remove : nil
        return line
    }

    private func actions(_ f: HzFinding, state: HzFindingStatus) -> some View {
        let busy = disabled || state == .applying
        let size: HzControlSize = narrow ? .lg : .sm
        return HStack(spacing: hz(T.Space.s8)) {
            if !f.fix.isEmpty {
                HzButton("Apply fix", variant: .primary, size: size, isLoading: state == .applying, fullWidth: narrow,
                         leading: .check) {
                    set(f.id, .resolved, announce: "Fix applied")
                    onApplyFix?(f.id)
                }
                .disabled(disabled)
            }
            HzButton("Reply", variant: .secondary, size: size, fullWidth: narrow, leading: .reply) { replying = true }
                .disabled(busy)
                .accessibilityValue(replying ? "expanded" : "collapsed")
            HzButton("Dismiss", variant: .ghost, size: size, fullWidth: narrow, leading: .close) {
                replying = false
                set(f.id, .dismissed, announce: "Finding dismissed")
                onDismiss?(f.id)
            }
            .disabled(busy)
            if let applyHint, !narrow {
                Text(verbatim: applyHint).hzFont(HzDesktopTextStyle(hz.type.xs))
                    .foregroundStyle(theme.colors.fgSubtle)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .hzAuditTag("finding.actions")
    }

    // MARK: Settled and the others

    private func settledCard(_ f: HzFinding) -> some View {
        HStack(spacing: hz(T.Space.s10)) {
            HzSeverityBadge(severity: f.severity)
            settledRow(f, status: status(f))
        }
        .padding(.vertical, hz(T.Space.s8))
        .padding(.leading, narrow ? 14 : hz(T.Space.s16))
        .padding(.trailing, hz(T.Space.s12))
        .frame(maxWidth: .infinity, minHeight: hz(48), alignment: .leading)
        .hzAgentCard()
    }

    /// web `Settled`: the 16 check-circle (success) or ban (subtle) with 28 margins (narrow none), the struck title
    /// (sm muted), the note (xs subtle; under the title when narrow) and a ghost Reopen.
    @ViewBuilder private func settledRow(_ f: HzFinding, status: HzFindingStatus) -> some View {
        let note = HzReviewFindingLogic.settledNote(f, status: status)
        HzIconView(status == .dismissed ? .ban : .success, size: 16)
            .foregroundStyle(status == .dismissed ? theme.colors.fgSubtle : theme.colors.success)
            .padding(.horizontal, narrow ? 0 : hz(28))
        let title = Text(verbatim: f.title).hzFont(HzDesktopTextStyle(hz.type.sm))
            .strikethrough(true, color: theme.colors.fgSubtle)
            .foregroundStyle(theme.colors.fgMuted)
            .lineLimit(1).truncationMode(.tail)
        let noteText = Text(verbatim: note).hzFont(HzDesktopTextStyle(hz.type.xs))
            .foregroundStyle(theme.colors.fgSubtle).lineLimit(1)
        Group {
            if narrow {
                VStack(alignment: .leading, spacing: 0) { title; noteText }
            } else {
                HStack(spacing: hz(T.Space.s10)) {
                    title.frame(maxWidth: .infinity, alignment: .leading)
                    noteText.fixedSize()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(status == .dismissed ? "Dismissed" : "Resolved"): \(f.title), \(note)")
        HzButton("Reopen", variant: .ghost, size: .sm) {
            set(f.id, .open, announce: "Finding reopened")
            onReopen?(f.id)
        }
        .disabled(disabled)
        .accessibilityLabel("Reopen: \(f.title)")
    }

    private func othersCard(_ others: [HzFinding]) -> some View {
        let closed = others.filter { status($0).isSettled }.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: hz(T.Space.s8)) {
                Text(verbatim: HzReviewFindingLogic.othersTitle(others))
                    .hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.semibold))
                    .foregroundStyle(theme.colors.fg).lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if closed > 0 {
                    Text("\(closed) resolved").hzFont(HzDesktopTextStyle(hz.type.xs))
                        .foregroundStyle(theme.colors.fgSubtle).fixedSize()
                }
            }
            .padding(.horizontal, narrow ? 14 : hz(T.Space.s16))
            .padding(.vertical, hz(T.Space.s8))
            ForEach(others) { other in otherRow(other) }
        }
        .padding(.vertical, hz(T.Space.s4))
        .hzAgentCard()
    }

    @ViewBuilder private func otherRow(_ x: HzFinding) -> some View {
        let state = status(x)
        Group {
            if state.isSettled {
                HStack(spacing: hz(T.Space.s10)) { settledRow(x, status: state) }
                    .padding(.leading, narrow ? 14 : hz(T.Space.s16))
                    .padding(.trailing, hz(T.Space.s12))
                    .frame(maxWidth: .infinity, minHeight: hz(40), alignment: .leading)
            } else {
                HzPressable(action: { open(x.id) }) { interaction in
                    HStack(spacing: hz(T.Space.s10)) {
                        HzSeverityBadge(severity: x.severity, width: narrow ? nil : 72)
                        Text(verbatim: x.title).hzFont(HzDesktopTextStyle(hz.type.sm))
                            .foregroundStyle(theme.colors.fg).lineLimit(1).truncationMode(.tail)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !narrow {
                            Text(verbatim: "\(HzReviewFindingLogic.baseName(x.file)):\(x.line)")
                                .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                                .foregroundStyle(theme.colors.fgSubtle).fixedSize()
                        }
                        HzIconView(.chevronDown, size: 14).foregroundStyle(theme.colors.fgSubtle)
                    }
                    .padding(.leading, narrow ? 14 : hz(T.Space.s16))
                    .padding(.trailing, hz(T.Space.s12))
                    .frame(maxWidth: .infinity, minHeight: hz(40), alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: hz.radius.control)
                        .fill(interaction.isHovered ? theme.colors.hover : .clear))
                    .hzFocusRing(interaction.isFocused, in: RoundedRectangle(cornerRadius: hz.radius.control))
                    .contentShape(Rectangle())
                }
                .accessibilityLabel("\(x.severity.label): \(x.title), \(HzReviewFindingLogic.baseName(x.file)):\(HzReviewFindingLogic.span(x))")
            }
        }
        .hzHairlineTop(\.lineSoft)
    }
}
#endif
