import A2UICore
import A2UISwiftUI
import BasicCatalogSwiftUI
import HorizonGenUIViews
import SwiftUI

/// The view builders of this platform's kit (HorizonMobile on iOS, HorizonDesktop on macOS): HorizonGenUIViews'
/// views, handed each node as `HzNodeProps`, and the A2UI Basic Catalog media players in the kit's frame.
@MainActor
enum HorizonA2UIViews {
    static let builders: [String: ComponentViewBuilder] = HzGenUIViews.builders.mapValues(bridge).merging([
        "Video": { HzGenUIViews.mediaFrame(AnyView(A2UIVideo(node: $0))) },
        "AudioPlayer": { HzGenUIViews.mediaFrame(AnyView(A2UIAudioPlayer(node: $0))) },
    ]) { views, _ in views }
    static var substitutes: [String: String] { HzGenUIViews.substitutes }

    /// A component this platform has no view for draws its `child` / `children` (nothing if it has none), so a
    /// newer catalog never breaks a surface; `HorizonA2UITests` fails while any catalog component lacks a view.
    static func builder(for name: String) -> ComponentViewBuilder {
        builders[name] ?? bridge(HzGenUIViews.builder(for: name))
    }

    private static func bridge(_ build: @escaping HzViewBuilder) -> ComponentViewBuilder {
        { node in AnyView(A2UIPropsView(node: node, build: build)) }
    }
}
