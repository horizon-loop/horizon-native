import SwiftUI

/// HorizonUI's generative-UI component views, shared by the renderers (HorizonA2UI, HorizonOpenUI): HorizonMobile on
/// iOS, HorizonDesktop on macOS, keyed by component name (the HorizonUI catalog's names) and reading `HzNodeProps`.
///
/// An implementation detail of those renderers, public only because SwiftPM has no package-internal products;
/// apps use the renderers' own APIs.
@MainActor
public enum HzGenUIViews {
    #if os(iOS)
    public static let builders = MobileViews.basic.merging(MobileViews.horizon) { basic, _ in basic }
    public static let substitutes = MobileViews.basicSubstitutes.merging(MobileViews.horizonSubstitutes) { basic, _ in basic }
    #elseif os(macOS)
    public static let builders = DesktopViews.basic.merging(DesktopViews.horizon) { basic, _ in basic }
    public static let substitutes = DesktopViews.basicSubstitutes.merging(DesktopViews.horizonSubstitutes) { basic, _ in basic }
    #else
    public static let builders: [String: HzViewBuilder] = [:]
    public static let substitutes: [String: String] = [:]
    #endif

    /// A component this platform has no view for draws its `child` / `children` (nothing if it has none), so a
    /// newer catalog never breaks a surface.
    public static func builder(for name: String) -> HzViewBuilder {
        builders[name] ?? { AnyView(A2UIChildrenOnly(node: $0)) }
    }

    /// `Video` and `AudioPlayer` are the renderer's own players (they need its media plumbing), in the kit's frame.
    public static func mediaFrame(_ player: AnyView) -> AnyView {
        #if os(iOS)
        AnyView(MobileMediaFrame { player })
        #elseif os(macOS)
        AnyView(DesktopMediaFrame { player })
        #else
        player
        #endif
    }
}

/// The fallback view: the node's `child` and `children`, stacked.
struct A2UIChildrenOnly: View {
    let node: HzNode

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let child = node.child(for: "child") { HzNodeView(node: child) }
            ForEach(node.children(for: "children"), id: \.id) { HzNodeView(node: $0) }
        }
    }
}
