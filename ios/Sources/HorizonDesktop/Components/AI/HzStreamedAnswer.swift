#if os(macOS)
import HorizonCore
import SwiftUI

/// A numbered citation under an answer (web `AnswerSource`).
public struct HzAnswerSource: Identifiable, Sendable, Equatable {
    public let id: String
    public var title: String
    public var url: String?

    public init(id: String, title: String, url: String? = nil) {
        self.id = id
        self.title = title
        self.url = url
    }
}

/// An assistant answer as it arrives (web `StreamedAnswer` with a host-driven stream): the content as Markdown (or
/// plain text) with the AI caret after it while `streaming` (blinking until the first token), the tail of the text
/// fading in; once done, numbered source chips and follow-up buttons, 12 apart.
public struct HzStreamedAnswer: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let content: String
    let streaming: Bool
    let markdown: Bool
    let sources: [HzAnswerSource]
    let followUps: [String]
    let onFollowUp: ((String) -> Void)?
    let onCopyCode: ((String) -> Void)?

    @Environment(\.hzDesktopTheme) private var theme

    public init(_ content: String, streaming: Bool = false, markdown: Bool = true, sources: [HzAnswerSource] = [],
                followUps: [String] = [], onFollowUp: ((String) -> Void)? = nil,
                onCopyCode: ((String) -> Void)? = nil) {
        self.content = content
        self.streaming = streaming
        self.markdown = markdown
        self.sources = sources
        self.followUps = followUps
        self.onFollowUp = onFollowUp
        self.onCopyCode = onCopyCode
    }

    /// The caret state: nil when done, `true` (blinking) while waiting for the first token.
    public static func caret(content: String, streaming: Bool) -> Bool? { streaming ? content.isEmpty : nil }

    public var body: some View {
        let caret = Self.caret(content: content, streaming: streaming)
        VStack(alignment: .leading, spacing: hz(T.Space.s12)) {
            if markdown {
                HzMarkdown(content, streaming: streaming, caret: caret, onCopyCode: onCopyCode)
            } else {
                plain(caret: caret)
            }
            if !streaming && !sources.isEmpty {
                HzChipFlow(spacing: hz(T.Space.s6)) {
                    ForEach(sources) { source in
                        HzSourceChip(url: source.url, horizontalPadding: hz(T.Space.s8)) {
                            Text(source.id)
                                .hzFont(HzDesktopTextStyle(hz.type.xs, weight: T.Typography.Weight.medium))
                                .foregroundStyle(theme.colors.fgMuted)
                                .frame(width: hz(16), height: hz(16))
                                .background(Circle().fill(theme.colors.inset))
                            Text(source.title).hzFont(HzDesktopTextStyle(hz.type.sm)).lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Sources")
            }
            if !streaming && !followUps.isEmpty {
                HzChipFlow(spacing: hz(T.Space.s6)) {
                    ForEach(followUps, id: \.self) { question in
                        HzButton(question, size: .sm) { onFollowUp?(question) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityValue(streaming ? "Responding" : "")
    }

    /// web: `whitespace-pre-wrap text-hz-md`: each source line wraps on its own.
    private func plain(caret: Bool?) -> some View {
        let lines = content.components(separatedBy: "\n")
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                let last = index == lines.count - 1
                HzInlineText(spans: [.text(line)], style: HzMarkdown.body, caret: last ? caret : nil,
                             fadeTail: streaming && last)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
#endif
