package com.horizonloop.openui.conformance

import com.horizonloop.openui.lang.ActionStep
import com.horizonloop.openui.lang.EvaluationContext
import com.horizonloop.openui.lang.Library
import com.horizonloop.openui.lang.OpenUIActionPlanValue
import com.horizonloop.openui.lang.OpenUIArray
import com.horizonloop.openui.lang.OpenUIElement
import com.horizonloop.openui.lang.OpenUIError
import com.horizonloop.openui.lang.OpenUIFunctionImpl
import com.horizonloop.openui.lang.OpenUIObject
import com.horizonloop.openui.lang.OpenUIValue
import com.horizonloop.openui.lang.ParseResult
import com.horizonloop.openui.lang.ReactiveAssign
import com.horizonloop.openui.lang.Store
import com.horizonloop.openui.lang.mergeStatements
import com.horizonloop.openui.lang.parseStructuredRules
import com.horizonloop.openui.lang.validateRules

// OpenUI's Appendix B program runner (spec-1.0/README.md), ported from lang-core's reference runner
// (`packages/lang-core/src/__tests__/conformance.test.ts` at @openuidev/lang-core 1.3.0) as the SwiftUI tests run it
// (ios/Tests/HorizonOpenUITests/Canonical.swift): parse a program (whole, streamed chunk by chunk, or merged with a
// patch), evaluate it at stream end, and compare its canonical JSON (`root`, `errors`, `unresolved`, `orphans`,
// `incomplete`, `state`, `statements`, `errorObjects`) with `expected.json` by the README's rules.

/** JSON as the comparison sees it: object key order does not count, a number is a number (`5` == `5.0`). */
internal sealed class Canon {
    data object Null : Canon()
    data class Bool(val value: Boolean) : Canon()
    class Num(val value: Double) : Canon() {
        override fun equals(other: Any?): Boolean = other is Num && other.value == value
        override fun hashCode(): Int = value.hashCode()
    }
    data class Str(val value: String) : Canon()
    data class Arr(val items: List<Canon>) : Canon()
    data class Obj(val members: Map<String, Canon>) : Canon()

    operator fun get(key: String): Canon? = (this as? Obj)?.members?.get(key)

    val list: List<Canon>? get() = (this as? Arr)?.items
    val string: String? get() = (this as? Str)?.value

    /** Compact JSON, keys sorted. */
    fun json(): String = when (this) {
        Null -> "null"
        is Bool -> value.toString()
        is Num -> if (value == kotlin.math.floor(value) && kotlin.math.abs(value) < 1e15) value.toLong().toString() else value.toString()
        is Str -> OpenUIValue.of(value).toJson()
        is Arr -> items.joinToString(",", "[", "]") { it.json() }
        is Obj -> members.entries.sortedBy { it.key }.joinToString(",", "{", "}") { Str(it.key).json() + ":" + it.value.json() }
    }

    companion object {
        fun parse(json: String): Canon = of(OpenUIValue.fromJson(json))

        /**
         * Plain data as JSON (`JSON.parse(JSON.stringify(v))`): absent object members are dropped, an absent array item
         * is null. Elements, plans and bindings are summarized by [Canonical], never here.
         */
        fun of(value: OpenUIValue): Canon = when (value) {
            is OpenUIValue.Bool -> Bool(value.value)
            is OpenUIValue.Num -> Num(value.value)
            is OpenUIValue.Str -> Str(value.value)
            is OpenUIArray -> Arr(value.items.map(::of))
            is OpenUIObject -> Obj(value.keys.mapNotNull { k -> value[k]?.takeUnless(::absent)?.let { k to of(it) } }.toMap())
            else -> Null
        }

        fun absent(value: OpenUIValue): Boolean = value is OpenUIValue.Null && value.isAbsent
    }
}

/** One library and its runner: the canonical result of a program case, and the case's differences from expected. */
internal class Canonical(spec: String, functions: Map<String, OpenUIFunctionImpl> = emptyMap()) {
    val library: Library = Library.fromJson(spec, functions)

    /** Each custom action's params, in key order (a custom action step's args). */
    private val actionParams: Map<String, List<String>> = run {
        val parsed = OpenUIValue.fromJson(spec) as OpenUIObject
        val actions = ((parsed["schema"] as? OpenUIObject)?.get("actions") as? OpenUIObject) ?: OpenUIObject.Empty
        actions.keys.associateWith { name ->
            (((actions[name] as? OpenUIObject)?.get("params") as? OpenUIObject)?.get("properties") as? OpenUIObject)?.keys.orEmpty()
        }
    }

    /** The README's comparison for one case folder's files; empty when the case passes. */
    fun run(files: Map<String, String>): List<String> {
        val expected = Canon.parse(files["expected.json"] ?: return listOf("no expected.json"))
        files["chunks.json"]?.let { chunks ->
            val pieces = Canon.parse(chunks).list.orEmpty().mapNotNull { it.string }
            val stream = library.stream()
            for (piece in pieces) stream.push(piece)
            return check(expected, stream.finish()).map { "streamed $it" } +
                check(expected, library.parse(pieces.joinToString(""))).map { "batch $it" }
        }
        val input = files["input.oui"] ?: return listOf("no input.oui")
        val patch = files["patch.oui"] ?: return check(expected, library.parse(input))
        val merged = mergeStatements(input, patch)
        return check(expected, library.parse(merged), statements(merged))
    }

    /** The canonical JSON at stream end (README, "How the tree is summarized"). */
    fun evaluate(result: ParseResult): Map<String, Canon> {
        val store = Store()
        store.initialize(result.stateDeclarations, OpenUIObject.Empty)
        val runtime = ArrayList<OpenUIError>()
        // At stream end no fetch has returned: a query reads its defaults, a mutation is idle.
        val context = EvaluationContext(state = store.snapshot, reportError = { runtime += it })
        val tree = result.evaluateRoot(context)
        val root = tree?.let { summarize(it, result, context) } ?: Canon.Null
        val errors = result.meta.errors + runtime
        return mapOf(
            "root" to root,
            "errors" to Canon.Arr(errors.map { Canon.Obj(mapOf("code" to Canon.Str(it.code.wire), "statementId" to text(it.statementId))) }),
            "errorObjects" to Canon.Arr(errors.map { e ->
                Canon.Obj(mapOf(
                    "source" to Canon.Str(e.source.wire), "code" to Canon.Str(e.code.wire), "statementId" to text(e.statementId),
                    "component" to text(e.component), "path" to text(e.path?.takeIf { it.isNotEmpty() }),
                ))
            }),
            "unresolved" to Canon.Arr(result.meta.unresolved.map(Canon::Str)),
            "orphans" to Canon.Arr(result.meta.orphaned.map(Canon::Str)),
            "incomplete" to Canon.Bool(result.meta.incomplete),
            "state" to Canon.of(result.stateDeclarations),
        )
    }

    private fun text(s: String?): Canon = s?.let(Canon::Str) ?: Canon.Null

    private fun summarize(value: OpenUIValue, result: ParseResult, context: EvaluationContext): Canon = when (value) {
        is OpenUIElement -> {
            val props = LinkedHashMap<String, Canon>()
            for (key in value.props.keys) {
                val prop = value.props[key] ?: continue
                if (Canon.absent(prop)) continue
                val summary = summarize(prop, result, context)
                if (summary != Canon.Null) props[key] = summary
            }
            Canon.Obj(mapOf("type" to Canon.Str(value.typeName), "props" to Canon.Obj(props)))
        }
        is OpenUIActionPlanValue -> Canon.Obj(mapOf("actions" to Canon.Arr(value.steps.map { summarize(it, result, context) })))
        is ReactiveAssign -> Canon.Obj(mapOf("\$binding" to Canon.Str(value.target)))
        is OpenUIArray -> Canon.Arr(value.items.map { if (Canon.absent(it)) Canon.Null else summarize(it, result, context) })
        // The reference runner summarizes any object with a `steps` list as a plan (`if (Array.isArray(o.steps))`): a data
        // object such as a Blueprint flow (`{id, label, steps}`), which this port keeps as data (fork commit c505212f9),
        // is summarized as lang-core's is, its steps by `summarizeAction`.
        is OpenUIObject -> (value["steps"] as? OpenUIArray)?.let { steps ->
            Canon.Obj(mapOf("actions" to Canon.Arr(steps.items.map { summarizeAction(it as? OpenUIObject ?: OpenUIObject.Empty, result, context) })))
        } ?: Canon.Obj(value.keys.mapNotNull { k ->
            value[k]?.takeUnless(Canon::absent)?.let { k to summarize(it, result, context) }
        }.toMap())
        else -> Canon.of(value)
    }

    /** lang-core's runner `summarizeAction` on a step as plain data (a data object's `steps` item). */
    private fun summarizeAction(s: OpenUIObject, result: ParseResult, context: EvaluationContext): Canon {
        fun action(name: String?, args: List<Canon>) =
            Canon.Obj(listOfNotNull(name?.let { "action" to Canon.Str(it) }, "args" to Canon.Arr(args)).toMap())
        fun plain(key: String) = s[key]?.takeUnless(Canon::absent)?.let { summarize(it, result, context) } ?: Canon.Null
        return when ((s["type"] as? OpenUIValue.Str)?.value) {
            "continue_conversation" -> action("ToAssistant", if (plain("context") == Canon.Null) listOf(plain("message")) else listOf(plain("message"), plain("context")))
            "open_url" -> action("OpenUrl", listOf(plain("url")))
            "reset" -> action("Reset", (plain("targets") as? Canon.Arr)?.items.orEmpty())
            "run" -> action("Run", listOf(plain("statementId")))
            else -> {
                val params = s["params"] as? OpenUIObject ?: OpenUIObject.Empty
                val name = (s["name"] as? OpenUIValue.Str)?.value
                val keys = name?.let { actionParams[it] } ?: params.keys
                action(name, keys.map { k -> params[k]?.let { summarize(it, result, context) } ?: Canon.Null })
            }
        }
    }

    private fun summarize(step: ActionStep, result: ParseResult, context: EvaluationContext): Canon {
        fun action(name: String, args: List<Canon>) = Canon.Obj(mapOf("action" to Canon.Str(name), "args" to Canon.Arr(args)))
        return when (step) {
            is ActionStep.ContinueConversation -> {
                val message = Canon.Str(step.message)
                val ctx = step.context
                if (ctx == null || ctx is OpenUIValue.Null) action("ToAssistant", listOf(message))
                else action("ToAssistant", listOf(message, summarize(ctx, result, EvaluationContext())))
            }
            is ActionStep.OpenUrl -> action("OpenUrl", listOf(Canon.Str(step.url)))
            is ActionStep.SetState -> action("Set", listOf(Canon.Str(step.target), summarize(result.evaluate(step.valueAst, context), result, context)))
            is ActionStep.Reset -> action("Reset", step.targets.map(Canon::Str))
            is ActionStep.Run -> action("Run", listOf(Canon.Str(step.statementId)))
            is ActionStep.Custom -> {
                val keys = actionParams[step.name] ?: step.params.keys
                action(step.name, keys.map { k -> step.params[k]?.let { summarize(it, result, context) } ?: Canon.Null })
            }
            // lang-core summarizes a step it cannot name as `{args: []}` (its name is undefined).
            is ActionStep.Unknown -> Canon.Obj(mapOf("args" to Canon.Arr(emptyList())))
        }
    }

    /** The README's comparison of one result; each difference as text. */
    fun check(expected: Canon, result: ParseResult, statements: List<String>? = null): List<String> {
        val actual = evaluate(result).toMutableMap()
        if (statements != null) actual["statements"] = Canon.Arr(statements.map(Canon::Str))
        val diffs = ArrayList<String>()
        for (key in listOf("root", "errors", "unresolved", "orphans", "incomplete", "state", "statements", "errorObjects")) {
            val want = expected[key]
            if (want == null && key in setOf("state", "statements", "errorObjects")) continue
            val got = actual[key] ?: Canon.Null
            val ok = when (key) {
                "errors" -> {
                    val wanted = want?.list.orEmpty()
                    val gotten = got.list.orEmpty()
                    wanted.size == gotten.size && claims(wanted, gotten)
                }
                "errorObjects" -> claims(want?.list.orEmpty(), got.list.orEmpty())
                "unresolved", "orphans" -> asSet(want ?: Canon.Null) == asSet(got)
                else -> (want ?: Canon.Null) == got
            }
            if (!ok) diffs += "$key: expected ${(want ?: Canon.Null).json()}, got ${got.json()}"
        }
        return diffs
    }

    companion object {
        /** A validation case: each value passes or fails its rules as listed (messages are not compared). */
        fun runValidation(text: String): List<String> {
            val cases = ((OpenUIValue.fromJson(text) as? OpenUIObject)?.get("cases") as? OpenUIArray) ?: return listOf("no cases")
            return cases.items.mapIndexedNotNull { index, item ->
                val o = item as OpenUIObject
                val rules = o["rules"] ?: OpenUIValue.NULL
                val value = o["value"] ?: OpenUIValue.NULL
                val error = validateRules(value, parseStructuredRules(rules))
                val valid = (o["valid"] as? OpenUIValue.Bool)?.value == true
                if ((error == null) == valid) null else "case $index ${rules.toJson()} ${value.toJson()}: got ${error ?: "valid"}"
            }
        }

        /** Statement names of a merged program: each line that starts with `name =` at column 0. */
        fun statements(program: String): List<String> {
            val pattern = Regex("""^(\$?\w+)\s*=(?!=)""")
            return program.split("\n").mapNotNull { pattern.find(it)?.groupValues?.get(1) }
        }

        /**
         * Each expected entry claims its own actual entry that agrees on the keys it lists (missing reads as null);
         * entries listing more keys go first.
         */
        fun claims(expected: List<Canon>, actual: List<Canon>): Boolean {
            val pool = actual.toMutableList()
            for (entry in expected.sortedByDescending { (it as? Canon.Obj)?.members?.size ?: 0 }) {
                val wanted = (entry as? Canon.Obj)?.members ?: return false
                val index = pool.indexOfFirst { got -> wanted.all { (k, v) -> (got[k] ?: Canon.Null) == v } }
                if (index < 0) return false
                pool.removeAt(index)
            }
            return true
        }

        private fun asSet(value: Canon): Canon {
            val items = value.list ?: return value
            return Canon.Arr(items.map { it.json() }.distinct().sorted().map(Canon::Str))
        }

        /** The files of each case folder in [files] (paths `<area>/<case>/<file>`), by case id (`area/case`), sorted. */
        fun cases(files: Map<String, String>): List<Pair<String, Map<String, String>>> {
            val out = LinkedHashMap<String, MutableMap<String, String>>()
            for ((path, text) in files) {
                val parts = path.split("/")
                if (parts.size != 3 || parts[0] == "..") continue
                out.getOrPut("${parts[0]}/${parts[1]}") { linkedMapOf() }[parts[2]] = text
            }
            return out.entries.sortedBy { it.key }.map { it.key to it.value }
        }
    }
}
