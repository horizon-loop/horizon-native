package com.horizonloop.openui

import androidx.compose.runtime.Stable
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.referentialEqualityPolicy
import com.horizonloop.openui.lang.AstNode
import com.horizonloop.openui.lang.EvaluationContext
import com.horizonloop.openui.lang.OpenUIElement
import com.horizonloop.openui.lang.OpenUIError
import com.horizonloop.openui.lang.OpenUIErrorCode
import com.horizonloop.openui.lang.OpenUIErrorSource
import com.horizonloop.openui.lang.OpenUIObject
import com.horizonloop.openui.lang.OpenUIValue
import com.horizonloop.openui.lang.ParseResult
import com.horizonloop.openui.lang.ReactiveAssign
import com.horizonloop.openui.lang.Store
import com.horizonloop.openui.lang.StreamParser
import com.horizonloop.openui.runtime.Actions
import com.horizonloop.openui.runtime.Fields
import com.horizonloop.openui.runtime.Forms
import com.horizonloop.openui.runtime.QueryHost
import com.horizonloop.openui.runtime.QueryManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancelChildren
import kotlin.coroutines.CoroutineContext

/**
 * One OpenUI Lang message's runtime (react-lang useOpenUIState + Renderer): its text, parse, state, forms, queries,
 * actions and errors. [HorizonOpenUiSurface] draws it; keep it where the app keeps the message (an Android ViewModel)
 * so its state, query results and running plans survive configuration changes, or let
 * `HorizonOpenUiSurface(response, isStreaming, ...)` keep one for you.
 *
 * ```
 * val session = remember { OpenUiSession(onAction = { agent.send(it.humanFriendlyMessage) }) }
 * LaunchedEffect(reply) { session.update(reply.text, reply.isStreaming) }
 * HzTheme { HorizonOpenUiSurface(session) }
 * ```
 *
 * Text goes in with [update] (the whole message so far, appended when it extends the last one, replaced otherwise),
 * [append] and [finish]. Every call parses at once (one streaming parse) and evaluates the root against the state;
 * once the stream has ended, queries are fetched through [tools] and errors are reported. Use it on the main thread:
 * it writes Compose snapshot state, and its callbacks run there, after the state they report is written.
 *
 * Ported from upstream kotlin-lang's `OpenUISession` (openui-compose 1.3.0; lang/Provenance.kt): the same text,
 * refresh, state, query and callback order; HorizonUI's views draw the evaluated elements instead of upstream's node
 * tree, and a chunk is parsed when it arrives rather than once per frame.
 *
 * @param library the component library; by default HorizonUI's ([HorizonOpenUi.library]).
 * @param tools what `Query(...)` and `Mutation(...)` call; null: queries read their defaults.
 * @param initialState a state saved earlier ([state], [OpenUIStateSnapshot.toJson]).
 * @param onAction every action event, in order (`@ToAssistant`, `@OpenUrl`, custom actions, presses without a plan).
 * @param onError every error list once the stream has ended (parser, evaluation, query and mutation errors).
 * @param onStateUpdate the state after each user edit or `@Set` / `@Reset`.
 * @param coroutineContext where plans, fetches and polling run (default: the main dispatcher).
 */
@Stable
public class OpenUiSession(
    public val library: OpenUiLibrary = HorizonOpenUi.library,
    tools: OpenUIToolProvider? = null,
    initialState: OpenUIStateSnapshot? = null,
    onAction: (OpenUIActionEvent) -> Unit = {},
    onError: (List<OpenUIError>) -> Unit = {},
    onStateUpdate: (OpenUIStateSnapshot) -> Unit = {},
    coroutineContext: CoroutineContext = Dispatchers.Main,
) {
    // ---- Callbacks: the latest ones, read when they fire. ----
    private var provider: OpenUIToolProvider? = tools
    public var onAction: (OpenUIActionEvent) -> Unit = onAction
    public var onError: (List<OpenUIError>) -> Unit = onError
    public var onStateUpdate: (OpenUIStateSnapshot) -> Unit = onStateUpdate

    internal val scope: CoroutineScope = CoroutineScope(SupervisorJob() + coroutineContext)

    /** Mutation tool calls: never cancelled (a mutation is not undone by leaving). */
    private val mutationScope: CoroutineScope = CoroutineScope(SupervisorJob() + coroutineContext)

    /** Moves when the message is replaced or the session is deactivated: older plans stop. */
    internal var generation: Int = 0
        private set
    private var active = true

    /** False after [deactivate] until [activate]. */
    internal val isActive: Boolean get() = active

    internal val store = Store()
    internal val forms = Forms { changed() }
    internal val actions = Actions(this)
    internal val queries = QueryManager(object : QueryHost {
        override val provider: OpenUIToolProvider? get() = this@OpenUiSession.provider
        override val scope: CoroutineScope get() = this@OpenUiSession.scope
        override val mutationScope: CoroutineScope get() = this@OpenUiSession.mutationScope
        override val minRefreshSeconds: Double get() = MIN_REFRESH_SECONDS
        override val pollingQueries: Int get() = POLLING_QUERIES
        override fun queriesChanged() = requestRefresh()
    })

    // ---- Observed by the surface ----
    private val rootState = mutableStateOf<OpenUIElement?>(null, referentialEqualityPolicy())
    private val streamingState = mutableStateOf(true)
    private val queryState = mutableStateOf(OpenUIQueryState.Idle)
    private val errorsState = mutableStateOf(emptyList<OpenUIError>(), referentialEqualityPolicy())
    private val revisionState = mutableLongStateOf(0L)

    /** The evaluated root element; null before the first statement. Snapshot-observable. */
    public val root: OpenUIElement? get() = rootState.value

    /** True while the message is still streaming (react-lang `isStreaming`); snapshot-observable. */
    public val isStreaming: Boolean get() = streamingState.value

    /** Query loading and failures (react-lang RendererQueryState); snapshot-observable. */
    public val query: OpenUIQueryState get() = queryState.value

    /** The last list passed to onError; snapshot-observable. */
    public val errors: List<OpenUIError> get() = errorsState.value

    /** Bumped on every change of the state, the tree or a form error; reading it follows the session. */
    public val revision: Long get() = revisionState.longValue

    /** The current state (react-lang store snapshot), to persist and pass back as `initialState`; snapshot-observable. */
    public val state: OpenUIStateSnapshot
        get() {
            revisionState.longValue
            return OpenUIStateSnapshot(store.snapshot)
        }

    /**
     * The tool provider. Setting another one (an app switching accounts) drops every cached result and refetches from
     * it.
     */
    public var tools: OpenUIToolProvider?
        get() = provider
        set(value) {
            if (value === provider) return
            provider = value
            queries.reset()
            requestRefresh()
        }

    // ---- Text ----
    private val text = StringBuilder()
    private var ended = false
    private var acceptedBytes = 0
    private var byteLimitHit = false
    private var stream: StreamParser? = null
    internal var result: ParseResult? = null
        private set
    private var lastSource: String? = null
    private var lastStreaming = true

    // ---- State restore (react-lang: $ keys are bindings, the rest is form state) ----
    private var persisted: OpenUIObject = OpenUIObject.Empty
    private var lastDeclarations: OpenUIObject? = null

    init {
        if (initialState != null) {
            val bindings = ArrayList<Pair<String, OpenUIValue>>()
            for (key in initialState.keys) {
                val v = initialState[key] ?: continue
                if (key.startsWith("$")) bindings.add(key to v) else store.set(key, v)
            }
            persisted = OpenUIObject(bindings)
        }
    }

    /** Appends a chunk of the streamed message and parses it. */
    public fun append(delta: String) {
        lastSource = null
        appendText(delta)
    }

    private fun appendText(delta: String) {
        val accepted = accept(delta)
        if (accepted.isEmpty()) return
        ended = false
        transaction {
            if (!streamingState.value) streamingState.value = true
            text.append(accepted)
            parseSafely { stream?.push(accepted) ?: library.lang.stream().also { stream = it }.set(text.toString()) }
            dirty = true
        }
    }

    /** Ends the stream: queries start and errors are reported. */
    public fun finish() {
        if (ended) return
        ended = true
        transaction {
            val s = stream
            // A message that never streamed (a stored one) goes through the stream parser too (react-lang sp.set).
            parseSafely { s?.finish() ?: library.lang.stream().set(text.toString(), complete = true) }
            stream = null
            streamingState.value = false
            dirty = true
        }
    }

    /**
     * The message as a whole: appends when [source] extends the text so far, otherwise replaces it; ends the stream when
     * [isStreaming] is false. A call with the same text and flag does nothing.
     */
    public fun update(source: String, isStreaming: Boolean) {
        if (source == lastSource && isStreaming == lastStreaming) return
        val last = lastSource
        val have = text.length
        val extends = if (last != null) source.startsWith(last) else source.startsWith(text)
        lastSource = source
        lastStreaming = isStreaming
        if (extends) {
            if (source.length > have) appendText(source.substring(have))
            if (!isStreaming) finish()
        } else replace(source, isStreaming)
    }

    /**
     * [source] replaces the text (an edit, or a regenerated message). As in react-lang, the query results carry over;
     * plans of the old text stop at their next step; validation errors are dropped; the state is kept.
     */
    public fun replace(source: String, isStreaming: Boolean = false) {
        lastSource = source
        lastStreaming = isStreaming
        transaction {
            generation++
            forms.clearAll()
            touched.clear()
            text.setLength(0)
            acceptedBytes = 0
            byteLimitHit = false
            text.append(accept(source))
            ended = !isStreaming
            val s = library.lang.stream()
            stream = if (isStreaming) s else null
            parseSafely { s.set(text.toString(), complete = !isStreaming) }
            streamingState.value = isStreaming
            dirty = true
        }
    }

    /** The parser's last exception (react-lang `parse-exception`), until a parse succeeds. */
    private var parseException: OpenUIError? = null

    private fun parseSafely(parse: () -> ParseResult) {
        result = try {
            parse().also { parseException = null }
        } catch (e: Exception) {
            stream = null
            parseException = OpenUIError(
                OpenUIErrorSource.Parser, OpenUIErrorCode.ParseException, "Parser crashed: ${e.message ?: e.toString()}",
                hint = "The response may contain syntax the parser cannot handle",
            )
            null
        }
    }

    /** The last element tree evaluated without an exception. */
    private var lastEvaluated: OpenUIElement? = null

    private fun evaluateSafely(errors: ArrayList<OpenUIError>?, evaluate: () -> OpenUIElement?): OpenUIElement? = try {
        evaluate()
    } catch (e: Exception) {
        errors?.add(OpenUIError(OpenUIErrorSource.Runtime, OpenUIErrorCode.RuntimeError, "Prop evaluation failed: ${e.message ?: e.toString()}"))
        lastEvaluated
    }

    /** The part of [s] within [MESSAGE_BYTES] (UTF-8); past it the message is cut and `size-limit` reported. */
    private fun accept(s: String): String {
        if (byteLimitHit || s.isEmpty()) return ""
        var bytes = acceptedBytes
        var i = 0
        while (i < s.length) {
            val c = s[i]
            val pair = c.isHighSurrogate() && i + 1 < s.length && s[i + 1].isLowSurrogate()
            val n = when {
                c.code < 0x80 -> 1
                c.code < 0x800 -> 2
                pair -> 4
                else -> 3
            }
            if (bytes + n > MESSAGE_BYTES) {
                byteLimitHit = true
                break
            }
            bytes += n
            i += if (pair) 2 else 1
        }
        acceptedBytes = bytes
        return if (i == s.length) s else s.substring(0, i)
    }

    // ---- Lifecycle ----

    /** Stops fetches, plans and timers (the message left the screen); the state and cached results are kept. */
    public fun deactivate() {
        if (!active) return
        active = false
        generation++
        scope.coroutineContext.cancelChildren()
        queries.dispose()
    }

    /** Resumes after [deactivate]: queries are evaluated again. */
    public fun activate() {
        if (active) return
        active = true
        queries.activate()
        requestRefresh()
    }

    /** Fetches the failed queries again (react-lang retryQueries). */
    public fun retryQueries() {
        if (blocked) return
        transaction { queries.invalidate(queries.failedQueryIds().ifEmpty { return@transaction }) }
    }

    // ---- The one refresh path ----

    /** True while the message streams: queries wait and nothing is reported. */
    internal val blocked: Boolean get() = streamingState.value

    private var depth = 0
    private var refreshing = false
    private var dirty = false
    private val callbacks = ArrayList<() -> Unit>()

    /** Queued onError calls: they run after the fetches a refresh starts (react-lang's effect order). */
    private val errorCallbacks = ArrayList<() -> Unit>()
    private var evaluationErrors: List<OpenUIError> = emptyList()
    private var reported: List<OpenUIError>? = null

    /** True while the surface that made the session composes for the first time: callbacks and fetches wait. */
    internal var holding: Boolean = false

    /** The first composition committed: queued callbacks run and fetches start. */
    internal fun release() {
        if (!holding) return
        holding = false
        settle()
    }

    /** Runs [block]; the outermost transaction ends with one refresh if anything changed, then the callbacks. */
    internal fun transaction(block: () -> Unit) {
        depth++
        try {
            block()
        } finally {
            depth--
            if (depth == 0) endTransaction()
        }
    }

    private fun endTransaction() {
        if (dirty && !refreshing) refresh() else runCallbacks()
    }

    /** Something evaluation reads changed: refresh now, or at the end of the current transaction. */
    internal fun requestRefresh() {
        if (refreshing) return
        dirty = true
        if (depth == 0) refresh()
    }

    /** A form error or the touched fields changed: the surface redraws. */
    private fun changed() {
        revisionState.longValue++
    }

    private fun refresh() {
        refreshing = true
        try {
            var rounds = 0
            val bound = 2 + (result?.queryStatements?.size ?: 0)
            while (dirty && rounds++ < bound) {
                dirty = false
                pass()
            }
            dirty = false
            publishErrors()
        } finally {
            refreshing = false
        }
        changed()
        settle()
    }

    /**
     * After a refresh, in react-lang's order: onAction and onStateUpdate, then the fetches the pass asks for start, then
     * onError. What an answer changes is evaluated after that.
     */
    private fun settle() {
        runCallbacks(errors = false)
        if (!holding && active) {
            depth++
            try {
                queries.startPending()
            } finally {
                depth--
            }
        }
        runCallbacks()
        if (dirty && depth == 0 && !refreshing) refresh()
    }

    private fun pass() {
        val r = result
        if (r != null) {
            val declarations = r.stateDeclarations
            if (declarations !== lastDeclarations && declarations != lastDeclarations) {
                if (!blocked && active) {
                    // react-lang initializes the store in an effect after the render: that render (state not yet
                    // declared) is evaluated and its errors published first.
                    val early = ArrayList<OpenUIError>()
                    if (r.hasRoot) evaluateSafely(early) { r.evaluateRoot(context(early)) }
                    val before = store.snapshot
                    store.initialize(declarations, persisted)
                    if (store.snapshot != before) {
                        evaluationErrors = early
                        publishErrors()
                    }
                } else store.initialize(declarations, persisted)
            }
            lastDeclarations = declarations
        }
        val errors = ArrayList<OpenUIError>()
        val used = queries.results()
        val usedMutations = queries.mutationResults()
        val usedRegistered = queries.registered()
        val el = if (r != null && r.hasRoot) evaluateSafely(errors) { r.evaluateRoot(context(errors)) } else null
        lastEvaluated = el
        if (rootState.value !== el) rootState.value = el
        evaluationErrors = errors
        if (!blocked && active) {
            queries.evaluateStatements(r?.queryStatements ?: emptyList(), r) { context(null) }
            val mutationNodes = r?.mutationStatements?.map { it.statementId to r.toMutationNode(it, context(null)).toolName } ?: emptyList()
            queries.registerMutations(mutationNodes)
            if (queries.results() != used || queries.mutationResults() != usedMutations || queries.registered() != usedRegistered) dirty = true
        }
        val q = OpenUIQueryState(queries.isLoading(), queries.errors().filter { it.source == OpenUIErrorSource.Query }, ::retryQueries)
        if (q != queryState.value) queryState.value = q
    }

    /** A fresh evaluation context over the current state and results; errors go to [sink] (or nowhere). */
    internal fun context(sink: ArrayList<OpenUIError>?): EvaluationContext =
        EvaluationContext(evaluationState(), queries.results(), queries.mutationResults(), { sink?.add(it) }, queries.registered())

    private var unwrapped: OpenUIObject? = null
    private var unwrappedFrom: OpenUIObject? = null

    /**
     * The state the evaluator reads (react-lang getState: unwrapFieldValue): a top-level `{value: x}` entry reads as
     * `x`. Copied only when such an entry exists; cached per snapshot.
     */
    private fun evaluationState(): OpenUIObject {
        val snap = store.snapshot
        if (snap === unwrappedFrom) return unwrapped!!
        var copy: ArrayList<Pair<String, OpenUIValue>>? = null
        val keys = snap.keys
        for (i in keys.indices) {
            val v = snap[keys[i]]!!
            val inner = (v as? OpenUIObject)?.get("value")
            if (inner != null && copy == null) {
                copy = ArrayList(keys.size)
                for (j in 0 until i) copy.add(keys[j] to snap[keys[j]]!!)
            }
            copy?.add(keys[i] to (inner ?: v))
        }
        val out = if (copy == null) snap else OpenUIObject(copy)
        unwrapped = out
        unwrappedFrom = snap
        return out
    }

    /**
     * react-lang useOpenUIErrors: nothing while streaming (one `[]` when a list was passed since the last stream
     * began), else every error when the list changes.
     */
    private fun publishErrors() {
        if (streamingState.value) {
            if (reported != null) {
                reported = null
                errorsState.value = emptyList()
                errorCallbacks.add { onError(emptyList()) }
            }
            return
        }
        val list = ArrayList<OpenUIError>()
        val r = result
        parseException?.let(list::add)
        if (text.isNotEmpty() && parseException == null && (r == null || r.meta.statementCount == 0)) {
            list.add(OpenUIError(OpenUIErrorSource.Parser, OpenUIErrorCode.ParseFailed, "Response could not be parsed as valid openui-lang",
                hint = "The entire response must be valid openui-lang code starting with root = ${library.root}(...)"))
        }
        if (r != null) list.addAll(r.meta.errors)
        list.addAll(evaluationErrors)
        if (byteLimitHit) list.add(OpenUIError(OpenUIErrorSource.Runtime, OpenUIErrorCode.SizeLimit,
            "The message is longer than $MESSAGE_BYTES bytes; the rest is not parsed"))
        list.addAll(queries.errors())
        if (list == reported) return
        reported = list
        errorsState.value = list
        errorCallbacks.add { onError(list) }
    }

    /** Runs the queued onAction and onStateUpdate calls, then (with [errors]) the queued onError calls. */
    private fun runCallbacks(errors: Boolean = true) {
        if (holding) return
        // A message that left the screen tells the app nothing more.
        if (!active) {
            callbacks.clear()
            errorCallbacks.clear()
            return
        }
        if (callbacks.isNotEmpty()) {
            val run = ArrayList(callbacks)
            callbacks.clear()
            for (c in run) c()
        }
        if (!errors || errorCallbacks.isEmpty()) return
        val run = ArrayList(errorCallbacks)
        errorCallbacks.clear()
        for (c in run) c()
    }

    // ---- Reads and writes the views make ----

    /** A user or action write (react-lang store.set): one onStateUpdate when it changed the state. */
    internal fun writeState(key: String, value: OpenUIValue, pristine: Boolean = false) {
        transaction {
            if (store.set(key, value, pristine)) {
                // The user's value wins from now on: a later re-initialization no longer restores the saved one over it.
                if (persisted[key] != null) persisted = OpenUIObject(persisted.keys.filter { it != key }.map { it to persisted[it]!! })
                stateChanged()
            }
        }
    }

    private fun stateChanged() {
        dirty = true
        val snapshot = store.snapshot
        callbacks.add { onStateUpdate(OpenUIStateSnapshot(snapshot)) }
    }

    internal fun queueAction(event: OpenUIActionEvent) {
        callbacks.add { onAction(event) }
    }

    /** Evaluates an action's value expression against the current state (lang-core evaluate). */
    internal fun evaluate(ast: AstNode): OpenUIValue = result?.evaluate(ast, context(null)) ?: OpenUIValue.NULL

    internal fun declaredDefault(name: String): OpenUIValue = result?.stateDeclarations?.get(name) ?: OpenUIValue.NULL

    /** A mutation's arguments with the current state; null when the statement is gone. */
    internal fun mutationArgs(statementId: String): OpenUIValue? {
        val r = result ?: return null
        val m = r.mutationStatements.firstOrNull { it.statementId == statementId } ?: return null
        return r.toMutationNode(m, context(null)).args
    }

    /** react-lang getFieldValue: the value stored under [name] in [form] (page level when null), or null. */
    internal fun fieldValue(form: String?, name: String): OpenUIValue? = Fields.readNamed(store, form, name)

    /** A binding's variable as stored (`$name`), or null. */
    internal fun variable(target: String): OpenUIValue? = store.get(target)

    /**
     * A component's write of a named field (react-lang setFieldValue / useStateField without a binding): a user edit,
     * one onStateUpdate when it changed the state, also while streaming.
     */
    internal fun writeNamedField(form: String?, name: String, value: OpenUIValue) {
        if (!active) return
        transaction {
            val (key, entry) = Fields.named(store, form, name, value)
            if (store.set(key, entry)) stateChanged()
        }
    }

    /** lang-core setValue through a binding (react-lang useStateField with `$binding`). */
    internal fun writeBinding(binding: ReactiveAssign, value: OpenUIValue) {
        val r = result ?: return
        if (!active) return
        writeState(binding.target, r.setValue(binding, value, context(null)))
    }

    /** Fields the user has changed since the message arrived (validation shows their first failing rule). */
    internal val touched: MutableSet<String> = HashSet()

    internal fun touch(field: String) {
        if (touched.add(field)) changed()
    }

    /**
     * A press (react-lang triggerAction(label, formName, action)): [action]'s plan runs, or without one [label] goes to
     * the assistant.
     */
    internal fun press(label: String, action: OpenUIValue?, formName: String? = null) {
        actions.press(label, action, formName)
    }

    internal companion object {
        /** UTF-8 bytes of message text parsed; the rest is ignored. */
        const val MESSAGE_BYTES: Int = 1_048_576

        /** The shortest `refreshInterval` a query may poll at, in seconds. */
        const val MIN_REFRESH_SECONDS: Double = 1.0

        /** Queries of one message that poll, in statement order; later ones are fetched without polling. */
        const val POLLING_QUERIES: Int = 20
    }
}
