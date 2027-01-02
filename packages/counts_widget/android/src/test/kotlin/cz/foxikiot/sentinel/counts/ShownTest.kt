package cz.foxikiot.sentinel.counts

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

class ShownTest {
    private val minute = 60_000L

    @Test fun oldIncompleteAndNoData() {
        assertNull(shown(0, 3, 1, false, 100))
        assertEquals(Shown("2", "0", old = false, alarm = true), shown(1, 2, 0, false, 1 + 45 * minute))
        assertEquals(Shown("2", "0", old = true, alarm = false), shown(1, 2, 0, false, 2 + 45 * minute))
        assertEquals(Shown("2+", "?", old = false, alarm = true), shown(1, 2, 0, true, 2))
        assertEquals(Shown("?", "1+", old = false, alarm = false), shown(1, 0, 1, true, 2))
    }

    @Test fun nothingIsCollectedForAWatchThatIsNotThere() {
        assertFalse(watchWanted(build = true, paired = false))
        assertFalse(watchWanted(build = false, paired = true))
    }
}
