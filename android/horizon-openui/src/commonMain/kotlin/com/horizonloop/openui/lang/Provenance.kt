// Provenance of the OpenUI Lang parser and runtime in this package, and of the ported runtime pieces in
// com.horizonloop.openui (OpenUiEvents.kt, OpenUiSession.kt, runtime/).
//
// Source: OpenUI's Kotlin runtime, `packages/kotlin-lang` of https://github.com/thesysdev/openui (MIT, Copyright Thesys
// Inc.; LICENSE-openui next to the module's build file), at tag `1.3.0`, commit 340e50d719dec9b3b6af5e479b94a08a7d438f26
// (the kotlin-lang sources are unchanged through main ec3d912c01922b271ceb116983804d9ed69b0990). It is a file-for-file
// port of @openuidev/lang-core 1.3.0, the version horizon-ui's openui/UPSTREAM.json pins.
//
// - `openui-lang/src/main/kotlin/*.kt` -> this package, one file each, package `com.openui.lang` renamed.
// - From `openui-compose/src/main/kotlin/com/openui/compose`: `api/OpenUIActionEvent.kt`, `api/OpenUIToolProvider.kt`,
//   `api/OpenUITools.kt`, `api/OpenUIQueryState.kt` and OpenUIStateSnapshot (`api/OpenUIState.kt`) -> OpenUiEvents.kt;
//   `runtime/queries/QueryManager.kt`, `runtime/Actions.kt`, `runtime/Forms.kt`, `runtime/WebUrl.kt` -> runtime/;
//   `api/OpenUISession.kt` -> OpenUiSession.kt (without upstream's node tree and typed components: HorizonUI's views
//   draw the evaluated elements through HzProps).
//
// Two fixes from HorizonLoop's fork (github.com/horizon-loop/openui), reported upstream as thesysdev/openui #1881 and
// #1880:
// - c505212f9ce36de7d6eb02e0ecf85a73917aaac2 (branch fix/steps-object-not-action-plan): a data object with a `steps`
//   list keeps its fields; only `{steps: [...]}` alone is an action plan (Evaluator.kt, `Plans.isProgramPlan`).
//   Blueprint `flows` items draw because of it.
// - 60bccb7e51a05b18a34a125631a834c4bedfd459 (branch fix/action-list-is-data): a plain list of actions in an
//   `ActionExpression` prop is data, not a type mismatch (SchemaValidation.kt, `isActionList`; spec 1.0 case
//   actions/011-action-list-is-data).
//
// Upstream is JVM-only; what changed so it builds for iosArm64 and iosSimulatorArm64 (Platform.kt and its actuals):
// - `java.util.IdentityHashMap` -> `IdentityHashMap` (the JDK's on Android and desktop, an identity-keyed map on iOS);
//   `Collections.newSetFromMap(IdentityHashMap())` -> `IdentityHashSet`; `System.identityHashCode` -> `identityHash`.
// - `java.text.Collator` / `java.util.Locale` (`localeCompare`) -> `LocaleCompare`: the JDK's collator in the default
//   locale on Android and desktop (as upstream), Foundation's `localizedCompare:` on iOS.
// - `java.math.BigDecimal` (Number::toString) and `BigInteger` (`0x` / `0o` / `0b` literals, WHATWG IPv4 parts) ->
//   `ExactDecimal` and plain arithmetic; `java.lang.Double.parseDouble` -> `String.toDouble` on validated text.
// - `java.net.IDN.toASCII` -> `Idna` (Punycode, RFC 3492; nameprep's NFKC mapping is not applied).
// - `java.util.BitSet` -> `Bits`; `Character.isUnicodeIdentifierStart/Part` (regex group names) -> the common Unicode
//   categories (a code point outside the Basic Multilingual Plane counts as a letter).
// - `fillInStackTrace` overrides -> `ControlFlowException` (no stack trace on the JVM); `VirtualMachineError` checks ->
//   `isFatalError`; `@Volatile` -> `kotlin.concurrent.Volatile`; `Math` -> `kotlin.math`; `javaClass` -> `::class`.
//
// To follow upstream: diff `packages/kotlin-lang` between the tag above and the new one, and apply it here.
package com.horizonloop.openui.lang
