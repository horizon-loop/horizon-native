#if os(iOS)
import HorizonCore
import SwiftUI
import UIKit

/// A finding's severity tag (web `SeverityBadge`): 18 high, 7 sideways, 11 medium, an 11 icon. Blocker: risk fill;
/// major: warning tint; minor: accent tint; nit: press, muted.
struct HzSeverityBadge: View {
    @Environment(\.hzMetrics) private var hz
    let severity: HzFindingSeverity
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let c = theme.colors
        let (fill, fg, icon): (Color, Color, HzIcon) = {
            switch severity {
            case .blocker: return (c.risk, c.accentFg, .alertCircle)
            case .major: return (c.warnTint, c.warnFg, .alert)
            case .minor: return (c.accentTint, c.accentText, .info)
            case .nit: return (c.press, c.muted, .minus)
            }
        }()
        HStack(spacing: hz(4)) {
            HzIconView(icon, size: hz(11))
            Text(severity.label).hzFont(HzAgentType.xs.weighted(500)).fixedSize()
        }
        .foregroundStyle(fg)
        .padding(.horizontal, hz(7))
        .frame(height: hz(18))
        .background(Capsule().fill(fill))
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}

/// A code block of the card: bg fill, hairline ring, 12 radius; a 32 header (12 in, 6 at the end, 8 apart) over a
/// hairline; then mono 11/18 rows, 6 above and below, fading out at the right edge (they scroll sideways).
private struct HzFindingCodeBlock<Header: View, Rows: View>: View {
    @Environment(\.hzMetrics) private var hz
    @ViewBuilder let header: Header
    @ViewBuilder let rows: Rows
    @Environment(\.hzTheme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hz(12))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: hz(8)) { header }
                .padding(.leading, hz(12))
                .padding(.trailing, hz(6))
                .frame(maxWidth: .infinity, minHeight: hz(32), maxHeight: hz(32), alignment: .leading)
                .overlay(alignment: .bottom) { theme.colors.hair.frame(height: 1) }
            HzScroll(.horizontal) {
                VStack(alignment: .leading, spacing: 0) { rows }
            }
            .padding(.vertical, hz(6))
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.85), .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
        }
        .background(theme.colors.bg)
        .clipShape(shape)
        .overlay { shape.strokeBorder(theme.colors.hair, lineWidth: 1) }
    }
}

/// One code review finding, ready to act on (web `ReviewFinding`, its narrow layout): the severity tag, the title, who
/// found it, the location on its own line, the excerpt with the flagged lines tinted, the reasoning, the suggested
/// fix as a diff, Apply fix / Reply / Dismiss (36, each a third) and the replies. The review's other findings collapse
/// into a list under it; tapping one opens it in the card. A resolved or dismissed finding collapses, struck through,
/// with Reopen.
///
/// The user's Apply fix, Dismiss and Reopen show at once and hold until the finding's `status` changes; a reply shows
/// at once and stays until its `replies` change. `active` is controlled when bound.
public struct HzReviewFinding: View {
    @Environment(\.hzMetrics) private var hz
    let findings: [HzFinding]
    let externalActive: Binding<String>?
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
    @Environment(\.hzTheme) private var theme

    /// `applyHint` is the web's note beside the actions; the narrow layout hides it (it stays the Apply fix hint for
    /// VoiceOver).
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

    let applyHint: String?

    private func status(_ finding: HzFinding) -> HzFindingStatus { HzReviewFindingLogic.status(of: finding, local: local) }

    private var current: HzFinding? {
        let id = externalActive?.wrappedValue ?? ownActive
        return findings.first { $0.id == id } ?? HzReviewFindingLogic.firstActive(findings, local: local)
    }

    private func set(_ id: String, _ status: HzFindingStatus, announce: String) {
        local[id] = .init(base: findings.first { $0.id == id }?.status, status: status)
        UIAccessibility.post(notification: .announcement, argument: announce)
    }

    private func open(_ id: String) {
        replying = false
        if let externalActive { externalActive.wrappedValue = id } else { ownActive = id }
    }

    public var body: some View {
        if let finding = current {
            let others = findings.filter { $0.id != finding.id }
            VStack(alignment: .leading, spacing: hz(12)) {
                if status(finding).isSettled { settledCard(finding) } else { card(finding) }
                if !others.isEmpty { othersCard(others) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Review findings")
        }
    }

    private func card(_ f: HzFinding) -> some View {
        let state = status(f)
        let found = HzReviewFindingLogic.found(f)
        let replies = HzThreadEcho.shown(f.replies, echo: echo[f.id])
        return VStack(alignment: .leading, spacing: hz(12)) {
            HStack(alignment: .top, spacing: hz(10)) {
                HzSeverityBadge(severity: f.severity).padding(.top, 1)
                VStack(alignment: .leading, spacing: hz(2)) {
                    Text(verbatim: f.title).hzFont(HzAgentType.md.weighted(600)).foregroundStyle(theme.colors.fg)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if !found.isEmpty {
                        Text(verbatim: found).hzFont(HzAgentType.xs).foregroundStyle(theme.colors.subtle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            location(f)
            if f.code != nil { excerpt(f) }
            if let reasoning = f.reasoning { HzAgentText(text: reasoning, style: .sans(13, line: 19)) }
            if !f.fix.isEmpty { fix(f) }
            actions(f, state: state)
            if !replies.isEmpty || replying {
                HzThreadSection {
                    if !replies.isEmpty { HzThreadMessages(replies) }
                    if replying {
                        HzReplyField(placeholder: "Reply to the reviewer…", disabled: disabled) { text in
                            echo[f.id] = HzThreadEcho.adding(text, to: f.replies, echo: echo[f.id])
                            onReply?(f.id, text)
                        }
                    }
                }
            }
        }
        .hzAuditTag("finding.content")
        .padding(hz(14))
        .frame(maxWidth: .infinity, alignment: .leading)
        .hzAgentCard()
        .hzAuditTag("finding", radius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(f.title)
    }

    /// web `Location`: 22 high, 8 sideways, 6 radius, press fill, mono 12 accent text after a 12 file icon.
    private func location(_ f: HzFinding) -> some View {
        HStack(spacing: hz(5)) {
            HzIconView(.fileCode, size: hz(12))
            Text(verbatim: "\(f.file):\(HzReviewFindingLogic.span(f))").hzFont(.mono(12, line: 16)).lineLimit(1)
        }
        .foregroundStyle(theme.colors.accentText)
        .padding(.horizontal, hz(8))
        .frame(height: hz(22))
        .background(RoundedRectangle(cornerRadius: hz(6)).fill(theme.colors.press))
    }

    private func number(_ value: Int?) -> some View {
        Text(verbatim: value.map(String.init) ?? "").hzFont(.mono(11, line: 18)).monospacedDigit()
            .foregroundStyle(theme.colors.subtle)
            .padding(.trailing, hz(8))
            .frame(width: hz(30), alignment: .trailing)
            .accessibilityHidden(true)
    }

    private func flagTint(_ severity: HzFindingSeverity) -> Color {
        switch severity {
        case .blocker: return theme.colors.risk.opacity(0.11)
        case .major: return theme.colors.warn.opacity(0.12)
        case .minor: return theme.colors.accent.opacity(0.11)
        case .nit: return theme.colors.press
        }
    }

    private func excerpt(_ f: HzFinding) -> some View {
        let (start, lines) = HzReviewFindingLogic.excerpt(f)
        let name = HzReviewFindingLogic.baseName(f.file)
        return HzFindingCodeBlock {
            HzIconView(.fileCode, size: hz(14)).foregroundStyle(theme.colors.muted)
            Text(verbatim: name).hzFont(HzAgentType.sm.weighted(500)).foregroundStyle(theme.colors.fg).lineLimit(1)
            if let tag = HzReviewFindingLogic.languageTag(f.file) {
                Text(verbatim: tag).hzFont(HzAgentType.caps).foregroundStyle(theme.colors.subtle)
            }
            Spacer(minLength: 0)
            Text(verbatim: "lines \(start)–\(start + lines.count - 1)").hzFont(HzAgentType.xs)
                .foregroundStyle(theme.colors.subtle)
        } rows: {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                let flagged = HzReviewFindingLogic.isFlagged(start + index, in: f)
                HStack(spacing: 0) {
                    number(start + index)
                    Text(verbatim: line.isEmpty ? " " : line).hzFont(.mono(11, line: 18))
                        .foregroundStyle(theme.colors.fg).fixedSize().padding(.trailing, hz(12))
                }
                .frame(minWidth: hz(330), minHeight: hz(18), alignment: .leading)
                .background(flagged ? flagTint(f.severity) : .clear)
                .accessibilityElement(children: .combine)
                .accessibilityLabel((flagged ? "Flagged: " : "") + line)
            }
        }
        .accessibilityLabel("\(name), lines \(start) to \(start + lines.count - 1)")
    }

    private func fix(_ f: HzFinding) -> some View {
        let rows = HzReviewFindingLogic.fixRows(f)
        let added = rows.filter { $0.sign == .add }.count, removed = rows.filter { $0.sign == .remove }.count
        return HzFindingCodeBlock {
            HzIconView(.wand, size: hz(14)).foregroundStyle(theme.colors.ai2)
            Text("Suggested fix").hzFont(HzAgentType.sm.weighted(500)).foregroundStyle(theme.colors.fg)
            HStack(spacing: hz(6)) {
                Text(verbatim: "+\(added)").foregroundStyle(theme.colors.okFg)
                Text(verbatim: "−\(removed)").foregroundStyle(theme.colors.riskFg)
            }
            .hzFont(.mono(11, line: 14, weight: 500))
            Spacer(minLength: 0)
            HzAgentIconButton(icon: copied ? .check : .copy, label: copied ? "Copied" : "Copy fix", size: hz(26),
                              color: copied ? theme.colors.okFg : theme.colors.muted) {
                UIPasteboard.general.string = HzReviewFindingLogic.fixedText(rows)
                copied = true
                UIAccessibility.post(notification: .announcement, argument: "Copied")
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
            }
        } rows: {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    number(row.oldNumber)
                    number(row.newNumber)
                    Text(row.sign == .add ? "+" : row.sign == .remove ? "−" : "").hzFont(.mono(11, line: 18))
                        .foregroundStyle(row.sign == .add ? theme.colors.okFg : theme.colors.riskFg)
                        .frame(width: hz(16))
                        .accessibilityHidden(true)
                    fixText(row).padding(.trailing, hz(12))
                }
                .frame(minWidth: hz(330), minHeight: hz(18), alignment: .leading)
                .background(row.sign == .add ? theme.colors.okTint : row.sign == .remove ? theme.colors.riskTint : .clear)
                .accessibilityLabel((row.sign == .add ? "Added: " : row.sign == .remove ? "Removed: " : "") + row.text)
            }
        }
        .accessibilityLabel("Suggested fix")
    }

    /// A fix row's text; a removal is struck after its indentation (risk at 60%).
    private func fixText(_ row: HzReviewFindingLogic.FixRow) -> some View {
        let indent = row.sign == .remove ? String(row.text.prefix { $0 == " " || $0 == "\t" }) : ""
        let rest = String(row.text.dropFirst(indent.count))
        return (Text(verbatim: indent) + Text(verbatim: rest.isEmpty && indent.isEmpty ? " " : rest)
            .strikethrough(row.sign == .remove, color: theme.colors.risk.opacity(0.6)))
            .hzFont(.mono(11, line: 18))
            .foregroundStyle(theme.colors.fg)
            .fixedSize()
    }

    private func actions(_ f: HzFinding, state: HzFindingStatus) -> some View {
        let busy = disabled || state == .applying
        return HStack(spacing: hz(8)) {
            if !f.fix.isEmpty {
                HzAgentButton(state == .applying ? "Applying…" : "Apply fix", variant: .primary,
                              icon: state == .applying ? nil : .check, busy: state == .applying, fullWidth: true) {
                    set(f.id, .resolved, announce: "Fix applied")
                    onApplyFix?(f.id)
                }
                .disabled(disabled || state == .applying)
                .accessibilityHint(applyHint ?? "")
            }
            HzAgentButton("Reply", variant: .secondary, icon: .reply, fullWidth: true) { replying = true }
                .disabled(busy)
            HzAgentButton("Dismiss", variant: .ghost, icon: .x, fullWidth: true) {
                replying = false
                set(f.id, .dismissed, announce: "Finding dismissed")
                onDismiss?(f.id)
            }
            .disabled(busy)
        }
    }

    private func settledCard(_ f: HzFinding) -> some View {
        HStack(spacing: hz(10)) {
            HzSeverityBadge(severity: f.severity)
            settledRow(f, status: status(f))
        }
        .padding(.vertical, hz(8))
        .padding(.leading, hz(14))
        .padding(.trailing, hz(12))
        .frame(maxWidth: .infinity, minHeight: hz(48), alignment: .leading)
        .hzAgentCard()
    }

    /// web `Settled` (narrow): the 16 check-circle (ok) or ban (subtle), the struck title (12 muted) over the note
    /// (11 subtle), Reopen.
    @ViewBuilder private func settledRow(_ f: HzFinding, status: HzFindingStatus) -> some View {
        let note = HzReviewFindingLogic.settledNote(f, status: status)
        HzIconView(status == .dismissed ? .ban : .checkCircle, size: hz(16))
            .foregroundStyle(status == .dismissed ? theme.colors.subtle : theme.colors.ok)
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: f.title).hzFont(HzAgentType.sm).strikethrough(true, color: theme.colors.subtle)
                .foregroundStyle(theme.colors.muted).lineLimit(1)
            Text(verbatim: note).hzFont(HzAgentType.xs).foregroundStyle(theme.colors.subtle).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(status == .dismissed ? "Dismissed" : "Resolved"): \(f.title), \(note)")
        Button {
            set(f.id, .open, announce: "Finding reopened")
            onReopen?(f.id)
        } label: {
            Text("Reopen").hzFont(HzAgentType.sm.weighted(500)).foregroundStyle(theme.colors.fg)
                .padding(.horizontal, hz(12)).frame(height: hz(36)).contentShape(Capsule())
        }
        .buttonStyle(HzPressStyle(shape: Capsule()))
        .disabled(disabled)
        .accessibilityLabel("Reopen: \(f.title)")
    }

    private func othersCard(_ others: [HzFinding]) -> some View {
        let closed = others.filter { status($0).isSettled }.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: hz(8)) {
                Text(verbatim: HzReviewFindingLogic.othersTitle(others)).hzFont(HzAgentType.sm.weighted(600))
                    .foregroundStyle(theme.colors.fg).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if closed > 0 {
                    Text("\(closed) resolved").hzFont(HzAgentType.xs).foregroundStyle(theme.colors.subtle)
                }
            }
            .padding(.horizontal, hz(14))
            .padding(.vertical, hz(8))
            ForEach(others) { other in
                otherRow(other).hzHairlineTop()
            }
        }
        .padding(.vertical, hz(4))
        .hzAgentCard()
    }

    @ViewBuilder private func otherRow(_ x: HzFinding) -> some View {
        let state = status(x)
        if state.isSettled {
            HStack(spacing: hz(10)) { settledRow(x, status: state) }
                .padding(.leading, hz(14))
                .padding(.trailing, hz(12))
                .frame(maxWidth: .infinity, minHeight: hz(40), alignment: .leading)
        } else {
            Button { open(x.id) } label: {
                HStack(spacing: hz(10)) {
                    HzSeverityBadge(severity: x.severity)
                    Text(verbatim: x.title).hzFont(HzAgentType.sm).foregroundStyle(theme.colors.fg).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HzIconView(.chevronDown, size: hz(14)).foregroundStyle(theme.colors.subtle)
                }
                .padding(.leading, hz(14))
                .padding(.trailing, hz(12))
                .frame(maxWidth: .infinity, minHeight: hz(40), alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(HzPressStyle(shape: Rectangle(), scales: false))
            .accessibilityLabel("\(x.severity.label): \(x.title), \(HzReviewFindingLogic.baseName(x.file)):\(HzReviewFindingLogic.span(x))")
        }
    }
}
#endif
