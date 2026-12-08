package com.horizonloop.openui.lang

import kotlin.experimental.ExperimentalNativeApi
import kotlin.native.identityHashCode
import platform.Foundation.NSOrderedAscending
import platform.Foundation.NSOrderedDescending
import platform.Foundation.NSString
import platform.Foundation.create
import platform.Foundation.localizedCompare

internal actual open class ControlFlowException actual constructor(message: String?) : RuntimeException(message)

internal actual fun isFatalError(e: Throwable): Boolean = false

@OptIn(ExperimentalNativeApi::class)
internal actual fun identityHash(value: Any?): Int = value.identityHashCode()

/** A key compared by identity. */
private class Identity<K>(val key: K) {
    override fun equals(other: Any?): Boolean = other is Identity<*> && other.key === key

    override fun hashCode(): Int = identityHash(key)
}

internal actual class IdentityHashMap<K, V> actual constructor() : AbstractMutableMap<K, V>() {
    private val map = LinkedHashMap<Identity<K>, V>()

    override val size: Int get() = map.size

    override fun get(key: K): V? = map[Identity(key)]

    override fun containsKey(key: K): Boolean = map.containsKey(Identity(key))

    override fun put(key: K, value: V): V? = map.put(Identity(key), value)

    override fun remove(key: K): V? = map.remove(Identity(key))

    override fun clear() = map.clear()

    override val entries: MutableSet<MutableMap.MutableEntry<K, V>>
        get() = object : AbstractMutableSet<MutableMap.MutableEntry<K, V>>() {
            override val size: Int get() = map.size

            override fun add(element: MutableMap.MutableEntry<K, V>): Boolean =
                throw UnsupportedOperationException("add an entry with put")

            override fun iterator(): MutableIterator<MutableMap.MutableEntry<K, V>> {
                val inner = map.entries.iterator()
                return object : MutableIterator<MutableMap.MutableEntry<K, V>> {
                    override fun hasNext(): Boolean = inner.hasNext()

                    override fun next(): MutableMap.MutableEntry<K, V> {
                        val entry = inner.next()
                        return object : MutableMap.MutableEntry<K, V> {
                            override val key: K get() = entry.key.key
                            override val value: V get() = entry.value
                            override fun setValue(newValue: V): V = entry.setValue(newValue)
                        }
                    }

                    override fun remove() = inner.remove()
                }
            }
        }
}

/** Foundation's `localizedCompare:`, in the current locale (what `localeCompare` does in Safari). */
internal actual class LocaleCompare actual constructor() {
    actual fun compare(a: String, b: String): Int = when (NSString.create(string = a).localizedCompare(b)) {
        NSOrderedAscending -> -1
        NSOrderedDescending -> 1
        else -> 0
    }
}
