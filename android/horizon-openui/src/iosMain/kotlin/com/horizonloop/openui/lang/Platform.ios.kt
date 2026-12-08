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

/** Foundation's `localizedCompare:`, in the current locale (what `localeCompare` does in Safari). */
internal actual class LocaleCompare actual constructor() {
    actual fun compare(a: String, b: String): Int = when (NSString.create(string = a).localizedCompare(b)) {
        NSOrderedAscending -> -1
        NSOrderedDescending -> 1
        else -> 0
    }
}
