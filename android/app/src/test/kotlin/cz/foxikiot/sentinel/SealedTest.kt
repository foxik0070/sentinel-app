package cz.foxikiot.sentinel

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

class SealedTest {
    @Test fun onlyTheRightPasswordAndAnUnchangedFileOpen() {
        val file = Sealed.seal("""{"v":1}""", "correct~horse")
        assertFalse(String(file).contains("\"v\""))
        assertEquals("""{"v":1}""", Sealed.open(file, "correct~horse"))
        assertNull(Sealed.open(file, "another~one"))
        assertNull(Sealed.open(file.also { it[it.size - 1] = (it[it.size - 1] + 1).toByte() }, "correct~horse"))
        assertNull(Sealed.open(ByteArray(3), "x"))
    }
}
