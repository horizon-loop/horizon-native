// swift-tools-version: 6.1
// Turns on the root package's `OpenUI` trait for Xcode, which has no trait switch for the package it opens:
// ios/OpenUI.xcworkspace holds the root package and this one, which depends on it with the trait, so the shared graph
// builds HorizonOpenUI with OpenUI and the `HorizonOpenUI` scheme runs HorizonOpenUITests (after HorizonA2UITests,
// whose shots it scores against). Needs Xcode 27 (OpenUI's manifest is swift-tools 6.4).
//
//     xcodebuild test -workspace ios/OpenUI.xcworkspace -scheme HorizonOpenUI -destination 'platform=macOS' \
//         -skipPackagePluginValidation -skipMacroValidation
import Foundation
import PackageDescription

/// The root package's identity is its directory's name (`horizon-native`, or a checkout's own name).
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

let package = Package(
    name: "OpenUIHost",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "OpenUIHost", targets: ["OpenUIHost"])],
    dependencies: [.package(path: "../..", traits: ["OpenUI"])],
    targets: [
        .target(name: "OpenUIHost", dependencies: [.product(name: "HorizonOpenUI", package: root.lastPathComponent)]),
    ]
)
