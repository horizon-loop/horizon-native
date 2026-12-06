#if os(macOS)
import A2UICore
import A2UISwiftUI
import AppKit
import HorizonCore
import HorizonDesktop
import JSONSchema
import SwiftUI

// HorizonUI feedback and disclosure: Banner, InlineAlert, ProgressBar, ProgressSteps, EmptyState, ErrorCard,
// Accordion, Stepper.

private typealias T = HzDesktopTokens

extension HzTone {
    /// The web `toneIcon`.
    var icon: HzIcon {
        switch self {
        case .success: return .success
        case .warning: return .warning
        case .danger: return .error
        case .ai: return .sparkles
        default: return .info
        }
    }

    /// Soft tinted surface text (web `TONE_TINT`).
    func tintText(_ colors: HzDesktopColors) -> Color { self == .ai ? colors.fg : foreground(colors) }

    /// The tone's 25% ring (web `TONE_RING`).
    func ring(_ colors: HzDesktopColors) -> Color { self == .neutral ? colors.line : glyph(colors).opacity(0.25) }
}

/// `Banner`: a full-width tinted strip (tone icon, bold title then text, the `action` component) with a dismiss
/// button when `onDismiss` is set; dismissing collapses it.
struct DesktopBanner: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @State private var dismissed = false
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let tone = DesktopProps.tone(node.string(for: "tone")) ?? .info
        if !dismissed {
            HStack(spacing: hz(T.Space.s12)) {
                HzIconView(tone.icon, size: 16).foregroundStyle(tone == .ai ? theme.colors.ai2 : tone.tintText(theme.colors))
                (Text(node.string(for: "title").map { $0 + " " } ?? "").fontWeight(.semibold)
                    + Text(node.string(for: "text") ?? ""))
                    .hzFont(HzDesktopTextStyle(hz.type.base))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let action = node.child(for: "action") { ComponentNodeView(node: action).fixedSize() }
                if node.a2uiHasAction("onDismiss") {
                    HzIconButton(.close, label: "Dismiss", size: .sm, tooltip: false,
                                 tint: tone.tintText(theme.colors)) {
                        node.a2uiPerform("onDismiss")
                        withAnimation(.easeOut(duration: 0.2)) { dismissed = true }
                    }
                }
            }
            .foregroundStyle(tone.tintText(theme.colors))
            .padding(.horizontal, hz(T.Space.s16))
            .padding(.vertical, hz(T.Space.s8))
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tone.tint(theme.colors))
            .transition(.opacity.combined(with: .move(edge: .top)))
            .accessibilityElement(children: .contain)
        }
    }
}

/// `InlineAlert`: a tinted, ringed callout: icon (16), bold title and text.
struct DesktopInlineAlert: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let tone = DesktopProps.tone(node.string(for: "tone")) ?? .warning
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        HStack(alignment: .top, spacing: hz(T.Space.s10)) {
            Group {
                if let name = node.string(for: "icon") { DesktopGlyph(name: name) } else { HzIconView(tone.icon, size: 16) }
            }
            .foregroundStyle(tone == .ai ? theme.colors.ai2 : tone.tintText(theme.colors))
            .padding(.top, 1)
            VStack(alignment: .leading, spacing: hz(T.Space.s2)) {
                if let title = node.string(for: "title") {
                    Text(title).hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.semibold))
                }
                if let text = node.string(for: "text") {
                    Text(A2UIMarkdownBlock.inline(text)).hzFont(HzDesktopTextStyle(hz.type.base))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(tone.tintText(theme.colors))
        .padding(hz(T.Space.s12))
        .background(shape.fill(tone.tint(theme.colors)))
        .overlay(shape.inset(by: 0.5).stroke(tone.ring(theme.colors)))
        .accessibilityElement(children: .combine)
    }
}

/// `ProgressBar`: HzProgressBar under the web's label / percent row.
struct DesktopProgressBar: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let total = node.double(for: "max") ?? 100
        let value = min(max(node.double(for: "value") ?? 0, 0), total)
        let indeterminate = node.bool(for: "indeterminate") ?? false
        let showValue = (node.bool(for: "showValue") ?? true) && !indeterminate
        let label = node.string(for: "label")
        VStack(alignment: .leading, spacing: hz(T.Space.s6)) {
            if label != nil || showValue {
                HStack(alignment: .firstTextBaseline, spacing: hz(T.Space.s12)) {
                    Text(label ?? "").foregroundStyle(theme.colors.fgMuted)
                    Spacer(minLength: 0)
                    if showValue {
                        Text("\(total > 0 ? Int((value / total * 100).rounded()) : 0)%").monospacedDigit()
                            .foregroundStyle(theme.colors.fgSubtle)
                    }
                }
                .hzFont(HzDesktopTextStyle(hz.type.sm))
            }
            HzProgressBar(value: indeterminate ? nil : value, total: total,
                          tone: DesktopProps.tone(node.string(for: "tone")),
                          size: node.string(for: "size").flatMap(HzProgressSize.init(rawValue:)) ?? .sm,
                          label: label ?? "Progress")
        }
    }
}

/// The 24 step node of ProgressSteps and Stepper (web `STEP_NODE`).
struct DesktopStepNode: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let status: String
    let index: Int
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        ZStack {
            switch status {
            case "done": Circle().fill(theme.colors.success)
            case "error": Circle().fill(theme.colors.danger)
            case "active":
                Circle().fill(theme.colors.surface).overlay(Circle().inset(by: 1).stroke(theme.colors.accent, lineWidth: 2))
            default:
                Circle().fill(theme.colors.surface).overlay(Circle().inset(by: 0.5).stroke(theme.colors.lineStrong))
            }
            switch status {
            case "done": HzIconView(.check, size: 14, strokeWidth: 2).foregroundStyle(theme.colors.onFill)
            case "error": HzIconView(.close, size: 14, strokeWidth: 2).foregroundStyle(theme.colors.onFill)
            case "active" where showsSpinner: HzSpinner(size: 14, tone: .accent)
            default:
                Text("\(index + 1)").hzFont(HzDesktopTextStyle(hz.type.xs, weight: T.Typography.Weight.medium))
                    .monospacedDigit()
                    .foregroundStyle(status == "active" ? theme.colors.accent : theme.colors.fgSubtle)
            }
        }
        .frame(width: hz(24), height: hz(24))
    }

    var showsSpinner = true
}

/// The connector between step nodes: line-strong, success-filled once its step is done.
struct DesktopStepConnector: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let filled: Bool
    let vertical: Bool
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        Capsule().fill(filled ? theme.colors.success : theme.colors.lineStrong)
            .frame(width: vertical ? 2 : nil, height: vertical ? nil : 2)
            .frame(maxWidth: vertical ? nil : .infinity, maxHeight: vertical ? .infinity : nil)
            .padding(vertical ? .top : .horizontal, vertical ? hz(T.Space.s4) : hz(T.Space.s8))
            .frame(minHeight: vertical ? 16 : nil)
    }
}

/// The label and description under (or beside) a step node (web `STEP_LABEL`).
struct DesktopStepText: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let status: String
    let label: String
    let description: String?
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label)
                .hzFont(HzDesktopTextStyle(hz.type.sm, weight: status == "active" || status == "error"
                                               ? T.Typography.Weight.medium : T.Typography.Weight.regular))
                .foregroundStyle(status == "error" ? theme.colors.dangerFg
                                 : status == "pending" ? theme.colors.fgMuted : theme.colors.fg)
            if let description {
                Text(description).hzFont(HzDesktopTextStyle(hz.type.xs)).foregroundStyle(theme.colors.fgSubtle)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Horizontal steps: equal columns (the last hugs its label), node then connector, the text below.
struct DesktopStepRow: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let steps: [(label: String, description: String?, status: String)]
    var spinner = true

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                let last = index == steps.count - 1
                VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
                    HStack(spacing: 0) {
                        DesktopStepNode(status: step.status, index: index, showsSpinner: spinner)
                        if !last { DesktopStepConnector(filled: step.status == "done", vertical: false) }
                    }
                    DesktopStepText(status: step.status, label: step.label, description: step.description)
                        .padding(.trailing, hz(T.Space.s8))
                }
                .frame(maxWidth: last ? nil : .infinity, alignment: .leading)
                .fixedSize(horizontal: last, vertical: false)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// `ProgressSteps`: numbered nodes (spinner while active) joined by connectors, horizontal or vertical.
struct DesktopProgressSteps: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node

    var body: some View {
        let steps = node.a2uiItems("steps").map {
            (label: $0["label"]?.stringValue ?? "", description: $0["description"]?.stringValue,
             status: $0["status"]?.stringValue ?? "pending")
        }
        if node.string(for: "orientation") == "vertical" {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: hz(T.Space.s12)) {
                        VStack(spacing: 0) {
                            DesktopStepNode(status: step.status, index: index)
                            if index < steps.count - 1 { DesktopStepConnector(filled: step.status == "done", vertical: true) }
                        }
                        DesktopStepText(status: step.status, label: step.label, description: step.description)
                            .padding(.bottom, hz(T.Space.s16))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            DesktopStepRow(steps: steps)
        }
    }
}

/// `EmptyState`: a centred hover-2 icon tile (40), title md semibold, description and the `actions` component.
struct DesktopEmptyState: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let small = node.string(for: "size") == "sm"
        VStack(spacing: small ? hz(T.Space.s8) : hz(T.Space.s12)) {
            if let icon = node.string(for: "icon") {
                DesktopGlyph(name: icon, size: hz(20))
                    .foregroundStyle(theme.colors.fgMuted)
                    .frame(width: hz(40), height: hz(40))
                    .background(RoundedRectangle(cornerRadius: hz.radius.card).fill(theme.colors.hover2))
            }
            Text(node.string(for: "title") ?? "")
                .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                .foregroundStyle(theme.colors.fg)
            if let description = node.string(for: "description") {
                Text(description).hzFont(HzDesktopTextStyle(hz.type.base)).foregroundStyle(theme.colors.fgMuted)
                    .frame(maxWidth: hz(320))
            }
            if let actions = node.child(for: "actions") {
                ComponentNodeView(node: actions).fixedSize().padding(.top, hz(T.Space.s4))
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, small ? hz(T.Space.s16) : hz(T.Space.s24))
        .padding(.vertical, small ? hz(T.Space.s24) : hz(T.Space.s48))
        .frame(maxWidth: .infinity)
    }
}

/// `ErrorCard`: an HzCard with the danger title, the message, a collapsible stack trace in an inset well, and
/// Retry (`onRetry`), Copy and Report (`onReport`) in the footer.
struct DesktopErrorCard: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @State private var open = false
    @State private var copied = false
    @Environment(\.hzDesktopTheme) private var theme

    var body: some View {
        let stack = node.string(for: "stack")
        HzCard {
            VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
                HStack(spacing: hz(T.Space.s8)) {
                    HzIconView(.error, size: 16)
                    Text(node.string(for: "title") ?? "Something went wrong")
                        .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                }
                .foregroundStyle(theme.colors.dangerFg)
                if let message = node.string(for: "message") {
                    Text(message).hzFont(HzDesktopTextStyle(hz.type.md)).foregroundStyle(theme.colors.fgMuted)
                }
                if let stack, !stack.isEmpty {
                    VStack(alignment: .leading, spacing: hz(T.Space.s8)) {
                        HzPressable(action: { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } }) { interaction in
                            HStack(spacing: hz(T.Space.s4)) {
                                Text("Stack trace")
                                HzIconView(.chevronDown, size: 12).rotationEffect(.degrees(open ? 180 : 0))
                            }
                            .hzFont(HzDesktopTextStyle(hz.type.sm, weight: T.Typography.Weight.medium))
                            .foregroundStyle(interaction.isHovered ? theme.colors.fg : theme.colors.fgMuted)
                        }
                        .accessibilityValue(open ? "expanded" : "collapsed")
                        if open {
                            Text(stack)
                                .hzFont(HzDesktopTextStyle(hz.type.xs, family: .mono))
                                .foregroundStyle(theme.colors.fgMuted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(hz(T.Space.s12))
                                .background(RoundedRectangle(cornerRadius: hz.radius.field).fill(theme.colors.inset))
                        }
                    }
                }
                HStack(spacing: hz(T.Space.s8)) {
                    HzButton("Retry", size: .sm, leading: .refresh) { node.a2uiPerform("onRetry") }
                    HzButton(copied ? "Copied" : "Copy", variant: .ghost, size: .sm, leading: copied ? .check : .copy) {
                        let pasteboard = NSPasteboard.general
                        pasteboard.clearContents()
                        copied = pasteboard.setString(stack ?? node.string(for: "message") ?? "", forType: .string)
                    }
                    if node.a2uiHasAction("onReport") {
                        HzButton("Report", variant: .ghost, size: .sm) { node.a2uiPerform("onReport") }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, hz(T.Space.s12))
                .padding(.horizontal, hz(T.Space.s16))
                .overlay(alignment: .top) { theme.colors.line.frame(height: 1) }
                .padding(.horizontal, -hz(T.Space.s16))
                .padding(.top, hz(T.Space.s4))
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// `Accordion`: disclosure rows (plain on hairlines, or card surfaces 8 apart): icon, title, meta and a chevron
/// that turns; `single` keeps one open. `value` holds the open sections (written back when bound).
struct DesktopAccordion: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @State private var local: [String]?
    @Environment(\.hzDesktopTheme) private var theme

    private struct Item: Identifiable {
        let value: String
        let title: String
        let icon: String?
        let meta: String?
        let content: Node?
        var id: String { value }
    }

    private var items: [Item] {
        if let array = node.array(for: "items") {
            return array.enumerated().map { index, element in
                let dictionary = element as? ResolvedDictionary
                let content = (dictionary?["content"] as? Node)
                    ?? node.allChildNodes.first { $0.id == (dictionary?["content"] as? String ?? "") }
                return Item(value: Node.resolvedString(dictionary?["value"]) ?? String(index),
                            title: Node.resolvedString(dictionary?["title"]) ?? "",
                            icon: Node.resolvedString(dictionary?["icon"]), meta: Node.resolvedString(dictionary?["meta"]),
                            content: content)
            }
        }
        return node.a2uiItems("items").enumerated().map { index, item in
            let contentID = item["content"]?.stringValue ?? ""
            return Item(value: item["value"]?.stringValue ?? String(index), title: item["title"]?.stringValue ?? "",
                        icon: item["icon"]?.stringValue, meta: item["meta"]?.stringValue,
                        content: node.allChildNodes.first { $0.id == contentID })
        }
    }

    var body: some View {
        let open = node.a2uiStrings("value", local: $local)
        let card = node.string(for: "variant") == "card"
        let single = node.string(for: "type") == "single"
        VStack(alignment: .leading, spacing: card ? hz(T.Space.s8) : 0) {
            ForEach(items) { item in
                let isOpen = open.wrappedValue.contains(item.value)
                VStack(alignment: .leading, spacing: 0) {
                    HzPressable(action: {
                        withAnimation(.easeOut(duration: 0.2)) {
                            if isOpen {
                                open.wrappedValue.removeAll { $0 == item.value }
                            } else {
                                open.wrappedValue = single ? [item.value] : open.wrappedValue + [item.value]
                            }
                        }
                    }) { interaction in
                        HStack(spacing: hz(T.Space.s8)) {
                            if let icon = item.icon { DesktopGlyph(name: icon).foregroundStyle(theme.colors.fgMuted) }
                            Text(item.title).lineLimit(1)
                                .hzFont(HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
                                .foregroundStyle(theme.colors.fg)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if let meta = item.meta {
                                Text(meta).hzFont(HzDesktopTextStyle(hz.type.sm)).foregroundStyle(theme.colors.fgSubtle)
                            }
                            HzIconView(.chevronDown, size: 16).foregroundStyle(theme.colors.fgSubtle)
                                .rotationEffect(.degrees(isOpen ? 180 : 0))
                        }
                        .padding(.horizontal, hz(T.Space.s12))
                        .padding(.vertical, hz(T.Space.s8))
                        .frame(minHeight: hz(40))
                        .background(interaction.isHovered ? theme.colors.hover2 : .clear)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel(item.title)
                    .accessibilityValue(isOpen ? "expanded" : "collapsed")
                    if isOpen, let content = item.content {
                        ComponentNodeView(node: content)
                            .hzFont(HzDesktopTextStyle(hz.type.md))
                            .foregroundStyle(theme.colors.fgMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, hz(T.Space.s12))
                            .padding(.bottom, hz(T.Space.s12))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: card ? hz.radius.card : 0))
                .background {
                    if card {
                        Color.clear.hzSurface(.card, in: RoundedRectangle(cornerRadius: hz.radius.card))
                    }
                }
                .overlay(alignment: .bottom) { if !card { theme.colors.line.frame(height: 1) } }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// `Stepper`: numbered steps (done checks, the current one ringed in accent), the current step's child (else its
/// description) on a hover-2 panel, and Back / Next (Finish on the last step fires `onFinish`). `current` is
/// written back when bound.
struct DesktopStepper: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let node: Node
    @State private var local: Double?
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.a2uiCatalogs) private var catalogs
    @Environment(\.a2uiDefaultCatalogID) private var defaultCatalogID

    var body: some View {
        let steps = node.a2uiItems("steps")
        let last = max(steps.count - 1, 0)
        let current = node.a2uiNumber("current", local: $local)
        let index = min(max(Int(current.wrappedValue), 0), last)
        let children = node.renderedChildren(for: "children", in: catalogs, defaultCatalogID: defaultCatalogID)
        VStack(alignment: .leading, spacing: hz(T.Space.s20)) {
            DesktopStepRow(steps: steps.enumerated().map { offset, step in
                (label: step["label"]?.stringValue ?? "", description: step["description"]?.stringValue,
                 status: offset < index ? "done" : offset == index ? "active" : "pending")
            }, spinner: false)
            Group {
                if index < children.count {
                    ComponentNodeView(node: children[index])
                } else {
                    Text(steps.indices.contains(index) ? steps[index]["description"]?.stringValue
                         ?? "Step \(index + 1) of \(steps.count)" : "")
                        .hzFont(HzDesktopTextStyle(hz.type.md)).foregroundStyle(theme.colors.fgMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(hz(T.Space.s16))
            .background(RoundedRectangle(cornerRadius: hz.radius.card).fill(theme.colors.hover2))
            HStack {
                HzButton("Back", variant: .ghost) { current.wrappedValue = Double(index - 1) }.disabled(index <= 0)
                Spacer(minLength: 0)
                if index < last {
                    HzButton("Next", variant: .primary) { current.wrappedValue = Double(index + 1) }
                } else {
                    HzButton("Finish", variant: .primary) { node.a2uiPerform("onFinish") }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
