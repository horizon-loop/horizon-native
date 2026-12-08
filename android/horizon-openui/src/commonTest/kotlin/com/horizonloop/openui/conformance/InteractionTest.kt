package com.horizonloop.openui.conformance

import com.horizonloop.openui.OpenUIActionEvent
import com.horizonloop.openui.OpenUIToolNotFoundException
import com.horizonloop.openui.OpenUIToolProvider
import com.horizonloop.openui.OpenUiLibrary
import com.horizonloop.openui.OpenUiSession
import com.horizonloop.openui.conformance.data.SpecCases
import com.horizonloop.openui.lang.OpenUIArray
import com.horizonloop.openui.lang.OpenUIElement
import com.horizonloop.openui.lang.OpenUIObject
import com.horizonloop.openui.lang.OpenUIValue
import com.horizonloop.openui.lang.ReactiveAssign
import kotlinx.coroutines.Dispatchers
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.fail

/**
 * The `interactions.json` part of OpenUI's spec 1.0 cases (spec-1.0/README.md, "Action and form cases"), run through
 * [OpenUiSession] as react-lang's reference runner (`conformance.interactions.test.tsx`) runs them through `<Renderer>`:
 * the spec's test library, its Form giving its name to what it holds, its Button pressing (`triggerAction(label,
 * formName, action)`) and its Input typing (`useStateField(name, value)`: a bound `$variable`, else the form's field)
 * by statement id; the host events, the state and the tool calls compared with `expected`.
 *
 * One allowance, which the README makes: "`componentType` is up to each platform's components". The session stores a
 * form field as `{value}` (react-ui's Input adds `componentType: "input"`), so `componentType` is dropped from the
 * expected form state.
 */
class InteractionTest {
    @Test
    fun specConformanceInteractionCases() {
        val library = OpenUiLibrary(SpecCases.byPath.getValue("library.json"))
        var run = 0
        var allowances = 0
        val failures = ArrayList<String>()
        for ((id, files) in Canonical.cases(SpecCases.byPath)) {
            val interactions = files["interactions.json"] ?: continue
            run++
            val (diffs, allowed) = runInteractions(library, files.getValue("input.oui"), Canon.parse(interactions))
            allowances += allowed
            if (diffs.isNotEmpty()) failures += "$id#interactions\n  " + diffs.joinToString("\n  ")
        }
        println("openui spec-1.0 interactions: ${run - failures.size}/$run pass through OpenUiSession ($allowances expected form fields compared without componentType)")
        if (failures.isNotEmpty()) fail(failures.joinToString("\n"))
        assertEquals(12, run)
    }

    /** The tools the interactions set: each answers with its last result; an unknown tool is `tool-not-found`. */
    private class Tools : OpenUIToolProvider {
        val results = LinkedHashMap<String, Canon>()
        val calls = ArrayList<Canon>()

        override suspend fun call(name: String, arguments: OpenUIValue): OpenUIValue {
            val result = results[name] ?: throw OpenUIToolNotFoundException(name, results.keys.toList())
            calls += Canon.Obj(mapOf("tool" to Canon.Str(name), "args" to Canon.of(arguments)))
            return OpenUIValue.fromJson(result.json())
        }
    }

    private fun runInteractions(library: OpenUiLibrary, program: String, spec: Canon): Pair<List<String>, Int> {
        val steps = spec["interactions"]?.list.orEmpty()
        val expected = spec["expected"] ?: Canon.Obj(emptyMap())
        val tools = Tools()
        val events = ArrayList<OpenUIActionEvent>()
        // Tool steps before the first user step apply before the program mounts.
        var index = 0
        while (index < steps.size && steps[index]["tool"] != null) {
            tools.results[steps[index]["tool"]!!.string!!] = steps[index]["result"] ?: Canon.Null
            index++
        }
        val session = OpenUiSession(library, tools, onAction = { events += it }, coroutineContext = Dispatchers.Unconfined)
        session.update(program, isStreaming = false)
        val diffs = ArrayList<String>()
        for (step in steps.drop(index)) {
            val tool = step["tool"]?.string
            if (tool != null) {
                tools.results[tool] = step["result"] ?: Canon.Null
                continue
            }
            val drawn = Drawn().also { it.walk(session.root, null) }
            val typed = step["type"]?.list
            if (typed != null) {
                val target = typed.first().string!!
                val input = drawn.inputs[target] ?: run { diffs += "nothing rendered for $target"; null } ?: break
                type(session, input.first, input.second, typed.last().string.orEmpty())
            } else {
                val target = step["click"]!!.string!!
                val button = drawn.buttons[target] ?: run { diffs += "nothing rendered for $target"; null } ?: break
                session.press(button.first.props["label"]?.toJsString().orEmpty(), button.first.props["action"], button.second)
            }
        }

        // Each expected event is compared on the keys it lists; null means absent or null.
        var allowances = 0
        val want = expected["events"]?.list.orEmpty()
        val got = events.map(::json)
        var eventsOk = want.size == got.size
        if (eventsOk) for ((wanted, actual) in want.zip(got)) {
            for ((key, value0) in (wanted as Canon.Obj).members) {
                var value = value0
                if (key == "formState") droppingComponentType(value)?.takeIf { it != value }?.let { value = it; allowances++ }
                if ((actual[key] ?: Canon.Null) != value) eventsOk = false
            }
        }
        if (!eventsOk) diffs += "events: expected ${Canon.Arr(want).json()}, got ${Canon.Arr(got).json()}"
        (expected["state"] as? Canon.Obj)?.members?.forEach { (key, value) ->
            val stored = session.state[key]?.let(Canon::of) ?: Canon.Null
            if (stored != value) diffs += "state $key: expected ${value.json()}, got ${stored.json()}"
        }
        expected["toolCalls"]?.let { wanted ->
            // Consecutive identical calls count once.
            val calls = ArrayList<Canon>()
            for (call in tools.calls) if (calls.lastOrNull() != call) calls += call
            if (wanted != Canon.Arr(calls)) diffs += "toolCalls: expected ${wanted.json()}, got ${Canon.Arr(calls).json()}"
        }
        return diffs to allowances
    }

    /** The test library's Input typing [text] (react-lang `useStateField(props.name, props.value)`). */
    private fun type(session: OpenUiSession, input: OpenUIElement, form: String?, text: String) {
        val value = input.props["value"]
        val name = input.props["name"]?.toJsString().orEmpty()
        if (value is ReactiveAssign) session.writeBinding(value, OpenUIValue.of(text))
        else session.writeNamedField(form, name, OpenUIValue.of(text))
    }

    /** The Buttons and Inputs drawn, by statement id, with the enclosing Form's name. */
    private class Drawn {
        val buttons = HashMap<String, Pair<OpenUIElement, String?>>()
        val inputs = HashMap<String, Pair<OpenUIElement, String?>>()

        fun walk(value: OpenUIValue?, form: String?) {
            when (value) {
                is OpenUIElement -> {
                    val id = value.statementId
                    if (id != null && value.typeName == "Button") buttons[id] = value to form
                    if (id != null && value.typeName == "Input") inputs[id] = value to form
                    val inner = if (value.typeName == "Form") value.props["name"]?.toJsString() else form
                    for (k in value.props.keys) walk(value.props[k], inner)
                }
                is OpenUIArray -> value.items.forEach { walk(it, form) }
                is OpenUIObject -> value.keys.forEach { walk(value[it], form) }
                else -> Unit
            }
        }
    }

    private fun json(event: OpenUIActionEvent): Canon = Canon.Obj(mapOf(
        "type" to Canon.Str(event.type),
        "params" to Canon.of(event.params),
        "humanFriendlyMessage" to Canon.Str(event.humanFriendlyMessage),
        "formName" to (event.formName?.let(Canon::Str) ?: Canon.Null),
        "formState" to (event.formState?.value?.let(Canon::of) ?: Canon.Null),
    ))

    /** The form state with every `componentType` member of a field (`{value, componentType}`) left out. */
    private fun droppingComponentType(value: Canon): Canon? {
        val members = (value as? Canon.Obj)?.members ?: return null
        if ("value" in members && "componentType" in members) return Canon.Obj(members - "componentType")
        return Canon.Obj(members.mapValues { droppingComponentType(it.value) ?: it.value })
    }
}
