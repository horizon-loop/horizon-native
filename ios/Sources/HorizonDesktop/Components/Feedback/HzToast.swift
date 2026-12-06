#if os(macOS)
import HorizonCore
import Observation
import SwiftUI

/// What a toast says and does (web `ToastOptions`).
public struct HzToastOptions: Sendable {
    public struct Action: Sendable {
        public let label: String
        public let perform: @MainActor @Sendable () -> Void

        public init(_ label: String, perform: @escaping @MainActor @Sendable () -> Void) {
            self.label = label
            self.perform = perform
        }
    }

    public var title: String
    public var description: String?
    public var tone: HzTone
    public var action: Action?
    /// Seconds before it dismisses itself; nil keeps it until dismissed (web `Infinity`).
    public var duration: TimeInterval?
    /// Replaces the tone's icon.
    public var icon: HzIcon?
    /// Reusing an id replaces that toast in place.
    public var id: String?

    public static let defaultDuration: TimeInterval = 5

    public init(_ title: String, description: String? = nil, tone: HzTone = .neutral, action: Action? = nil,
                duration: TimeInterval? = HzToastOptions.defaultDuration, icon: HzIcon? = nil, id: String? = nil) {
        self.title = title
        self.description = description
        self.tone = tone
        self.action = action
        self.duration = duration
        self.icon = icon
        self.id = id
    }

    /// The icon shown: `icon`, else the tone's (success, warning, error, AI sparkles, info).
    public var resolvedIcon: HzIcon {
        if let icon { return icon }
        switch tone {
        case .success: return .success
        case .warning: return .warning
        case .danger: return .error
        case .ai: return .sparkles
        default: return .info
        }
    }
}

/// The toast list (web `Toast.tsx` module store): push, replace by id, dismiss (fade out, then remove), trim.
public struct HzToastQueue: Sendable {
    public struct Entry: Sendable, Identifiable {
        public var options: HzToastOptions
        /// Bumped each time the id is reused (the clock restarts).
        public var revision: Int
        /// Dismissed and fading out.
        public var leaving: Bool
        public var id: String { options.id ?? "" }
    }

    /// Without a toaster nothing trims the list; it keeps the newest `cap`.
    public static let cap = 20

    public private(set) var entries: [Entry] = []
    private var seq = 0

    public init() {}

    /// Adds a toast, or replaces the one with the same id. Returns its id.
    @discardableResult
    public mutating func push(_ options: HzToastOptions) -> String {
        var options = options
        let id = options.id ?? {
            seq += 1
            return "hz-toast-\(seq)"
        }()
        options.id = id
        if let i = entries.firstIndex(where: { $0.id == id }) {
            entries[i] = Entry(options: options, revision: entries[i].revision + 1, leaving: false)
        } else {
            entries.append(Entry(options: options, revision: 0, leaving: false))
        }
        if entries.count > Self.cap { entries.removeFirst(entries.count - Self.cap) }
        return id
    }

    /// Starts the exit of one toast (or all, `id` nil). With no toaster mounted there is nothing to animate: they go.
    public mutating func dismiss(_ id: String? = nil, animated: Bool = true) {
        if !animated {
            entries.removeAll { id == nil || $0.id == id }
            return
        }
        for i in entries.indices where id == nil || entries[i].id == id { entries[i].leaving = true }
    }

    /// Drops a toast (its exit finished).
    public mutating func remove(_ id: String) {
        entries.removeAll { $0.id == id }
    }

    /// Drops the oldest beyond `max` (a toaster shows at most that many).
    public mutating func trim(to max: Int) {
        if entries.count > max { entries.removeFirst(entries.count - max) }
    }

    /// Drops the toasts that were fading out (their toaster went away).
    public mutating func dropLeaving() {
        entries.removeAll(where: \.leaving)
    }

    /// True while the toast is shown and not dismissed.
    public func isAlive(_ id: String) -> Bool {
        entries.contains { $0.id == id && !$0.leaving }
    }
}

/// A toast's auto-dismiss clock (web `LiveToast` timer): runs from `start`, pauses while the pointer is over the
/// toast or it holds focus (each tracked on its own: it resumes only when neither is), keeps what was left, and
/// restarts from the full duration when the toast is replaced. A nil duration never fires.
public struct HzToastClock: Sendable, Equatable {
    public private(set) var duration: TimeInterval?
    public private(set) var remaining: TimeInterval?
    private var startedAt: Date?
    private var hovered = false
    private var focused = false

    public init(duration: TimeInterval?) {
        self.duration = duration
        self.remaining = duration
    }

    public var isPaused: Bool { hovered || focused }

    /// When it fires; nil while paused, stopped or without a duration.
    public var deadline: Date? {
        guard let startedAt, let remaining else { return nil }
        return startedAt.addingTimeInterval(remaining)
    }

    /// Starts (or restarts after a pause) the countdown at `now`.
    public mutating func start(at now: Date) {
        guard remaining != nil, !isPaused else { return }
        startedAt = now
    }

    /// Back to the full duration (a new revision, which may bring a new `duration`), running from `now` unless
    /// the toast is hovered or focused.
    public mutating func reset(duration: TimeInterval?, at now: Date) {
        self.duration = duration
        remaining = duration
        startedAt = nil
        start(at: now)
    }

    public mutating func setHovered(_ value: Bool, at now: Date) { update(hovered: value, focused: focused, at: now) }
    public mutating func setFocused(_ value: Bool, at now: Date) { update(hovered: hovered, focused: value, at: now) }

    /// Keyboard focus moved: `focusedToast` is the toast holding focus anywhere inside it (its dismiss or action
    /// button), published as a focused value; the clock pauses while it is `id`.
    public mutating func focusWithin(_ focusedToast: String?, id: String, at now: Date) {
        setFocused(focusedToast == id, at: now)
    }

    private mutating func update(hovered: Bool, focused: Bool, at now: Date) {
        let wasPaused = isPaused
        self.hovered = hovered
        self.focused = focused
        if isPaused && !wasPaused, let startedAt, let left = remaining {
            remaining = max(0, left - now.timeIntervalSince(startedAt))
            self.startedAt = nil
        } else if !isPaused && wasPaused {
            start(at: now)
        }
    }
}

/// The toasts of an app (web `toast` store): `show` / `success` / `error` / `ai` add one (returning its id),
/// `dismiss` removes one or all. Any `HzToaster` given the store renders it; `shared` is the app-wide one the
/// `HzToast` functions use.
@MainActor @Observable
public final class HzToastStore {
    public static let shared = HzToastStore()

    public private(set) var queue = HzToastQueue()
    /// Toasters currently showing this store.
    @ObservationIgnored var mounted = 0

    public init() {}

    public var entries: [HzToastQueue.Entry] { queue.entries }

    @discardableResult
    public func show(_ options: HzToastOptions) -> String {
        let id = queue.push(options)
        // web: the toaster is a polite live region; danger toasts are alerts.
        AccessibilityNotification.Announcement([options.title, options.description].compactMap { $0 }
            .joined(separator: ". ")).post()
        return id
    }

    @discardableResult
    public func success(_ title: String, description: String? = nil, action: HzToastOptions.Action? = nil,
                        duration: TimeInterval? = HzToastOptions.defaultDuration, icon: HzIcon? = nil,
                        id: String? = nil) -> String {
        show(HzToastOptions(title, description: description, tone: .success, action: action, duration: duration,
                            icon: icon, id: id))
    }

    @discardableResult
    public func error(_ title: String, description: String? = nil, action: HzToastOptions.Action? = nil,
                      duration: TimeInterval? = HzToastOptions.defaultDuration, icon: HzIcon? = nil,
                      id: String? = nil) -> String {
        show(HzToastOptions(title, description: description, tone: .danger, action: action, duration: duration,
                            icon: icon, id: id))
    }

    @discardableResult
    public func ai(_ title: String, description: String? = nil, action: HzToastOptions.Action? = nil,
                   duration: TimeInterval? = HzToastOptions.defaultDuration, icon: HzIcon? = nil,
                   id: String? = nil) -> String {
        show(HzToastOptions(title, description: description, tone: .ai, action: action, duration: duration,
                            icon: icon, id: id))
    }

    /// Dismisses one toast, or all with `id` nil (fading out when a toaster shows them).
    public func dismiss(_ id: String? = nil) {
        queue.dismiss(id, animated: mounted > 0)
    }

    /// Shows `loading` (refresh glyph, neutral, until dismissed) while `operation` runs, then swaps it for `success`
    /// or `error`; a toast dismissed meanwhile stays gone. Returns or throws what `operation` does.
    public func promise<T>(_ operation: () async throws -> T, loading: String, success: String,
                           error: String) async rethrows -> T {
        let id = show(HzToastOptions(loading, tone: .neutral, duration: nil, icon: .refresh))
        do {
            let value = try await operation()
            if queue.isAlive(id) { show(HzToastOptions(success, tone: .success, id: id)) }
            return value
        } catch let failure {
            if queue.isAlive(id) { show(HzToastOptions(error, tone: .danger, id: id)) }
            throw failure
        }
    }

    func remove(_ id: String) { queue.remove(id) }
    func trim(to max: Int) { queue.trim(to: max) }
    func dropLeaving() { queue.dropLeaving() }
}

/// The app-wide toast functions (web `toast`), on `HzToastStore.shared`.
@MainActor
public enum HzToast {
    @discardableResult
    public static func show(_ options: HzToastOptions) -> String { HzToastStore.shared.show(options) }

    @discardableResult
    public static func success(_ title: String, description: String? = nil, duration: TimeInterval? = 5,
                               id: String? = nil) -> String {
        HzToastStore.shared.success(title, description: description, duration: duration, id: id)
    }

    @discardableResult
    public static func error(_ title: String, description: String? = nil, duration: TimeInterval? = 5,
                             id: String? = nil) -> String {
        HzToastStore.shared.error(title, description: description, duration: duration, id: id)
    }

    @discardableResult
    public static func ai(_ title: String, description: String? = nil, duration: TimeInterval? = 5,
                          id: String? = nil) -> String {
        HzToastStore.shared.ai(title, description: description, duration: duration, id: id)
    }

    public static func dismiss(_ id: String? = nil) { HzToastStore.shared.dismiss(id) }
}

/// One toast (web `ToastCard`): 360 wide, raised, elevation 3, card radius, 12 in, parts 12 apart: the tone's icon
/// (16, 2 down; AI toasts also get a 2 wide AI-gradient bar on the left edge), the title (md medium) over the
/// description (base muted, 2 below) and an optional ghost action, and a small ghost dismiss button pulled 4 into
/// the top-trailing corner.
public struct HzToastCard: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let options: HzToastOptions
    let onDismiss: () -> Void
    @Environment(\.hzDesktopTheme) private var theme

    public init(_ options: HzToastOptions, onDismiss: @escaping () -> Void = {}) {
        self.options = options
        self.onDismiss = onDismiss
    }

    public var body: some View {
        let c = theme.colors
        let shape = RoundedRectangle(cornerRadius: hz.radius.card)
        HStack(alignment: .top, spacing: hz(T.Space.s12)) {
            HzIconView(options.resolvedIcon, size: 16)
                .foregroundStyle(options.tone == .ai ? HzTone.ai.glyph(c) : options.tone.foreground(c))
                .padding(.top, hz(T.Space.s2))
                .hzAuditTag("toast.icon")
            VStack(alignment: .leading, spacing: 0) {
                Text(options.title)
                    .hzFont(HzDesktopTextStyle(hz.type.md, weight: T.Typography.Weight.medium))
                    .fixedSize(horizontal: false, vertical: true)
                if let description = options.description {
                    Text(description)
                        .hzFont(HzDesktopTextStyle(hz.type.base))
                        .foregroundStyle(c.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, hz(T.Space.s2))
                }
                if let action = options.action {
                    HzButton(action.label, variant: .ghost, size: .sm) { action.perform() }
                        .padding(.leading, -hz(T.Space.s10)) // web: -ml-2.5 (the label lines up with the text)
                        .padding(.top, hz(T.Space.s6))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .hzAuditTag("toast.text")
            HzIconButton(.close, label: "Dismiss notification", size: .sm, tooltip: false, action: onDismiss)
                .padding(.top, -hz(T.Space.s4)) // web: -mt-1 -mr-1
                .padding(.trailing, -hz(T.Space.s4))
        }
        .foregroundStyle(c.fg)
        .padding(hz(T.Space.s12))
        .frame(width: hz(360), alignment: .leading)
        .overlay(alignment: .leading) {
            if options.tone == .ai {
                Color.clear.frame(width: hz(2)).hzBoxShadow([], fill: .gradient(theme.aiGradient), in: Rectangle())
            }
        }
        .clipShape(shape)
        .hzBoxShadow(theme.shadows.elevation3, fill: .color(c.raised), in: shape)
        .hzAuditTag("toast", radius: hz.radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel([options.title, options.description].compactMap { $0 }.joined(separator: ", "))
    }
}

/// Where a toaster stacks its toasts, 16 from the window's edges.
public enum HzToasterPosition: String, Sendable, CaseIterable {
    case bottomRight, topRight, bottomLeft, topCenter

    var alignment: Alignment {
        switch self {
        case .bottomRight: return .bottomTrailing
        case .topRight: return .topTrailing
        case .bottomLeft: return .bottomLeading
        case .topCenter: return .top
        }
    }

    var stack: HorizontalAlignment {
        switch self {
        case .bottomRight, .topRight: return .trailing
        case .bottomLeft: return .leading
        case .topCenter: return .center
        }
    }
}

/// Renders a store's toasts (web `Toaster`): fill the window with it (an overlay at the root); it stacks the newest
/// `max` toasts 8 apart (newest at the bottom) in the `position` corner, 16 in, and takes clicks only on the toasts.
/// Each toast dismisses itself after its duration, paused while hovered or focused; dismissed toasts fade out (at
/// once under reduced motion). `demo` shows three static sample toasts instead.
public struct HzToaster: View {
    @Environment(\.hzDesktopMetrics) private var hz
    let store: HzToastStore
    let position: HzToasterPosition
    let max: Int
    let demo: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.hzStaticRendering) private var isStatic

    /// `store` nil is the app-wide `HzToastStore.shared` (resolved here, on the main actor: a default argument would
    /// be evaluated in the caller's isolation).
    @MainActor
    public init(store: HzToastStore? = nil, position: HzToasterPosition = .bottomRight, max: Int = 5,
                demo: Bool = false) {
        self.store = store ?? .shared
        self.position = position
        self.max = max
        self.demo = demo
    }

    public static let demoToasts: [HzToastOptions] = [
        HzToastOptions("Pushed 3 commits", description: "main to origin/main", tone: .success, id: "d1"),
        HzToastOptions("Apollo finished the refactor", description: "12 files changed. Review the diff.", tone: .ai,
                       id: "d2"),
        HzToastOptions("Build failed", description: "Cannot find RateTable", tone: .danger,
                       action: .init("Open log") {}, id: "d3"),
    ]

    private var animates: Bool { !reduceMotion && !isStatic }

    public var body: some View {
        VStack(alignment: demo ? .leading : position.stack, spacing: hz(T.Space.s8)) {
            if demo {
                ForEach(Self.demoToasts, id: \.id) { HzToastCard($0) }
            } else {
                ForEach(store.entries.suffix(max)) { entry in
                    HzLiveToast(entry: entry, store: store, animates: animates)
                        .transition(animates ? .move(edge: .bottom).combined(with: .opacity) : .identity)
                }
            }
        }
        .padding(demo ? 0 : hz(T.Space.s16))
        .frame(maxWidth: demo ? nil : .infinity, maxHeight: demo ? nil : .infinity,
               alignment: demo ? .topLeading : position.alignment)
        .animation(animates ? .timingCurve(0.23, 1, 0.32, 1, duration: T.Motion.d2) : nil,
                   value: store.entries.map(\.id))
        .onAppear { if !demo { store.mounted += 1 } }
        .onDisappear {
            guard !demo else { return }
            store.mounted -= 1
            if store.mounted == 0 { store.dropLeaving() }
        }
        .onChange(of: store.entries.count) { _, _ in if !demo { store.trim(to: max) } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Notifications")
    }
}

/// One live toast: its auto-dismiss clock (paused while hovered or while keyboard focus is inside it) and its exit.
private struct HzLiveToast: View {
    let entry: HzToastQueue.Entry
    let store: HzToastStore
    let animates: Bool
    @State private var clock: HzToastClock
    /// The toast keyboard focus is inside (its buttons publish it): focus-within, as the web's `onFocus` / `onBlur`
    /// bubbling from the dismiss and action buttons.
    @FocusedValue(\.hzToastFocus) private var focusedToast

    init(entry: HzToastQueue.Entry, store: HzToastStore, animates: Bool) {
        self.entry = entry
        self.store = store
        self.animates = animates
        _clock = State(initialValue: HzToastClock(duration: entry.options.duration))
    }

    var body: some View {
        HzToastCard(entry.options) { store.dismiss(entry.id) }
            .focusedValue(\.hzToastFocus, entry.id)
            .opacity(entry.leaving ? 0 : 1)
            .animation(animates ? .easeOut(duration: 0.16) : nil, value: entry.leaving)
            .onHover { clock.setHovered($0, at: .now) }
            .onChange(of: focusedToast) { _, id in clock.focusWithin(id, id: entry.id, at: .now) }
            .onAppear { clock.start(at: .now) }
            .onChange(of: entry.revision) { _, _ in clock.reset(duration: entry.options.duration, at: .now) }
            .task(id: clock.deadline) {
                guard let deadline = clock.deadline, !entry.leaving else { return }
                let wait = deadline.timeIntervalSinceNow
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                if !Task.isCancelled { store.dismiss(entry.id) }
            }
            .task(id: entry.leaving) {
                guard entry.leaving else { return }
                if animates { try? await Task.sleep(for: .milliseconds(160)) }
                store.remove(entry.id)
            }
    }
}

private struct HzToastFocusKey: FocusedValueKey {
    typealias Value = String
}

extension FocusedValues {
    /// The toast (its id) holding keyboard focus, published by the toast's subtree.
    fileprivate var hzToastFocus: String? {
        get { self[HzToastFocusKey.self] }
        set { self[HzToastFocusKey.self] = newValue }
    }
}
#endif
