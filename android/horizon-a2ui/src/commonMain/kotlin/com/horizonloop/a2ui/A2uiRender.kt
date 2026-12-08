@file:OptIn(HzPropsSeam::class)

package com.horizonloop.a2ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import com.horizonloop.a2ui.core.Accessibility
import com.horizonloop.a2ui.core.Resolved
import com.horizonloop.a2ui.core.Scope
import com.horizonloop.a2ui.core.Surface
import com.horizonloop.a2ui.core.asArray
import com.horizonloop.a2ui.core.asObject
import com.horizonloop.a2ui.core.asString
import com.horizonloop.a2ui.core.instanceKey
import com.horizonloop.a2ui.core.isNull
import com.horizonloop.a2ui.core.jsonObjectOf
import com.horizonloop.a2ui.core.jsonOf
import com.horizonloop.a2ui.core.toBool
import com.horizonloop.a2ui.core.toNumber
import com.horizonloop.a2ui.core.toPlain
import com.horizonloop.a2ui.core.toText
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject

// The render layer: HorizonA2uiSurface draws a session's surface by composing one instance per component instance
// (the component id plus `_<index>` per enclosing list template), each drawn by the view registered for its component
// name in an [A2uiRenderers]. A view reads its props through [HzProps] (resolved: bindings, calls and `@checks`
// evaluated), writes user input back through it (two-way bindings), fires its actions through it, and draws its
// children with [HzChild]. Every session change recomposes the surface; views keep their own view state (open tab,
// a modal's open flag) in `remember`, which follows the instance key.

/** A component view: draws one instance from its [HzProps], in this component's [A2uiComponentScope]. */
public typealias A2uiView = @Composable A2uiComponentScope.(props: HzProps, modifier: Modifier) -> Unit

/**
 * The views by component name, and what stands in for a referenced component that has not arrived ([pending], a
 * still placeholder line: progressive rendering) and for one no view knows ([unsupported]).
 */
@Immutable
public class A2uiRenderers(
    public val views: Map<String, A2uiView>,
    public val pending: @Composable (modifier: Modifier) -> Unit,
    public val unsupported: @Composable (component: String, modifier: Modifier) -> Unit,
) {
    public operator fun get(component: String): A2uiView? = views[component]

    /** These renderers with [more] views added (a later view replaces an earlier one of the same name). */
    public operator fun plus(more: Map<String, A2uiView>): A2uiRenderers = A2uiRenderers(views + more, pending, unsupported)
}

/** One child instance: component [id] in the data context [scope] (an item's scope for list templates). */
@Immutable
public class A2uiChild(public val id: String, public val scope: Scope) {
    /** Unique in the surface: the id plus `_<index>` per enclosing template (`row_0`, `cell_2_1`). */
    public val key: String = instanceKey(id, scope)

    override fun equals(other: Any?): Boolean = other is A2uiChild && other.id == id && other.scope == scope
    override fun hashCode(): Int = id.hashCode() * 31 + scope.hashCode()
    override fun toString(): String = key
}

/**
 * The props seam's second source: what lets a renderer other than A2UI's (the OpenUI Lang renderer,
 * `com.horizonloop:horizon-compose-openui`) feed these views through [HzProps] and [A2uiComponentScope]. Opt in to use
 * it; its shape may change in a patch release, the views' API does not.
 */
@RequiresOptIn(message = "The props seam for renderers other than A2UI; its shape may change in a patch release.")
@Retention(AnnotationRetention.BINARY)
@Target(AnnotationTarget.CLASS, AnnotationTarget.CONSTRUCTOR, AnnotationTarget.FUNCTION, AnnotationTarget.PROPERTY)
public annotation class HzPropsSeam

/**
 * Draws the component instances of a tree that does not come from an [A2uiSession]: a child prop holds child ids, as
 * in A2UI, and the host knows what each id stands for.
 */
@HzPropsSeam
public interface HzPropsHost {
    /** The instances a child prop's value stands for: one id, or a list of ids. */
    public fun expand(scope: A2uiComponentScope, list: JsonElement): List<A2uiChild>

    /** [child]'s props without drawing it, or null while it has not arrived. */
    public fun peek(scope: A2uiComponentScope, child: A2uiChild): HzProps?

    /** Every child instance [props] reference (slots, child lists, children in list items). */
    public fun references(props: HzProps): List<A2uiChild>

    /** Draws [child] of [parent] with the view registered for its component. */
    @Composable
    public fun Draw(parent: A2uiComponentScope, child: A2uiChild, modifier: Modifier)
}

/** The writes and actions of one instance a [HzPropsHost] draws (what an A2UI instance sends to its session). */
@HzPropsSeam
public interface HzPropsSource {
    /** What [key] is bound to (a state variable), or null for a literal. */
    public fun binding(key: String): String?

    /** The user's [value] for [key] (two-way props). */
    public fun write(key: String, value: JsonElement)

    /** Runs the action [key] as a user gesture; [item] is the data a view attaches (`nodeId`, `rowId`, ...). */
    public fun perform(key: String, item: Map<String, Any?>)
}

/** The component instance a view draws. */
@Stable
public class A2uiComponentScope internal constructor(
    public val session: A2uiSession,
    public val surfaceId: String,
    /** The component id. */
    public val id: String,
    /** The component name (`Button`, `Tree`, ...). */
    public val component: String,
    /** The data context: relative bindings resolve against `context.path`. */
    public val context: Scope,
    internal val renderers: A2uiRenderers,
    /** The ids from the root down to this instance (cycle and depth guard). */
    internal val ancestors: List<String>,
    /** What draws this instance's children when they do not come from [session]. */
    internal val host: HzPropsHost? = null,
) {
    /**
     * Instance [id] of [component] in a tree [host] draws (the OpenUI renderer's). [session] is not drawn from: views
     * read it only for its `openUrl`.
     */
    @HzPropsSeam
    public constructor(
        session: A2uiSession,
        id: String,
        component: String,
        renderers: A2uiRenderers,
        host: HzPropsHost,
    ) : this(session, "", id, component, Scope.Root, renderers, emptyList(), host)

    /** The instance key (see [A2uiChild.key]). */
    public val key: String = instanceKey(id, context)

    public val surface: Surface? get() = session.surface(surfaceId)

    /** The instances a `ChildList` (ids or a template) or a single component id stands for in this context. */
    public fun expand(list: JsonElement?): List<A2uiChild> {
        if (list == null || list.isNull) return emptyList()
        host?.let { return it.expand(this, list) }
        val surface = surface ?: return emptyList()
        return session.processor.children(surface, list, context).map { (id, scope) -> A2uiChild(id, scope) }
    }

    /** Component [id] in this context (a reference nested in a prop, such as `tabs[i].child`). */
    public fun child(id: String): A2uiChild = A2uiChild(id, context)

    /**
     * What [child] is without drawing it (its component name in `scope.component`, its resolved props), or null
     * while it has not arrived. Not followed: call it from a view, which recomposes on every session change.
     */
    public fun peek(child: A2uiChild): HzProps? {
        host?.let { return it.peek(this, child) }
        val surface = surface ?: return null
        val raw = surface.component(child.id) ?: return null
        val resolved = session.processor.resolve(surface, child.id, child.scope) ?: return null
        val scope = A2uiComponentScope(
            session, surfaceId, child.id, raw["component"].asString.orEmpty(), child.scope, renderers, ancestors + id,
        )
        return HzProps(scope, resolved, raw, null, null)
    }

    /** The first text [child]'s subtree shows (a Button's label from its Text child): `text` or `label` props. */
    public fun label(child: A2uiChild, depth: Int = 0): String? {
        if (depth > 16) return null
        val props = peek(child) ?: return null
        if (props.component == "Text") return props.string("text")?.takeIf { it.isNotEmpty() }
        props.string("label")?.takeIf { it.isNotEmpty() }?.let { return it }
        return props.referencedChildren().firstNotNullOfOrNull { label(it, depth + 1) }
    }

    /** The first `Icon` name [child]'s subtree shows. */
    public fun icon(child: A2uiChild, depth: Int = 0): String? {
        if (depth > 16) return null
        val props = peek(child) ?: return null
        if (props.component == "Icon") return props.string("name")
        return props.referencedChildren().firstNotNullOfOrNull { icon(it, depth + 1) }
    }
}

/**
 * Asks before an action of a component below it runs (a Modal opens on its trigger's action). Return true to
 * consume the action (it is not sent), false to let it run.
 */
public typealias A2uiActionInterceptor = (scope: A2uiComponentScope, key: String) -> Boolean

/** The innermost interceptor around the components being drawn. */
public val LocalA2uiActionInterceptor: androidx.compose.runtime.ProvidableCompositionLocal<A2uiActionInterceptor?> =
    staticCompositionLocalOf { null }

/** Runs [onIntercept] before every action fired by the components in [content] (see [A2uiActionInterceptor]). */
@Composable
public fun ProvideA2uiActionInterceptor(onIntercept: A2uiActionInterceptor, content: @Composable () -> Unit) {
    val outer = LocalA2uiActionInterceptor.current
    val chained: A2uiActionInterceptor = { scope, key -> onIntercept(scope, key) || outer?.invoke(scope, key) == true }
    CompositionLocalProvider(LocalA2uiActionInterceptor provides chained, content = content)
}

/**
 * A component's props, resolved (bindings, function calls and `@checks` evaluated; actions and child references as
 * the agent wrote them), with two-way writes and actions. Literals and bindings read alike; a view that lets the user
 * change a value calls [write] (or [writer]): a bound prop writes its data path, a literal keeps the value as the
 * instance's view state.
 */
@Stable
public class HzProps internal constructor(
    public val scope: A2uiComponentScope,
    /** The resolved instance. */
    public val resolved: Resolved,
    /** The component as the agent sent it. */
    public val raw: JsonObject,
    private val local: MutableMap<String, JsonElement>?,
    private val interceptor: A2uiActionInterceptor?,
    private val source: HzPropsSource? = null,
) {
    /**
     * Props from another renderer (the OpenUI renderer): [resolved] holds the current values and failing checks, [raw]
     * the same props as the views read slots and actions from (child ids, an object for each action), and [source]
     * takes the writes and actions. [interceptor] is the one around the instance ([LocalA2uiActionInterceptor]).
     */
    @HzPropsSeam
    public constructor(
        scope: A2uiComponentScope,
        resolved: Resolved,
        raw: JsonObject,
        source: HzPropsSource,
        interceptor: A2uiActionInterceptor?,
    ) : this(scope, resolved, raw, null, interceptor, source)

    /** The component name. */
    public val component: String get() = scope.component

    /** Whether the payload sets [key] (or the user set an unbound [key]). */
    public operator fun contains(key: String): Boolean =
        (raw[key]?.isNull == false) || (local?.containsKey(key) == true)

    /** The data path [key] is bound to (`{"@path": ...}`), or null for a literal. */
    public fun binding(key: String): String? = source?.binding(key) ?: raw[key].asObject?.get("@path").asString

    /** [key]'s value as JSON (null when absent or null). */
    public fun json(key: String): JsonElement? {
        if (binding(key) == null) local?.get(key)?.let { return it }
        return resolved.props[key]?.takeUnless { it.isNull }
    }

    /** [key]'s value as plain Kotlin: String, Double, Boolean, `List<Any?>`, `Map<String, Any?>` (key order kept). */
    public fun value(key: String): Any? = json(key).toPlain()

    /** [key] as display text (numbers in their shortest form, objects and arrays as JSON); null when absent. */
    public fun string(key: String): String? = json(key)?.let(::toText)

    /** [key] as display text, `""` when absent. */
    public fun text(key: String): String = string(key).orEmpty()

    /** [key] as a number (numbers and numeric strings). */
    public fun number(key: String): Double? = json(key)?.let(::toNumber)

    /** [key] as a boolean (`DynamicBoolean` coercion); null when absent. */
    public fun bool(key: String): Boolean? = json(key)?.let(::toBool)

    /** [key] as a boolean, false when absent. */
    public fun flag(key: String): Boolean = bool(key) ?: false

    /** A string list prop. */
    public fun stringList(key: String): List<String>? = json(key).asArray?.map(::toText)

    /** A list prop (rows, items, files ...): its items as maps or scalars. */
    @Suppress("UNCHECKED_CAST")
    public fun list(key: String): List<Any?> = value(key) as? List<Any?> ?: emptyList()

    /** An object prop as a map (key order kept). */
    @Suppress("UNCHECKED_CAST")
    public fun map(key: String): Map<String, Any?>? = value(key) as? Map<String, Any?>

    /**
     * Writes the user's [value] for [key] now: to the bound data path (two-way binding), or to the instance's view
     * state when [key] is a literal. Values are plain Kotlin or JSON ([jsonOf]).
     */
    public fun write(key: String, value: Any?) {
        val json = jsonOf(value)
        if (source != null) return source.write(key, json)
        val path = binding(key)
        if (path != null) scope.session.write(scope.surfaceId, path, scope.context, json)
        else local?.set(key, json)
    }

    /** [write] for [key] as a function. */
    public fun writer(key: String): (Any?) -> Unit = { value -> write(key, value) }

    /** A component id prop (a slot such as `child`, `actions`, `footer`). */
    public fun child(key: String): String? = raw[key].asString

    /** The instances of a `ChildList` prop (static ids or a data template) or of a single id prop. */
    public fun children(key: String = "children"): List<A2uiChild> = scope.expand(raw[key])

    /** The action [key] as the agent wrote it, or null when the payload sets none (hide the control that fires it). */
    public fun action(key: String): JsonObject? = raw[key].asObject

    public fun hasAction(key: String): Boolean = action(key) != null

    /**
     * Fires the action [key] as a user gesture. [item] is the data the HorizonUI catalog sends in
     * `action.metadata.extensions.horizonui` (`nodeId`, `rowId`, ...).
     */
    public fun perform(key: String, item: Map<String, Any?> = emptyMap()) {
        if (!hasAction(key)) return
        if (interceptor?.invoke(scope, key) == true) return
        if (source != null) return source.perform(key, item)
        val metadata = if (item.isEmpty()) null
        else jsonObjectOf("extensions" to jsonObjectOf("horizonui" to jsonOf(item)))
        scope.session.dispatch(scope.surfaceId, scope.id, key, scope.context, metadata)
    }

    /** No `@checks` rule failed with severity `error` (buttons stay disabled while false). */
    public val valid: Boolean get() = resolved.isValid()

    /** The first failing `@checks` message of severity `error` (shown under fields). */
    public fun error(): String? = resolved.messages().firstOrNull()

    /** Failing `@checks` messages of severity `warning` or `info`. */
    public fun notices(): List<String> = resolved.notices()

    /** The resolved `@accessibility` (the surface applies label, description, live and hidden around the view). */
    public val accessibility: Accessibility get() = resolved.a11y

    /** Every component the raw props reference (slots, child lists, nested `child` ids), expanded. */
    internal fun referencedChildren(): List<A2uiChild> {
        scope.host?.let { return it.references(this) }
        val surface = scope.surface ?: return emptyList()
        val def = scope.session.processor.componentDef(surface, raw) ?: return emptyList()
        return com.horizonloop.a2ui.core.referenceValues(def, raw).flatMap { scope.expand(it) }
    }
}

/**
 * Draws [surfaceId] of [session] with [renderers] (by default the platform kit's: Horizon Mobile on Android and iOS,
 * Horizon Desktop on desktop), inside the host's `HzTheme`. Nothing is drawn until the surface has a `root`.
 */
@Composable
public fun HorizonA2uiSurface(
    session: A2uiSession,
    surfaceId: String,
    modifier: Modifier = Modifier,
    renderers: A2uiRenderers = HorizonA2ui.renderers,
) {
    val uriHandler = LocalUriHandler.current
    SideEffect { session.platformOpenUrl = { uriHandler.openUri(it) } }
    session.revision
    val surface = session.surface(surfaceId) ?: return
    if (!surface.hasRoot()) return
    val root = remember(surfaceId) {
        A2uiComponentScope(session, surfaceId, "", "", Scope.Root, renderers, emptyList())
    }
    A2uiInstance(root, A2uiChild("root", Scope.Root), modifier, renderers)
    SideEffect { session.flushIfNeeded() }
}

/** Draws the component with [id] (a slot prop) in this component's data context. */
@Composable
public fun A2uiComponentScope.HzChild(id: String, modifier: Modifier = Modifier) {
    A2uiInstance(this, child(id), modifier, renderers)
}

/** Draws a child instance (from [HzProps.children]). */
@Composable
public fun A2uiComponentScope.HzChild(child: A2uiChild, modifier: Modifier = Modifier) {
    A2uiInstance(this, child, modifier, renderers)
}

@Composable
private fun A2uiInstance(parent: A2uiComponentScope, child: A2uiChild, modifier: Modifier, renderers: A2uiRenderers) {
    parent.host?.let { host ->
        host.Draw(parent, child, modifier)
        return
    }
    val session = parent.session
    session.revision
    val surface = session.surface(parent.surfaceId) ?: return
    val raw = surface.component(child.id)
    val ancestors = if (parent.id.isEmpty()) emptyList() else parent.ancestors + parent.id
    // A component not sent yet, a cycle or runaway depth draws the still placeholder instead of recursing.
    if (raw == null || child.id in ancestors || ancestors.size > session.processor.validation().maxDepth) {
        key(child.key) { renderers.pending(modifier) }
        return
    }
    val component = raw["component"].asString.orEmpty()
    val resolved = session.processor.resolve(surface, child.id, child.scope) ?: return
    key(child.key, component) {
        val scope = remember(session, parent.surfaceId, child, component, renderers, ancestors) {
            A2uiComponentScope(session, parent.surfaceId, child.id, component, child.scope, renderers, ancestors)
        }
        val local = remember { mutableStateMapOf<String, JsonElement>() }
        val props = HzProps(scope, resolved, raw, local, LocalA2uiActionInterceptor.current)
        val view = renderers[component]
        val m = modifier.a2uiAccessibility(resolved.a11y)
        if (view == null) renderers.unsupported(component, m) else view(scope, props, m)
        SideEffect { session.flushIfNeeded() }
    }
}

/** The resolved `@accessibility` as semantics: label (and description) read out, live region, hidden. */
public fun Modifier.a2uiAccessibility(accessibility: Accessibility): Modifier {
    if (accessibility.hidden) return clearAndSetSemantics {}
    val label = accessibility.label
    val description = accessibility.description
    val live = accessibility.live
    if (label == null && description == null && (live == null || live == "off")) return this
    return semantics {
        val text = listOfNotNull(label, description).joinToString(". ")
        if (text.isNotEmpty()) contentDescription = text
        when (live) {
            "polite" -> liveRegion = LiveRegionMode.Polite
            "assertive" -> liveRegion = LiveRegionMode.Assertive
        }
    }
}
