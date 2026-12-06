#if os(macOS)
import HorizonCore
import SwiftUI

/// Presence shown on an avatar's corner.
public enum HzAvatarStatus: String, Sendable, CaseIterable { case online, busy, away, offline }

/// Person or agent avatar (web `Avatar`): initials on a categorical colour picked from the name, or the Bot glyph on
/// the AI gradient; an optional status dot ringed with the surface colour. Sizes 16, 20, 24, 32, 40.
public struct HzAvatar: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let name: String
    let size: CGFloat
    let status: HzAvatarStatus?
    let bot: Bool
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ name: String, size: CGFloat = 24, status: HzAvatarStatus? = nil, bot: Bool = false) {
        self.name = name
        self.size = size
        self.status = status
        self.bot = bot
    }

    /// The web's initials: first letters of the first and last word, or the first two letters of a single word.
    public static func initials(_ name: String) -> String {
        let words = name.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        let letters = words.count > 1 ? String(words[0].prefix(1)) + String(words[words.count - 1].prefix(1))
            : String(words.first?.prefix(2) ?? "")
        return letters.uppercased()
    }

    private var catColor: Color {
        var h: UInt32 = 0
        for scalar in name.unicodeScalars { h = h &* 31 &+ scalar.value }
        let c = theme.colors
        return [c.cat1, c.cat2, c.cat3, c.cat4, c.cat5, c.cat6, c.cat7, c.cat8][Int(h % 8)]
    }

    private var textStep: HzTextStep {
        switch size {
        case ..<18: return HzTextStep(size: 7, lineHeight: 7) // web: text-[7px]
        case ..<22: return HzTextStep(size: 8, lineHeight: 8) // web: text-[8px]
        case ..<28: return HzTextStep(size: 10, lineHeight: 10) // web: text-[10px]
        case ..<36: return hz.type.xs
        default: return hz.type.sm
        }
    }

    private var dot: CGFloat { size <= 16 ? 6 : size <= 24 ? 8 : 10 }

    private var statusColor: Color {
        switch status {
        case .online: return theme.colors.success
        case .busy: return theme.colors.danger
        case .away: return theme.colors.warning
        default: return theme.colors.fgSubtle
        }
    }

    public var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if bot {
                    HzIconView(.bot, size: (size * 0.53).rounded()) // web: GLYPH 9/11/13/17/21
                        .foregroundStyle(theme.colors.onFill) // web: FILL_TEXT.ai (on-fill)
                        .frame(width: hz(size), height: hz(size))
                        .hzBoxShadow([], fill: .gradient(theme.aiGradient), in: Circle())
                } else {
                    Text(Self.initials(name))
                        .hzFont(HzDesktopTextStyle(textStep, weight: T.Typography.Weight.semibold))
                        .foregroundStyle(theme.colors.onFill)
                        .frame(width: hz(size), height: hz(size))
                        .background(catColor, in: Circle())
                }
            }
            if status != nil {
                Circle().fill(statusColor).frame(width: hz(dot), height: hz(dot))
                    .background(Circle().fill(theme.colors.surface).padding(hz(-2)))
            }
        }
        .frame(width: hz(size), height: hz(size))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
    }
}
#endif
