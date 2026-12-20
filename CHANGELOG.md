# Changelog

## 0.4.7 — unreleased

### Fixed

- SwiftUI desktop gets 0.4.5's pill search field and settings icons, as Compose desktop has them.
  `HzTextField` and `HzSearchField` take `shape: .pill` (the web's `rounded-full`): the fill, well shadow,
  validation ring and focus glow follow it. `HzSettingsNode` takes an `icon`, drawn like a tree row's icon; a page
  without one keeps no icon slot. In `HzTree` (new `HzTreeNode.noIcon`) and the settings tree, a row without an icon
  under a row with one starts its label on the parent's label; other rows keep the 16 step. The gallery has the
  `search-field-pill` and `settings-icons` stories, so CI's macOS manifest test passes again.

## 0.4.6 — 2026-12-20

### Added

- Compose desktop and SwiftUI desktop: the composer hands over the files the user attaches, so the app can read
  them. `HzAttachment` gains `file: java.io.File?` (Compose) and `url: URL?` (SwiftUI); `HzPromptComposer` fills it
  for files from Attach and they arrive in `onAttachmentsChange` / `attachments` and in the submission. Mentions and
  attachments the app builds keep it null. Kotlin callers that build `HzAttachment` keep compiling; code compiled
  against 0.4.5 has to be rebuilt, as the constructor gained a parameter.
- Compose desktop and SwiftUI desktop: files dropped on the composer's tray become attachments the same way. While
  they hover, the tray shows the AI ring and glow, as when it has focus. Folders and anything that isn't a file on
  disk are skipped. SwiftUI: `HzAttachment.file(_:)` builds one from a file URL.

## 0.4.5 — 2026-12-16

### Fixed

- Compose desktop: text is as heavy as the web's. Light text on dark backgrounds came out heavier than Chrome draws
  it (at 1x, white on black +29% ink at 13 px, +40% at 11 px; at 2x +17%) and dark text on light lighter (at 1x black
  on white −19%), so dark themes looked bold and weights ran together. Skiko's Skia puts grayscale glyph edges through
  a contrast and gamma table picked by the text colour's luminance; Chrome on macOS doesn't. `hzTextStyle`, and with
  it `HzText` and every desktop component, now carries its colour as `hzTextBrush(color)`, which gets edges blended
  as Chrome blends them: within 1.2% of Chrome's ink for every text luminance, in Inter and JetBrains Mono at
  11–26 px, at 1x and 2x, with no pixel more than 2/255 off on the probe grid. The desktop reference shots score
  closer to the web (mean 1.03% → 0.72% of pixels off on macOS, 1.07% → 0.79% on Linux; text fields 0.3–0.5% →
  0.03%).
- Compose desktop: `HzTree` and `HzSettingsLayout`, as the web's Tree and SettingsLayout (horizon-ui 0.4.17): a row
  without an icon (`noIcon`, or a settings page without `icon`) under a row with one starts its label on the parent's
  label. Before, it started 6 left of it. Other rows keep the 16 step, so file trees are unchanged.

### Added

- Compose desktop: `hzTextBrush(color)`, text in a colour drawn like the web's, for your own coloured spans
  (`SpanStyle(brush = hzTextBrush(c))`) and styles. A style from `hzTextStyle(color = …)` now holds its colour in its
  brush: `style.color` reads `Unspecified`, and `copy(color = …)` gets the old, heavier rendering
  (`copy(brush = hzTextBrush(…))` keeps the fix).
- Compose desktop: `HzSettingsNode(icon = HzIcons.Calendar)`, as the web's `SettingsNode.icon` (horizon-ui 0.4.17).
  The settings tree draws it like an `HzTree` row's icon: 16, 6 from the label, in the row's text colour. A node
  without one keeps no icon slot, as before.
- Compose desktop: `HzWindow(titleBarHeight = 60.dp)` (default 44). The `HzTitleBar` row inside takes that height
  and centres its items on it. On JetBrains Runtime the macOS custom title bar is as high, and the system centres the
  traffic lights in it (at 60 they sit 24 from the top and left; the project chip moves to the system's wider inset).
  On other JDKs AppKit keeps the lights at the top of the row. `HzWindowControls.titleBarHeight` reports it.
- Compose desktop: `HzTextField(shape = …)` and `HzSearchField(shape = …)` (null: the 6 radius field). The well's
  fill, border, validation ring and focus glow follow the shape, so `shape = CircleShape` is the web's
  `className="rounded-full"` pill. For a taller field use `size = HzSize.Lg` (40; sm 26, md 34).

## 0.4.4 — 2026-12-08

### Added

- Compose: `com.horizonloop:horizon-compose-openui`, HorizonUI as an [OpenUI](https://www.openui.com) library on
  Android, desktop JVM and iOS: `HorizonOpenUiSurface(reply, isStreaming, onAction = ...)` draws OpenUI Lang with the
  same views as `horizon-compose-a2ui` (Horizon Mobile on Android and iOS, Horizon Desktop on desktop). Its library is
  horizon-ui's `openui/library.json` (`HorizonOpenUi.libraryJson`); actions reach the host as `<Component>.<prop>` plus
  JSON arguments, two-way props are state fields, inputs check their validation `rules`, and queries and mutations
  call your `OpenUIToolProvider`, as on the web. Keep an `OpenUiSession` yourself to hold a message's state across
  configuration changes.
- The OpenUI parser and runtime underneath are OpenUI's Kotlin runtime (`kotlin-lang` 1.3.0, MIT) ported to common
  Kotlin, with two fixes reported upstream (thesysdev/openui #1880, #1881): a plain list of actions is data, and an
  object with a `steps` list keeps its fields. So Tabs and Accordion items and Blueprint flows draw on Compose, which
  OpenUI's Swift runtime 1.3.0 still can't. Every target passes OpenUI's 59 spec 1.0 cases (and their 12 interaction
  cases) and HorizonUI's 36 OpenUI fixtures.
- Compose A2UI: `HzProps` and `A2uiComponentScope` gain constructors for another renderer's props, behind the opt-in
  `@HzPropsSeam` (`HzPropsHost`, `HzPropsSource`). The views and the rest of the API are unchanged.

### Fixed

- A2UI and OpenUI `Row` without weighted children now lays out like the web's flex row. Each child takes its
  content's width and none grows; if the row overflows, children shrink in proportion, none below its narrowest. A
  single-line field counts as the web input's 190 wide. Before, Compose gave the first full-width child the whole
  row (OpenUI drops `weight`, so contact-form's Last Name was one letter wide), and stacked full-width Stats on the
  phone. SwiftUI split the row evenly. Phones still stack a row that doesn't fit, now when the children's content
  widths don't fit. Rows with weights are unchanged.

## 0.4.3 — 2026-12-08

### Added

- SwiftUI: `HorizonOpenUI`, HorizonUI as an [OpenUI](https://www.openui.com) library on OpenUI's Swift runtime 1.3.0:
  `OpenUIView(reply).openUILibrary(HorizonOpenUI.library)` draws OpenUI Lang with the same views as `HorizonA2UI`,
  on iOS and macOS. Its 67 components come from horizon-ui's `openui/library.json` (`tools/openui-swift.py`);
  actions reach the host as `<Component>.<prop>` plus JSON arguments, as on the web. It needs Xcode 27 and sits
  behind the package trait `OpenUI`:
  `.package(url: "https://github.com/horizon-loop/horizon-native", from: "0.4.3", traits: ["OpenUI"])`.
  `HorizonOpenUI.substitutes` lists the components drawn by a stand-in view (Video and AudioPlayer use AVKit and
  AVFoundation players in the kit's media frame).
- Known limits of OpenUI's Swift runtime 1.3.0, which `HorizonOpenUI` can't work around: Tabs and Accordion draw no
  items (a component inside a list item gets no node), and Blueprint flows are dropped (an object with a `steps` list
  is read as an action plan). `HorizonA2UI` draws all three. Tests pin both as expected failures, so they flip once
  OpenUI fixes them.

### Changed

- Swift package: the manifest is swift-tools 6.1 (Xcode 16.3+, as `HorizonA2UI` already needed); sources still
  build in the Swift 5 language mode. Without the `OpenUI` trait, toolchains before Swift 6.4 don't fetch OpenUI
  (Xcode 27 fetches it but doesn't build it).
- SwiftUI: the A2UI component views moved into the target `HorizonGenUIViews` and read their props through
  `HzNodeProps`, so A2UI and OpenUI draw with the same code. `HorizonA2UI`'s API is unchanged.

### Fixed

- SwiftUI A2UI: whole-number props given as catalog numbers were ignored, so `Column`/`Row` `gap: 4` drew the
  default gap (12 instead of 16).

## 0.4.2 — 2026-12-08

### Added

- Question, as on the web (`@horizonloop/ui` 0.4.13): picking Tell me more opens a field under its row for what the
  user wants explained; Enter asks. `moreText` is its text (two-way), `morePlaceholder` its placeholder (default
  "What should the agent explain?"). `submitLabel` sets the send button's label (default "Send answer"); while Tell me
  more is picked the button reads Ask. Without them a Question behaves as before.
  - Compose: `HzQuestion(moreText, onMoreTextChange, morePlaceholder, submitLabel)` on desktop and phone.
  - SwiftUI: `HzQuestion(moreText:, defaultMoreText:, morePlaceholder:, submitLabel:)` on macOS and iOS.
  - A2UI (Compose and SwiftUI): Question binds `moreText` two-way and reads `morePlaceholder` and `submitLabel`. The
    catalog is synced from the web's.
  - Galleries: a Tell me more story (desktop) and section (phone).

## 0.4.1 — 2026-12-06

### Added

- UI scale, the web's `HorizonProvider scale` (small, regular, large; regular is the default and unchanged): small and
  large change spacing, padding, gaps and icon boxes (×0.875 / ×1.125), control and row heights and radii (the web's
  tables), the tray padding (small 4) and the small type steps; colours, depth and motion stay. Inherited like the
  theme, carried into overlays; phone touch targets stay at least 44. `HzScale` in `com.horizonloop.core` and in
  `HorizonCore`.
  - Compose: `HzTheme(scale = …)` on desktop and phone; `HzTheme.radius`, `.type`, `.trayPad` (desktop) and
    `.space`, `.size`, `.radius` (phone), `HzScaledDensity`. Inside a scaled theme `dp` are the scale's unit and `sp`
    keep their size.
  - SwiftUI: `.hzDesktopScale(_:)` and `\.hzDesktopMetrics` (macOS), `.hzScale(_:)` and `\.hzMetrics` (iOS);
    `HzDesktopSizes.of(_:scale:)`; desktop `HzIconView` and `HzSpinner` sizes follow the scale.
  - A2UI surfaces (Compose and SwiftUI) take the scale of the theme or environment around them.
  - Tokens: `HzDesktopTokens.Scale.{small,regular,large}` (from the web's tokens) and `HzTokens.Scale.*` (the phone
    tokens with the web's ratios).

### Changed

- Desktop compact row height is 24 (was 22), as the web's tokens now are.
- Compose: `HzType` steps (desktop) and styles (phone), `HzTrayPadding.value` and phone `HzButtonSize` measures are
  read in composition (they follow the scale); `HzTrayPadding` no longer takes a constructor value.
- SwiftUI: `HzTrayShape(radius:metrics:)`, `HzCaret(lineStyle:)`, phone `HzRowText` styles, `HzSectionLabel(top:)`,
  `HzIconView(size:)` and `HzIconButton(iconSize:)` take optional values that default to the scale's;
  `HzTabPanel(_:text:)` draws `HzTabPanelText`.

## 0.4.0 — 2026-12-03

### Changed

- `com.horizonloop:horizon-compose-a2ui` is Kotlin Multiplatform (Android, desktop JVM, iosArm64,
  iosSimulatorArm64; same coordinate, add it in commonMain) and has its own A2UI 1.0 engine in common Kotlin, a port
  of horizon-gpui's (messages, validation, data model, bindings, functions, the A2UI regex subset, checks, actions,
  agent function calls). It no longer builds on `androidx.a2ui` (which spoke v0.9.1). All 67 components (the Basic
  Catalog and the HorizonUI catalog) are drawn with Horizon Mobile on Android and on iOS (through Compose
  Multiplatform) and with Horizon Desktop on desktop; `android/horizon-a2ui/README.md` lists the desktop gaps.
- A2UI Accordion (mobile and desktop): `value` only sets the items open at first and is no longer written back
  (apps binding `value` no longer see the user's opening and closing). The defaults are now multiple items open and
  the plain style, as in the catalog and on the web.
- A2UI Stepper (desktop): Finish is always shown and enabled and fires `onFinish` only when the agent set one; Back
  is a ghost button; the panel shows the step's child, else its description (as on mobile and the web).
- A2UI on iOS: long file paths are cut in the middle, not at the end.
- Horizon Mobile on iOS: lines mixing inline `code` with body text keep the line height (they were about 1pt
  taller than on Android, which pushed everything below them down).
- Horizon Desktop `HzDiffReview` (moved to `HzDiffReview.kt`): a summary bar, Unified / Split view (`view`,
  `defaultView`, `onViewChange`), Accept all / Reject all (`onAcceptAll`, `onRejectAll`), per-hunk Accept / Reject
  (`onHunkDecision`, `HzDiffDecision`; `HzDiffHunk.status`: `HzDiffHunkStatus`) and collapsed receipts for decided
  hunks; `HzDiffFile.added` / `removed` are constructor parameters (default: the hunks' counts); `hzDiffHunk(...)`
  builds a hunk from its header numbers; `HzDiffReviewTags`.
- Horizon Desktop `HzCodeBlock`: `showLineNumbers`, `wrap`, and Applied / Copy / Insert / Apply in the header
  (`applied`, `onApply`, `onInsert`).
- HorizonDesktop (SwiftUI) `HzCodeBlock`: wrapped lines break at spaces as on the web (not inside `build/reports`),
  line numbers are in the mono face at the top of their line, `language` takes the web's names and fence aliases
  (`kt`, `ts`, `sh`, …); `HzCodeLanguage` gains `tsx`, `javascript`, `python`, `go`, `rust` and `bash` (the Compose
  grammars) and `named(_:)`; the A2UI DiffReview highlights by file extension.
- HorizonDesktop (SwiftUI): `HzWrappedText` lays its words out at Chrome's fractional advances (rows of words no
  longer drift right); `hzExactWidth(_:truncates:)`; an AI-tone `HzProgressBar` fills with the AI gradient, as the
  web's `bg-hz-ai`; `HzRovingFocus` takes `allArrows`, reports `onMove` and can `prefer(_:)` a tab stop.
- Horizon Desktop `HzTokenUsage` is at most 384 wide; `HzInlineAlert`'s ring is drawn outside the box, as the web's
  `ring-1`; `HzReviewFinding`'s "lines" label is right-aligned and its line numbers sit as on the web;
  `HzAiShimmerText` takes `mono`, `tracking` and `maxLines`.
- Horizon Desktop text now sits on Chromium's baseline. Blink rounds a font's ascent and descent to whole pixels and
  floors the half-leading; Compose centres the exact metrics and snaps a fractional baseline to a device pixel its
  own way, which can be one off either way.
  - `hzTextStyle` splits each line's spare height so Compose's baseline falls on a whole pixel next to the web's
    (a whole-pixel baseline stays where it is).
  - New public `Modifier.hzWebBaseline(style)` moves the glyphs the rest of the way, by whole device pixels; layout
    is untouched.
  - Covers Inter and JetBrains Mono at every step with a line taller than its font size; `leading-none` lines are
    not moved.
  - Applied in `HzText`, `HzCaps` and every `BasicText` / `BasicTextField` in the kit and the A2UI desktop renderer.
    `HzStatusPill`'s 0.5px offset and `hzCodeLineStyle`'s 42/58 split are gone.
  - Change a style's size or line height through `HzTextStep`, not with `.copy(lineHeight = …)`.
- Horizon Desktop inline code chips in agent text (`HzAgentText`: ReviewFinding, the thread, Question) are inline
  placeholders and no longer make their line about half a pixel taller.
- Horizon Desktop single-line fields hold the inner text to one line height: an empty field was 1–2 device px taller,
  which moved the placeholder off the text's baseline.
- Conformance: the A2UI project's core suites (rpc_functions.yaml included), the Basic Catalog's 43 examples, the
  specification's contact form and HorizonUI's fixtures run in commonTest (`tools/a2ui-suites.py` converts them).
- `callRendererFunction` checks nested and template calls against their own catalogs, puts agent refusals before
  unknown functions, checks arguments against the function's `args` schema and runs `agentOnly` functions for the
  agent; `MessageProcessor.userActivation` lets user-activation functions run for the agent during a gesture;
  `Functions.registerTemplate` adds template functions; an action stops at an agent call a later step needs.

### Added

- `A2uiSession` (process agent messages, `onSend` for actions, agent calls and errors as 1.0 JSON, `record()` /
  `restore` to keep the user's edits across process death), `A2uiOutbound`, `A2uiRenderers`, `A2uiView`,
  `A2uiChild`, `A2uiComponentScope`, `ProvideA2uiActionInterceptor`, `HorizonA2ui.renderers`,
  `HorizonA2ui.catalogJson`, `HorizonA2ui.Version`, the engine API in `com.horizonloop.a2ui.core`.
- Horizon Desktop (Compose and SwiftUI): `HzRadioGroup` / `HzRadioOption`, `HzPlanChecklist` (`HzPlanItem`,
  `HzPlanStatus`, `HzPlanVariant`: list or capsules), `HzStatusPill` (`HzStatusPillStatus`), each with a gallery story
  and a web reference (`docs/desktop/reference`), as are the CodeBlock (`code-block`, `-diff`, `-wrap`) and
  DiffReview (`diff-review`, `-split`, `-decided`) stories; the A2UI renderers draw RadioGroup (and single-choice
  ChoicePicker, whose chips are toggle buttons), PlanChecklist and StatusPill with them.
- `iosTest` for horizon-compose-a2ui: the fixtures drawn on the iOS simulator
  (`./gradlew :horizon-a2ui:iosSimulatorArm64Test -Phz.iosSimulator=<udid>`); `tools/compare.py --ref DIR` scores
  one set of shots against another.

### Removed and renamed (horizon-compose-a2ui public API since 0.3.0)

- `A2uiV10` (`toRenderer`, `process`, `toAgent`, `withItemData`, `VERSION`, `RENDERER_VERSION`,
  `UnsupportedMessage`): the engine speaks 1.0, so nothing is translated. Messages in: `A2uiSession.process(text)`;
  out: `A2uiOutbound.text` / `.json`; item data is in `action.metadata.extensions.horizonui` natively;
  `A2uiV10.VERSION` is `HorizonA2ui.Version`. `callRendererFunction`, `agentFunctionResponse` and `@index` now work.
- `HorizonA2ui.messageProcessor(context, interceptors)` → `A2uiSession(catalogs, validation, onSend)`; interceptors
  → `onSend` (every outbound message) or `ProvideA2uiActionInterceptor` (in the UI).
- `HorizonA2ui.catalog(context)`, `basicCatalog(context, catalogId)`, `catalogs(context)` → `catalog()`,
  `basicCatalog()`, `catalogs()` without a Context, returning the engine's `Catalog`. The v0.9 Basic Catalog id is no
  longer registered (A2UI 1.0 only).
- `HorizonA2uiSurface(surface: A2uiSurfaceModel, modifier, onError)` → `HorizonA2uiSurface(session, surfaceId,
  modifier, renderers)`; `onError` is gone (a failing binding resolves to null and is sent to the agent as an
  `error`).
- `HzProps`: `scope` is `com.horizonloop.a2ui.A2uiComponentScope` (was androidx's); its readers are no longer
  `@Composable`; `writer(key)` never returns null (a literal keeps the user's value as view state); `children()`
  returns `List<A2uiChild>`; `action(key)` returns a `JsonObject?` (was a `Map`). New: `json`, `text`, `flag`,
  `binding`, `write`, `hasAction`, `valid`, `notices`, `accessibility`, `resolved`, `raw`, `component`.
- `A2uiComponentScope.HzChild(reference: A2uiComponentReference)` → `HzChild(child: A2uiChild)`; `HzChild(id)` is
  unchanged.
- `A2uiIcons`: unchanged members, plus a `strokeWidth` parameter and `horizonNames`.
- Unchanged: `HorizonA2ui.CatalogId`, `HorizonA2ui.BasicCatalogId`, `HorizonA2ui.substitutes`.
- Dependencies: `androidx.a2ui.compose:compose-ui` and `androidx.a2ui:a2ui-engine` are gone;
  `org.jetbrains.kotlinx:kotlinx-serialization-json` is new (the engine's JSON).

## 0.3.0 — 2026-12-02

### Added

- `com.horizonloop:horizon-compose-a2ui` (Android): HorizonUI as an A2UI 1.0 catalog for the Jetpack Compose A2UI
  renderer, drawn with Horizon Mobile. Published to Maven Central with `horizon-compose`.
- Swift package product `HorizonA2UI` (iOS and macOS): the same catalog for the A2UI SwiftUI renderer.
- Blueprint, Question and ReviewFinding in Compose and SwiftUI.
- Icons Broadcast, Reply and CornerDownRight.
- macOS TokenUsage: the budget line.

### Changed

- DecisionCard is drawn as Question's rows.

### Fixed

- Parity fixes against the web library.
