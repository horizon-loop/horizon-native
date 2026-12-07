#if OpenUI
import AVKit
import HorizonGenUIViews
import OpenUI
import SwiftUI

/// HorizonUI as an OpenUI Lang component library: the web library's 67 components (`openui/library.json` in
/// horizon-ui, root `Column`), drawn by the HorizonUI views the A2UI renderer draws: HorizonMobile on iOS,
/// HorizonDesktop on macOS.
///
/// ```swift
/// OpenUIView(reply, isStreaming: streaming)
///     .openUILibrary(HorizonOpenUI.library)
///     .onOpenUIAction { event in agent.send(event) }
/// ```
///
/// Put it in the kit's theme (`.hzTheme` on iOS, `.hzDesktopTheme` on macOS) as any HorizonUI view. The events and
/// state are the web client's (`@horizonloop/a2ui/openui`): a press of an action prop is labelled
/// `<Component>.<prop>`, plus ` <JSON args>` for an item's action (`Tree.onNodeClick {"nodeId":"src"}`); two-way props
/// are state fields named `<statement>.<prop>`.
///
/// Needs the package trait `OpenUI` (OpenUI's Swift runtime, Swift 6.4).
///
/// Substitutes (`substitutes` says what draws each): `Video` is AVKit's `VideoPlayer` and `AudioPlayer` a play button,
/// scrubber and times on AVFoundation, both in the kit's card frame (the A2UI renderer draws the A2UI Basic Catalog's
/// players there). Every other substitute is the A2UI renderer's (`HorizonA2UI`):
/// - iOS: Accordion, AgentStatus, Avatar, AvatarStack, Badge, Banner, ButtonGroup, Card, CheckBox, ChoicePicker,
///   CodeBlock, Column, DataGrid, DateTimeInput, DeltaPill, DiffReview, EmptyState, ErrorCard, FileDrop, FormField,
///   IconButton, Image, InlineAlert, InsightCarousel, Link, Markdown, Modal, NumberField, PermissionPrompt,
///   PlanChecklist, ProgressBar, ProgressSteps, PropertyGrid, RadioGroup, ResourceChip, ResourceTable, Row, Select,
///   Slider, Sparkline, Stat, StatusPill, Stepper, Tabs, Tag, TagInput, TextArea, Timeline, TokenUsage, ToolRun, Tray,
///   Tree, WorkflowGraph.
/// - macOS: Accordion, Avatar, AvatarStack, Banner, DateTimeInput, EmptyState, ErrorCard, FileDrop, Image,
///   InlineAlert, Link, Modal, NumberField, ProgressBar, ProgressSteps, PropertyGrid, ResourceChip, ResourceTable,
///   Stepper, Tag, TagInput, TextField, Timeline.
///
/// OpenUI's Swift runtime 1.3.0 drops two kinds of list item (`RuntimeLimitTests`): an object with a `steps` list,
/// which it reads as an action plan and loses the other fields of (Blueprint `flows`), and an object holding a child
/// component, which gets no node to draw (Tabs `tabs[].child`, Accordion `items[].content`). Those items do not draw
/// until the runtime keeps them.
public enum HorizonOpenUI {
    /// The components this platform draws with a stand-in for a HorizonUI view the kit lacks, and what draws each.
    @MainActor
    public static var substitutes: [String: String] {
        HzGenUIViews.substitutes.merging([
            "Video": "AVKit's VideoPlayer (the poster as its play button) in a Horizon card frame",
            "AudioPlayer": "a play button, scrubber and times on AVFoundation in a Horizon card frame",
        ]) { _, media in media }
    }

    /// The view of the component `name`: HorizonGenUIViews', or the media players.
    @MainActor
    static func builder(for name: String) -> HzViewBuilder {
        switch name {
        case "Video":
            return { HzGenUIViews.mediaFrame(AnyView(OpenUIVideo(url: $0.string(for: "url") ?? "",
                                                                 poster: $0.string(for: "posterUrl")))) }
        case "AudioPlayer":
            return { HzGenUIViews.mediaFrame(AnyView(OpenUIAudioPlayer(url: $0.string(for: "url") ?? "",
                                                                       description: $0.string(for: "description")))) }
        default:
            return HzGenUIViews.builder(for: name)
        }
    }

    /// An http(s) URL with the whitespace around it dropped; nil for anything else (media never loads other schemes).
    static func mediaURL(_ string: String?) -> URL? {
        guard let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines), let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", url.host != nil else { return nil }
        return url
    }
}

// MARK: - Media

/// `Video`: AVKit's player, laid out as the A2UI Basic Catalog's (220pt, the poster as a play button until pressed);
/// "No video URL provided" until it has a player.
struct OpenUIVideo: View {
    let url: String
    let poster: String?
    @State private var player: AVPlayer?
    @State private var showsPoster = true

    /// macOS test runners cannot host `VideoPlayer` (`AVPlayerView` aborts headless): a black panel stands in there.
    private static let canHostPlayer: Bool = {
        #if os(macOS)
        let process = ProcessInfo.processInfo
        return process.environment["XCTestConfigurationFilePath"] == nil && process.environment["XCTestBundlePath"] == nil
            && !process.processName.contains("xctest") && !process.processName.contains("testing-helper")
        #else
        return true
        #endif
    }()

    var body: some View {
        Group {
            if let player {
                ZStack {
                    if Self.canHostPlayer {
                        VideoPlayer(player: player)
                            .frame(minHeight: 220)
                            .clipShape(.rect(cornerRadius: 8))
                    } else {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.black.opacity(0.85))
                            .frame(minHeight: 220)
                    }
                    if showsPoster, let posterURL = HorizonOpenUI.mediaURL(poster) {
                        Button {
                            showsPoster = false
                            player.play()
                        } label: {
                            ZStack {
                                AsyncImage(url: posterURL) { phase in
                                    if case .success(let image) = phase {
                                        image.resizable().scaledToFill()
                                    } else {
                                        Color.black.opacity(0.6)
                                    }
                                }
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 48))
                                    .foregroundStyle(.white)
                                    .shadow(radius: 4)
                            }
                            .frame(maxWidth: .infinity, minHeight: 220)
                            .clipShape(.rect(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Play video")
                    }
                }
            } else {
                ContentUnavailableView("No video URL provided", systemImage: "video.slash")
                    .frame(maxWidth: .infinity, minHeight: 200)
                    .background(Color.gray.opacity(0.12))
                    .clipShape(.rect(cornerRadius: 8))
            }
        }
        .onAppear { load() }
        .onChange(of: url) {
            showsPoster = true
            load()
        }
        .onDisappear {
            player?.pause()
            player = nil
        }
    }

    private func load() {
        player?.pause()
        player = HorizonOpenUI.mediaURL(url).map { AVPlayer(url: $0) }
    }
}

/// `AudioPlayer`: the description, a play / pause button, a scrubber and the times, laid out as the A2UI Basic
/// Catalog's.
struct OpenUIAudioPlayer: View {
    let url: String
    let description: String?
    @State private var model = OpenUIAudioModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let description, !description.isEmpty {
                Text(description)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            HStack(spacing: 12) {
                Button { model.togglePlay() } label: {
                    Image(systemName: model.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 36))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
                VStack(spacing: 2) {
                    Slider(value: $model.position, in: 0...max(0.1, model.duration)) { editing in
                        model.isScrubbing = editing
                        if !editing { model.seek() }
                    }
                    .disabled(model.duration == 0)
                    HStack {
                        Text(Self.time(model.position)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        Spacer()
                        Text(Self.time(model.duration)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.gray.opacity(0.12))
        .clipShape(.rect(cornerRadius: 10))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .onAppear { model.load(HorizonOpenUI.mediaURL(url)) }
        .onChange(of: url) { model.load(HorizonOpenUI.mediaURL(url)) }
        .onDisappear { model.load(nil) }
    }

    private static func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// The audio player's playback: the position follows the player every quarter second, except while scrubbing.
@MainActor
@Observable
final class OpenUIAudioModel {
    var isPlaying = false
    var position: Double = 0
    var duration: Double = 0
    /// The user drags the scrubber: the player's ticks leave the position alone.
    @ObservationIgnored var isScrubbing = false
    @ObservationIgnored private var player: AVPlayer?
    @ObservationIgnored private var observer: Any?
    @ObservationIgnored private var url: URL?

    func load(_ url: URL?) {
        guard url != self.url || url == nil else { return }
        if let observer { player?.removeTimeObserver(observer) }
        player?.pause()
        player = nil
        observer = nil
        self.url = url
        isPlaying = false
        position = 0
        duration = 0
        guard let url else { return }
        let player = AVPlayer(url: url)
        self.player = player
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.25, preferredTimescale: 600),
                                                  queue: .main) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time) }
        }
    }

    private func tick(_ time: CMTime) {
        guard let item = player?.currentItem else { return }
        let length = CMTimeGetSeconds(item.duration)
        if length.isFinite, length > 0 { duration = length }
        let seconds = CMTimeGetSeconds(time)
        if !isScrubbing, seconds.isFinite, seconds >= 0 { position = seconds }
        if duration > 0, position >= duration, isPlaying {
            isPlaying = false
            player?.seek(to: .zero)
        }
    }

    func togglePlay() {
        guard let player else { return }
        if isPlaying {
            player.pause()
        } else {
            if duration > 0, position >= duration { player.seek(to: .zero) }
            player.play()
        }
        isPlaying.toggle()
    }

    func seek() {
        player?.seek(to: CMTime(seconds: position, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
}
#endif
