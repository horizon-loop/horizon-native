package com.horizonloop.openui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import com.horizonloop.a2ui.A2uiActionInterceptor
import com.horizonloop.a2ui.A2uiChild
import com.horizonloop.a2ui.A2uiComponentScope
import com.horizonloop.a2ui.A2uiRenderers
import com.horizonloop.a2ui.A2uiSession
import com.horizonloop.a2ui.HzProps
import com.horizonloop.a2ui.HzPropsHost
import com.horizonloop.a2ui.HzPropsSource
import com.horizonloop.a2ui.LocalA2uiActionInterceptor
import com.horizonloop.a2ui.core.Resolved
import com.horizonloop.a2ui.core.Scope
import com.horizonloop.a2ui.core.jsonOf
import com.horizonloop.openui.lang.OpenUIActionPlanValue
import com.horizonloop.openui.lang.OpenUIArray
import com.horizonloop.openui.lang.OpenUIElement
import com.horizonloop.openui.lang.OpenUIObject
import com.horizonloop.openui.lang.OpenUIValue
import com.horizonloop.openui.lang.ReactiveAssign
import com.horizonloop.openui.runtime.hasActiveRules
import com.horizonloop.openui.runtime.validateFieldRules
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

// The OpenUI renderer's side of the views' props seam (HzProps): an evaluated OpenUI element read as the A2UI views read
// an A2UI instance. It does what the web's `packages/a2ui/src/openui.tsx` does for its views, so a host sees the same
// events and state from both clients:
//
// - every element in the props (a child slot, a list of children, a child in a list item: `tabs[i].child`,
//   `items[i].content`) stands as a child id, its path from the root (`root/children.0/tabs.1.child`), which the views
//   draw with HzChild as they draw an A2UI child id;
// - two-way props are state fields named `<statementId ?: Component>.<prop>` (react-lang `useStateField`): a bound
//   `$variable` is read and written, a literal is the field's first value;
// - an action prop runs with the label `<Component>.<prop>`, plus ` <JSON args>` when the view attaches item data;
// - validation rules check the component's first two-way prop: the first failing rule shows once the user has changed
//   the value (HorizonUI's library has no form);
// - any other prop a view writes (an open flag, an expanded item) is the instance's own view state, as in A2UI.

/** What draws one message's elements through HzProps: the child ids of the last evaluation and their elements. */
internal class OpenUiTree(
    private val session: OpenUiSession,
    private val renderers: A2uiRenderers,
    private val a2ui: A2uiSession,
) : HzPropsHost {
    private val elements = HashMap<String, OpenUIElement>()
    private val childrenOf = HashMap<String, List<String>>()

    /** The scope the root is drawn in. */
    val rootScope: A2uiComponentScope = A2uiComponentScope(a2ui, "", "", renderers, this)

    fun mount(root: OpenUIElement) {
        elements[ROOT] = root
    }

    override fun expand(scope: A2uiComponentScope, list: JsonElement): List<A2uiChild> = when (list) {
        is JsonPrimitive -> if (list.isString && list.content in elements) listOf(A2uiChild(list.content, Scope.Root)) else emptyList()
        is JsonArray -> list.flatMap { expand(scope, it) }
        else -> emptyList()
    }

    override fun peek(scope: A2uiComponentScope, child: A2uiChild): HzProps? {
        val element = elements[child.id] ?: return null
        return props(scopeOf(child.id, element), element, emptyMap(), null, null)
    }

    override fun references(props: HzProps): List<A2uiChild> =
        childrenOf[props.scope.id].orEmpty().map { A2uiChild(it, Scope.Root) }

    @Composable
    override fun Draw(parent: A2uiComponentScope, child: A2uiChild, modifier: Modifier) {
        session.revision
        val element = elements[child.id] ?: return
        key(child.id, element.typeName) {
            val scope = remember(child.id, element.typeName) { scopeOf(child.id, element) }
            val local = remember { mutableStateMapOf<String, JsonElement>() }
            val props = props(scope, element, local, local, LocalA2uiActionInterceptor.current)
            val view = renderers[element.typeName]
            if (view == null) renderers.unsupported(element.typeName, modifier) else view(scope, props, modifier)
        }
    }

    private fun scopeOf(id: String, element: OpenUIElement) = A2uiComponentScope(a2ui, id, element.typeName, renderers, this)

    /**
     * [element]'s props as the views read them: values as JSON, elements as child ids, actions as objects, two-way
     * props from the message's state, [local] view state over the rest, the first failing rule as a failed check.
     */
    private fun props(
        scope: A2uiComponentScope,
        element: OpenUIElement,
        local: Map<String, JsonElement>,
        writable: MutableMap<String, JsonElement>?,
        interceptor: A2uiActionInterceptor?,
    ): HzProps {
        val id = scope.id
        val info = session.library.components[element.typeName]
        val kids = ArrayList<String>()
        val out = LinkedHashMap<String, JsonElement>()
        for (key in element.props.keys) {
            val value = element.props[key] ?: continue
            val json = when {
                info != null && key in info.bound -> bound(element, key)?.let { json(it, "$id/$key", kids) }
                (info != null && key in info.actions && value !is OpenUIValue.Null) || isAction(value) -> ACTION
                else -> local[key] ?: json(value, "$id/$key", kids)
            } ?: continue
            out[key] = json
        }
        // A two-way prop the model left out still reads what the user set (react-lang useStateField(name, undefined)).
        for (key in info?.bound.orEmpty()) if (key !in out) bound(element, key)?.let { json(it, "$id/$key", kids) }?.let { out[key] = it }
        for ((key, value) in local) if (key !in out && info?.bound?.contains(key) != true) out[key] = value
        childrenOf[id] = kids
        val error = info?.checked?.let { checked -> validation(element, checked) }
        val checks = error?.let {
            listOf(JsonObject(mapOf("valid" to JsonPrimitive(false), "message" to JsonPrimitive(it), "severity" to JsonPrimitive("error"))))
        }.orEmpty()
        val obj = JsonObject(out)
        return HzProps(scope, Resolved(props = obj, checks = checks), obj, Source(element, info, writable), interceptor)
    }

    private fun field(element: OpenUIElement, prop: String) = "${element.statementId ?: element.typeName}.$prop"

    /** A two-way prop's value (lang-core resolveStateField): its `$variable`, else the field stored under its name, else its literal. */
    private fun bound(element: OpenUIElement, prop: String): OpenUIValue? {
        val raw = element.props[prop]
        if (raw is ReactiveAssign) return session.variable(raw.target)
        return session.fieldValue(null, field(element, prop)) ?: raw
    }

    /** The checked prop's first failing rule, once the user has changed it. */
    private fun validation(element: OpenUIElement, checked: String): String? {
        val rules = element.props["rules"]
        if (!hasActiveRules(rules) || field(element, checked) !in session.touched) return null
        return validateFieldRules(bound(element, checked) ?: OpenUIValue.NULL, rules!!)
    }

    private fun json(value: OpenUIValue, path: String, kids: MutableList<String>): JsonElement? = when (value) {
        is OpenUIValue.Null -> if (value.isAbsent) null else JsonNull
        is OpenUIValue.Bool -> JsonPrimitive(value.value)
        is OpenUIValue.Num -> number(value.value)
        is OpenUIValue.Str -> JsonPrimitive(value.value)
        is OpenUIArray -> JsonArray(value.items.mapIndexed { i, item -> json(item, "$path.$i", kids) ?: JsonNull })
        is OpenUIObject -> JsonObject(LinkedHashMap<String, JsonElement>().also { out ->
            for (k in value.keys) value[k]?.let { json(it, "$path.$k", kids) }?.let { out[k] = it }
        })
        is OpenUIElement -> {
            elements[path] = value
            kids += path
            JsonPrimitive(path)
        }
        is OpenUIActionPlanValue -> ACTION
        is ReactiveAssign -> null
    }

    /** A JSON number as an A2UI message writes it: whole numbers without a fraction. */
    private fun number(d: Double): JsonPrimitive =
        if (d.isFinite() && d == kotlin.math.floor(d) && kotlin.math.abs(d) < 9.007199254740992E15) JsonPrimitive(d.toLong()) else JsonPrimitive(d)

    private fun isAction(value: OpenUIValue): Boolean =
        value is OpenUIActionPlanValue || (value is OpenUIArray && value.items.isNotEmpty() && value.items.all { it is OpenUIActionPlanValue })

    /** One drawn element's writes and actions. */
    private inner class Source(
        private val element: OpenUIElement,
        private val info: ComponentInfo?,
        private val local: MutableMap<String, JsonElement>?,
    ) : HzPropsSource {
        override fun binding(key: String): String? = (element.props[key] as? ReactiveAssign)?.target

        override fun write(key: String, value: JsonElement) {
            if (info == null || key !in info.bound) {
                local?.set(key, value)
                return
            }
            val v = OpenUIValue.fromJson(value.toString())
            val raw = element.props[key]
            if (raw is ReactiveAssign) session.writeBinding(raw, v) else session.writeNamedField(null, field(element, key), v)
            if (key == info.checked) session.touch(field(element, key))
        }

        override fun perform(key: String, item: Map<String, Any?>) {
            val action = element.props[key] ?: return
            // The web's `trigger("<Component>.<prop>" + (args ? " " + JSON.stringify(args) : ""), formName, action)`.
            val label = "${element.typeName}.$key" + if (item.isEmpty()) "" else " " + jsonOf(item).toString()
            session.press(label, action)
        }
    }

    companion object {
        /** The root element's id. */
        const val ROOT: String = "root"

        /** What an action prop reads as (the views only test that one is there). */
        private val ACTION = JsonObject(mapOf("openui" to JsonPrimitive("action")))
    }
}
