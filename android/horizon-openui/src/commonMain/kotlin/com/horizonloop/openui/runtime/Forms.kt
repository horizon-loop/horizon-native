// Ported from upstream kotlin-lang's openui-compose 1.3.0 (runtime/Forms.kt; lang/Provenance.kt): field values and form
// validation. Upstream keeps one Compose state cell per field; here the session's revision is the one signal.
package com.horizonloop.openui.runtime

import com.horizonloop.openui.lang.OpenUIObject
import com.horizonloop.openui.lang.OpenUIValue
import com.horizonloop.openui.lang.Store
import com.horizonloop.openui.lang.parseStructuredRules
import com.horizonloop.openui.lang.validateRules

/**
 * Named field values (react-lang useStateField): an unbound field keeps `{value: x}` under its name, inside its form's
 * entry (`store[form][name]`) or at page level (`store[name]`).
 */
internal object Fields {
    /**
     * react-lang getFieldValue(formName, name): the value stored under [name] in form [form] (or at page level when
     * [form] is null or empty), unwrapped from `{value}`; null when nothing is stored.
     */
    fun readNamed(store: Store, form: String?, name: String): OpenUIValue? {
        val f = form?.takeIf { it.isNotEmpty() }
        val stored = if (f == null) store.get(name) else (store.get(f) as? OpenUIObject)?.get(name)
        return (stored as? OpenUIObject)?.get("value") ?: stored
    }

    /** react-lang setFieldValue: [form]'s entry (or the page) with `{value}` under [name]: (key, value) to store. */
    fun named(store: Store, form: String?, name: String, value: OpenUIValue): Pair<String, OpenUIValue> {
        val wrapped = OpenUIObject.of("value" to value)
        val f = form?.takeIf { it.isNotEmpty() } ?: return name to wrapped
        val old = store.get(f) as? OpenUIObject
        val entries = ArrayList<Pair<String, OpenUIValue>>()
        var replaced = false
        if (old != null) for (k in old.keys) {
            if (k == name) {
                entries.add(k to wrapped)
                replaced = true
            } else entries.add(k to old[k]!!)
        }
        if (!replaced) entries.add(name to wrapped)
        return f to OpenUIObject(entries)
    }
}

/** lang-core validation.ts: validate(value, parseStructuredRules(rules)); null when it passes. */
internal fun validateFieldRules(value: OpenUIValue, rules: OpenUIValue): String? = validateRules(value, parseStructuredRules(rules))

/** Whether [rules] turns any rule on (react-lang: parseStructuredRules(rules).length > 0). */
internal fun hasActiveRules(rules: OpenUIValue?): Boolean = rules != null && parseStructuredRules(rules).isNotEmpty()

/**
 * The form-field index and validation (react-lang useFormValidation): a field registers while it is drawn; validation
 * reads each registered field's name, rules and value at that moment.
 */
internal class Forms(private val changed: () -> Unit) {
    /** A field registered by a drawn component: its [form], [name], [rules] and how to read its raw [value]. */
    class Registration(val form: String, val name: String, val rules: OpenUIValue, val value: () -> OpenUIValue)

    private val registered = LinkedHashMap<Pair<String, String>, Registration>()
    private val errors = HashMap<String, HashMap<String, String>>()

    fun register(r: Registration) {
        registered[r.form to r.name] = r
    }

    fun unregister(form: String, name: String) {
        registered.remove(form to name)
    }

    /** The error shown for field [name] of [form]. Outside a form there is none. */
    fun error(form: String?, name: String): String? = form?.let { errors[it]?.get(name) }

    private fun set(form: String, name: String, message: String?) {
        val map = errors.getOrPut(form) { HashMap() }
        if (map[name] == message) return
        if (message == null) map.remove(name) else map[name] = message
        changed()
    }

    fun clear(form: String?, name: String) {
        if (form != null && errors[form]?.containsKey(name) == true) set(form, name, null)
    }

    /** Validates every registered field of [form] with its raw value; true when all pass. */
    fun validate(form: String): Boolean {
        val next = LinkedHashMap<String, String?>()
        for (r in registered.values) if (r.form == form) next[r.name] = validateFieldRules(r.value(), r.rules)
        for (name in errors[form]?.keys?.toList().orEmpty()) if (next[name] == null) set(form, name, null)
        for ((name, message) in next) set(form, name, message)
        return next.values.all { it == null }
    }

    /** A replaced message starts without validation errors. */
    fun clearAll() {
        if (errors.values.any { it.isNotEmpty() }) changed()
        errors.clear()
    }
}
