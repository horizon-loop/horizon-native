// What a message hands the app: action events, its state, query state; and the tools its queries and mutations call.
// Ported from upstream kotlin-lang's openui-compose 1.3.0 (OpenUIActionEvent.kt, OpenUIState.kt, OpenUIToolProvider.kt,
// OpenUITools.kt, OpenUIQueryState.kt; lang/Provenance.kt) with the same names, so a later move to upstream's runtime
// stays a rename of the package.
package com.horizonloop.openui

import androidx.compose.runtime.Immutable
import com.horizonloop.openui.lang.OpenUIError
import com.horizonloop.openui.lang.OpenUIErrorCode
import com.horizonloop.openui.lang.OpenUIErrorSource
import com.horizonloop.openui.lang.OpenUIException
import com.horizonloop.openui.lang.OpenUIObject
import com.horizonloop.openui.lang.OpenUIValue

/**
 * What a button, list row or link asks the app to do (lang-core parser/types.ts ActionEvent). Closed: handle it with
 * an exhaustive `when`. A HorizonUI component's press is labelled `<Component>.<prop>` (plus ` <JSON args>` for an
 * item's action, `Tree.onNodeClick {"nodeId":"src"}`), as on the web; a press without a plan sends that label.
 */
public sealed interface OpenUIActionEvent {
    /** `continue_conversation`, `open_url`, or the custom action's name. */
    public val type: String

    /** ActionEvent.params: `{}` or `{context}`, `{url}`, or the custom action's params. */
    public val params: OpenUIValue

    /** The text a chat shows as the user's message. */
    public val humanFriendlyMessage: String

    /** The form the action came from, or null outside a form. */
    public val formName: String?

    /** `{form: {field: {value}}}` when the form has stored a field, else the whole page state, read when the step ran. */
    public val formState: OpenUIStateSnapshot?

    /**
     * `@ToAssistant(message, context)`, a press without an action, or an action object (`{type: "continue_conversation",
     * context}`, react-lang's legacy form, labelled with the press): send [message] as the next user turn.
     */
    public class ContinueConversation(
        public val message: String,
        public val context: OpenUIValue?,
        override val formName: String?,
        override val formState: OpenUIStateSnapshot?,
    ) : OpenUIActionEvent {
        override val type: String get() = "continue_conversation"
        override val params: OpenUIValue
            get() = if (context != null) OpenUIObject.of("context" to context) else OpenUIObject.Empty
        override val humanFriendlyMessage: String get() = message
        override fun toString(): String = "ContinueConversation($message)"
    }

    /**
     * `@OpenUrl(url)`: [url] as written, a character a URL cannot hold percent-encoded (`a b` gives `a%20b`). http and
     * https only. The renderer does not open it: the app does, in onAction (react-lang).
     */
    public class OpenUrl(
        public val url: String,
        override val formName: String?,
        override val formState: OpenUIStateSnapshot?,
        /** "" for `@OpenUrl`; the press's label for an action object (`{type: "open_url", url}`, react-lang's legacy form). */
        override val humanFriendlyMessage: String = "",
    ) : OpenUIActionEvent {
        override val type: String get() = "open_url"
        override val params: OpenUIValue get() = OpenUIObject.of("url" to OpenUIValue.of(url))
        override fun toString(): String = "OpenUrl($url)"
    }

    /** A library action `@Name(params)`, or an action object of a type of its own (`{type: "approve", params}`). */
    public class Custom(
        public val name: String,
        override val params: OpenUIValue,
        override val formName: String?,
        override val formState: OpenUIStateSnapshot?,
        /** "" for a library action; the press's label for an action object of another type (`{type, params}`). */
        override val humanFriendlyMessage: String = "",
    ) : OpenUIActionEvent {
        override val type: String get() = name
        override fun toString(): String = "Custom($name)"
    }
}

/**
 * The state of one message at one moment ([OpenUiSession.state], `onStateUpdate`): `$name` keys hold binding values,
 * other keys hold form state (`{form: {field: {value}}}`) or page-level fields (`{field: {value}}`, a two-way prop set
 * to a literal: `<statement>.<prop>`). [toJson] persists it; pass it back as `initialState`.
 */
@Immutable
public class OpenUIStateSnapshot(public val value: OpenUIObject) {
    /** The keys in store order. */
    public val keys: List<String> get() = value.keys

    /** An own entry. */
    public operator fun get(key: String): OpenUIValue? = value[key]

    public fun toJson(): String = value.toJson()

    override fun equals(other: Any?): Boolean = other is OpenUIStateSnapshot && other.value == value
    override fun hashCode(): Int = value.hashCode()
    override fun toString(): String = value.toString()

    public companion object {
        /** An empty state. */
        public val Empty: OpenUIStateSnapshot = OpenUIStateSnapshot(OpenUIObject.Empty)

        /** From stored JSON. Throws [OpenUIException] (`parse-failed`) on invalid JSON and on JSON that is not an object. */
        public fun fromJson(json: String): OpenUIStateSnapshot = OpenUIStateSnapshot(
            OpenUIValue.fromJson(json) as? OpenUIObject
                ?: throw OpenUIException(OpenUIError(OpenUIErrorSource.Runtime, OpenUIErrorCode.ParseFailed, "The state JSON must be an object")),
        )
    }
}

/**
 * Runs the tools `Query(...)` and `Mutation(...)` call (lang-core queryManager.ts ToolProvider). Called on the
 * session's dispatcher (the main thread by default); suspend for I/O. Throw [OpenUIToolNotFoundException] for an unknown
 * tool (reported as `tool-not-found`); any other exception is reported as `tool-error`: `Query "<tool>" failed: <its
 * message>` (the program reads a mutation's error as that message, so keep secrets out of it).
 */
public fun interface OpenUIToolProvider {
    public suspend fun call(name: String, arguments: OpenUIValue): OpenUIValue
}

/** The provider has no tool called [name]; [available] is shown in the error's hint. */
public class OpenUIToolNotFoundException(public val name: String, public val available: List<String> = emptyList()) :
    Exception("Tool \"$name\" not found")

/** A provider over a map of functions (react-lang Renderer's function-map form). Lookup is by exact key. */
public class OpenUITools(tools: Map<String, suspend (OpenUIValue) -> OpenUIValue>) : OpenUIToolProvider {
    private val tools: Map<String, suspend (OpenUIValue) -> OpenUIValue> = LinkedHashMap(tools)

    /** The tools this provider answers. */
    public val names: Set<String> get() = tools.keys

    override suspend fun call(name: String, arguments: OpenUIValue): OpenUIValue {
        val tool = tools[name] ?: throw OpenUIToolNotFoundException(name, tools.keys.toList())
        return tool(arguments)
    }
}

/** Query state of one message (react-lang `useRendererQuery()`): whether a query is loading, the failed queries, and [retry]. */
@Immutable
public class OpenUIQueryState internal constructor(
    public val isLoading: Boolean,
    public val errors: List<OpenUIError>,
    private val onRetry: () -> Unit,
) {
    /** A failed query is fetching again (react-lang `isRetrying`). */
    public val isRetrying: Boolean get() = errors.isNotEmpty() && isLoading

    /** Fetches the failed queries again (react-lang `retry`); nothing while the message streams. */
    public fun retry(): Unit = onRetry()

    override fun equals(other: Any?): Boolean = other is OpenUIQueryState && other.isLoading == isLoading && other.errors == errors
    override fun hashCode(): Int = isLoading.hashCode() * 31 + errors.hashCode()

    internal companion object {
        val Idle: OpenUIQueryState = OpenUIQueryState(false, emptyList()) {}
    }
}
