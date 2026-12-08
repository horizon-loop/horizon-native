package com.horizonloop.openui.conformance

import com.horizonloop.openui.HorizonOpenUi
import com.horizonloop.openui.conformance.data.HorizonFixtures
import com.horizonloop.openui.conformance.data.SpecCases
import com.horizonloop.openui.lang.OpenUIFunctionImpl
import com.horizonloop.openui.lang.OpenUIValue
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.fail

/**
 * The port against HorizonUI's shared OpenUI suite (horizon-ui `openui/`, synced by tools/sync-openui.py, as Kotlin data
 * by tools/openui-suites.py), on every target (JVM desktop, the Android host, the iOS simulator):
 * 1. HorizonOpenUi.library exports exactly the web's `library.json`;
 * 2. OpenUI's own spec 1.0 cases pass at program level (InteractionTest runs their interactions through the session);
 * 3. HorizonUI's fixtures, whole and streamed, give lang-core's `expected.json`, through the parser built from the
 *    web's `library.json` and through HorizonOpenUi.library.
 * A case listed in [knownFailures] must still fail, with its reason; one that passes fails the test (drop it there).
 */
class ConformanceTest {
    /** Cases this port fails (`<suite> <case id>`), and why. None: every case passes. */
    private val knownFailures: Map<String, String> = emptyMap()

    @Test
    fun exportedSpecIsTheWebLibrary() {
        val web = Canon.parse(HorizonFixtures.byPath.getValue("../library.json"))
        assertEquals(web, Canon.parse(HorizonOpenUi.library.spec), "HorizonOpenUi.library's spec differs from library.json")
        assertEquals(web, Canon.parse(HorizonFixtures.byPath.getValue("library.json")), "fixtures/library.json is not the top-level library.json")
        assertEquals(67, HorizonOpenUi.library.componentNames.size)
        assertEquals("Column", HorizonOpenUi.library.root)
    }

    @Test
    fun upstreamPinIsLangCore13() {
        val upstream = Canon.parse(HorizonFixtures.byPath.getValue("../UPSTREAM.json"))
        assertEquals("1.3.0", upstream["langCore"]?.string)
        assertEquals("1.0", upstream["spec"]?.get("version")?.string)
    }

    @Test
    fun specConformanceProgramCases() {
        val runner = Canonical(SpecCases.byPath.getValue("library.json"), mapOf(
            "Upper" to OpenUIFunctionImpl { args -> OpenUIValue.of((args["text"]?.toJsString() ?: "").uppercase()) },
        ))
        val cases = Canonical.cases(SpecCases.byPath)
        val results = cases.associate { (id, files) ->
            id to (files["validation.json"]?.let(Canonical::runValidation) ?: runner.run(files))
        }
        report("spec-1.0", results)
        assertEquals(59, cases.size)
        assertEquals(12, cases.count { "interactions.json" in it.second })
    }

    @Test
    fun horizonFixturesMatchLangCore() {
        val cases = Canonical.cases(HorizonFixtures.byPath)
        assertEquals(9, cases.count { it.first.startsWith("program/") })
        assertEquals(27, cases.count { it.first.startsWith("streaming/") })
        for ((label, spec) in listOf(
            "library.json" to HorizonFixtures.byPath.getValue("library.json"),
            "HorizonOpenUi.library" to HorizonOpenUi.library.spec,
        )) {
            val runner = Canonical(spec)
            report("fixtures ($label)", cases.associate { (id, files) -> id to runner.run(files) })
        }
    }

    /** Fails on a case that differs from its expected result (unless known), on a known failure that passes, and on one that matches no case. */
    private fun report(suite: String, results: Map<String, List<String>>) {
        val problems = ArrayList<String>()
        for ((id, diffs) in results) {
            val known = knownFailures["$suite $id"]
            when {
                known != null && diffs.isEmpty() -> problems += "$id passes now: drop it from knownFailures ($known)"
                known == null && diffs.isNotEmpty() -> problems += "$id\n  " + diffs.joinToString("\n  ")
            }
        }
        for (key in knownFailures.keys) if (key.startsWith("$suite ") && key.removePrefix("$suite ") !in results) problems += "known failure $key matches no case"
        println("openui $suite: ${results.count { it.value.isEmpty() }}/${results.size} cases pass")
        if (problems.isNotEmpty()) fail("$suite:\n" + problems.joinToString("\n"))
    }
}
