package org.sentinel.lock_screen

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AlarmTest {
    @Test fun onlyALockedScreenIsDismissedFirst() {
        assertTrue(mustUnlock(34, true))
        assertFalse(mustUnlock(34, false))
        assertFalse(mustUnlock(25, true))
    }
}
