# Desktop references

The desktop libraries (Compose Desktop and SwiftUI for macOS) target the web HorizonUI at web density. Their visual
target is `reference/`: renders of the web playground, one PNG per story and theme, at 2x.

```
reference/<story-id>-<theme>.png   2x renders, light and dark
reference/manifest.json            story id → component, wave, playground section, crop, CSS size, background
render-references.mjs              regenerates both from the web repo
```

## What is in it

73 stories, each in light and dark except `blueprint-opened` (light only), 145 PNGs: wave 1 (Surface and Card depth,
Tray, Groove, Well, Button, IconButton, Key, Toolbar, SplitButton, ButtonGroup, ToggleButton, SegmentedControl,
TextField, SearchField (pill), Select, Checkbox, RadioGroup, Switch, Slider, Menu, ContextMenu, Popover, Tooltip,
Dialog, Tabs, Sidebar, Tree), the shell (AppFrame, TitleBar, DockPanel, EditorTabs, StatusBar, SplitPane,
SettingsLayout with icons), wave 2 (DataGrid, List,
ChatThread, PromptComposer, ToolRun, PlanChecklist, StatusPill, PermissionPrompt, ModelPicker, CodeBlock,
DiffReview), the agent components (`blueprint`, `blueprint-opened`,
`question`, `review-finding`, `decision-card`, `decision-card-other`) and the three screens (`screen-ide`,
`screen-agent-dashboard`, `screen-settings`, the playground's `screens-ade`, `screens-agent-dashboard`,
`screens-settings` at 1440 x 900).

Each manifest entry says what to shoot natively:

| Field | Meaning |
| --- | --- |
| `component`, `wave` | the native component the story is the target for; `1`, `"shell"`, `2` or `"screen"` |
| `section` | playground section id (`horizon-ui/playground/src/sections/*.tsx`); open it with `?section=<id>&theme=<t>` |
| `frame` | `specimen`: the playground's Specimen card (surface, `shadow-hz-1`, card radius, padding 20, caps label on top); `theme-block`: a themed block inside the card (padding 16, canvas unless the section sets a bg); `screen`: the whole screen |
| `specimen` | the card's label (per theme for theme blocks; `pair: true`: one card with light left, dark right) |
| `pick`, `pad` | the crop is only part of the frame: the element after a caption, or the elements matching a CSS selector, plus `pad` CSS px around them; everything else in the frame was hidden for the shot |
| `css` | crop size in CSS px (the PNG is twice that); per theme only if the themes differ |
| `background` | the colour token behind the crop (`surface`, `canvas`, …): the native story renders on it |

Open overlays (menus, submenus, select lists, popovers, tooltips) belong to the crop that owns their trigger and are
part of it; renders use reduced motion, so loops and entry animations are at rest.

## Regenerate

Needs the web repo next to this one (`../horizon-ui`, or `HORIZON_UI_DIR`) with its `node_modules`, Chromium
(`CHROMIUM_PATH`, default `/Applications/Chromium.app`, else Playwright's) and python3 with Pillow.

```sh
node docs/desktop/render-references.mjs                 # every story, both themes (about a minute)
node docs/desktop/render-references.mjs tooltip dialog  # only these (the manifest keeps the others)
node docs/desktop/render-references.mjs --list          # sections, specimen labels, themed blocks, captions
```

The script rebuilds the library CSS from the web sources and the playground into a temp dir (nothing is written into
the web repo), serves it with `vite preview` on a free port, shoots each section once per theme in a viewport as tall
as the page (so anchored overlays open the same way in both themes) and crops every story from it. PNGs are
recompressed losslessly. A full run also deletes reference PNGs no story produces. To add a story, add a line to
`STORIES` in the script (`--list` shows what can be picked) and rerun.

## Score native shots

Shoot each story at its manifest CSS size (2x), name the files `<story-id>-<theme>.png`, then:

```sh
python3 tools/compare.py --desktop <shots-dir> --out <shots-dir>/sheets
```

It prints the share of pixels whose largest channel difference exceeds 24/255 per story, against the targets (stories
≤ 3%, screens ≤ 5%), notes size mismatches, and writes reference | native | diff sheets. Look at the sheets, not only
the numbers. The phone flow (`python3 tools/compare.py <shots>` against `docs/design/reference`) is unchanged.

## Linux

The Compose Desktop tests and shots also run on Linux, in Docker (`linux/`, details in `linux/README.md`):

```sh
linux/run.sh             # :horizon:desktopTest and :gallery-desktop:test; shots in android/gallery-desktop/build/linux/hz-shots
linux/run.sh --compare   # scores them against reference/; sheets in android/gallery-desktop/build/linux/compare
```

Text is pinned to the same rasterisation on every OS (`hzTextStyle`: grayscale anti-aliasing, no hinting, subpixel
positioning, glyph edges blended linearly as Chrome blends them through `hzTextBrush`) and the fonts come from the
library jar, so Linux (FreeType) and macOS shots differ only on glyph edges
(≤ 0.22% of pixels) and score within 0.1 point of each other. The targets are the same; `toggle-button` is accepted
at up to 3.5% on Linux as on macOS (3.3–3.9%).
