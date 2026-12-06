# horizon-native: agent instructions

HorizonUI 1.1 as native libraries that must look the same as each other and as their target:

- **Phone (Horizon Mobile):** `android/horizon` `mobileMain` (Compose Multiplatform: Jetpack Compose on Android, and
  Compose on iOS; `androidMain` / `iosMain` hold only platform pieces) and `ios/` `HorizonMobile` (SwiftUI). The
  approved design is `docs/design/horizon-mobile.bluedoc.json`; its screens are `docs/design/horizon-mobile.design/*.html`,
  rendered to `docs/design/reference/*.png` (2x, dark and light). The references are the target.
- **Desktop:** `android/horizon` `desktopMain` (Compose Desktop) and `ios/` `HorizonDesktop` (SwiftUI, macOS). The web
  library (`../horizon-ui`) is the target: `docs/desktop/reference/*.png` are its playground stories at 2x.

## Versions

**NEVER raise the MAJOR or MINOR version without Andrei's explicit consent**: not in `VERSION_NAME`, a tag, a
release or a changelog heading. On 0.x the minor is the release line (0.4 → 0.5 needs his yes). Patch bumps need no
question.

## Layout

```
tokens/generate.py                  writes phone (HorizonTokens) and desktop (HzDesktopTokens) files; --check if stale
tokens/horizon-mobile.tokens.json   phone tokens (colours OKLCH, depth recipes, type, space, size, radius, motion)
ios/Sources/*/Fonts/                Geist (phone), Inter + JetBrains Mono (desktop); static TTFs, OFL (Gradle reads them here)
android/                            :horizon (Compose Multiplatform: commonMain, mobileMain + androidMain + iosMain,
                                    desktopMain), :gallery-mobile (phone screens, Android + iOS), :gallery,
                                    :gallery-desktop, :horizon-a2ui (A2UI 1.0 engine + renderers, KMP; API.md)
Package.swift (root) + ios/         Swift package: HorizonCore, HorizonMobile, HorizonDesktop + galleries + tests
samples/                            android-only, kmp, desktop-jvm and macos apps consuming the published libraries
linux/                              Docker run of the Compose Desktop tests on Linux (run.sh, --compare)
docs/desktop/                       web reference renders (render-references.mjs) and manifest.json
tools/compare.py                    native screenshots vs references: score + sheets (phone, or --desktop)
tools/a2ui-suites.py                A2UI conformance suites → Kotlin test data (--check); sync-a2ui-catalog.py,
                                    a2ui-icons.py: the shared catalog, fixtures and icon table
```

Never edit the generated token files; change the source and run `python3 tokens/generate.py`.

## Rules (from the design, strict)

- **Targets:** every tappable thing ≥ 44pt; buttons 52 (small 36), rows 56, icon buttons 44, tab bar 64. Switches are
  38x22 and the whole 56pt row is their tap target.
- **Depth budget:** one raised tray per screen: the floating tab bar, or the composer / bottom action bar on pushed
  screens. Inside it at most one raised element (the selected tab) and one sunken (a field). Selection is the raised
  thumb (tab, chip, segment). Never depth inside depth. Cards are flat (ring + lit edge only). Status is a tinted tag.
- **Actions in the thumb zone:** primary actions at the bottom; sheets put actions last, primary first.
- **Padding:** the HorizonUI rules P1–P11 (`../horizon-gpui/skills/horizon-gpui/references/padding.md`)
  apply with the mobile scale: spacing from 0 2 4 8 12 16 20 24 32 40 48; screen margin 16, sheet margin 20; containers
  of controls pad evenly; inner radius = outer radius − padding; text ≥ 16 from card edges; one-line rows centred by height.
- **Type:** Geist / Geist Mono only, from the type tokens; scale with Dynamic Type (iOS) and font scale (Android).
- **Platform behaviour, one look:** iOS swipe-back and sheet detents; Android edge-to-edge, predictive back, no
  ripples (Horizon press feedback instead). Visuals identical.

## Done means

- Token files fresh (`python3 tokens/generate.py --check`).
- Library builds, tests pass, gallery app runs (simulator/emulator for phones, a window for desktop).
- Screenshot tests render every reference in dark and light; `python3 tools/compare.py [--desktop] <shots>` reviewed
  and the sheets looked at (desktop targets: stories ≤ 3%, screens ≤ 5%).
- Padding audits pass for every container component.
