# horizon-compose-a2ui

An [A2UI](https://a2ui.org) 1.0 renderer for Compose with HorizonUI: agents send a surface as HorizonUI and Basic
Catalog components, and the app draws it with Horizon Mobile (Android, iOS) or Horizon Desktop (macOS, Windows,
Linux). Kotlin Multiplatform; the protocol engine is common Kotlin (a port of horizon-gpui's `horizon-a2ui` crate),
with no renderer library underneath. API and the contract for component views: [API.md](API.md).

## Install

Android app or desktop JVM app (Compose Multiplatform for desktop):

```kotlin
dependencies {
    implementation("com.horizonloop:horizon-compose-a2ui:0.4.1")
}
```

Kotlin Multiplatform app (Android, desktop JVM, iOS through Compose Multiplatform): the one coordinate in commonMain.

```kotlin
kotlin {
    sourceSets {
        commonMain.dependencies {
            implementation("com.horizonloop:horizon-compose-a2ui:0.4.1")
        }
    }
}
```

From Maven Central: the root coordinate resolves to the Android AAR (minSdk 26, compileSdk 37.2 or newer), the
desktop jar (JDK 17+) and the iosArm64 / iosSimulatorArm64 klibs. It brings `com.horizonloop:horizon-compose` and
`kotlinx-serialization-json`.

## Use

```kotlin
val session = remember { A2uiSession(onSend = { agent.send(it.text) }) }   // actions, agent calls, errors (1.0 JSON)
LaunchedEffect(agent) { agent.messages.collect { session.process(it) } }   // A2UI 1.0 messages in (JSON, JSONL)

HzTheme {
    Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp)) {
        session.surfaceIds.forEach { HorizonA2uiSurface(session, it) }
    }
}
```

- `A2uiSession(catalogs, validation, onSend)`: the HorizonUI catalog (`HorizonA2ui.CatalogId`) and the Basic Catalog
  (`HorizonA2ui.BasicCatalogId`) by default; relaxed validation (progressive rendering) by default.
- `HorizonA2uiSurface(session, surfaceId)` draws a surface inside your `HzTheme` (`com.horizonloop.mobile.HzTheme` on
  the phone, `com.horizonloop.desktop.HzTheme` on desktop).
- `HorizonA2ui.substitutes` names what stands in where the kit has no counterpart (a checkbox row for `CheckBox`, a
  Horizon sheet for `Modal`, rows of `HzRow`s for `DataGrid`, ...).
- `HorizonA2ui.catalogJson`: the HorizonUI catalog's text, with the instructions for the agent's system prompt.

## What is drawn

All 67 components are drawn on every platform:

| | Basic Catalog (18) | HorizonUI catalog (49) |
|---|---|---|
| Android, iOS (Horizon Mobile) | yes | yes |
| Desktop (Horizon Desktop) | yes | yes |

- `Image` loads `http(s)`, `data:` and `file:` URLs with a small memory cache (no image library). Android apps that
  load remote images need the `INTERNET` permission.
- `DateTimeInput` shows the locale's short form (the system locale) and writes ISO 8601.

## Gaps

Props Horizon Desktop has no equivalent for, and what is drawn instead:

| Component | Prop | Desktop |
|---|---|---|
| Sparkline | `animate` | ignored: nothing animates on mount |
| DataGrid | `stickyHeader` | ignored: the HzDataGrid header always stays above the scrolling rows |
| Tree | `onActivate` | fires on double click or Enter (HzTree's activation); a single click selects |
| Stat | `icon` | drawn from the shared icon table (`A2uiIcons`), as every icon prop is; `accountCircle` there is a user in a circle where the web draws a plain user |
| ProgressBar | `tone: "ai"` | a solid AI colour where the web draws a gradient |
| Accordion, ErrorCard, Timeline, PropertyGrid, ProgressSteps, Stepper, Banner, EmptyState | (layout) | no Horizon Desktop component: composed from desktop tokens (see `HorizonA2ui.substitutes`) |
| Link, TextArea, NumberField, TagInput, FileDrop, Tag, ResourceChip, AvatarStack | (layout) | no Horizon Desktop component: composed from desktop tokens and kit pieces (see `HorizonA2ui.substitutes`) |
| ButtonGroup | `children` | HzButtonGroup takes labelled buttons only: a group with any other child (an IconButton, a Row) draws the children in a row (attached: overlapping by 1px) |
| TagInput | `suggestions` | small soft buttons under the well while the field is focused; no ArrowUp / ArrowDown navigation of the web's tray |
| FileDrop | `accept` | the FileDialog filters by extension and probed MIME type; macOS's native dialog ignores AWT filters, so there any file can be picked (drops are not filtered, as on the web) |
| Select | `required` | no marker (HzSelect has none; the web sets only `aria-required`) |

## Build and test

```
cd android && ./gradlew :horizon-a2ui:check
./gradlew :horizon-a2ui:iosSimulatorArm64Test -Phz.iosSimulator=<udid>   # macOS with Xcode; `xcrun simctl list devices`
```

- `commonTest` (run on desktop JVM, Android and the iOS simulator): the engine's unit tests and the conformance run:
  the A2UI project's core suites, the Basic Catalog's examples, the specification's contact form, HorizonUI's
  fixtures (`tools/a2ui-suites.py` converts them; `--check` fails when stale).
- `androidHostTest` (Robolectric): every fixture in `ios/Tests/HorizonA2UITests/Fixtures` (shared with the Swift
  tests) drawn dark and light to `android/build/a2ui-shots/<fixture>-<theme>.png`, inputs writing the data model,
  item actions carrying their metadata.
- `iosTest` (`IosShotsTest`, Compose for iOS on the simulator `-Phz.iosSimulator` names): approval-card,
  basic-catalog-all, blueprint, diff-review, question, review-finding, run-summary and settings-form drawn dark and
  light at 2x (390pt wide) to `android/build/a2ui-shots-ios/<fixture>-<theme>.png`; `HORIZON_LOCALE` reaches the
  simulator process.
- `desktopTest`: the views' behaviour, and (`DesktopShotsTest`) approval-card, basic-catalog-all, blueprint,
  diff-review, question, review-finding, run-summary, settings-form (760 wide, 24 padding) and the specification's
  contact form (560 wide, 16 padding) drawn offscreen dark and light at 2x to
  `android/build/a2ui-shots-desktop/<name>-<theme>.png`.
- `scripts/a2ui-parity.py` in horizon-ui scores these against the web renderer (runtimes `android`,
  `compose-desktop`, `ios-compose`).
