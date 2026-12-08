// Common-code replacements for the JVM classes upstream's openui-lang uses (Provenance.kt): identity maps,
// BitSet, BigDecimal number printing, BigInteger radix parsing, java.net.IDN, code points and Unicode identifiers.
package com.horizonloop.openui.lang

import kotlin.math.pow

/** A `RuntimeException` thrown for control flow: on the JVM it fills in no stack trace. */
internal expect open class ControlFlowException(message: String? = null) : RuntimeException

/** An error the evaluator lets through instead of reporting (the JVM's `VirtualMachineError`s but a stack overflow). */
internal expect fun isFatalError(e: Throwable): Boolean

/** `System.identityHashCode`. */
internal expect fun identityHash(value: Any?): Int

/** A key compared by identity. */
private class Identity<K>(val key: K) {
    override fun equals(other: Any?): Boolean = other is Identity<*> && other.key === key

    override fun hashCode(): Int = identityHash(key)
}

/** `java.util.IdentityHashMap`: keys compared with `===`, hashed by [identityHash]. */
internal class IdentityHashMap<K, V> : AbstractMutableMap<K, V>() {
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


/** `Collections.newSetFromMap(IdentityHashMap())`, as far as the merge uses it. */
internal class IdentityHashSet<T> {
    private val map = IdentityHashMap<T, Boolean>()

    fun add(value: T): Boolean = map.put(value, true) == null

    operator fun contains(value: T): Boolean = map.containsKey(value)
}

/** A fixed-size `java.util.BitSet`, as far as RegExp's liveness pass uses it. */
internal class Bits private constructor(private val words: LongArray) {
    constructor(bits: Int) : this(LongArray((bits + 63) / 64))

    val isEmpty: Boolean get() = words.all { it == 0L }

    fun clear() = words.fill(0L)

    fun clear(bit: Int) {
        if (bit / 64 < words.size) words[bit / 64] = words[bit / 64] and (1L shl bit).inv()
    }

    fun set(bit: Int) {
        words[bit / 64] = words[bit / 64] or (1L shl bit)
    }

    fun or(other: Bits) {
        for (i in 0 until minOf(words.size, other.words.size)) words[i] = words[i] or other.words[i]
    }

    fun copy(): Bits = Bits(words.copyOf())

    fun cardinality(): Int = words.sumOf { it.countOneBits() }

    /** The first set bit at or after [from], or -1. */
    fun nextSetBit(from: Int): Int {
        var i = from / 64
        if (i >= words.size) return -1
        var word = words[i] and (-1L shl from)
        while (true) {
            if (word != 0L) return i * 64 + word.countTrailingZeroBits()
            if (++i >= words.size) return -1
            word = words[i]
        }
    }

    // BitSet equality: the same bits set, whatever the sizes.
    override fun equals(other: Any?): Boolean {
        if (other !is Bits) return false
        val n = maxOf(words.size, other.words.size)
        for (i in 0 until n) if (words.getOrElse(i) { 0L } != other.words.getOrElse(i) { 0L }) return false
        return true
    }

    override fun hashCode(): Int {
        var h = 1234L
        for (i in words.indices.reversed()) h = h xor (words[i] * (i + 1))
        return ((h shr 32) xor h).toInt()
    }
}

/** `String.codePointAt`. */
internal fun codePointAt(s: String, i: Int): Int {
    val c = s[i]
    if (c.isHighSurrogate() && i + 1 < s.length && s[i + 1].isLowSurrogate()) {
        return 0x10000 + ((c.code - 0xD800) shl 10) + (s[i + 1].code - 0xDC00)
    }
    return c.code
}

/** `StringBuilder.appendCodePoint`. */
internal fun appendCodePoint(sb: StringBuilder, cp: Int): StringBuilder {
    if (cp < 0x10000) return sb.append(cp.toChar())
    val v = cp - 0x10000
    return sb.append((0xD800 + (v shr 10)).toChar()).append((0xDC00 + (v and 0x3FF)).toChar())
}

/**
 * `Character.isUnicodeIdentifierStart` (ID_Start: letters and letter numbers) by the common Unicode categories. A code
 * point outside the Basic Multilingual Plane has no category in common Kotlin and counts as a letter.
 */
internal fun isUnicodeIdStart(cp: Int): Boolean {
    if (cp >= 0x10000) return true
    return when (cp.toChar().category) {
        CharCategory.UPPERCASE_LETTER, CharCategory.LOWERCASE_LETTER, CharCategory.TITLECASE_LETTER,
        CharCategory.MODIFIER_LETTER, CharCategory.OTHER_LETTER, CharCategory.LETTER_NUMBER -> true
        else -> false
    }
}

/** `Character.isUnicodeIdentifierPart && !isIdentifierIgnorable` (ID_Continue), as [isUnicodeIdStart]. */
internal fun isUnicodeIdPart(cp: Int): Boolean {
    if (isUnicodeIdStart(cp)) return true
    if (cp >= 0x10000) return true
    return when (cp.toChar().category) {
        CharCategory.NON_SPACING_MARK, CharCategory.COMBINING_SPACING_MARK, CharCategory.DECIMAL_DIGIT_NUMBER,
        CharCategory.CONNECTOR_PUNCTUATION -> true
        else -> false
    }
}

/**
 * The exact decimal value of a double (`java.math.BigDecimal(d)`), and the shortest digits that read back as it
 * (ECMA-262 Number::toString), on a small base-10⁹ integer.
 */
internal object ExactDecimal {
    private const val BASE = 1_000_000_000L

    /** Digits of the integer in little-endian base-10⁹ limbs. */
    private class Big(first: Long) {
        var limbs = LongArray(8)
        var size = 1

        init {
            limbs[0] = first % BASE
            if (first >= BASE) { limbs[1] = first / BASE % BASE; size = 2 }
            if (first >= BASE * BASE) { limbs[2] = first / BASE / BASE; size = 3 }
        }

        fun times(factor: Long) {
            var carry = 0L
            for (i in 0 until size) {
                val v = limbs[i] * factor + carry
                limbs[i] = v % BASE
                carry = v / BASE
            }
            while (carry > 0) {
                if (size == limbs.size) limbs = limbs.copyOf(size * 2)
                limbs[size++] = carry % BASE
                carry /= BASE
            }
        }

        override fun toString(): String {
            val sb = StringBuilder(size * 9)
            sb.append(limbs[size - 1])
            for (i in size - 2 downTo 0) {
                val part = limbs[i].toString()
                repeat(9 - part.length) { sb.append('0') }
                sb.append(part)
            }
            return sb.toString()
        }
    }

    /** A positive finite [d] as `(digits, n)`: d = 0.digits × 10ⁿ exactly, digits without leading zeros. */
    fun exact(d: Double): Pair<String, Int> {
        val bits = d.toRawBits()
        val biased = ((bits ushr 52) and 0x7FF).toInt()
        val fraction = bits and ((1L shl 52) - 1)
        var mantissa = if (biased == 0) fraction else fraction or (1L shl 52)
        var exponent = if (biased == 0) -1074 else biased - 1075
        while (mantissa and 1L == 0L && exponent < 0) { mantissa = mantissa shr 1; exponent++ }
        val big = Big(mantissa)
        var scale = 0
        if (exponent >= 0) {
            var left = exponent
            while (left > 0) { val step = minOf(left, 29); big.times(1L shl step); left -= step }
        } else {
            // m × 2^e = m × 5^-e / 10^-e
            var left = -exponent
            while (left > 0) { val step = minOf(left, 13); big.times(5.0.pow(step).toLong()); left -= step }
            scale = -exponent
        }
        val digits = big.toString()
        return digits to digits.length - scale
    }

    /** [digits] rounded half-even to [p] significant digits, as `(digits, n)`. */
    private fun round(digits: String, n: Int, p: Int): Pair<String, Int> {
        if (digits.length <= p) return digits to n
        val next = digits[p]
        val restZero = (p + 1 until digits.length).all { digits[it] == '0' }
        val up = next > '5' || (next == '5' && (!restZero || (digits[p - 1] - '0') % 2 == 1))
        if (!up) return digits.substring(0, p) to n
        val out = digits.substring(0, p).toCharArray()
        var i = p - 1
        while (i >= 0) {
            if (out[i] == '9') { out[i] = '0'; i-- } else { out[i] = out[i] + 1; break }
        }
        return if (i < 0) ("1" + out.concatToString()) to n + 1 else out.concatToString() to n
    }

    /**
     * The fewest significant digits (1 to 17, rounded half-even from the exact value) that read back as [d], trailing
     * zeros dropped: `(digits, n)` with d ≈ 0.digits × 10ⁿ.
     */
    fun shortest(d: Double): Pair<String, Int> {
        val (digits, n) = exact(d)
        var chosen = round(digits, n, 17)
        for (p in 1..17) {
            val r = round(digits, n, p)
            if ("0.${r.first}e${r.second}".toDouble() == d) { chosen = r; break }
        }
        return chosen.first.trimEnd('0').ifEmpty { "0" } to chosen.second
    }

    /**
     * `BigInteger(s.substring(start), radix).toDouble()` for a radix of 2, 8 or 16 (validated digits): rounded half-even
     * to 53 bits.
     */
    fun radixToDouble(s: String, start: Int, radix: Int): Double {
        val per = when (radix) { 2 -> 1; 8 -> 3; else -> 4 }
        val bits = StringBuilder((s.length - start) * per)
        for (i in start until s.length) {
            val v = s[i].digitToInt(radix)
            for (b in per - 1 downTo 0) bits.append(if ((v shr b) and 1 == 1) '1' else '0')
        }
        val first = bits.indexOf('1')
        if (first < 0) return 0.0
        val significant = bits.length - first
        if (significant <= 53) return bits.substring(first).toLong(2).toDouble()
        var mantissa = bits.substring(first, first + 53).toLong(2)
        val half = bits[first + 53] == '1'
        val sticky = (first + 54 until bits.length).any { bits[it] == '1' }
        if (half && (sticky || mantissa and 1L == 1L)) mantissa++
        return mantissa.toDouble() * 2.0.pow(significant - 53)
    }
}

/**
 * `java.net.IDN.toASCII(host, ALLOW_UNASSIGNED)`: each non-ASCII label lowercased and Punycode-encoded as `xn--…`
 * (RFC 3490 / 3492); null where IDN throws (a label longer than 63 characters). Nameprep's NFKC mapping is not applied.
 */
internal object Idna {
    private const val BASE = 36
    private const val TMIN = 1
    private const val TMAX = 26
    private const val SKEW = 38
    private const val DAMP = 700

    fun toAscii(host: String): String? {
        val labels = host.split('.', '\u3002', '\uFF0E', '\uFF61')
        val out = StringBuilder(host.length + 8)
        for ((index, label) in labels.withIndex()) {
            if (index > 0) out.append('.')
            val ascii = if (label.all { it.code < 0x80 }) label else "xn--" + (punycode(label.lowercase()) ?: return null)
            if (ascii.length > 63) return null
            out.append(ascii)
        }
        return out.toString()
    }

    private fun digit(d: Int): Char = if (d < 26) 'a' + d else '0' + (d - 26)

    private fun adapt(deltaArg: Int, points: Int, first: Boolean): Int {
        var delta = if (first) deltaArg / DAMP else deltaArg / 2
        delta += delta / points
        var k = 0
        while (delta > ((BASE - TMIN) * TMAX) / 2) {
            delta /= BASE - TMIN
            k += BASE
        }
        return k + (BASE - TMIN + 1) * delta / (delta + SKEW)
    }

    /** RFC 3492 encoding of [label]'s code points. */
    private fun punycode(label: String): String? {
        val points = ArrayList<Int>(label.length)
        var i = 0
        while (i < label.length) {
            val cp = codePointAt(label, i)
            points.add(cp)
            i += if (cp >= 0x10000) 2 else 1
        }
        val out = StringBuilder()
        for (cp in points) if (cp < 0x80) out.append(cp.toChar())
        val basic = out.length
        var handled = basic
        if (basic > 0) out.append('-')
        var n = 0x80
        var delta = 0L
        var bias = 72
        while (handled < points.size) {
            val m = points.filter { it >= n }.min()
            delta += (m - n).toLong() * (handled + 1)
            if (delta > Int.MAX_VALUE) return null
            n = m
            for (cp in points) {
                if (cp < n) delta++
                if (cp == n) {
                    var q = delta.toInt()
                    var k = BASE
                    while (true) {
                        val t = if (k <= bias) TMIN else if (k >= bias + TMAX) TMAX else k - bias
                        if (q < t) break
                        out.append(digit(t + (q - t) % (BASE - t)))
                        q = (q - t) / (BASE - t)
                        k += BASE
                    }
                    out.append(digit(q))
                    bias = adapt(delta.toInt(), handled + 1, handled == basic)
                    delta = 0
                    handled++
                }
            }
            delta++
            n++
        }
        return out.toString()
    }
}
