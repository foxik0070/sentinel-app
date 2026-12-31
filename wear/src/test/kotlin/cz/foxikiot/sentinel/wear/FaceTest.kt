package cz.foxikiot.sentinel.wear

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class FaceTest {
    private val zone = TimeZone.getTimeZone("Europe/Prague")

    private fun at(day: Int, hour: Int, minute: Int) =
        Calendar.getInstance(zone).apply { clear(); set(2026, Calendar.DECEMBER, day, hour, minute) }.timeInMillis

    private val now = at(28, 14, 32)
    private val fresh = Numbers(2, 1, at(28, 14, 29), at(28, 16, 0), "cs")

    private fun words(n: Numbers, t: Long = now) = Face.tile(n, t, true, zone).map { it.text }

    @Test fun `numbers, duty and their time`() {
        assertEquals(listOf("2", "kritické nálezy", "1 stroj offline", "Služba do 16:00", "stav z 14:29"), words(fresh))
        assertEquals(listOf("2", "critical findings", "1 machine offline", "On duty until 16:00", "as of 14:29"), words(fresh.copy(lang = "en")))
        assertEquals("2", Face.complication(fresh, now))
    }

    @Test fun `zero is said with its own shape, large numbers are cut`() {
        val calm = Face.tile(fresh.copy(critical = 0, offline = 0, dutyUntil = 0), now, true, zone)
        assertEquals(listOf("0", "kritických nálezů", "žádný stroj offline", "stav z 14:29"), calm.map { it.text })
        assertEquals(Icon.OK, calm[0].icon)
        assertEquals("999+", words(fresh.copy(critical = 12000))[0])
        assertEquals("999+", Face.complication(fresh.copy(critical = 12000), now))
        assertEquals("5 strojů offline", words(fresh.copy(offline = 5))[2])
        assertEquals("kritický nález", words(fresh.copy(critical = 1))[1])
    }

    @Test fun `old numbers never say that all is well`() {
        val calm = fresh.copy(critical = 0, offline = 0)
        val later = calm.at + Face.OLD_AFTER
        assertFalse(Face.old(calm, later - 1))
        val lines = Face.tile(calm, later, true, zone)
        assertEquals(listOf("–", "Staré údaje", "z 14:29", "tehdy kritické: 0"), lines.map { it.text })
        assertTrue(lines.none { it.icon == Icon.OK || it.tone == Tone.GREEN })
        assertEquals("–", Face.complication(calm, later))
    }

    @Test fun `another day is named`() {
        assertEquals("z 28.12. 14:29", words(fresh, at(29, 8, 0))[2])
        assertEquals("On duty until 29.12. 8:00", words(fresh.copy(dutyUntil = at(29, 8, 0), lang = "en"))[3])
    }

    @Test fun `no data, also after a sign-out`() {
        val none = Numbers(lang = "cs")
        assertEquals(listOf("–", "Žádné údaje", "otevřete Sentinel", "v telefonu"), words(none))
        assertEquals("–", Face.complication(none, now))
        assertEquals(emptyList<Long>(), Face.changes(none, now, zone))
    }

    @Test fun `the duty that has ended is not said`() {
        assertEquals(listOf("2", "kritické nálezy", "1 stroj offline", "stav z 14:29"), words(fresh.copy(dutyUntil = now)))
    }

    @Test fun `the moments at which the tile changes are known in advance`() {
        assertEquals(listOf(fresh.at + Face.OLD_AFTER, fresh.dutyUntil, at(29, 0, 0)), Face.changes(fresh, now, zone))
        assertEquals(listOf(at(29, 0, 0)), Face.changes(fresh.copy(dutyUntil = 0), at(28, 20, 0), zone))
    }

    @Test fun `the tile is built with an entry for each stretch`() {
        val entries = TileLayout.timeline(fresh, fresh.at + 1, true).timelineEntries
        assertEquals(Face.changes(fresh, fresh.at + 1).size + 1, entries.size)
        assertTrue(entries.dropLast(1).all { it.validity != null })
        assertEquals(null, entries.last().validity)
    }
}
