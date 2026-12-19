# horizon-native

[HorizonUI](https://horizonui.dev/) as native libraries: **Compose Multiplatform** for Android and iOS (Jetpack Compose
on Android) and for macOS, Windows and Linux (Compose Desktop), from one module, and **SwiftUI** for iOS and macOS (one
Swift package). Tokens are generated from one generator. The siblings are
[horizon-ui](https://github.com/horizon-loop/horizon-ui) (React, the source of truth for tokens and looks) and
[horizon-gpui](https://github.com/horizon-loop/horizon-gpui) (Rust on GPUI, macOS).

- **Phone (Horizon Mobile):** 44pt touch targets, one raised tray per screen, Geist, native behaviour per platform.
- **Desktop (Horizon Desktop):** the web's density and look (controls 26/30/36), Inter and JetBrains Mono, pointer
  hover and keyboard focus; the web playground is the visual target.

**Scale.** Both libraries take the web's whole-UI size (`HorizonProvider scale`): small, regular (the default) or
large. Small and large change geometry only: spacing, padding, gaps and icon boxes by 0.875 / 1.125 (the web's
3.5 / 4.5px spacing unit), control and row heights and radii from the web's tables, and the small type steps
(small: md 13/18; large: xs–md one step up). Colours, depth and motion are the same at every scale, and phone touch
targets never drop below 44. The scale is inherited like the theme; a nested regular restores regular; overlays,
popovers and menus keep the scale of the view that opened them.

| Library | Set it | Read it |
|---|---|---|
| Compose desktop | `HzTheme(scale = HzScale.Small)` (`com.horizonloop.core.HzScale`) | `HzTheme.scale`, `.sizes`, `.radius`, `.type`, `.trayPad` |
| Compose phone | `HzTheme(scale = HzScale.Large)` | `HzTheme.scale`, `.space`, `.size`, `.radius`; `HzType.*` follow it |
| SwiftUI macOS | `.hzDesktopScale(.small)` (`HzScale` from `HorizonCore`) | `@Environment(\.hzDesktopMetrics)`: `hz(8)`, `hz.radius`, `hz.type`, `hz.trayPad`; `\.hzDesktopSizes` |
| SwiftUI iOS | `.hzScale(.large)` | `@Environment(\.hzMetrics)`: `hz(8)`, `hz.space`, `hz.size`, `hz.radius`, `hz.type` |

In Compose a scaled theme lays out on the scale's unit, so your own `dp` inside it scale too, while `sp` keep their
size. In SwiftUI, scale your own lengths with the metrics (`hz(12)`); lengths you pass to components (`spacing`,
`size`, `padding`, `width`) are regular-scale points and the component scales them. Text styles you pass are used as
given: build them from `hz.type` to follow the scale.

## Install

One dependency per app, for its platform; an app gets only that platform's library.

| App | Add | You get |
|---|---|---|
| Android (plain Android, no Kotlin Multiplatform needed) | `implementation("com.horizonloop:horizon-compose:0.4.6")` | Horizon Mobile, `com.horizonloop.mobile` (the AAR) |
| Kotlin Multiplatform (Compose Multiplatform, Android and iOS) | `implementation("com.horizonloop:horizon-compose:0.4.6")` in `commonMain` | Horizon Mobile, `com.horizonloop.mobile`: the AAR on `android`, klibs on `iosArm64` and `iosSimulatorArm64` |
| Desktop JVM (Compose Desktop: macOS, Windows, Linux) | `implementation("com.horizonloop:horizon-compose:0.4.6")` | Horizon Desktop, `com.horizonloop.desktop` (the JVM jar) |
| iOS (SwiftUI) | package `https://github.com/horizon-loop/horizon-native`, from `0.4.6`, product `HorizonMobile` | Horizon Mobile |
| macOS (SwiftUI) | package `https://github.com/horizon-loop/horizon-native`, from `0.4.6`, product `HorizonDesktop` | Horizon Desktop |

**Gradle.** The artifact is on Maven Central (`mavenCentral()`). Its Gradle module metadata picks the Android AAR for
Android, the iOS klibs for iOS and the JVM jar for desktop, so every app uses the same line (a Kotlin Multiplatform app
adds it once in `commonMain`). Android: minSdk 26, compileSdk 37.2 or newer; it brings androidx.compose 1.13 (Compose
BOM 2026.11.01), or your newer one. iOS: the targets `iosArm64` (devices) and `iosSimulatorArm64` (Apple-silicon
simulators; no `iosX64`), Compose Multiplatform 1.13 or newer with its Gradle plugin, which copies Geist (the
library's Compose resources) into the app when Xcode builds the framework (`embedAndSignAppleFrameworkForXcode`); host
the UI with `ComposeUIViewController` and set `CADisableMinimumFrameDurationOnPhone` in the Info.plist, as Compose
asks. On iOS the components follow the SwiftUI package's behaviour: selection haptics, the edge swipe dismisses
`HzSheet`. Desktop: JDK 17 or newer, the Compose Multiplatform Gradle plugin and
`implementation(compose.desktop.currentOs)`; open windows with `HzWindow` and wrap content in `HzTheme`.
`HzWindow(titleBarHeight = 60.dp)` makes the title bar row taller than the web's 44 (on JetBrains Runtime the macOS
traffic lights stay centred in it).

**Swift Package Manager.** In Xcode: File › Add Package Dependencies…, the URL above, then the product. In a
`Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/horizon-loop/horizon-native", from: "0.4.6"),
],
targets: [
    .target(name: "MyMacApp", dependencies: [.product(name: "HorizonDesktop", package: "horizon-native")]),
]
```

`HorizonMobile` needs iOS 17, `HorizonDesktop` macOS 14. Each compiles empty on the other platform, so a
multiplatform SwiftUI target can add both products as they are (guard its own code with `#if os(iOS)` /
`#if os(macOS)`). The fonts ship inside the package and register on first use.

Working examples, built by CI against the current commit: `samples/android-only`, `samples/kmp` (one Compose UI for
Android and iOS), `samples/desktop-jvm` and `samples/macos`. Releases: `docs/RELEASING.md`.

## Generative UI (A2UI)

HorizonUI is also an [A2UI](https://a2ui.org) 1.0 catalog (`https://horizonui.dev/a2ui/v1/catalog.json`, defined by
the web library): agents send a surface as a list of HorizonUI and Basic Catalog components, and the app draws them
with these native libraries.

| App | Add | Entry point |
|---|---|---|
| iOS / macOS (SwiftUI) | package `https://github.com/horizon-loop/horizon-native`, from `0.4.6`, product `HorizonA2UI` | `HorizonA2UI.catalogs()` for `MessageProcessor` and `Surface` (HorizonMobile on iOS, HorizonDesktop on macOS) |
| Compose: Android, desktop JVM, iOS (KMP) | `implementation("com.horizonloop:horizon-compose-a2ui:0.4.6")` in `dependencies` (Android, desktop) or in `kotlin { sourceSets { commonMain.dependencies { ... } } }` (KMP app with iOS) | `A2uiSession(onSend = ...)`, `session.process(json)`, `HorizonA2uiSurface(session, surfaceId)` (Horizon Mobile on Android and iOS, Horizon Desktop on desktop) |

On every Compose platform the code is the same: keep one `A2uiSession(onSend = { agent.send(it.text) })` next to the
agent connection, pass each message the agent sends to `session.process(text)`, and inside your `HzTheme` draw
`session.surfaceIds.forEach { HorizonA2uiSurface(session, it) }`. A surface takes the scale of the `HzTheme` around it
(SwiftUI: of the `hzScale` / `hzDesktopScale` environment around `Surface`), as it takes the theme and density. The user's actions, agent function calls and errors
come back through `onSend` as A2UI 1.0 JSON. Android and iOS draw with Horizon Mobile (`com.horizonloop.mobile.HzTheme`),
desktop with Horizon Desktop (`com.horizonloop.desktop.HzTheme`); all 67 Basic Catalog and HorizonUI components are
drawn on all three.

`HorizonA2UI` builds on the A2UI SwiftUI renderer (`https://github.com/a2ui-project/a2ui`, Swift tags
`vX.Y.Z+swift`), whose manifest needs Swift 6.1 (Xcode 16.3+). Its build-tool plugin asks for consent once in Xcode;
command-line `xcodebuild` needs `-skipPackagePluginValidation`. The Compose artifact has its own A2UI 1.0 engine in
common Kotlin (a port of horizon-gpui's, run against the A2UI project's conformance suites); see
`android/horizon-a2ui/README.md` and `API.md`. `tools/sync-a2ui-catalog.py` copies the catalog and its fixtures from
the web library; `tools/a2ui-icons.py` writes the shared icon table; `tools/a2ui-suites.py` converts the vendored
conformance suites for the Kotlin tests.

## Generative UI (OpenUI Lang)

HorizonUI is also an [OpenUI](https://www.openui.com) library: the model writes OpenUI Lang (one prompt,
`horizonOpenUILibrary.prompt()` from `@horizonloop/a2ui/openui` or the library spec `openui/library.json` in
horizon-ui) and the native libraries draw it with the same views as their A2UI renderers. Actions reach the host as
`<Component>.<prop>` plus JSON arguments, as on the web.

| App | Add | Entry point |
|---|---|---|
| iOS / macOS (SwiftUI) | package `https://github.com/horizon-loop/horizon-native`, from `0.4.6`, trait `OpenUI`, product `HorizonOpenUI` | `OpenUIView(reply).openUILibrary(HorizonOpenUI.library)` (HorizonMobile on iOS, HorizonDesktop on macOS) |
| Compose: Android, desktop JVM, iOS (KMP) | `implementation("com.horizonloop:horizon-compose-openui:0.4.6")` in `dependencies` (Android, desktop) or in `commonMain` (KMP app with iOS) | `HorizonOpenUiSurface(reply, isStreaming, onAction = ...)` (Horizon Mobile on Android and iOS, Horizon Desktop on desktop) |

**SwiftUI.** `HorizonOpenUI` runs on OpenUI's Swift runtime (`https://github.com/thesysdev/openui` 1.3.0), which needs
Xcode 27 (Swift 6.4), so it sits behind the package trait `OpenUI`; without the trait the package resolves and builds
as before on Xcode 16.3+.

```swift
.package(url: "https://github.com/horizon-loop/horizon-native", from: "0.4.6", traits: ["OpenUI"]),
// target: .product(name: "HorizonOpenUI", package: "horizon-native")

OpenUIView(reply, isStreaming: streaming)
    .openUILibrary(HorizonOpenUI.library)
    .onOpenUIAction { event in agent.send(event) }
```

OpenUI's macros ask for trust once in Xcode; command-line `xcodebuild` needs `-skipMacroValidation` (and
`-skipPackagePluginValidation` for A2UI). `xcodebuild` has no trait switch: `ios/OpenUI.xcworkspace` enables it for the
`HorizonOpenUI` scheme. `HorizonOpenUI.substitutes` lists the components drawn by a stand-in view. `tools/openui-swift.py`
writes the components from `library.json`; `tools/sync-openui.py` copies the spec, fixtures and OpenUI's spec cases for
the tests. Known limits of OpenUI's Swift runtime 1.3.0: Tabs and Accordion draw no items, and Blueprint flows are
dropped. `HorizonA2UI` and the Compose renderer draw all three.

**Compose.** `com.horizonloop:horizon-compose-openui` (module `android/horizon-openui`) carries OpenUI's Kotlin parser
and runtime ported to common Kotlin (upstream's `openui-lang` 1.3.0 is JVM-only; the port, its two fixes and what
changed are listed in `lang/Provenance.kt`), so one coordinate serves Android, desktop JVM and iOS. It brings
`horizon-compose-a2ui`, whose views it draws.

```kotlin
HzTheme {
    HorizonOpenUiSurface(
        reply.text, isStreaming = reply.isStreaming,
        onAction = { event -> agent.send(event.humanFriendlyMessage) },   // OpenUIActionEvent
        tools = OpenUIToolProvider { tool, args -> api.call(tool, args) },   // what Query / Mutation call
    )
}
```

- `HorizonOpenUiSurface(response, isStreaming, ...)` keeps the message's `OpenUiSession` (its state, forms, queries and
  running plans) while it stays composed; a new `response` that extends the last one is appended. To keep a message
  across configuration changes, hold an `OpenUiSession` yourself (an Android ViewModel), feed it with
  `session.update(text, isStreaming)` and draw it with `HorizonOpenUiSurface(session)`.
- `onStateUpdate` and `initialState` save and restore a message's state (`OpenUIStateSnapshot.toJson()`); `onError`
  gets the parser's, evaluation, query and mutation errors once the stream has ended.
- `HorizonOpenUi.libraryJson` is `library.json` (the system prompt's source); `HorizonOpenUi.substitutes` lists the
  components drawn by a stand-in view, as `HorizonA2ui.substitutes` does.

Every target runs the shared suite in `commonTest`: OpenUI's 59 spec 1.0 cases (and their 12 interaction cases through
the session) and HorizonUI's 36 fixtures, from Kotlin data `tools/openui-suites.py` writes from the synced copy.

## Layout

```
tokens/generate.py                  writes the phone and desktop token files (Kotlin + Swift); --check fails if stale
tokens/horizon-mobile.tokens.json   phone tokens: colours (OKLCH), depth recipes, type, space, size, radius, motion
android/                            Gradle: :horizon (Compose Multiplatform: commonMain, mobileMain for Android + iOS,
                                    desktopMain; published as com.horizonloop:horizon-compose), :horizon-a2ui (A2UI;
                                    horizon-compose-a2ui), :horizon-openui (OpenUI Lang; horizon-compose-openui),
                                    :gallery-mobile (the phone gallery screens, Android + iOS), :gallery (Android app),
                                    :gallery-desktop (Compose Desktop app)
Package.swift                       the Swift package (sources in ios/): HorizonMobile (iOS), HorizonDesktop (macOS),
                                    shared HorizonCore
ios/                                the package's sources and tests + Gallery apps (XcodeGen: ios/Gallery,
                                    ios/GalleryMac)
ios/Sources/HorizonMobile/Fonts/    Geist + Geist Mono (phone); ios/Sources/HorizonDesktop/Fonts/: Inter + JetBrains
                                    Mono (desktop); SIL OFL 1.1. The one copy: the Gradle build reads them from here
samples/                            apps on the published libraries: android-only, kmp, desktop-jvm, macos
docs/design/                        the phone design (bluedoc), its screens and reference PNGs
docs/desktop/                       web reference renders for desktop and the script that makes them
tools/compare.py                    native screenshots vs the references (phone, or --desktop)
```

## Build and test

| Platform | Requires | Command |
|---|---|---|
| Android | Android SDK (compileSdk 37.2, minSdk 26) | `cd android && ./gradlew :horizon:check :gallery:assembleDebug :gallery:testDebugUnitTest` |
| Desktop (JVM) | JDK 21 | `cd android && ./gradlew :gallery-desktop:test` (run the gallery: `:gallery-desktop:run`) |
| iOS (SwiftUI) | Xcode with an iOS 17+ simulator; XcodeGen for the Gallery app | `xcodebuild test -scheme HorizonMobile -destination 'platform=iOS Simulator,id=<udid>'` (repository root) |
| iOS (Compose) | Xcode with an iOS simulator, JDK 21, Android SDK | `cd android && ./gradlew :horizon:iosSimulatorArm64Test :gallery-mobile:iosSimulatorArm64Test -Phz.iosSimulator=<udid>` (shots in `android/build/hz-shots-ios`: `python3 tools/compare.py android/build/hz-shots-ios`) |
| macOS | Xcode, macOS 14+; XcodeGen for the Gallery app | `xcodebuild test -scheme HorizonDesktop -destination 'platform=macOS'` (repository root; `swift build` and `swift test` work too) |
| OpenUI (Compose) | JDK 21, Android SDK; an iOS simulator | `cd android && ./gradlew :horizon-openui:allTests -Phz.iosSimulator=<udid>` (fixture shots in `android/build/openui-shots`, `-desktop`, `-ios`) |
| Publishing | JDK 21, Android SDK; macOS for the iOS klibs | `cd android && ./gradlew :horizon:publishToMavenLocal` (`com.horizonloop:horizon-compose` in `~/.m2`) |

Tokens: edit the token source, then run `python3 tokens/generate.py` (`tokens/README.md`). Never edit the generated
`HorizonTokens.*` / `HzDesktopTokens.*` files.

## Licence

Apache License 2.0, copyright 2026 HorizonLoop SRL. See `LICENSE` and `NOTICE`. The fonts in
`ios/Sources/HorizonMobile/Fonts/` (Geist) and `ios/Sources/HorizonDesktop/Fonts/` (Inter, JetBrains Mono) are under
the SIL Open Font License 1.1 (OFL texts beside them).
