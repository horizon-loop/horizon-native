# Tokens

`generate.py` (Python 3 stdlib only) writes the Kotlin and Swift token files for both Horizon scales. The generated
files are never edited by hand: change the source and regenerate.

```sh
python3 tokens/generate.py                  # write all four files
python3 tokens/generate.py --check          # exit 1 if any of the four is stale
python3 tokens/generate.py --scale desktop  # only one scale (mobile | desktop); combines with --check
```

## Mobile scale (touch)

Source: `tokens/horizon-mobile.tokens.json` (this repo). Outputs:

| File | Package / module |
| --- | --- |
| `android/horizon/src/mobileMain/kotlin/com/horizonloop/mobile/tokens/HorizonTokens.kt` | `com.horizonloop.mobile.tokens.HzTokens` |
| `ios/Sources/HorizonMobile/Tokens/HorizonTokens.swift` | `HorizonMobile`, `HzTokens` |

### UI scales (small, regular, large)

`HzTokens.Scale.small` / `.regular` / `.large` (`HzScaleTokens`: `unit` and the `HzSpaceSet`, `HzSizeSet`,
`HzRadiusSet`, `HzTypeSet` tables; regular is the values above). The phone tokens are not the web's desktop scale, so
small and large apply the web's ratios, read from `../horizon-ui/src/tokens/tokens.json`:

- space and size: times the web's spacing unit over 4px (0.875 / 1.125), rounded to whole points; the touch targets
  (`minTarget`, buttons, rows, fields, segmented, bars) never drop below `minTarget` (44); `strokeWidth` stays;
- radius: times the matching web tier's ratio (`MOBILE_RADIUS_TIER`: row leads control, fields field, cards,
  bubbles and code card, sheets tray); the switch radii stay half their scaled heights; `pill` stays;
- type: a step whose size is one the web scale changes (small: 14 → 13; large: 11–14 one up) takes the web's new
  size and line-height change, tracking in proportion.

## Desktop scale (web density)

The web library's tokens, exactly as it ships them. Sources, read from the sibling checkout `../horizon-ui`:

| Source | What is read |
| --- | --- |
| `src/tokens/tokens.json` | token names, colours (light, dark), radius, text, font stacks, spacing (control heights), durations, easings |
| `src/styles/tokens.css` | shadow and gradient values per theme (tokens.json lists only their names), compact density heights, the `[data-hz-scale]` blocks (checked against tokens.json's `scale`) |
| `src/styles/base.css` | root `font-feature-settings` |
| `src/styles/tactile.css` | `hz-caps` letter spacing and weight |

All of them are built from the web's `src/tokens/tokens.ts` by `scripts/build-tokens.ts`; the generator asserts that
the colours in tokens.json and tokens.css agree, so run the web build first if it fails. Outputs:

| File | Package / module |
| --- | --- |
| `android/horizon/src/desktopMain/kotlin/com/horizonloop/desktop/tokens/HzDesktopTokens.kt` | `com.horizonloop.desktop.tokens.HzDesktopTokens` |
| `ios/Sources/HorizonDesktop/Tokens/HzDesktopTokens.swift` | `HorizonDesktop`, `HzDesktopTokens` (uses `HzShadowLayer`, `HzGradient` from `HorizonCore`) |

Structure (Swift names `Typography` for `Type`, which is reserved there):

| Group | Contents |
| --- | --- |
| `Color.light` / `.dark` | the 86 `--color-hz-*` colours, camelCase (`fg-muted` → `fgMuted`, `cat-1` → `cat1`) |
| `Depth.light` / `.dark` | the 16 `--hz-shadow-*` tokens as layer lists `{x, y, blur, spread, color, inset}` in CSS order (first on top); `1`..`4` → `elevation1`..`elevation4` |
| `Gradient.light` / `.dark` | the 6 `--hz-gradient-*` tokens as `{angle, stops[(color, position)]}` |
| `Radius` | chip 6, control / field / key 8, card 12, tray / window 16 |
| `Space` | `s0` … `s48`: the padding scale 0 2 4 6 8 10 12 16 20 24 32 40 48 (padding rule P1) |
| `Size`, `SizeCompact` | control and row heights, comfortable (the web default: controls 26 / 30 / 36) and compact |
| `Type` | steps `xs` … `xxl` (size, line height), `Weight`, `Tracking` (em), families `Inter` / `JetBrains Mono`, CSS stacks, font features |
| `Motion` | durations `press`, `d1` … `d3` (Kotlin ms, Swift seconds); easings `out`, `inOut`, `spring` (cubic Béziers) |
| `Scale.small` / `.regular` / `.large` | the UI scales (web `HorizonProvider scale`, tokens.json `scale` and `inset`): `unit` (spacing unit over regular's: 0.875 / 1 / 1.125), `trayPad` (4 / 8 / 8), complete `radius`, `type`, `size` and `sizeCompact` tables (`HzDesktopRadii`, `HzDesktopTypeSteps`, `HzDesktopHeights`; Kotlin `/ k` divides every length) |

Every colour, shadow and gradient set, and the scalar groups, also expose `all`: `(css name, value)` pairs in source
order, for galleries and audits.

### How CSS values become data

- **Colours** convert from OKLCH to sRGB (gamut-clipped, like Chrome) with alpha, using the same converter as the
  mobile scale. Kotlin: `Color(0xAARRGGBB)`; Swift: `Color(.sRGB, red:green:blue:opacity:)`.
- **`var(--color-hz-*)`** resolves against the theme block that declares the shadow or gradient. That is what CSS does:
  a custom property's `var()` references are substituted where it is declared, and tokens.css redeclares every
  shadow and gradient in the dark (and light) blocks, so `shadow-hz-key` picks up each theme's `key-ring`.
- **`color-mix(in oklch, …)`** follows CSS Color 5: missing percentages complete to 100 %, a sum under 100 % scales
  the alpha, interpolation is premultiplied, an achromatic side (chroma < 1e-4) has a missing hue and takes the
  other's, hue takes the shorter arc. Mixing with `transparent` therefore only scales the other colour's alpha
  (`ai-glow`, `ai-fill`, `focus`). Same decisions as horizon-gpui's `color::mix` / `color::alpha`.
- **Shadows**: each comma-separated layer is `[inset] x y [blur [spread]] colour`; `blur` stays the CSS blur radius
  (2 sigma). **Gradients**: `linear-gradient([<angle>deg,] stops)`, default angle 180 (top to bottom), stops without
  positions spread evenly.

Not in the web token file, so fixed in `generate.py`: the `Space` scale (horizon-gpui
`skills/horizon-gpui/references/padding.md`, P1), the weights the components use (Tailwind `font-normal` 400,
`font-medium` 500, `font-semibold` 600) and Tailwind's tracking (`tight` −0.025em, `normal` 0, `wide` 0.025em).
