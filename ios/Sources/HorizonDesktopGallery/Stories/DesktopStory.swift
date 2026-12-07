#if os(macOS)
import HorizonCore
import HorizonDesktop
import SwiftUI

/// One web reference story (`docs/desktop/reference/manifest.json`): the native rendering of the crop the web
/// playground shot, at the same CSS size (the screenshot test renders it at 2x as `<id>-<theme>.png`).
public struct DesktopStory: Identifiable {
    /// The manifest's story id.
    public let id: String
    /// The playground section it comes from (the gallery page it shows on).
    public let section: String
    /// The crop size in CSS px (points), per theme when the themes differ.
    let sizes: (light: CGSize, dark: CGSize)
    let render: @MainActor () -> AnyView

    init<Content: View>(_ id: String, section: String, width: CGFloat, height: CGFloat,
                        darkHeight: CGFloat? = nil, @ViewBuilder content: @escaping @MainActor () -> Content) {
        self.id = id
        self.section = section
        self.sizes = (CGSize(width: width, height: height), CGSize(width: width, height: darkHeight ?? height))
        self.render = { AnyView(content()) }
    }

    public func size(_ theme: HzDesktopTheme) -> CGSize { theme.isDark ? sizes.dark : sizes.light }

    /// The story at its crop size in `theme`, on the page canvas, with its own overlay host. Screenshots clip it to
    /// the crop; the gallery lets overlays opened by hand draw past it.
    @MainActor public func view(_ theme: HzDesktopTheme, clipped: Bool = true) -> some View {
        let size = size(theme)
        return render()
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .hzOverlayHost()
            .background(theme.colors.canvas)
            .clipShape(Rectangle().inset(by: clipped ? 0 : -10_000))
            .hzDesktopTheme(theme)
    }
}

/// Every story, in manifest order per family.
public enum DesktopStories {
    @MainActor public static var all: [DesktopStory] { components + shellStories + screenStories }

    /// The wave 1 and wave 2 component stories (the component pages show them by playground section).
    @MainActor static var components: [DesktopStory] {
        dataStories + actionStories + inputStories + overlayStories + wave2
    }

    /// The wave 2 stories: data (DataGrid, List), chat (ChatThread, ToolRun, PlanChecklist), code (CodeBlock,
    /// DiffReview), composer (PromptComposer, ModelPicker, PermissionPrompt), agent components (Blueprint, Question,
    /// ReviewFinding, DecisionCard).
    @MainActor static var wave2: [DesktopStory] {
        dataGridStories + chatStories + codeStories + composerStories + agentStories
    }

    /// The component stories of one playground section, then its gallery-only ones.
    @MainActor public static func section(_ id: String) -> [DesktopStory] {
        (components + galleryOnly).filter { $0.section == id }
    }

    /// Stories the gallery shows that have no web reference shot yet (not in the manifest, so not screenshot-scored):
    /// the web design-sync previews ported by hand.
    @MainActor static var galleryOnly: [DesktopStory] { agentGalleryStories }

    /// The shell stories (the Shell page), in manifest order.
    @MainActor public static var shell: [DesktopStory] { shellStories }

    /// The three reference screens at 1440 x 900 (`screen-ide`, `screen-agent-dashboard`, `screen-settings`).
    @MainActor public static var screens: [DesktopStory] { screenStories }
}

// MARK: Frames

/// The playground's Specimen card filling the crop: surface, elevation 1, card radius, 20 padding, the label (xs,
/// uppercase, wide tracking, subtle) 16 above the content.
struct SpecimenFrame<Content: View>: View {
    let label: String
    let content: Content
    @Environment(\.hzDesktopTheme) private var theme

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: T.Space.s16) {
            HzWrappedText(label, style: HzDesktopTextStyle(T.Typography.xs, tracking: T.Typography.Tracking.wide,
                                                           uppercase: true))
                .foregroundStyle(theme.colors.fgSubtle)
            content
        }
        .padding(T.Space.s20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .hzBoxShadow(theme.shadows.elevation1, fill: .color(theme.colors.surface),
                     in: RoundedRectangle(cornerRadius: T.Radius.card))
    }
}

/// A themed block (`HorizonProvider className="rounded-hz-card p-4"`) filling the crop: canvas, card radius, 16
/// padding, on the specimen's surface (which shows in its corners).
struct ThemeBlockFrame<Content: View>: View {
    let padding: CGFloat
    let content: Content
    @Environment(\.hzDesktopTheme) private var theme

    init(padding: CGFloat = T.Space.s16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(theme.colors.canvas, in: RoundedRectangle(cornerRadius: T.Radius.card))
            .background(theme.colors.surface)
    }
}

/// A picked crop: the content `pad` from the edges on the background the manifest names.
struct CropFrame<Content: View>: View {
    let background: KeyPath<HzDesktopColors, Color>
    let pad: CGFloat
    let alignment: Alignment
    let content: Content
    @Environment(\.hzDesktopTheme) private var theme

    init(_ background: KeyPath<HzDesktopColors, Color> = \.surface, pad: CGFloat = T.Space.s8,
         alignment: Alignment = .topLeading, @ViewBuilder content: () -> Content) {
        self.background = background
        self.pad = pad
        self.alignment = alignment
        self.content = content()
    }

    var body: some View {
        content
            .padding(pad)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
            .background(theme.colors[keyPath: background])
    }
}

/// The playground's `Inline` (flex row, wrapping) with a gap in Tailwind units × 4: items left to right, wrapping
/// to the next line, lines `gap` apart, items centred on their line.
struct Inline: Layout {
    let spacing: CGFloat
    var lineSpacing: CGFloat?
    var alignment: VerticalAlignment = .center

    init(_ spacing: CGFloat, lineSpacing: CGFloat? = nil, alignment: VerticalAlignment = .center) {
        self.spacing = spacing
        self.lineSpacing = lineSpacing
        self.alignment = alignment
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = arrange(subviews, width: proposal.width ?? .infinity)
        let width = lines.map(\.width).max() ?? 0
        let height = lines.map(\.height).reduce(0, +) + CGFloat(max(0, lines.count - 1)) * (lineSpacing ?? spacing)
        return CGSize(width: proposal.width.map { min($0, width) } ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for (index, size) in line.items {
                let dy: CGFloat
                switch alignment {
                case .top: dy = 0
                case .bottom: dy = line.height - size.height
                default: dy = (line.height - size.height) / 2
                }
                subviews[index].place(at: CGPoint(x: x, y: y + dy), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += line.height + (lineSpacing ?? spacing)
        }
    }

    private struct Line {
        var items: [(Int, CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Line] {
        var lines: [Line] = [Line()]
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let extra = lines[lines.count - 1].items.isEmpty ? size.width : spacing + size.width
            if !lines[lines.count - 1].items.isEmpty && lines[lines.count - 1].width + extra > width + 0.5 {
                lines.append(Line())
            }
            var line = lines[lines.count - 1]
            line.width += line.items.isEmpty ? size.width : spacing + size.width
            line.height = max(line.height, size.height)
            line.items.append((index, size))
            lines[lines.count - 1] = line
        }
        return lines.filter { !$0.items.isEmpty }
    }
}
#endif
