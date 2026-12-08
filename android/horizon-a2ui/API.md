# horizon-compose-a2ui: API

A2UI 1.0 for Compose with HorizonUI. An agent sends A2UI messages (a flat list of components from a catalog, plus a
data model); an **`A2uiSession`** applies them and keeps each surface; **`HorizonA2uiSurface`** draws one surface with
the platform's kit (Horizon Mobile on Android and iOS, Horizon Desktop on desktop); the user's actions, agent function
calls and errors go back through the session's `onSend`. The protocol engine is a Kotlin port of horizon-gpui's
`horizon-a2ui` crate (same validation, errors, functions, regex subset and conformance results); horizon-zgx's Luau
port is its sibling.

Module `android/horizon-a2ui`, published as `com.horizonloop:horizon-compose-a2ui` (Kotlin Multiplatform: Android,
desktop JVM, iosArm64, iosSimulatorArm64; add the one coordinate in commonMain).

## Sessions

```kotlin
val session = remember {
    A2uiSession(
        catalogs = HorizonA2ui.catalogs(),            // default: the HorizonUI catalog and the Basic Catalog
        validation = ValidationConfig.RELAXED,        // progressive rendering (default) or ValidationConfig.STRICT
        onSend = { outbound -> agent.send(outbound.text) },  // every renderer → agent message, as A2UI 1.0 JSON
    )
}
LaunchedEffect(agent) { agent.messages.collect { text -> session.process(text) } }

HzTheme {
    Column(Modifier.verticalScroll(rememberScrollState()).padding(16.dp)) {
        session.surfaceIds.forEach { HorizonA2uiSurface(session, it) }
    }
}
```

- `session.process(text)` takes one envelope, a JSON array of envelopes, `{"messages": [...]}` or JSON Lines, and
  returns the failures (each also sent as an `error` message). A failing message changes nothing; in JSON Lines,
  later lines still apply. `session.process(json: JsonElement)` takes a parsed value (kotlinx.serialization keeps key
  order and `null`, which deletes in `updateDataModel`).
- `A2uiOutbound`: `message` (the engine's `RendererMessage`: `Action`, `CallAgentFunction`,
  `RendererFunctionResponse`, `Error`), `json` / `text` (what the agent reads, `"version": "1.0"`), `dataModel` (the
  `a2uiRendererDataModel` transport metadata when the surface was created with `sendDataModel`).
- `session.surfaceIds`, `session.surface(id)` and `session.revision` are Compose state: composables reading them
  follow the session. Use the session on the main thread.
- `session.openUrl`: opens `openUrl` calls (user gestures); when null, the drawing surface's `LocalUriHandler` does.
- `session.processor` is the engine (`MessageProcessor`): `processor.functions().register(name) { args, ctx -> ... }`
  adds renderer functions a catalog declares (`ctx.write(path, value)` writes the data model from an action),
  `processor.capabilities(includeInline)` is `a2uiRendererCapabilities`, `processor.dataModelMetadata()` is
  `a2uiRendererDataModel`. After changing surfaces through it, call `session.changed()`.
- `session.write(surfaceId, path, scope, value)` and `session.dispatch(surfaceId, id, key, scope, metadata)` are what
  the views call; hosts rarely need them. `session.flush()` sends the queued renderer → agent messages and opens the
  queued URLs (`changed()` flushes too).
- The session is a plain object: keep it where the app keeps its agent connection (an Android ViewModel), so the
  surfaces and the user's edits survive configuration changes.

### Process death

The app keeps the agent's messages (they are deterministic) and replays them; to keep the user's edits too, save
`session.record()` with the app's state (`rememberSaveable`, a `SavedStateHandle`, a file) and pass it back:

```kotlin
val session = A2uiSession(onSend = ::send, restore = savedRecord)
messages.forEach { session.process(it) }   // the same inputs, in the same order (one process call each)
session.caughtUp()                         // the app has replayed all it had
```

- The record holds a hash of every input the session applied and a journal of the user's data model writes (two-way
  bindings, and the data model after an action whose local functions wrote it), each after the input it followed,
  coalesced to the last value per path between two inputs.
- While `session.replaying`, each journaled edit is applied after the same input, so agent updates and user edits
  interleave as they did, and nothing is sent (no `callAgentFunction` or `error` again). The replay ends when the
  inputs reach the recorded count, at `caughtUp()` (the rest of the journal is dropped), or at the user's first
  action.
- An input whose hash differs from the recorded one ends the replay and drops the journal: the session goes on as a
  fresh one.
- Past `A2uiSession.JOURNAL_CAP` (2000) distinct edits the record keeps none.

## HorizonA2ui

- `HorizonA2ui.CatalogId` (`https://horizonui.dev/a2ui/v1/catalog.json`), `HorizonA2ui.BasicCatalogId`
  (`https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json`), `HorizonA2ui.Version` (`"1.0"`).
- `HorizonA2ui.catalog()`, `basicCatalog()`, `catalogs()`: the engine's `Catalog`s.
- `HorizonA2ui.catalogJson`: the HorizonUI catalog document, with the `instructions` for an agent's system prompt
  (also in the JVM jars as `com/horizonloop/a2ui/catalog.json`).
- `HorizonA2ui.renderers`: this platform's views (`A2uiRenderers`); `HorizonA2ui.substitutes`: what stands in where
  the kit has no counterpart (component → substitute).
- `A2uiIcons`: the icon table (`icons.json`) as `ImageVector`s: `named(name, strokeWidth = 1.75f)` (a Basic Catalog
  name, else a HorizonUI name; null when neither), `namedOrHelp(name)` (falls back to `help`), `svg(path)` (raw SVG
  path data, `Icon.svgPath`), `basicNames`, `horizonNames`. Both kits draw icon props from this table.
- `DateLocale.system()` (engine): the locale DateTimeInput shows dates and times in, as Chromium's inputs do
  (`12/24/2026, 02:30 PM` in en-US, `24.12.2026, 14:30` in de-DE). It is the system's format locale (iOS: the
  current `NSLocale`, region settings included), or the `HORIZON_LOCALE` environment variable when set (parity runs
  pin it).

## Drawing

`HorizonA2uiSurface(session, surfaceId, modifier, renderers = HorizonA2ui.renderers)` draws a surface inside the
host's `HzTheme` (the mobile or desktop one), with its theme, density and scale (`HzTheme(scale = …)`; a
surface has no scale of its own). Nothing is drawn until the surface has a `root`. A referenced component
that has not arrived draws a still placeholder line; a component no view knows draws "Unsupported component X".
Every session change recomposes the surface. `Modifier.a2uiAccessibility(accessibility)` is the semantics the surface
applies for a resolved `@accessibility`.

## Writing a component view (phase 2)

A view draws one component instance. Register it by the catalog's component name:

```kotlin
internal val horizonViews: Map<String, A2uiView> = mapOf(
    "Badge" to { props, modifier ->
        HzBadge(props.text("text"), tone = props.string("tone") ?: "neutral", modifier = modifier)
    },
)
// the platform's renderers: A2uiRenderers(basicViews + horizonViews, pending = ..., unsupported = ...)
// an app adds its own: HorizonA2uiSurface(session, id, renderers = HorizonA2ui.renderers + ("MyCard" to myCard))
```

`typealias A2uiView = @Composable A2uiComponentScope.(props: HzProps, modifier: Modifier) -> Unit`. The instance is
composed under `key(instanceKey, component)`: the instance key is the component id plus `_<index>` per enclosing list
template (`row_0`, `cell_2_1`), so `remember`ed view state (the open tab, a modal's open flag, an expanded row)
follows the instance; when its component type changes it starts over. The surface applies the resolved
`@accessibility` (label and description as the content description, live region, hidden) around the view: do not
apply it again. Apply `modifier` to the view's outermost element.

`HzProps` (the instance's props, resolved: bindings, function calls and `@checks` evaluated; actions and child
references as the agent wrote them):

| Member | What |
| --- | --- |
| `string(key)`, `text(key)` | display text (`toText`: numbers in their shortest form, objects as JSON); `text` is `""` when absent |
| `number(key)`, `bool(key)`, `flag(key)` | numbers (and numeric strings); `DynamicBoolean` coercion; `flag` is false when absent |
| `stringList(key)`, `list(key)`, `map(key)`, `value(key)` | plain Kotlin: `List<Any?>`, `Map<String, Any?>` (key order kept), `String`, `Double`, `Boolean` |
| `json(key)` | the value as a kotlinx `JsonElement`, objects in the agent's key order (ToolRun lists `args` so) |
| `contains(key)`, `binding(key)` | whether the payload sets `key`; the data path it is bound to (`{"@path"}`), null for a literal |
| `write(key, value)`, `writer(key)` | the user's input: written to the bound data path (two-way binding), or kept as the instance's view state when `key` is a literal |
| `children(key = "children")`, `child(key)` | a `ChildList` (ids or a template) or single id prop as `A2uiChild`ren; a single id prop's id |
| `action(key)`, `hasAction(key)` | the action as written; null when the component has none (hide the control that fires it) |
| `perform(key, item = emptyMap())` | fires the action as a user gesture; `item` goes to the agent as `action.metadata.extensions.horizonui` (`itemId`, `nodeId`, `rowId`, `fileIndex` / `hunkId` / `decision`, `findingId`, `text`, ...) |
| `valid`, `error()`, `notices()` | `@checks`: no `error`-severity rule failed (block buttons while false); the first failing message (show it under fields); warnings and infos |
| `accessibility`, `resolved`, `raw`, `component`, `scope` | the resolved `@accessibility`; the engine's `Resolved`; the component as sent; its name; the `A2uiComponentScope` |

`A2uiChild(id, scope)` is one child instance (`key`: the instance key). `A2uiComponentScope` (the receiver):
`session`, `surfaceId`, `id`, `component`, `context` (the data scope), `key`, `surface` (the engine's `Surface`);
`HzChild(child | id, modifier)` draws a child instance; `child(id)` is a child in this scope; `expand(json)` expands
a reference nested in a prop (`tabs[i].child`: `HzChild(child(id))`); `peek(child)` is what a child is without
drawing it (its `component` and props: a Row reads its children's `weight`, a button bar their `variant`);
`label(child)` / `icon(child)` are the first text / icon its subtree shows (a Button's label from its Text child).
`A2uiRenderers(views, pending, unsupported)`: `renderers[component]` is a view, `renderers + map` adds or replaces
views.

`ProvideA2uiActionInterceptor(onIntercept) { ... }` sees every action fired below it before it runs (a Modal opens on
its trigger's action); return true to consume it. `A2uiActionInterceptor` is `(scope, key) -> Boolean`;
`LocalA2uiActionInterceptor` holds the nearest one.

The same views draw OpenUI Lang (`com.horizonloop:horizon-compose-openui`) through a second source for `HzProps`,
behind the opt-in `@HzPropsSeam`: `A2uiComponentScope(session, id, component, renderers, host)` is an instance of a
tree an `HzPropsHost` draws (child props hold ids, as in A2UI; the host expands, peeks and draws them), and
`HzProps(scope, resolved, raw, source, interceptor)` reads `resolved` and `raw` as above and hands writes and actions
to an `HzPropsSource`. A view written against `HzProps` and its scope draws both; nothing else changes for it. The
seam's shape may change in a patch release.

Rules for views:

- Kit composables and tokens only (AGENTS.md: targets ≥ 44pt on the phone, the depth budget, the padding rules).
- Nothing animates on mount; no timers at rest; key lists by the item's id.
- Item actions via `props.perform(key, item)`. A component that writes props back before firing (PermissionPrompt
  `decided`, DiffReview hunk `status`, Question `value`) calls `props.write` then `props.perform`, as horizon-gpui's
  `render/horizon/agents.rs` documents.
- Platform pieces (pickers, media, the system locale) via expect/actual in androidMain / iosMain / desktopMain;
  mobileMain and commonMain stay free of `java.*` and `android.*`.

## The engine (`com.horizonloop.a2ui.core`)

Pure common Kotlin over kotlinx.serialization's `JsonElement` (objects keep key order, `JsonNull` is null): ports of
`processor.rs` (`MessageProcessor`, `Surface`, `ValidationConfig`), `message.rs` (`AgentMessage`, `RendererMessage`,
`ActionEvent`), `eval.rs` (`Env`, `Scope`, `Mode`, `Effect`), `resolve.rs` (`Resolved`, `Accessibility`),
`data_model.rs` (`DataModel`, JSON Pointers), `expression.rs` (templates), `functions.rs` (`Functions`, the Basic
Catalog's functions: `formatNumber`, `formatCurrency`, `formatDate`, `pluralize`, validators), `locale.rs`
(`DateLocale`: DateTimeInput's short forms per locale), `regex_subset.rs` (`SubsetRegex`, the A2UI regex subset, no
platform regex), `catalog.rs` (`Catalog`, loaded at run time from 1.0 documents) and `error.rs` (`A2uiError`,
`ErrorKind`, `ErrorCode`). Errors are thrown as `A2uiError`; the session's methods return them.

The catalogs and the icon table are compiled in (`build/generated/a2uiData`, from
`ios/Sources/HorizonA2UI/Resources/catalog.json`, `ios/Sources/HorizonGenUIViews/Resources/icons.json` and
`android/horizon-a2ui/catalogs/`), so every target reads them synchronously.

## Testing

### Conformance

`src/commonTest/.../conformance` replays the A2UI project's 14 core suites (vendored in `src/commonTest/a2ui-spec`,
see its ATTRIBUTION), the Basic Catalog's 43 examples, the specification's contact form, HorizonUI's fixtures and
basic-catalog-all, converted to Kotlin by `tools/a2ui-suites.py` (`--check`). It runs on desktop JVM, Android (host
tests) and the iOS simulator: **457 cases pass, 30 are skipped, 0 fail**. That is horizon-gpui's 426 / 21 plus
`rpc_functions.yaml` (31 / 9), which horizon-gpui and horizon-zgx do not run yet. The skips are listed with their
reasons in `ConformanceSupport.kt` (horizon-gpui's 12, the 9 below, plus cases that only apply to v0.9), and a skip
that matches no case fails the run.

### The rpc_functions.yaml runner

Every case is `action: handle_rpc`; its `args` hold one of three step kinds. The suite names functions its reference
harness provides, so a runner must provide the same ones. These are the semantics of `rpcFunctionsSuite`
(`ConformanceTest.kt`, helpers at the end of `ConformanceSupport.kt`), written so the same runner can be ported to
horizon-gpui (Rust) and horizon-zgx (Luau):

- **Harness functions** (registered on the processor; they run only where a catalog of the case declares them):
  `playMedia` → `{"playing": true, "timestamp": 0}`; `openExternalUrl` → `{"opened": true}`; `failingFunction`
  fails with an execution error "An error occurred during function execution."; `syncState`,
  `internalStateReset` → `null`; `echoArgs` → its (resolved) arguments; `tagValue` → `"tagged:" + text(value)`;
  `agentSecret` → `"AGENT_OK"`; `secretRendererOnly` → `"SECRET"`; `calculateTax` → `amount × 0.2`.
  `renderTemplate` is a template function: it formats its `value` argument as `formatString` does (its
  `${...}` calls take its catalog) and is checked like `formatString` when the agent calls it.
- **Validation** is relaxed (progressive rendering), as an agent-facing renderer runs.
- **`args.message`** (`callRendererFunction` or `agentFunctionResponse`):
  - Catalogs: `basic`, `media_catalog`, `system_catalog`, `store_catalog`, every `catalogId` a `functionMetadata`
    entry names, and `args.catalogId` at `args.catalogVersion` (default 1.0). Each is a catalog with no components.
    A `functionMetadata` entry with a `catalogId` is declared there only; one without is declared in the four
    defaults and in `args.catalogId`. The entry's `allowedCallers` and `requiresUserActivation` carry over (absent
    `allowedCallers` means `rendererOnly`); its `parameters` become the function's `args` schema.
  - `args.userActivationPresent` sets the processor's user activation (default false).
  - `args.surfaceId` first creates that surface on `basic` with `args.dataModel` (default `{}`); what that sends
    is discarded.
  - The message is processed. `expectError` is checked like every suite's (category, code, message pattern,
    `functionCallId`, `rendererError` against the last `error` sent). `expect.error` asks for a raised error whose
    `message` (a substring or pattern), and `code` / `functionCallId` when given, match.
  - `expect.response: null`: nothing raised, nothing sent. Otherwise the last `rendererFunctionResponse` sent must
    have the same `version` and `functionCallId`, and the same `value` (numbers by value), or an `error` with the
    same `code` and a `message` matching the expected one as a substring or pattern.
- **`args.uiBindingScenario`** (a binding or a check rule calling an agent function):
  - The catalog is the Basic Catalog under the scenario's `catalogId` (`store_catalog`). The surface is created
    with `component` (or `components`).
  - The observed component is `observe.componentId` (default: the first component) and its prop
    `observe.property` (default `text`).
  - When `expect.validationResult` is given, the component's first check rule (`checks` or `@checks`) is evaluated
    as `@checks` are. Otherwise the component is resolved, and the prop must equal `expect.initialValue` (null while
    the call is in flight).
  - Exactly one `callAgentFunction` must be sent, with `expect.outboundCall` as a subset (the call id is the
    renderer's own).
  - The runner answers it with an `agentFunctionResponse` carrying that id and `inboundResponseValue`, or
    `inboundResponseError`.
  - Then the check rule result must hold `expect.validationResult` (subset), or the prop must equal
    `expect.resolvedValue`. Each `expect.siblings` component's resolved props must hold the expected ones.
  - `expect.surfaceError` must be a subset of the last `error` sent, with `"$outboundCallId"` standing for the
    call's id.
- **`args.uiActionFallbackScenario`** (an action whose function call goes to the agent):
  - The catalog is the Basic Catalog under `catalogId`, plus `localFunctions`, declared and registered. A local
    function returns `true`, and its `effect.setData` writes `value` at `path`, as an action's write does.
  - The surface holds one `root` Text. `actionPayload` runs as `root`'s action (a user gesture).
  - Exactly one `callAgentFunction` must be sent (`expect.outboundCall` as a subset), and it must be pending until
    the runner answers it as above; the answer must settle it.
  - `expect.result` must equal the answer's value, with no `error` sent. `expect.dataModel` must equal the
    surface's data model. `expect.surfaceError` is checked as above.
- **Skipped (9):** the cases with `outboundCall`, `secondOutboundCall`, `afterCall`, `outboundListener` or
  `lateInboundResponse` test an SDK's programmatic agent-call client: caller-chosen call ids, timeouts,
  cancel/dispose and listener checks. This renderer calls agent functions only from bindings, checks and actions,
  with ids it makes itself, and has no timeouts.

The engine changes the suite asked for (horizon-gpui and horizon-zgx would need the same to pass it):

- `callRendererFunction` checks every call in the request, nested calls and template calls included, against the
  catalog each one resolves to (its own `catalogId`, else the surface default; template calls take their function's
  catalog).
- A refusal (`... cannot be called by agent (allowedCallers is rendererOnly).`, `Function 'X' requires user
  activation context to execute.`) wins over an unknown catalog or function (`Catalog not found: X`, `Function not
  found: X`) or arguments that do not fit the function's `args` schema (required keys, top-level types).
- A catalog of another protocol version is refused with `... does not match message protocol version 1.0`.
- `agentOnly` functions run when the agent is the caller. Functions that require user activation run for the agent
  only while `MessageProcessor.userActivation` is set.
- `Functions.registerTemplate(name)` makes template functions besides `formatString`.
- An action stops at an agent call nested in another call's arguments (or in a template): the call is sent, and
  the data model writes of the steps that ran stay. The answer settles the call, but the rest of the action does
  not resume. Before, the action went on with `null` for the call's value.
