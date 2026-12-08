package com.horizonloop.openui.lang

import java.text.Collator
import java.util.Locale

internal actual open class ControlFlowException actual constructor(message: String?) : RuntimeException(message) {
    override fun fillInStackTrace(): Throwable = this
}

internal actual fun isFatalError(e: Throwable): Boolean = e is VirtualMachineError && e !is StackOverflowError

internal actual fun identityHash(value: Any?): Int = System.identityHashCode(value)

internal actual typealias IdentityHashMap<K, V> = java.util.IdentityHashMap<K, V>

internal actual class LocaleCompare actual constructor() {
    private val collator: Collator = Collator.getInstance(Locale.getDefault()).also {
        it.strength = Collator.TERTIARY
        it.decomposition = Collator.CANONICAL_DECOMPOSITION
    }

    actual fun compare(a: String, b: String): Int {
        val c = collator.compare(a, b)
        return if (c < 0) -1 else if (c > 0) 1 else 0
    }
}
