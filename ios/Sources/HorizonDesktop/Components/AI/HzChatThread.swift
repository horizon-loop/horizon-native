#if os(macOS)
import HorizonCore
import SwiftUI

/// Scroll-following rules of a chat thread (web `ChatThread`), apart from the view.
public enum HzChatThreadLogic {
    /// web `NEAR_BOTTOM`: within 24 of the end counts as at the bottom.
    public static let nearBottom: CGFloat = 24

    /// Whether a viewport `viewport` tall, scrolled `offset` into content `contentHeight` tall, is at the bottom.
    public static func isNearBottom(contentHeight: CGFloat, offset: CGFloat, viewport: CGFloat) -> Bool {
        contentHeight - offset - viewport <= nearBottom
    }

    /// The assistant placeholder shown while `typing` (web `TYPING`): a live one-step trace.
    public static let typingMessage = HzChatMessageData(
        id: "typing", role: .assistant, streaming: true,
        thinking: HzThoughtTraceData(steps: [HzThoughtStep("think", label: "Thinking…", status: .active)]))

    /// The rendered turns: the messages, then the typing placeholder.
    public static func rows(_ messages: [HzChatMessageData], typing: Bool) -> [HzChatMessageData] {
        typing ? messages + [typingMessage] : messages
    }
}

/// The default empty state (web `DefaultEmpty`): a 40 sparkles tile, "Ask Apollo", a line of help and the suggested
/// prompts as small buttons.
public struct HzChatEmptyState: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let assistantName: String
    let suggestions: [String]
    let onSuggestion: ((String) -> Void)?
    @Environment(\.hzDesktopTheme) private var theme

    public init(assistantName: String = "Apollo", suggestions: [String] = [],
                onSuggestion: ((String) -> Void)? = nil) {
        self.assistantName = assistantName
        self.suggestions = suggestions
        self.onSuggestion = onSuggestion
    }

    public var body: some View {
        VStack(spacing: hz(T.Space.s12)) {
            HzIconView(.sparkles, size: 20)
                .foregroundStyle(theme.colors.fgMuted)
                .frame(width: hz(40), height: hz(40))
                .background(theme.colors.hover2, in: RoundedRectangle(cornerRadius: hz.radius.card))
                .accessibilityHidden(true)
            Text("Ask \(assistantName)")
                .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.semibold))
                .foregroundStyle(theme.colors.fg)
            Text("Describe a change, ask a question, or hand over a task.")
                .hzFont(HzDesktopTextStyle(hz.type.base))
                .foregroundStyle(theme.colors.fgMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: hz(320))
            if !suggestions.isEmpty {
                HzChipFlow(spacing: hz(T.Space.s8)) {
                    ForEach(suggestions, id: \.self) { prompt in
                        HzButton(prompt, size: .sm) { onSuggestion?(prompt) }
                    }
                }
                .frame(maxWidth: hz(576))
                .padding(.top, hz(T.Space.s8))
            }
        }
        .padding(.horizontal, hz(T.Space.s24))
        .padding(.vertical, hz(T.Space.s48))
        .frame(maxWidth: .infinity)
    }
}

/// A scrolling conversation (web `ChatThread`): the turns in a centred column (at most 768 wide, 16 sideways, 24
/// above and below, 24 apart) on the surface, then `footer` (a pending permission prompt, a review button) inside
/// the scroller after the log. With `autoScroll` it follows new content while the reader is at the bottom; scrolled
/// up, a "Jump to latest" button brings them back. Still renders show the end of the thread with `autoScroll`, the
/// start without it.
public struct HzChatThread<Footer: View, Empty: View>: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let messages: [HzChatMessageData]
    let typing: Bool
    let autoScroll: Bool
    let assistantName: String
    let onCopy: ((String) -> Void)?
    let onRetry: ((String) -> Void)?
    let onFeedback: ((String, HzChatFeedback) -> Void)?
    let emptyState: Empty
    let footer: Footer

    @State private var stuck = true
    @State private var away = false
    /// The content height last seen: a change is new content (follow it), no change while leaving the bottom is the
    /// reader scrolling up.
    @State private var seenHeight: CGFloat = 0
    @Environment(\.hzDesktopTheme) private var theme
    @Environment(\.hzStaticRendering) private var isStatic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(messages: [HzChatMessageData], typing: Bool = false, autoScroll: Bool = true,
                assistantName: String = "Apollo", onCopy: ((String) -> Void)? = nil,
                onRetry: ((String) -> Void)? = nil, onFeedback: ((String, HzChatFeedback) -> Void)? = nil,
                @ViewBuilder emptyState: () -> Empty, @ViewBuilder footer: () -> Footer) {
        self.messages = messages
        self.typing = typing
        self.autoScroll = autoScroll
        self.assistantName = assistantName
        self.onCopy = onCopy
        self.onRetry = onRetry
        self.onFeedback = onFeedback
        self.emptyState = emptyState()
        self.footer = footer()
    }

    private static var bottomID: String { "hz.chat.bottom" }
    private static var space: String { "hz.chat.scroll" }

    public var body: some View {
        ZStack(alignment: .bottom) {
            if isStatic {
                GeometryReader { proxy in
                    column
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: proxy.size.width, height: proxy.size.height,
                               alignment: autoScroll ? .bottom : .top)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
                        .clipped()
                }
            } else {
                scroller
            }
            if away {
                HzButton("Jump to latest", size: .sm, leading: .arrowDown) { jump() }
                    .padding(.bottom, hz(T.Space.s12))
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }

    @State private var jumpRequest = 0

    private func jump() {
        stuck = true
        away = false
        jumpRequest += 1
    }

    private var scroller: some View {
        GeometryReader { outer in
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        column
                            .background(GeometryReader { inner in
                                Color.clear.preference(key: HzChatScrollKey.self,
                                                       value: inner.frame(in: .named(Self.space)))
                            })
                        Color.clear.frame(height: 0).id(Self.bottomID)
                    }
                }
                .coordinateSpace(name: Self.space)
                .defaultScrollAnchor(autoScroll ? .bottom : .top)
                .onPreferenceChange(HzChatScrollKey.self) { frame in
                    let near = HzChatThreadLogic.isNearBottom(contentHeight: frame.height, offset: -frame.minY,
                                                              viewport: outer.size.height)
                    let grew = seenHeight != frame.height
                    if near {
                        stuck = true
                    } else if !grew {
                        stuck = false
                    }
                    if autoScroll && stuck && grew { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
                    // web: `away` changes on scroll events only, not when content arrives.
                    if !grew { away = !near }
                    seenHeight = frame.height
                }
                .onChange(of: HzChatThreadLogic.rows(messages, typing: typing)) { _, _ in
                    if autoScroll && stuck { proxy.scrollTo(Self.bottomID, anchor: .bottom) }
                }
                .onChange(of: jumpRequest) { _, _ in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: T.Motion.d3)) {
                        proxy.scrollTo(Self.bottomID, anchor: .bottom)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Conversation")
    }

    private var column: some View {
        let rows = HzChatThreadLogic.rows(messages, typing: typing)
        return VStack(alignment: .leading, spacing: hz(T.Space.s24)) {
            VStack(alignment: .leading, spacing: hz(T.Space.s24)) {
                if rows.isEmpty { emptyState }
                ForEach(rows) { message in
                    HzChatMessage(message, assistantName: assistantName, onCopy: onCopy,
                                  onRetry: onRetry.map { retry in { retry(message.id) } },
                                  onFeedback: onFeedback.map { feedback in { feedback(message.id, $0) } })
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Messages")
            footer
        }
        .padding(.horizontal, hz(T.Space.s16))
        .padding(.vertical, hz(T.Space.s24))
        .frame(maxWidth: hz(768)) // web: max-w-3xl
        .frame(maxWidth: .infinity)
    }
}

private struct HzChatScrollKey: PreferenceKey {
    static let defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

extension HzChatThread where Empty == HzChatEmptyState {
    /// A thread with the default empty state (suggested prompts reported through `onSuggestion`) and a footer.
    public init(messages: [HzChatMessageData], suggestions: [String] = [], typing: Bool = false,
                autoScroll: Bool = true, assistantName: String = "Apollo", onSuggestion: ((String) -> Void)? = nil,
                onCopy: ((String) -> Void)? = nil, onRetry: ((String) -> Void)? = nil,
                onFeedback: ((String, HzChatFeedback) -> Void)? = nil, @ViewBuilder footer: () -> Footer) {
        self.init(messages: messages, typing: typing, autoScroll: autoScroll, assistantName: assistantName,
                  onCopy: onCopy, onRetry: onRetry, onFeedback: onFeedback,
                  emptyState: { HzChatEmptyState(assistantName: assistantName, suggestions: suggestions,
                                                 onSuggestion: onSuggestion) },
                  footer: footer)
    }
}

extension HzChatThread where Empty == HzChatEmptyState, Footer == EmptyView {
    /// A thread with the default empty state and no footer.
    public init(messages: [HzChatMessageData], suggestions: [String] = [], typing: Bool = false,
                autoScroll: Bool = true, assistantName: String = "Apollo", onSuggestion: ((String) -> Void)? = nil,
                onCopy: ((String) -> Void)? = nil, onRetry: ((String) -> Void)? = nil,
                onFeedback: ((String, HzChatFeedback) -> Void)? = nil) {
        self.init(messages: messages, suggestions: suggestions, typing: typing, autoScroll: autoScroll,
                  assistantName: assistantName, onSuggestion: onSuggestion, onCopy: onCopy, onRetry: onRetry,
                  onFeedback: onFeedback, footer: { EmptyView() })
    }
}
#endif
