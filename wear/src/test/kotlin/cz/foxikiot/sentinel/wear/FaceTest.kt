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
        assertEquals(listOf("Zatím bez údajů", "otevřete Sentinel", "v telefonu"), words(none))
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

    @Test fun `critical notifications stay on the watch face after the last change`() {
        val only = Details(lang = "en", sentinels = listOf(Sentinel("Home", 0, 0, 0, notices = true, received = 2)))
        val (stretches, after) = Face.field(Numbers(lang = "en"), now, zone, only)
        assertTrue(stretches.isEmpty())
        assertEquals(Face.Said("2", State.CRITICAL, null), after)

        val mixed = only.copy(sentinels = only.sentinels + Sentinel("Work", 0, 0, now))
        val (some, last) = Face.field(Numbers(at = now, lang = "en"), now, zone, mixed)
        assertTrue(some.isNotEmpty() && some.all { it.third.text == "2" })
        assertEquals(Face.Said("2", State.CRITICAL, "Home"), last)
    }

    @Test fun `a Sentinel that had critical findings and fell silent does not turn the watch green`() {
        val d = Details(lang = "en", sentinels = listOf(Sentinel("Home", 0, 0, now), Sentinel("Work", 3, 0, now - Face.OLD_AFTER)))
        val n = Numbers(3, 0, now - Face.OLD_AFTER, 0, "en")
        assertEquals(State.OLD, Face.state(n, d, now))
        val lines = Face.tile(n, now, true, zone, d)
        assertEquals(Line("0", 44, Tone.AMBER, bold = true), lines[0])
        assertTrue(lines.none { it.icon == Icon.OK || it.tone == Tone.GREEN })
        assertTrue(lines.any { it.text == "Work: 3 critical, old 13:47" && it.tone == Tone.AMBER })
        // It is said before the ones without findings, which a tile may leave out.
        val more = d.copy(sentinels = listOf(Sentinel("A", 0, 0, 0), Sentinel("B", 0, 0, 0)) + d.sentinels)
        assertEquals("Work: 3 critical, old 13:47", Face.quiet(n, more, now, true, zone)[0].text)
        // Without findings then, nothing changes.
        val calm = d.copy(sentinels = listOf(d.sentinels[0], d.sentinels[1].copy(critical = 0)))
        assertEquals(State.OK, Face.state(n, calm, now))
    }

    @Test fun `Sentinels whose names start the same are told apart and keep their own colour`() {
        val d = Details(lang = "en", sentinels = listOf(Sentinel("Sentinel-Home", 2, 0, now - Face.OLD_AFTER), Sentinel("Sentinel-Shop", 5, 0, now - Face.OLD_AFTER)))
        val lines = Face.quiet(Numbers(at = now), d, now, true, zone)
        assertEquals(listOf(0, 1), lines.map { it.of })
        assertEquals(2, lines.map { it.text.substringBefore(':') }.toSet().size)
        assertEquals(listOf("Home", "Work"), Face.labels(listOf("Home", "Work"), 10))
        assertEquals(listOf("Sent…Home", "Sent…Shop"), Face.labels(listOf("Sentinel-Home", "Sentinel-Shop"), 9))
        assertEquals(listOf("Senti 1", "Senti 2"), Face.labels(listOf("Sentinel", "Sentinel"), 7))
    }
}
