// swift-tools-version: 6.1
import PackageDescription

// One package, two Horizon scales (see HANDOFF.md). It lives at the repository root so apps can add it by URL
// (`https://github.com/horizon-loop/horizon-native`, tags vX.Y.Z); the sources stay in `ios/`.
//   HorizonMobile   the phone kit (touch scale, Geist), iOS 17. Its sources are `#if os(iOS)`: on macOS the
//                   target builds empty.
//   HorizonDesktop  the desktop kit (web density, Inter + JetBrains Mono), macOS 14. Its sources are
//                   `#if os(macOS)`: on iOS the target builds empty. So the whole package builds on either platform
//                   and a multiplatform app adds both products without platform conditions.
//   HorizonCore     what both share: OKLCH colour, CSS box-shadow / gradient painting, font registration and CSS
//                   line heights, the SVG path parser for the Lucide icons.
// The fonts are real files in each target's `Fonts` directory: the single copy, which the Gradle build also reads.
//   HorizonA2UI     HorizonUI as an A2UI 1.0 catalog: registers the HorizonMobile (iOS) and HorizonDesktop (macOS)
//                   views with the official A2UI SwiftUI renderer (github.com/a2ui-project/a2ui, Swift tags
//                   vX.Y.Z+swift; its manifest needs Swift 6.1, so Xcode 16.3+). Only apps that add this product
//                   build the renderer; SwiftPM still resolves the a2ui package for every consumer.
//   HorizonGenUIViews  the generative-UI component views both renderers share (A2UI here, OpenUI), on HorizonMobile
//                   and HorizonDesktop, reading props through `HzNodeProps`; no renderer dependency. A target, not
//                   a product: an implementation detail of HorizonA2UI and HorizonOpenUI.
//   HorizonOpenUI   HorizonUI as an OpenUI Lang component library (github.com/thesysdev/openui, its Swift runtime):
//                   the same views, behind the package trait `OpenUI`, off by default. openui's manifest needs Swift
//                   6.4 (Xcode 27), so a consumer without the trait never loads it: SwiftPM prunes a dependency that
//                   only trait-conditioned products use, and every HorizonOpenUI source is `#if OpenUI` (the target
//                   builds empty). Apps opt in with `.package(url: ..., from: ..., traits: ["OpenUI"])`.
// Tools 6.1 for traits; `swiftLanguageModes: [.v5]` keeps the language mode the 5.9 manifest had.
let package = Package(
    name: "horizon-native",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "HorizonMobile", targets: ["HorizonMobile"]),
        .library(name: "HorizonDesktop", targets: ["HorizonDesktop"]),
        // The gallery screens, for the Gallery apps (ios/Gallery, ios/GalleryMac); apps don't need them.
        .library(name: "HorizonMobileGallery", targets: ["HorizonMobileGallery"]),
        .library(name: "HorizonDesktopGallery", targets: ["HorizonDesktopGallery"]),
        .library(name: "HorizonA2UI", targets: ["HorizonA2UI"]),
        .library(name: "HorizonOpenUI", targets: ["HorizonOpenUI"]),
    ],
    traits: [
        .trait(name: "OpenUI",
               description: "HorizonOpenUI: the HorizonUI views as an OpenUI Lang library (needs Swift 6.4, Xcode 27)."),
    ],
    dependencies: [
        .package(url: "https://github.com/a2ui-project/a2ui", .upToNextMinor(from: "0.13.0")),
        // JSON Schema for the HorizonUI catalog's component schemas (the version the a2ui package pins).
        .package(url: "https://github.com/ajevans99/swift-json-schema", .upToNextMinor(from: "0.13.1")),
        // Only the `OpenUI` trait's products use it, so consumers without the trait never fetch or load it.
        .package(url: "https://github.com/thesysdev/openui", from: "1.3.0"),
    ],
    targets: [
        .target(name: "HorizonCore", path: "ios/Sources/HorizonCore"),
        .target(name: "HorizonMobile", dependencies: ["HorizonCore"], path: "ios/Sources/HorizonMobile",
                resources: [.copy("Fonts")]),
        // The gallery screens: shared by the Gallery app and the screenshot tests.
        .target(name: "HorizonMobileGallery", dependencies: ["HorizonMobile"],
                path: "ios/Sources/HorizonMobileGallery"),
        .testTarget(name: "HorizonMobileTests", dependencies: ["HorizonMobile", "HorizonMobileGallery"],
                    path: "ios/Tests/HorizonMobileTests"),
        .target(name: "HorizonDesktop", dependencies: ["HorizonCore"], path: "ios/Sources/HorizonDesktop",
                resources: [.copy("Fonts")]),
        // The desktop gallery pages: shared by the GalleryMac app and the macOS screenshot tests.
        .target(name: "HorizonDesktopGallery", dependencies: ["HorizonDesktop"],
                path: "ios/Sources/HorizonDesktopGallery"),
        .testTarget(name: "HorizonDesktopTests", dependencies: ["HorizonDesktop", "HorizonDesktopGallery"],
                    path: "ios/Tests/HorizonDesktopTests"),
        // The renderer-neutral component views. `Resources/icons.json` (tools/a2ui-icons.py) is the single copy of
        // the icon table, which the Gradle build also reads.
        .target(name: "HorizonGenUIViews", dependencies: ["HorizonCore", "HorizonMobile", "HorizonDesktop"],
                path: "ios/Sources/HorizonGenUIViews", resources: [.copy("Resources/icons.json")]),
        // The HorizonUI catalog's JSON (`Resources/catalog.json`, synced from the web library by
        // tools/sync-a2ui-catalog.py) is the single copy, which the Gradle build also reads.
        .target(name: "HorizonA2UI",
                dependencies: [
                    "HorizonCore", "HorizonMobile", "HorizonDesktop", "HorizonGenUIViews",
                    .product(name: "A2UISwiftCore", package: "a2ui"),
                    .product(name: "A2UISwiftUI", package: "a2ui"),
                    .product(name: "BasicCatalog", package: "a2ui"),
                    .product(name: "BasicCatalogSwiftUI", package: "a2ui"),
                    .product(name: "JSONSchema", package: "swift-json-schema"),
                ],
                // Files, not the folder: a top-level `Resources` directory makes the iOS bundle unsignable.
                path: "ios/Sources/HorizonA2UI",
                resources: [.copy("Resources/catalog.json")]),
        // Renders the shared fixtures (`Fixtures`, synced with the catalog) on iOS and macOS.
        .testTarget(name: "HorizonA2UITests",
                    dependencies: [
                        "HorizonA2UI", "HorizonGenUIViews", "HorizonMobile", "HorizonDesktop",
                        .product(name: "A2UISwiftCore", package: "a2ui"),
                        .product(name: "A2UISwiftUI", package: "a2ui"),
                        .product(name: "BasicCatalog", package: "a2ui"),
                        .product(name: "JSONSchema", package: "swift-json-schema"),
                    ],
                    path: "ios/Tests/HorizonA2UITests", resources: [.copy("Fixtures")]),
        // The OpenUI renderer: the generated `@OpenUIComponent` structs (tools/openui-swift.py) drawing
        // HorizonGenUIViews. Its sources are `#if OpenUI`: without the trait the target builds empty.
        .target(name: "HorizonOpenUI",
                dependencies: [
                    "HorizonGenUIViews",
                    .product(name: "OpenUI", package: "openui", condition: .when(traits: ["OpenUI"])),
                    .product(name: "OpenUILang", package: "openui", condition: .when(traits: ["OpenUI"])),
                ],
                path: "ios/Sources/HorizonOpenUI"),
        // The spec, OpenUI's conformance cases and HorizonUI's fixtures (`Fixtures`, synced from the web library by
        // tools/sync-openui.py), and the fixtures' shots. Only meaningful with the trait (`--traits OpenUI`).
        .testTarget(name: "HorizonOpenUITests",
                    dependencies: [
                        "HorizonOpenUI", "HorizonGenUIViews", "HorizonMobile", "HorizonDesktop",
                        .product(name: "OpenUI", package: "openui", condition: .when(traits: ["OpenUI"])),
                        .product(name: "OpenUILang", package: "openui", condition: .when(traits: ["OpenUI"])),
                    ],
                    path: "ios/Tests/HorizonOpenUITests", resources: [.copy("Fixtures")]),
    ],
    swiftLanguageModes: [.v5]
)
