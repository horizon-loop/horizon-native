package com.horizonloop.openui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import com.horizonloop.a2ui.A2uiChild
import com.horizonloop.a2ui.A2uiRenderers
import com.horizonloop.a2ui.A2uiSession
import com.horizonloop.a2ui.HorizonA2ui
import com.horizonloop.a2ui.core.Scope
import com.horizonloop.openui.lang.Library
import com.horizonloop.openui.lang.OpenUIError
import com.horizonloop.openui.lang.OpenUIObject
import com.horizonloop.openui.lang.OpenUIValue

/**
 * HorizonUI as an OpenUI Lang component library on Compose: the web library's 67 components (`openui/library.json` in
 * horizon-ui, root `Column`), drawn by the views the A2UI renderer draws (`com.horizonloop:horizon-compose-a2ui`):
 * Horizon Mobile on Android and iOS, Horizon Desktop on desktop.
 *
 * ```
 * HzTheme {
 *     HorizonOpenUiSurface(reply.text, isStreaming = reply.isStreaming, onAction = { agent.send(it) })
 * }
 * ```
 *
 * The events and state are the web client's (`@horizonloop/a2ui/openui`): a press of an action prop is labelled
 * `<Component>.<prop>`, plus ` <JSON args>` for an item's action (`Tree.onNodeClick {"nodeId":"src"}`); a two-way
 * prop set to a literal is the state field `<statement>.<prop>`; an input's validation rules show their first failing
 * rule once the user has changed the value.
 */
public object HorizonOpenUi {
    /** The library spec as JSON text (`library.json`): what the backend builds the model's system prompt from. */
    public val libraryJson: String get() = OpenUiData.LIBRARY

    /** HorizonUI's library: [libraryJson] as the parser's library. */
    public val library: OpenUiLibrary by lazy { OpenUiLibrary(OpenUiData.LIBRARY) }

    /** The views of this platform's kit (`HorizonA2ui.renderers`): Horizon Mobile on Android and iOS, Horizon Desktop on desktop. */
    public val renderers: A2uiRenderers get() = HorizonA2ui.renderers

    /** What stands in where this platform's kit has no counterpart for a component (`HorizonA2ui.substitutes`). */
    public val substitutes: Map<String, String> get() = HorizonA2ui.substitutes.filterKeys { it in library.componentNames }
}

/**
 * An OpenUI Lang component library from its `LibrarySpec` JSON ([spec], lang-core `library.toSpec()`): the parser's
 * library, and for each component its two-way props (signatures print `$binding<…>`), its action props
 * (`ActionExpression`) and the prop its validation `rules` check.
 */
@Immutable
public class OpenUiLibrary internal constructor(
    /** The spec as given: what the library exports. */
    public val spec: String,
) {
    internal val lang: Library = Library.fromJson(spec)

    /** The root component a program starts with (`root = Column([...])`). */
    public val root: String = lang.rootName.orEmpty()

    /** The component names, in the spec's order. */
    public val componentNames: List<String>

    internal val components: Map<String, ComponentInfo>

    /** The actions the library declares (`schema.actions`): `@Name(...)` calls. */
    private val actionNames: Set<String>

    /** Whether the library declares the action `@[name]`. */
    internal fun declaresAction(name: String): Boolean = name in actionNames

    init {
        val parsed = OpenUIValue.fromJson(spec) as OpenUIObject
        componentNames = (parsed["components"] as? OpenUIObject)?.keys.orEmpty()
        val schema = parsed["schema"] as? OpenUIObject
        val defs = (schema?.get("\$defs") as? OpenUIObject) ?: OpenUIObject.Empty
        actionNames = (schema?.get("actions") as? OpenUIObject)?.keys.orEmpty().toSet()
        components = componentNames.associateWith { name ->
            val properties = ((defs[name] as? OpenUIObject)?.get("properties") as? OpenUIObject) ?: OpenUIObject.Empty
            val props = properties.keys
            val bound = props.filter { lang.isBindable(name, it) }
            val actions = props.filter { p ->
                ((properties[p] as? OpenUIObject)?.get("\$ref") as? OpenUIValue.Str)?.value == "#/\$defs/ActionExpression"
            }.toSet()
            ComponentInfo(name, bound, actions, if ("rules" in props) bound.firstOrNull() else null)
        }
    }
}

/** One component's two-way props, action props and the prop its `rules` check (react: `COMPONENT_META`). */
internal class ComponentInfo(val name: String, val bound: List<String>, val actions: Set<String>, val checked: String?)

/**
 * Draws [session]'s message with [renderers] (by default the platform kit's), inside the host's `HzTheme`. Nothing is
 * drawn until the message has a root.
 */
@Composable
public fun HorizonOpenUiSurface(
    session: OpenUiSession,
    modifier: Modifier = Modifier,
    renderers: A2uiRenderers = HorizonOpenUi.renderers,
) {
    val tree = remember(session, renderers) { OpenUiTree(session, renderers, A2uiSession(catalogs = emptyList())) }
    session.revision
    val root = session.root ?: return
    tree.mount(root)
    tree.Draw(tree.rootScope, A2uiChild(OpenUiTree.ROOT, Scope.Root), modifier)
}

/**
 * Draws one OpenUI Lang message (the model's reply so far: [response]; [isStreaming] until it has ended) with
 * HorizonUI's library. The surface keeps the message's [OpenUiSession] (state, forms, queries, plans) while it stays in
 * the composition; a new [response] that extends the last one is appended, any other replaces it.
 *
 * @param tools what `Query(...)` and `Mutation(...)` call.
 * @param initialState a state saved earlier from [onStateUpdate].
 */
@Composable
public fun HorizonOpenUiSurface(
    response: String,
    isStreaming: Boolean,
    modifier: Modifier = Modifier,
    onAction: (OpenUIActionEvent) -> Unit = {},
    onError: (List<OpenUIError>) -> Unit = {},
    onStateUpdate: (OpenUIStateSnapshot) -> Unit = {},
    tools: OpenUIToolProvider? = null,
    initialState: OpenUIStateSnapshot? = null,
    renderers: A2uiRenderers = HorizonOpenUi.renderers,
) {
    val latestAction = rememberUpdatedState(onAction)
    val latestError = rememberUpdatedState(onError)
    val latestState = rememberUpdatedState(onStateUpdate)
    val scope = rememberCoroutineScope()
    val session = remember {
        OpenUiSession(
            tools = tools,
            initialState = initialState,
            onAction = { latestAction.value(it) },
            onError = { latestError.value(it) },
            onStateUpdate = { latestState.value(it) },
            coroutineContext = scope.coroutineContext,
        ).apply {
            // The first frame shows the message; callbacks and fetches wait until it has committed.
            holding = true
            update(response, isStreaming)
        }
    }
    SideEffect {
        session.tools = tools
        session.update(response, isStreaming)
        session.release()
    }
    DisposableEffect(session) { onDispose { session.deactivate() } }
    HorizonOpenUiSurface(session, modifier, renderers)
}
