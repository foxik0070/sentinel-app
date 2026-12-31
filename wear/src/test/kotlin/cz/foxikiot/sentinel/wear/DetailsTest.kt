package cz.foxikiot.sentinel.wear

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class DetailsTest {
    private val zone = TimeZone.getTimeZone("Europe/Prague")

    private fun at(day: Int, hour: Int, minute: Int) =
        Calendar.getInstance(zone).apply { clear(); set(2026, Calendar.DECEMBER, day, hour, minute) }.timeInMillis

    private val now = at(28, 14, 32)
    private val home = Sentinel("Home", 0, 0, at(28, 14, 29))
    private val silent = Sentinel("Work", 0, 0, 0)
    private val stale = Sentinel("Lab", 3, 1, at(28, 9, 0))
    private fun details(vararg s: Sentinel) = Details(lang = "en", order = listOf("offline", "duty", "alert", "numbers", "findings"), sentinels = s.toList())

    private fun tile(d: Details, t: Long = now) = Face.tile(Numbers(), t, true, zone, d)

    @Test fun `never a green all clear over a Sentinel without current numbers`() {
        for (other in listOf(silent, stale)) {
            val d = details(home, other)
            val lines = tile(d)
            assertTrue(lines.toString(), lines.none { it.tone == Tone.GREEN || it.icon == Icon.OK })
            assertTrue(lines.none { it.text == "no machine offline" })
            assertEquals("?", lines[0].text)
            assertEquals("?", Face.complication(Numbers(), now, d))
            val screen = Screen.items(Numbers(), d, now, true, zone)
            assertTrue(screen.none { it.tone == Tone.GREEN || it.text == "none" })
        }
        assertEquals("Work: no data", tile(details(home, silent))[2].text)
        assertEquals("Lab: old, 9:00", tile(details(home, stale))[2].text)
    }

    @Test fun `with all of them current zero is green, one that gets old takes it away`() {
        val d = details(home, home.copy(name = "Lab", at = at(28, 14, 0)))
        assertEquals(Icon.OK, tile(d)[0].icon)
        assertEquals("no machine offline", tile(d)[2].text)
        assertEquals("?", tile(d, at(28, 14, 46))[0].text) // Lab is 46 minutes old, Home is not
        assertTrue(Face.changes(Numbers(), now, zone, d).contains(at(28, 14, 45)))
        assertEquals("–", Face.complication(Numbers(), at(28, 18, 0), d))
    }

    @Test fun `what is known of the current ones stays red, numbers of each are said`() {
        val d = details(home.copy(critical = 2, offline = 1), silent)
        assertEquals("2", tile(d)[0].text)
        assertTrue(tile(d).any { it.text == "1 machine offline" })
        val words = Screen.items(Numbers(), d, now, true, zone).map { it.text }
        assertTrue(words.containsAll(listOf("Work", "no data", "critical 2 · offline 1")))
    }

    @Test fun `no Sentinel with data at all`() {
        assertEquals("No data", tile(details(silent))[1].text)
        assertEquals("–", Face.complication(Numbers(), now, details(silent)))
        assertEquals("Old data", tile(details(stale, silent))[1].text)
    }

    @Test fun `an old phone - details it does not renew are not used, without them the numbers alone`() {
        val numbers = Numbers(critical = 1, at = home.at)
        assertNull(Face.useful(numbers, details(stale)))
        assertEquals("1", Face.tile(numbers, now, true, zone, details(stale))[0].text)
        assertTrue(Screen.items(numbers, null, now, true, zone).any { it.text.contains("2026.12.018") })
    }

    @Test fun `what the phone sends is read, anything else is nothing`() {
        val d = Details.parse("""{"v":1,"lang":"cs","order":["findings","alert"],"sentinels":[{"n":"Home","c":1,"o":2,"at":5}],
            "findings":[["node-1","Disk is full",7,""]],"down":[["node-9",""]],"today":[{"s":"","l1":"Novak","l2":"","to":9}],
            "next":{"from":10,"to":11,"level":"L2"},"alert":{"attacks":5,"bans":2,"places":[["CN",35,105,4]]},
            "vibrate":true,"quiet":[1320,420],"newest":7,"later":"ignored"}""")!!
        assertEquals(Sentinel("Home", 1, 2, 5), d.sentinels.single())
        assertEquals(Place("CN", 35, 105, 4), d.alert!!.places.single())
        assertEquals("Disk is full", d.findings.single().title)
        assertEquals(1320, d.quietFrom)
        assertNull(Details.parse("not json"))
        assertNull(Details.parse(null))
        assertEquals(emptyList<String>(), Details.parse("{}")!!.order)
    }

    @Test fun `the screen in the order of the person, the globe only with places`() {
        val d = details(home).copy(order = listOf("alert", "findings"), findings = listOf(Finding("node-1", "Disk is full", now, "")),
            alert = Attacks(5, 2, listOf(Place("CN", 35, 105, 4))))
        val items = Screen.items(Numbers(), d, now, true, zone)
        assertTrue(items.indexOfFirst { it.text == "Alert" } < items.indexOfFirst { it.text == "Last critical" })
        assertEquals(1, items.count { it.globe })
        assertTrue(items.any { it.text == "Blocked today: 2" })
        assertFalse(Screen.items(Numbers(), d.copy(alert = Attacks(5, -1, emptyList())), now, true, zone).any { it.globe || it.text.startsWith("Blocked") })
    }

    @Test fun `vibration - only news, not the first, not in the quiet hours`() {
        val d = Details(vibrate = true, quietFrom = 22 * 60, quietTo = 7 * 60, newest = now - 1000)
        assertTrue(Buzz.wanted(d, 0, now, zone))
        assertFalse(Buzz.wanted(d, null, now, zone))
        assertFalse(Buzz.wanted(d, d.newest, now, zone))
        assertFalse(Buzz.wanted(d.copy(vibrate = false), 0, now, zone))
        assertFalse(Buzz.wanted(d.copy(newest = now - 3 * 3600_000), 0, now, zone))
        assertTrue(Buzz.quiet(22 * 60, 7 * 60, at(28, 23, 0), zone))
        assertTrue(Buzz.quiet(22 * 60, 7 * 60, at(29, 6, 59), zone))
        assertFalse(Buzz.quiet(22 * 60, 7 * 60, at(29, 7, 0), zone))
        assertFalse(Buzz.quiet(0, 0, now, zone))
    }

    @Test fun `only an own, newer package signed by the own key is installed`() {
        val key = setOf("k")
        assertNull(Update.refusal("app", "app", 2, 1, key, key))
        assertEquals("package", Update.refusal("other", "app", 2, 1, key, key))
        assertEquals("package", Update.refusal(null, "app", 2, 1, key, key))
        assertEquals("signer", Update.refusal("app", "app", 2, 1, setOf("x"), key))
        assertEquals("signer", Update.refusal("app", "app", 2, 1, emptySet(), emptySet()))
        assertEquals("older", Update.refusal("app", "app", 1, 1, key, key))
        val file = kotlin.io.path.createTempFile().toFile()
        assertEquals("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", Update.copy("abc".byteInputStream(), file))
        file.delete()
    }

    @Test fun `the globe shows the near side only`() {
        val globe = Globe(listOf(0f to 0f, 0f to 180f))
        val into = FloatArray(4)
        assertEquals(2, globe.project(0f, 100f, 100f, 50f, into))
        assertEquals(100f, into[0], 0.01f)
        val seen = IntArray(2)
        assertEquals(2, globe.project(180f, 100f, 100f, 50f, into, seen))
        assertEquals(1, seen[0])
    }
}
