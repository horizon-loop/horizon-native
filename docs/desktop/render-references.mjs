/* Renders the desktop web references: docs/desktop/reference/<story-id>-<theme>.png (2x) + manifest.json.
 *
 * Usage: node docs/desktop/render-references.mjs [--list] [<story-id>...]
 *   (no args)    render every story in STORIES below, light and dark; remove reference PNGs no story produces
 *   <story-id>   render only these stories (manifest.json keeps the other stories' entries)
 *   --list       print every playground section with its specimens, themed blocks and captions (to pick new
 *                stories), render nothing
 *
 * Source: the web playground of ../../../horizon-ui (env HORIZON_UI_DIR) in single-section mode
 * (`?section=<id>&theme=<t>`: modal and anchored specimens render open), shot like the web repo's
 * scripts/screenshot.mjs (2x) with reduced motion like horizon-gpui's fidelity/ (loops and entry animations end at
 * rest, so renders are deterministic). Nothing is written into the web repo: the library stylesheet is rebuilt from
 * src/ into a temp dir (the committed dist/ CSS can lag the sources) and the playground is built there and served
 * with `vite preview` on a free port, stopped at exit.
 * Needs the web repo's node_modules (vite, tailwindcss, playwright), Chromium (env CHROMIUM_PATH, default
 * /Applications/Chromium.app, else Playwright's own) and python3 with Pillow (lossless PNG optimisation).
 */
import { createRequire } from "node:module";
import { spawnSync } from "node:child_process";
import { copyFileSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const HERE = import.meta.dirname;
const WEB = resolve(process.env.HORIZON_UI_DIR ?? join(HERE, "../../../horizon-ui"));
const OUT = join(HERE, "reference");
const CHROMIUM = process.env.CHROMIUM_PATH ?? "/Applications/Chromium.app/Contents/MacOS/Chromium";
const require = createRequire(join(WEB, "package.json"));
const { chromium } = require("playwright");
process.env.VITE_CONFIG_NATIVE_IGNORE_WARNING ??= "true";
const vite = await import(pathToFileURL(require.resolve("vite")).href);

/* One story = one crop of one playground section, rendered in both themes.
 *   id         reference file stem: reference/<id>-<theme>.png
 *   component  the native component(s) it is the target for
 *   wave       1 | "shell" | 2 | "screen" (the plan's build order); "agent" for the copied shots (COPIED below)
 *   section    playground section id (playground/src/sections/*.tsx)
 *   frame      where the crop starts (manifest `frame`):
 *     "specimen"     the Specimen card labelled `label`, page theme = story theme. The card is bg-hz-surface,
 *                    shadow-hz-1, rounded-hz-card, padding 20, with a caps label on top.
 *     "theme-block"  the section draws each theme explicitly: a HorizonProvider block (rounded-hz-card, padding 16,
 *                    canvas unless the section sets another bg) inside the card labelled `light` / `dark` (default
 *                    "Light" / "Dark", the sections' both() helper) or, with `pair`, inside one card holding
 *                    [light, dark] side by side. Page theme = story theme as well.
 *     "screen"       a composed screen (bare section) at its 1440 x 900 viewport, edge to edge.
 *   pick       optional, narrows the crop to part of the frame:
 *     { caption }    the element right after the caption (small subtle label) whose text starts with `caption`
 *     { css, nth }   elements matching `css` inside the frame (`:scope` = the frame), all of them or the nth
 *   pad        CSS px added around a pick (default 8; clamped to the frame), so outer shadows and rings are in.
 * Open overlays (Radix popper content: menus, tooltips, select lists) that touch the crop are added to it. */
const W1 = 1, SHELL = "shell", W2 = 2, SCREEN = "screen";
const STORIES = [
  // Wave 1: surfaces, actions, inputs, overlays, navigation.
  { id: "surface-levels", component: "Surface", wave: W1, section: "foundations-elevation", frame: "specimen", label: "Levels 0 to 4 on canvas" },
  { id: "card-elevations", component: "Surface (Card)", wave: W1, section: "data-cards", frame: "theme-block", pick: { css: ".grid.grid-cols-3", nth: 0 } },
  { id: "tray-groove", component: "Tray, Groove", wave: W1, section: "foundations-layout", frame: "specimen", label: "Tray, Groove and Kbd (tactile layer)" },
  { id: "well", component: "Well", wave: W1, section: "actions-toolbar", frame: "specimen", label: "Tactile toolbar", pick: { css: '[aria-label="Compact"] .hz-well' } },
  { id: "button-variants", component: "Button", wave: W1, section: "actions-button", frame: "specimen", label: "Variants" },
  { id: "button-sizes", component: "Button", wave: W1, section: "actions-button", frame: "specimen", label: "Sizes (sm, md, lg)" },
  { id: "button-states", component: "Button", wave: W1, section: "actions-button", frame: "specimen", label: "States (default, hover, pressed, focused, disabled, loading)" },
  { id: "button-leading-trailing", component: "Button", wave: W1, section: "actions-button", frame: "specimen", label: "Leading and trailing" },
  { id: "icon-button", component: "IconButton", wave: W1, section: "actions-button", frame: "specimen", label: "IconButton" },
  { id: "key", component: "Key", wave: W1, section: "actions-toolbar", frame: "specimen", label: "Tactile toolbar", pick: { css: '[role="toolbar"][aria-label="Run controls"]' } },
  { id: "key-states", component: "Key", wave: W1, section: "actions-toolbar", frame: "specimen", label: "Tactile toolbar", pick: { css: '[role="toolbar"][aria-label="Compact"]' } },
  { id: "toolbar", component: "Toolbar", wave: W1, section: "actions-toolbar", frame: "specimen", label: "Tactile toolbar" },
  { id: "split-button", component: "SplitButton", wave: W1, section: "actions-split", frame: "specimen", label: "SplitButton, ButtonGroup, ToggleButton, Link", pick: { css: ":scope > div:nth-child(2) > div:nth-child(-n+2) > *" } },
  { id: "button-group", component: "ButtonGroup", wave: W1, section: "actions-split", frame: "specimen", label: "SplitButton, ButtonGroup, ToggleButton, Link", pick: { css: ':scope > div:nth-child(2) > div:nth-child(3) > [role="group"]' } },
  { id: "toggle-button", component: "ToggleButton", wave: W1, section: "actions-split", frame: "specimen", label: "SplitButton, ButtonGroup, ToggleButton, Link", pick: { css: ":scope > div:nth-child(2) > div:nth-child(3) > button[aria-pressed]" } },
  { id: "segmented-control", component: "SegmentedControl", wave: W1, section: "actions-segmented", frame: "specimen", label: "SegmentedControl (sm, md, lg, icons, disabled)" },
  { id: "text-field", component: "TextField", wave: W1, section: "inputs-text", frame: "specimen", label: "TextField" },
  { id: "search-field-pill", component: "SearchField", wave: W1, section: "inputs-text", frame: "specimen", label: "SearchField, pill" },
  { id: "select-open", component: "Select", wave: W1, section: "inputs-select", frame: "specimen", label: "Select (open)" },
  { id: "select-states", component: "Select", wave: W1, section: "inputs-select", frame: "specimen", label: "Select states" },
  { id: "checkbox", component: "Checkbox", wave: W1, section: "inputs-choice", frame: "specimen", label: "Checkbox" },
  { id: "radio-group", component: "RadioGroup", wave: W1, section: "inputs-choice", frame: "specimen", label: "RadioGroup" },
  { id: "switch", component: "Switch", wave: W1, section: "inputs-choice", frame: "specimen", label: "Switch" },
  { id: "slider", component: "Slider", wave: W1, section: "inputs-advanced", frame: "specimen", label: "Slider" },
  { id: "dropdown-menu", component: "Menu (DropdownMenu)", wave: W1, section: "overlays-menus", frame: "theme-block", pair: "DropdownMenu with submenu open, light and dark" },
  { id: "context-menu", component: "ContextMenu", wave: W1, section: "overlays-menus", frame: "theme-block", pair: "ContextMenu, light and dark" },
  { id: "popover", component: "Popover", wave: W1, section: "overlays-popover", frame: "theme-block", light: "Popover light", dark: "Popover dark" },
  { id: "tooltip", component: "Tooltip", wave: W1, section: "data-tooltip", frame: "theme-block", pick: { css: "button" } },
  { id: "dialog", component: "Dialog", wave: W1, section: "overlays-dialog", frame: "theme-block", light: "Dialog light", dark: "Dialog dark" },
  { id: "dialog-not-dismissible", component: "Dialog", wave: W1, section: "overlays-dialog", frame: "theme-block", light: "Dialog not dismissible, light", dark: "Dialog not dismissible, dark" },
  { id: "tabs", component: "Tabs", wave: W1, section: "nav-tabs", frame: "theme-block" },
  { id: "sidebar", component: "Sidebar", wave: W1, section: "nav-sidebar", frame: "theme-block" },
  { id: "tree", component: "Tree", wave: W1, section: "data-tree", frame: "theme-block", pick: { caption: "Default, focused selection" } },
  { id: "tree-vcs", component: "Tree", wave: W1, section: "data-tree", frame: "theme-block", pick: { caption: "VCS colours" } },
  // The IDE shell.
  { id: "app-frame", component: "AppFrame", wave: SHELL, section: "shell-app-frame", frame: "theme-block" },
  { id: "title-bar-mac", component: "TitleBar", wave: SHELL, section: "shell-titlebar", frame: "theme-block", pick: { caption: "mac, idle" } },
  { id: "title-bar-mac-ai", component: "TitleBar", wave: SHELL, section: "shell-titlebar", frame: "theme-block", pick: { caption: "mac, Apollo working" } },
  { id: "title-bar-windows", component: "TitleBar", wave: SHELL, section: "shell-titlebar", frame: "theme-block", pick: { caption: "windows, building" } },
  { id: "dock-panel", component: "DockPanel (with DockBar)", wave: SHELL, section: "shell-toolwindow", frame: "theme-block" },
  { id: "editor-tabs", component: "EditorTabs", wave: SHELL, section: "shell-editor", frame: "theme-block", pick: { css: '.h-10:has([role="tablist"][aria-label="Open files"])', nth: 0 }, pad: 0 },
  { id: "status-bar", component: "StatusBar", wave: SHELL, section: "shell-statusbar", frame: "theme-block" },
  { id: "split-pane", component: "SplitPane", wave: SHELL, section: "foundations-layout", frame: "specimen", label: "SplitPane" },
  { id: "settings-icons", component: "SettingsLayout", wave: SHELL, section: "shell-settings-icons", frame: "theme-block" },
  // Wave 2: data and AI.
  { id: "data-grid", component: "DataGrid", wave: W2, section: "data-grid", frame: "theme-block", pick: { caption: "Sorted by duration" } },
  { id: "data-grid-empty", component: "DataGrid", wave: W2, section: "data-grid", frame: "theme-block", pick: { caption: "Empty" } },
  { id: "list", component: "List (TrackList)", wave: W2, section: "data-glide-list", frame: "theme-block" },
  { id: "chat-thread", component: "ChatThread", wave: W2, section: "ai-chat", frame: "theme-block", pick: { caption: "default conversation" } },
  { id: "prompt-composer", component: "PromptComposer", wave: W2, section: "ai-composer", frame: "theme-block", pick: { caption: "resting, empty" } },
  { id: "prompt-composer-slash", component: "PromptComposer", wave: W2, section: "ai-composer", frame: "theme-block", pick: { caption: "focused, with attachments, slash menu open" } },
  { id: "tool-run", component: "ToolRun", wave: W2, section: "ai-tools", frame: "theme-block", pick: { caption: "every status" } },
  { id: "tool-run-expanded", component: "ToolRun", wave: W2, section: "ai-tools", frame: "theme-block", pick: { caption: "expanded: args and a diff result" } },
  { id: "plan-checklist", component: "PlanChecklist", wave: W2, section: "ai-plan", frame: "theme-block", pick: { caption: "list, default plan" } },
  { id: "plan-checklist-states", component: "PlanChecklist", wave: W2, section: "ai-plan", frame: "theme-block", pick: { caption: "list, every status" } },
  { id: "plan-checklist-capsules", component: "PlanChecklist", wave: W2, section: "ai-plan", frame: "theme-block", pick: { caption: "capsules, every status" } },
  { id: "status-pill", component: "StatusPill", wave: W2, section: "data-badges", frame: "theme-block", pick: { css: ".h-\\[34px\\]" } },
  { id: "permission-prompt", component: "PermissionPrompt", wave: W2, section: "ai-approval", frame: "theme-block", pick: { caption: "pending (AI border" } },
  { id: "permission-prompt-high-risk", component: "PermissionPrompt", wave: W2, section: "ai-approval", frame: "theme-block", pick: { caption: "high risk, files listed" } },
  { id: "model-picker", component: "ModelPicker", wave: W2, section: "ai-composer", frame: "theme-block", pick: { caption: "model picker (open)" } },
  { id: "code-block", component: "CodeBlock", wave: W2, section: "ai-code", frame: "theme-block", pick: { caption: "Apply and Insert, line numbers" } },
  { id: "code-block-diff", component: "CodeBlock", wave: W2, section: "ai-code", frame: "theme-block", pick: { caption: "diff variant" } },
  { id: "code-block-wrap", component: "CodeBlock", wave: W2, section: "ai-code", frame: "theme-block", pick: { caption: "wrapped lines" } },
  { id: "diff-review", component: "DiffReview", wave: W2, section: "ai-diff", frame: "theme-block", pick: { caption: "unified" } },
  { id: "diff-review-split", component: "DiffReview", wave: W2, section: "ai-diff", frame: "theme-block", pick: { caption: "split" } },
  { id: "diff-review-decided", component: "DiffReview", wave: W2, section: "ai-diff", frame: "theme-block", pick: { caption: "controlled statuses" } },
  // The three screens.
  { id: "screen-ide", component: "IDE screen (ADE with Apollo)", wave: SCREEN, section: "screens-ade", frame: "screen" },
  { id: "screen-agent-dashboard", component: "Agent dashboard screen", wave: SCREEN, section: "screens-agent-dashboard", frame: "screen" },
  { id: "screen-settings", component: "Settings screen", wave: SCREEN, section: "screens-settings", frame: "screen" },
];

/* The agent components' references are the web repo's own shots (screenshots/agent-components/<web>-<theme>.png, 1x:
 * the component on canvas with its page padding), copied to reference/<id>-<theme>.png on every run: manifest
 * `frame: "shot"`, `scale: 1`, `source` the web file stem. `themes` lists the shots that exist (default both). */
const AGENT = "agent";
const COPIED = [
  { id: "blueprint", component: "Blueprint", section: "ai-blueprint", web: "blueprint-desktop" },
  { id: "blueprint-opened", component: "Blueprint", section: "ai-blueprint", web: "blueprint-desktop-opened", themes: ["light"] },
  { id: "question", component: "Question", section: "ai-question", web: "question-desktop" },
  { id: "review-finding", component: "ReviewFinding", section: "ai-review-finding", web: "finding-desktop" },
  { id: "decision-card", component: "DecisionCard", section: "ai-insights", web: "decisioncard-recommended-desktop" },
  { id: "decision-card-other", component: "DecisionCard", section: "ai-insights", web: "decisioncard-other-desktop" },
];

/** Copies the agent shots into reference/ and returns their manifest entries. */
function copyAgentShots() {
  const entries = {};
  for (const c of COPIED) {
    const files = {};
    let css;
    for (const theme of c.themes ?? THEMES) {
      const src = join(WEB, "screenshots/agent-components", `${c.web}-${theme}.png`);
      const file = `${c.id}-${theme}.png`;
      copyFileSync(src, join(OUT, file));
      const png = readFileSync(src);
      css = { width: png.readUInt32BE(16), height: png.readUInt32BE(20) };
      files[theme] = file;
    }
    entries[c.id] = { component: c.component, wave: AGENT, section: c.section, frame: "shot", source: c.web, scale: 1, css, background: "canvas", files };
  }
  return entries;
}

const THEMES = ["light", "dark"];
const CARD = "div.shadow-hz-1.rounded-hz-card.p-5"; // playground/src/Section.tsx Specimen

function freePort() {
  return new Promise((res, rej) => {
    const s = createServer();
    s.unref();
    s.on("error", rej);
    s.listen(0, "127.0.0.1", () => { const { port } = s.address(); s.close(() => res(port)); });
  });
}

function run(cmd, args, opts = {}) {
  const r = spawnSync(cmd, args, { stdio: "inherit", ...opts });
  if (r.status !== 0) throw new Error(`${cmd} ${args.join(" ")} failed (${r.status ?? r.signal})`);
}

/** Builds the playground (fresh library CSS, temp outDir) and serves it with `vite preview` on a free port. */
async function serve(tmp) {
  const css = join(tmp, "horizon-ui.css");
  run(join(WEB, "node_modules/.bin/tailwindcss"), ["-i", "src/styles/index.css", "-o", css], { cwd: WEB, stdio: "ignore" });
  const inline = {
    configFile: join(WEB, "playground/vite.config.ts"),
    logLevel: "warn",
    // playground/src/main.tsx imports ../../dist/horizon-ui.css; point it at the fresh build.
    resolve: { alias: [{ find: /^\.\.\/\.\.\/dist\/horizon-ui\.css$/, replacement: css }] },
    build: { outDir: join(tmp, "playground"), emptyOutDir: true, chunkSizeWarningLimit: 1e9 },
  };
  await vite.build(inline);
  const port = await freePort();
  const server = await vite.preview({ ...inline, preview: { port, strictPort: true, host: "127.0.0.1" } });
  return { server, base: `http://127.0.0.1:${port}/` };
}

/** Page side, --list: every Specimen card with its outermost themed blocks and captions. */
function specimensInPage(CARD) {
  return [...document.querySelectorAll(CARD)].map((card) => {
    const r = card.getBoundingClientRect();
    const blocks = [...card.querySelectorAll("[data-hz-theme]")]
      .filter((b) => !card.contains(b.parentElement.closest("[data-hz-theme]")))
      .map((b) => b.getAttribute("data-hz-theme"));
    const captions = [...card.querySelectorAll(".text-hz-xs.text-hz-fg-subtle")]
      .filter((c) => c !== card.firstElementChild && c.nextElementSibling)
      .map((c) => { const n = c.nextElementSibling.getBoundingClientRect(); return `${c.textContent} [${Math.round(n.width)}x${Math.round(n.height)}]`; });
    return { label: card.firstElementChild?.textContent ?? "", w: Math.round(r.width), h: Math.round(r.height), blocks, captions };
  });
}

/** Page side: the crop of one story in document CSS px, plus the background token behind it. */
function cropInPage({ story, theme, CARD }) {
  const fail = (msg) => ({ error: `${story.id} ${theme}: ${msg}` });
  const doc = (r) => ({ x: r.left + scrollX, y: r.top + scrollY, r: r.right + scrollX, b: r.bottom + scrollY });
  const union = (a, b) => ({ x: Math.min(a.x, b.x), y: Math.min(a.y, b.y), r: Math.max(a.r, b.r), b: Math.max(a.b, b.b) });
  const hits = (a, b) => a.x < b.r && b.x < a.r && a.y < b.b && b.y < a.b;
  const card = (label) => [...document.querySelectorAll(CARD)].find((c) => c.firstElementChild?.textContent === label);
  const outerBlocks = (c) => [...c.querySelectorAll("[data-hz-theme]")].filter((b) => !c.contains(b.parentElement.closest("[data-hz-theme]")));

  let frame;
  if (story.frame === "screen") {
    frame = document.querySelector('[data-ready="true"]');
  } else if (story.frame === "specimen") {
    frame = card(story.label);
    if (!frame) return fail(`no specimen "${story.label}"`);
    if (outerBlocks(frame).length) return fail(`specimen "${story.label}" holds themed blocks; use frame "theme-block"`);
  } else {
    const label = story.pair ?? story[theme] ?? (theme === "light" ? "Light" : "Dark");
    const c = card(label);
    if (!c) return fail(`no specimen "${label}"`);
    const blocks = outerBlocks(c);
    frame = story.pair ? blocks[["light", "dark"].indexOf(theme)] : blocks[0];
    if (!frame || blocks.length !== (story.pair ? 2 : 1)) return fail(`specimen "${label}" has ${blocks.length} themed blocks`);
    if (frame.getAttribute("data-hz-theme") !== theme) return fail(`block in "${label}" is ${frame.getAttribute("data-hz-theme")}`);
  }
  const frameRect = doc(frame.getBoundingClientRect());

  let targets = [frame];
  if (story.pick?.caption) {
    const cap = [...frame.querySelectorAll(".text-hz-xs.text-hz-fg-subtle")].find((e) => e.textContent.trim().startsWith(story.pick.caption) && e.nextElementSibling);
    if (!cap) return fail(`no caption "${story.pick.caption}"`);
    targets = [cap.nextElementSibling];
  } else if (story.pick?.css) {
    targets = [...frame.querySelectorAll(story.pick.css)];
    if (story.pick.nth !== undefined) targets = targets.slice(story.pick.nth, story.pick.nth + 1);
    if (!targets.length) return fail(`nothing matches ${story.pick.css}`);
  }
  let crop = targets.map((t) => doc(t.getBoundingClientRect())).reduce(union);
  let bounds = frameRect;
  if (story.pick) {
    const pad = story.pad ?? 8;
    crop = { x: crop.x - pad, y: crop.y - pad, r: crop.r + pad, b: crop.b + pad };
  }
  const hidden = (window.__hzHidden = []);
  const hide = (e) => { hidden.push([e, e.style.visibility]); e.style.visibility = "hidden"; };
  // A pick shows only itself: everything else in the frame is hidden (layout kept), so neighbours that its pad,
  // or an overlay it owns, reach over stay out of the reference.
  if (story.pick) {
    const isolate = (e) => {
      for (const child of e.children) {
        if (targets.includes(child)) continue;
        if (targets.some((t) => child.contains(t))) isolate(child);
        else hide(child);
      }
    };
    isolate(frame);
  }
  // Open overlays (Radix popper content, portalled out of the frame): one is part of the crop when the crop owns it
  // (an element in the crop, or in an overlay already taken, controls or is described by it: Select, menus and
  // submenus, popovers, tooltips), or nobody owns it and it touches the crop (context menus). Another specimen's
  // overlay that reaches over the crop is hidden.
  const visible = (w) => { const r = w.getBoundingClientRect(); return r.width >= 1 && r.height >= 1; };
  const wrappers = [...document.querySelectorAll("[data-radix-popper-content-wrapper]")].filter((w) => visible(w) && !frame.contains(w));
  const ownerOf = (w) => {
    const ids = [w, ...w.querySelectorAll("[id]")].map((e) => e.id).filter(Boolean);
    for (const e of document.querySelectorAll("[aria-controls], [aria-describedby], [aria-owns]")) {
      if (w.contains(e)) continue;
      const refs = ["aria-controls", "aria-describedby", "aria-owns"].flatMap((a) => (e.getAttribute(a) ?? "").split(/\s+/));
      if (refs.some((id) => id && ids.includes(id))) return e;
    }
    return null;
  };
  const owners = new Map(wrappers.map((w) => [w, ownerOf(w)]));
  const taken = [];
  const inCrop = (e) => targets.some((t) => t.contains(e)) || taken.some((w) => w.contains(e));
  for (let grew = true; grew; ) {
    grew = false;
    for (const w of wrappers) {
      if (taken.includes(w)) continue;
      const o = owners.get(w);
      const near = { x: crop.x - 16, y: crop.y - 16, r: crop.r + 16, b: crop.b + 16 };
      if (o ? inCrop(o) : hits(doc(w.getBoundingClientRect()), near)) { taken.push(w); grew = true; }
    }
  }
  for (const w of taken) {
    const r = doc(w.getBoundingClientRect());
    crop = union(crop, { x: r.x - 8, y: r.y - 8, r: r.r + 8, b: r.b + 8 });
    bounds = union(bounds, r);
  }
  crop = { x: Math.max(crop.x, bounds.x), y: Math.max(crop.y, bounds.y), r: Math.min(crop.r, bounds.r), b: Math.min(crop.b, bounds.b) };
  for (const w of wrappers) if (!taken.includes(w) && hits(doc(w.getBoundingClientRect()), crop)) hide(w);
  const x = Math.floor(crop.x), y = Math.floor(crop.y);
  const rect = { x, y, width: Math.ceil(crop.r) - x, height: Math.ceil(crop.b) - y };

  // Background token behind the crop: the nearest bg-hz-* class around the picked element(s) or on the frame.
  let background = "canvas";
  for (let e = story.pick ? targets[0].parentElement : frame; e; e = e.parentElement) {
    const m = [...e.classList].find((k) => /^bg-hz-[a-z-]+$/.test(k));
    if (m) { background = m.slice("bg-hz-".length); break; }
  }
  return { rect, background };
}

async function settle(page, ms) {
  await page.evaluate(() => document.fonts.ready);
  await page.waitForTimeout(ms);
  // Finite animations (entry, collapsible) have finished under reduced motion; wait out any stragglers.
  await page.waitForFunction(() => document.getAnimations().every((a) => a.playState !== "running" || a.effect?.getTiming().iterations === Infinity), null, { timeout: 5000 }).catch(() => {});
}

/** Opens a section. With `fit`, a page taller than the viewport is reopened in a viewport as tall as the page:
 * anchored overlays (menus, popovers, pickers) avoid the viewport edge, so a specimen far down the page would
 * otherwise open them flipped (upward) and differently per theme. */
async function openSection(page, base, id, theme, viewport, fit = false) {
  await page.setViewportSize(viewport);
  const w = viewport.width !== 1280 ? `&w=${viewport.width}` : "";
  const load = async () => {
    await page.goto(`${base}?section=${id}&theme=${theme}${w}`);
    const ready = await page.waitForSelector('[data-ready="true"], [data-ready="error"]', { timeout: 20000 });
    if ((await ready.getAttribute("data-ready")) === "error") throw new Error(`section ${id} failed to render`);
  };
  await load();
  if (!fit) return;
  await page.evaluate(() => document.fonts.ready);
  const height = await page.evaluate(() => document.documentElement.scrollHeight);
  if (height > viewport.height) {
    await page.setViewportSize({ width: viewport.width, height });
    await load();
  }
}

const args = process.argv.slice(2);
const only = args.filter((a) => !a.startsWith("--"));
const unknown = only.filter((id) => !STORIES.some((s) => s.id === id));
if (unknown.length) throw new Error(`unknown story id(s): ${unknown.join(", ")}`);
const todo = only.length ? STORIES.filter((s) => only.includes(s.id)) : STORIES;

const tmp = mkdtempSync(join(tmpdir(), "hz-desktop-ref-"));
// Also on an abrupt exit (Ctrl-C, a closed stdout pipe), where the finally below never runs.
process.on("exit", () => rmSync(tmp, { recursive: true, force: true }));
for (const signal of ["SIGINT", "SIGTERM"]) process.on(signal, () => process.exit(130));
let browser, server;
try {
  const served = await serve(tmp);
  server = served.server;
  let page;
  const launch = async () => {
    await browser?.close().catch(() => {});
    browser = await chromium.launch(existsSync(CHROMIUM) ? { executablePath: CHROMIUM } : {});
    page = await browser.newPage({ viewport: { width: 1280, height: 900 }, deviceScaleFactor: 2, reducedMotion: "reduce" });
  };
  await launch();
  await page.goto(`${served.base}?list=1`);
  const ids = JSON.parse(await page.locator("#section-ids").textContent());
  const viewports = JSON.parse(await page.locator("#section-viewports").textContent());
  const settleMs = JSON.parse(await page.locator("#section-settle").textContent());
  const viewportOf = (id) => viewports[id] ?? { width: 1280, height: id.startsWith("overlays-") ? 1500 : 900 };

  if (args.includes("--list")) {
    for (const id of ids) {
      await openSection(page, served.base, id, "light", viewportOf(id));
      await settle(page, settleMs[id] ?? 400);
      const specs = await page.evaluate(specimensInPage, CARD);
      console.log(`${id}${viewports[id] ? ` (viewport ${viewports[id].width}x${viewports[id].height})` : ""}`);
      for (const s of specs) {
        console.log(`  ${s.w}x${s.h}  ${JSON.stringify(s.label)}${s.blocks.length ? `  blocks: ${s.blocks.join(",")}` : ""}`);
        if (s.label !== "Dark") for (const c of s.captions) console.log(`      caption ${JSON.stringify(c)}`);
      }
    }
  } else {
    const missingSections = [...new Set(todo.map((s) => s.section))].filter((id) => !ids.includes(id));
    if (missingSections.length) throw new Error(`playground has no section(s): ${missingSections.join(", ")}`);
    mkdirSync(OUT, { recursive: true });
    const manifestPath = join(OUT, "manifest.json");
    const old = existsSync(manifestPath) ? JSON.parse(readFileSync(manifestPath, "utf8")).stories ?? {} : {};
    const entries = {};
    const written = [];
    const failures = [];
    // One page load per section and theme; every story of that section is cropped from it.
    const bySection = Map.groupBy(todo, (s) => s.section);
    for (const [section, stories] of bySection) {
      for (const theme of THEMES) {
        for (let attempt = 1; ; attempt++) {
          try {
            await openSection(page, served.base, section, theme, viewportOf(section), true);
            await settle(page, Math.max(settleMs[section] ?? 350, 600));
            // At rest now. Hiding a pick's neighbours changes inherited visibility, which would start transitions
            // (1ms under reduced motion, but still in flight at the next story's shot): turn them off.
            await page.addStyleTag({ content: "*, *::before, *::after { transition: none !important; }" });
            for (const story of stories) {
              const res = await page.evaluate(cropInPage, { story, theme, CARD });
              if (res.error) throw new Error(res.error);
              const file = `${story.id}-${theme}.png`;
              await page.screenshot({ path: join(OUT, file), clip: res.rect, fullPage: true });
              await page.evaluate(() => { for (const [e, v] of window.__hzHidden) e.style.visibility = v; });
              written.push(join(OUT, file));
              const e = (entries[story.id] ??= {
                component: story.component, wave: story.wave, section, frame: story.frame,
                // The Specimen card(s) the crop comes from: one label, or one per theme; `pair`: one card, light left.
                ...(story.frame === "specimen" ? { specimen: story.label } : {}),
                ...(story.frame === "theme-block" ? (story.pair ? { specimen: story.pair, pair: true } : { specimen: { light: story.light ?? "Light", dark: story.dark ?? "Dark" } }) : {}),
                ...(story.pick ? { pick: story.pick, pad: story.pad ?? 8 } : {}),
                ...(story.frame === "screen" ? { viewport: viewportOf(section) } : {}),
                css: {}, background: {}, files: {},
              });
              e.css[theme] = { width: res.rect.width, height: res.rect.height };
              e.background[theme] = res.background;
              e.files[theme] = file;
            }
            break;
          } catch (err) {
            if (attempt === 2) { failures.push(`${section} ${theme}: ${String(err.message ?? err).split("\n")[0]}`); break; }
            if (!browser.isConnected() || page.isClosed()) await launch();
          }
        }
      }
    }
    // Same CSS size in both themes collapses to one `css`.
    for (const e of Object.values(entries)) {
      const [l, d] = [e.css.light, e.css.dark];
      if (l && d && l.width === d.width && l.height === d.height) e.css = l;
      if (e.background.light && e.background.light === e.background.dark) e.background = e.background.light;
    }
    const stories = {
      ...Object.fromEntries(STORIES.flatMap((s) => (entries[s.id] ?? old[s.id]) ? [[s.id, entries[s.id] ?? old[s.id]]] : [])),
      ...copyAgentShots(),
    };
    writeFileSync(manifestPath, `${JSON.stringify({
      about: "Web references for the desktop libraries: HorizonUI playground (single-section mode, reduced motion) at deviceScaleFactor 2. Regenerate with docs/desktop/render-references.mjs; score with tools/compare.py --desktop.",
      scale: 2,
      themes: THEMES,
      stories,
    }, null, 2)}\n`);
    if (!only.length) {
      const keep = new Set(Object.values(stories).flatMap((e) => Object.values(e.files)));
      for (const f of readdirSync(OUT)) if (f.endsWith(".png") && !keep.has(f)) rmSync(join(OUT, f));
    }
    // Lossless recompression (zlib 9 + filter search); Playwright writes fast, large PNGs.
    const files = [...new Set(written)];
    if (files.length) {
      run("python3", ["-c", "import sys\nfrom PIL import Image\nfor p in sys.argv[1:]:\n    im = Image.open(p); im.load(); im.save(p, optimize=True)", ...files]);
    }
    console.log(`references: ${files.length} PNGs for ${Object.keys(entries).length} stories → ${OUT}`);
    if (failures.length) {
      console.error(`failed:\n  ${failures.join("\n  ")}`);
      process.exitCode = 1;
    }
  }
} finally {
  await browser?.close().catch(() => {});
  await server?.close().catch(() => {});
  rmSync(tmp, { recursive: true, force: true });
}
