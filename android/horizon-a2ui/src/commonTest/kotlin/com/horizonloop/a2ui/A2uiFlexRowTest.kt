package com.horizonloop.a2ui

import kotlin.test.Test
import kotlin.test.assertContentEquals

/** [flexShrink]: the widths CSS flex gives `flex: 0 1 auto` items in a row too narrow for their bases. */
class A2uiFlexRowTest {
    @Test fun itemsThatFitKeepTheirBasis() {
        assertContentEquals(intArrayOf(190, 120), flexShrink(intArrayOf(190, 120), intArrayOf(40, 40), 400))
    }

    @Test fun equalBasesShareAnOverflowingRowEqually() {
        assertContentEquals(intArrayOf(150, 150), flexShrink(intArrayOf(190, 190), intArrayOf(0, 0), 300))
    }

    @Test fun overflowIsTakenInProportionToTheBasis() {
        // 100 over: 300 gives 75, 100 gives 25.
        assertContentEquals(intArrayOf(225, 75), flexShrink(intArrayOf(300, 100), intArrayOf(0, 0), 300))
    }

    @Test fun anItemStopsAtItsMinContentAndTheRestShareWhatIsLeft() {
        // Proportionally 225 + 75; the second cannot go under 80, so the first takes the other 220.
        assertContentEquals(intArrayOf(220, 80), flexShrink(intArrayOf(300, 100), intArrayOf(0, 80), 300))
    }
}
