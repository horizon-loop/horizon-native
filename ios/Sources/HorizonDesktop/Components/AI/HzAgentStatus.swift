#if os(macOS)
import HorizonCore
import SwiftUI

/// What an agent is doing (web `AgentState`).
public enum HzAgentState: String, Sendable, CaseIterable {
    case idle, thinking, acting, waiting, error, done

    /// The status label (web `AGENT_STATE_TEXT`).
    public var label: String {
        switch self {
        case .idle: return "Idle"
        case .thinking: return "Thinking"
        case .acting: return "Working"
        case .waiting: return "Waiting for you"
        case .error: return "Error"
        case .done: return "Done"
        }
    }

    /// Thinking and acting are live: the avatar glows and pulses, the label shimmers.
    public var isLive: Bool { self == .thinking || self == .acting }
}

/// Elapsed-time formatting for `HzAgentStatus`.
public enum HzAgentStatusFormat {
    /// `mm:ss` of whole seconds, minutes unbounded, negative times as zero (web `mmss`): 42 000 → "00:42".
    public static func elapsed(milliseconds: Int) -> String {
        let seconds = max(0, milliseconds / 1000)
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }
}

/// The agent's live state (web `AgentStatus`): a bot avatar with a state ring, its name, a status label, the model
/// id, what it is doing, and the elapsed time.
///
/// Full: a 32 avatar 12 before a column; its first row (text base, 8 apart) is the name (medium), the label (AI
/// shimmer while live, muted otherwise), the model (mono xs muted) and the elapsed time (sm muted, tabular) pushed
/// to the end; the detail (sm muted, one line) under it. Compact: one 24 tall row, a 20 avatar, the detail filling
/// the room. Live states glow (`ai-glow`) and pulse a ring in `ai-2`; waiting, error and done put a 10 (done: 14,
/// with a check) dot on the avatar's corner, ringed 2 with the surface.
public struct HzAgentStatus: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let state: HzAgentState
    let name: String
    let detail: String?
    let elapsedMilliseconds: Int?
    let model: String?
    let compact: Bool

    @Environment(\.hzDesktopTheme) private var theme

    public init(name: String, state: HzAgentState = .idle, detail: String? = nil, elapsedMilliseconds: Int? = nil,
                model: String? = nil, compact: Bool = false) {
        self.name = name
        self.state = state
        self.detail = detail
        self.elapsedMilliseconds = elapsedMilliseconds
        self.model = model
        self.compact = compact
    }

    public var body: some View {
        Group {
            if compact { compactRow } else { full }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var full: some View {
        HStack(spacing: hz(T.Space.s12)) {
            avatar(size: hz(32)).hzAuditTag("agent.avatar")
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: hz(T.Space.s8)) {
                    nameLabel
                    stateLabel
                    if let model {
                        HzLabel(model, HzDesktopTextStyle(hz.type.xs, family: .mono))
                            .foregroundStyle(theme.colors.fgMuted)
                    }
                    Spacer(minLength: 0)
                    elapsed
                }
                .frame(height: hz.type.base.lineHeight)
                if let detail {
                    Text(verbatim: detail).hzFont(HzDesktopTextStyle(hz.type.sm))
                        .foregroundStyle(theme.colors.fgMuted)
                        .lineLimit(1).truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .hzAuditTag("agent.text")
        }
        .hzAuditTag("agent.status")
    }

    private var compactRow: some View {
        HStack(spacing: hz(T.Space.s8)) {
            avatar(size: hz(20))
            nameLabel
            stateLabel
            if let detail {
                Text(verbatim: detail).hzFont(HzDesktopTextStyle(hz.type.base))
                    .foregroundStyle(theme.colors.fgMuted)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Spacer(minLength: 0)
            }
            elapsed
        }
        .frame(height: hz(24))
        .hzAuditTag("agent.status")
    }

    private var nameLabel: some View {
        HzLabel(name, HzDesktopTextStyle(hz.type.base, weight: T.Typography.Weight.medium))
            .foregroundStyle(theme.colors.fg)
    }

    @ViewBuilder private var stateLabel: some View {
        let label = HzLabel(state.label, HzDesktopTextStyle(hz.type.base))
        if state.isLive {
            label.hzAIShimmer()
        } else {
            label.foregroundStyle(theme.colors.fgMuted)
        }
    }

    @ViewBuilder private var elapsed: some View {
        if let elapsedMilliseconds {
            Text(verbatim: HzAgentStatusFormat.elapsed(milliseconds: elapsedMilliseconds))
                .font(HzFontRegistry.font(postScriptName: HzDesktopTextStyle(hz.type.sm).postScriptName,
                                          size: hz.type.sm.size, features: ["tnum"]))
                .hzFont(HzDesktopTextStyle(hz.type.sm))
                .foregroundStyle(theme.colors.fgMuted)
                .fixedSize()
                .accessibilityLabel("Elapsed \(HzAgentStatusFormat.elapsed(milliseconds: elapsedMilliseconds))")
        }
    }

    private func avatar(size: CGFloat) -> some View {
        HzAvatar(name, size: size, bot: true)
            .background {
                if state.isLive { Color.clear.hzBoxShadow(theme.shadows.aiGlow, fill: .none, in: Circle()) }
            }
            .hzRingPulse(state.isLive, color: theme.colors.ai2)
            .overlay(alignment: .bottomTrailing) { stateBadge.offset(x: hz(2), y: hz(2)) }
            .accessibilityHidden(true)
    }

    @ViewBuilder private var stateBadge: some View {
        switch state {
        case .waiting: badge(theme.colors.warning, side: 10)
        case .error: badge(theme.colors.danger, side: 10)
        case .done:
            badge(theme.colors.success, side: 14)
                .overlay { HzIconView(.check, size: 10).foregroundStyle(theme.colors.onFill) }
        case .idle, .thinking, .acting: EmptyView()
        }
    }

    private func badge(_ fill: Color, side: CGFloat) -> some View {
        Circle().fill(fill).frame(width: hz(side), height: hz(side))
            .background(Circle().fill(theme.colors.surface).padding(hz(-2)))
    }
}
#endif
