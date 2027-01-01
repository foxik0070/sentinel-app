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
    private fun words(d: Details) = tile(d).map { it.text }
    private fun pages(d: Details, n: Numbers = Numbers()) = Screen.pages(n, d, now, true, zone)
    private fun texts(d: Details) = pages(d).flatMap { p -> listOf(p.title) + p.cards.flatMap { c -> c.rows.map { it.text } } }
    private val quietWork = Sentinel("Work", 0, 0, 0, notices = true)
    private val quietLab = Sentinel("Lab", 0, 0, 0, notices = true)
    private val green = { l: List<Line> -> l.any { it.tone == Tone.GREEN && it.text == "0" } }

    /** Whatever says that all is well says of whom, and nothing says only that something is not known. */
    private fun honest(d: Details) {
        val t = words(d)
        if (green(tile(d))) assertEquals("Home", t[2])
        for (x in t + texts(d) + Face.sentinelsTile(Numbers(), now, true, zone, d).map { it.text })
            assertFalse(x, x == "?" || "not known" in x || "not all" in x)
    }

    @Test fun `all live - zero is green and says of whom`() {
        val d = details(home, home.copy(name = "Lab"))
        assertEquals(State.OK, Face.state(Numbers(), d, now))
        assertEquals(listOf("0", "critical findings", "Home · Lab", "no machine offline"), words(d).take(4))
        assertEquals("0", Face.complication(Numbers(), now, d))
        assertNull(Face.complicationTitle(Numbers(), now, d))
        assertTrue(Face.quiet(Numbers(), d, now, true, zone).isEmpty())
        assertEquals("none", Face.findingsTile(Numbers(), now, true, zone, d)[1].text)
    }

    @Test fun `one live and two that only notify - no question mark, a quiet chip each`() {
        val d = details(home, quietWork, quietLab)
        honest(d)
        assertEquals(State.OK, Face.state(Numbers(), d, now))
        assertEquals(listOf("0", "critical findings", "Home", "Work · notifications only", "Lab · notifications only"), words(d).take(5))
        assertEquals("0", Face.complication(Numbers(), now, d))
        assertEquals("Home", Face.complicationTitle(Numbers(), now, d))
        val overview = pages(d).first().cards
        assertEquals(2, overview.count { it.chip && it.rows.single().tone == Tone.GREY })
        assertTrue(pages(d).none { it.kind == Kind.FINDINGS || it.kind == Kind.DUTY })
        assertEquals("Home", pages(d).single { it.kind == Kind.OFFLINE }.cards.single().rows.last().text)
    }

    @Test fun `a critical notification turns everything red`() {
        val d = details(home, quietWork.copy(received = 2), quietLab)
        honest(d)
        assertEquals(State.CRITICAL, Face.state(Numbers(), d, now))
        assertEquals(listOf("2", "critical findings", "Home · Work"), words(d).take(3))
        assertEquals(Tone.RED, tile(d).single { it.text == "Work · 2 critical" }.tone)
        assertEquals("2", Face.complication(Numbers(), now, d))
        // Also with nothing else to count: no number of the others, only theirs.
        val alone = details(quietWork.copy(received = 1), quietLab)
        assertEquals(State.CRITICAL, Face.state(Numbers(), alone, now))
        assertEquals(listOf("1", "critical finding", "Work"), words(alone).take(3))
        assertEquals("Work", Face.complicationTitle(Numbers(), now, alone))
    }

    @Test fun `only notifications and none critical, or nothing at all - neutral, never green`() {
        for (d in listOf(details(quietWork, quietLab), details(silent), details())) {
            val lines = tile(d)
            assertTrue(lines.toString(), lines.none { it.tone == Tone.GREEN || it.icon == Icon.OK })
            assertEquals(State.NONE, Face.state(Numbers(), d, now))
            assertEquals("–", Face.complication(Numbers(), now, d))
            assertTrue(pages(d).none { it.kind == Kind.OFFLINE || it.kind == Kind.FINDINGS })
        }
        assertEquals("Notifications only", words(details(quietWork))[0])
        assertEquals("Nothing here yet", words(details(silent))[0])
        assertEquals("Nothing here yet", words(details())[0])
    }

    @Test fun `old numbers are not counted and turn nothing green`() {
        val d = details(home, stale)
        honest(d)
        assertEquals("0", words(d)[0])
        assertTrue("Lab: 3 critical, old 9:00" in words(d))
        assertEquals("Home", Face.complicationTitle(Numbers(), now, d))
        assertEquals(State.OLD, Face.state(Numbers(), details(stale, silent), now))
        assertEquals("Old data", tile(details(stale, silent))[1].text)
        val both = details(home, home.copy(name = "Lab", at = at(28, 14, 0)))
        assertEquals("Home", tile(both, at(28, 14, 46))[2].text) // Lab is 46 minutes old, Home is not
        assertTrue(Face.changes(Numbers(), now, zone, both).contains(at(28, 14, 45)))
        assertEquals("–", Face.complication(Numbers(), at(28, 18, 0), both))
    }

    @Test fun `switched off on the phone - only the chosen ones are counted, and it is said`() {
        val d = details(home).copy(left = 2)
        assertTrue(texts(d).contains("chosen Sentinels only"))
        for (lines in listOf(tile(d), Face.sentinelsTile(Numbers(), now, true, zone, d), Face.findingsTile(Numbers(), now, true, zone, d)))
            assertTrue(lines.toString(), lines.any { it.text.startsWith("chosen Sentinels only") })
        assertEquals("Home", Face.complicationTitle(Numbers(), now, d))
        assertEquals("Nothing chosen", tile(details().copy(left = 3))[0].text)
    }

    @Test fun `a duty with nothing to show is not there at all`() {
        for (today in listOf(emptyList(), listOf(Today("", "", "", at(28, 20, 0))), listOf(Today("", "Novak", "", at(28, 9, 0))))) {
            val d = details(home).copy(today = today, names = false)
            assertTrue(pages(d).none { it.kind == Kind.DUTY })
            assertTrue(words(d).none { "L1" in it || "uty" in it || "hidden" in it })
            assertEquals("nothing to show", Face.dutyTile(Numbers(), now, true, zone, d)[1].text)
        }
        val d = details(home).copy(today = listOf(Today("", "Novak", "", at(28, 20, 0))))
        assertEquals("L1 Novak", pages(d).single { it.kind == Kind.DUTY }.cards.single().rows.single().text)
        assertTrue("L1 Novak" in words(d))
        assertTrue(pages(details(home).copy(dutyUntil = at(28, 20, 0))).any { it.kind == Kind.DUTY })
    }

    @Test fun `what is known of the current ones stays red, numbers of each are said`() {
        val d = details(home.copy(critical = 2, offline = 1), silent)
        assertEquals("2", tile(d)[0].text)
        assertTrue(tile(d).any { it.text == "1 machine offline" })
        assertTrue(texts(d).containsAll(listOf("Work", "no data", "2 critical · offline 1", "3 min ago")))
    }

    @Test fun `an old phone - details it does not renew are not used, without them the numbers alone`() {
        val numbers = Numbers(critical = 1, at = home.at)
        assertNull(Face.useful(numbers, details(stale)))
        assertEquals("1", Face.tile(numbers, now, true, zone, details(stale))[0].text)
        assertTrue(Screen.pages(numbers, null, now, true, zone).single().cards.any { c -> c.rows.any { "2026.12.018" in it.text } })
    }

    @Test fun `what the phone sends is read, anything else is nothing`() {
        val d = Details.parse("""{"v":1,"lang":"cs","order":["findings","alert"],"sentinels":[{"n":"Home","c":1,"o":2,"at":5},{"n":"Work","c":0,"o":0,"at":0,"q":true,"k":3}],
            "left":1,"findings":[["node-1","Disk is full",7,""]],"down":[["node-9",""]],"today":[{"s":"","l1":"Novak","l2":"","to":9}],
            "next":{"from":10,"to":11,"level":"L2"},"alert":{"attacks":5,"bans":2,"places":[["CN",35,105,4]]},
            "vibrate":true,"quiet":[1320,420],"newest":7,"later":"ignored"}""")!!
        assertEquals(listOf(Sentinel("Home", 1, 2, 5), Sentinel("Work", 0, 0, 0, true, 3)), d.sentinels)
        assertEquals(1, d.left)
        assertEquals(Place("CN", 35, 105, 4), d.alert!!.places.single())
        assertEquals("Disk is full", d.findings.single().title)
        assertEquals(1320, d.quietFrom)
        assertNull(Details.parse("not json"))
        assertNull(Details.parse(null))
        assertEquals(emptyList<String>(), Details.parse("{}")!!.order)
    }

    @Test fun `the pages in the order of the person, the globe only with places`() {
        val d = details(home).copy(order = listOf("alert", "findings"), findings = listOf(Finding("node-1", "Disk is full", now, "")),
            alert = Attacks(5, 2, listOf(Place("CN", 35, 105, 4), Place("RU", 60, 90, 8))))
        assertEquals(listOf(Kind.OVERVIEW, Kind.ALERT, Kind.GLOBE, Kind.COUNTRIES, Kind.FINDINGS), pages(d).map { it.kind })
        assertEquals(listOf("RU" to 1f, "CN" to 0.5f), pages(d).single { it.kind == Kind.COUNTRIES }.cards.single().rows.map { it.text to it.share })
        val none = pages(d.copy(alert = Attacks(5, -1, emptyList())))
        assertTrue(none.none { it.kind == Kind.GLOBE || it.kind == Kind.COUNTRIES })
        assertEquals(1, none.single { it.kind == Kind.ALERT }.cards.size)
    }

    @Test fun `the tile of the attacks says how old it is`() {
        val d = details(home).copy(alert = Attacks(5, 2, listOf(Place("CN", 35, 105, 4))))
        val (top, bottom) = Face.attacksTile(Numbers(), now, true, zone, d)
        assertEquals(listOf("Attacks today: 5", "blocked: 2"), top.map { it.text })
        assertEquals(listOf("CN 4", "as of 14:29"), bottom.map { it.text })
        assertEquals("no data", Face.attacksTile(Numbers(), now, true, zone, details(home)).first[1].text)
    }

    @Test fun `the list comes to rest on a page, a long one scrolls inside itself`() {
        val ranges = listOf(0..0, 450..700, 1150..1150)
        assertEquals(600, Pager.rest(600, 1, ranges, 0))
        assertEquals(450, Pager.rest(128, 1, ranges, 0))
        assertEquals(0, Pager.rest(30, 1, ranges, 56))
        assertEquals(1150, Pager.rest(828, 1, ranges, 0))
        assertEquals(0, Pager.rest(322, -1, ranges, 0))
        assertEquals(700, Pager.rest(1022, -1, ranges, 0))
        assertEquals(1150, Pager.rest(1400, 1, ranges, 0))
        assertEquals(1, Pager.page(600, 450, ranges))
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
    }

    @Test fun `only the announced file is kept, the rest is deleted`() {
        val sum = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" // of "abc"
        val dir = kotlin.io.path.createTempDirectory().toFile()
        val part = java.io.File(dir, "update-1.part")
        val apk = java.io.File(dir, "update.apk")
        fun received(text: String, complete: Boolean) = Update.accept(part.apply { writeText(text) }, apk, sum, complete)
        assertEquals("transfer", received("ab", false))
        assertEquals("checksum", received("abd", true))
        assertEquals(false, part.exists() || apk.exists())
        assertNull(received("abc", false)) // an older phone closes the channel itself: the checksum decides
        assertEquals("abc", apk.readText())
        assertEquals("transfer", Update.accept(part, apk, sum, true))
        dir.deleteRecursively()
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

    private val apart = Details(lang = "en", apart = true, order = listOf("offline", "alert", "numbers", "findings"),
        alert = Attacks(12, 3, listOf(Place("CN", 35, 105, 9), Place("RU", 60, 90, 3))),
        findings = listOf(Finding("web1", "Disk is full", now, "Home")), down = listOf("db2" to "Work"),
        sentinels = listOf(
            home.copy(critical = 1, findings = listOf(Finding("web1", "Disk is full", now, "")), alert = Attacks(7, 2, listOf(Place("CN", 35, 105, 7)))),
            Sentinel("Work", 0, 1, home.at, down = listOf("db2"), alert = Attacks(5, 1, listOf(Place("CN", 35, 105, 2), Place("RU", 60, 90, 3)))),
            Sentinel("Lab", 0, 0, 0, notices = true), Sentinel("New", 0, 0, 0)))

    private fun scopes(d: Details) = Screen.scopes(Numbers(), d, now, true, zone)
    private fun rows(s: Scope) = s.pages.flatMap { p -> p.cards.flatMap { it.rows } }

    @Test fun `all together first, then each Sentinel alone with only its own data`() {
        val views = scopes(apart)
        assertEquals(listOf("All", "Home", "Work", "Lab", "New"), views.map { it.name })
        val (all, home1, work) = views
        assertNull(all.color)
        assertEquals(5, views.drop(1).map { it.color }.plus(Screen.color(4)).distinct().size)
        // Home: its finding, its attacks and countries, nothing of Work.
        assertTrue(rows(home1).any { it.text == "Disk is full" })
        assertTrue(rows(home1).none { "db2" in it.text || it.text == "RU" })
        assertTrue(rows(home1).any { it.text == "7" })
        assertEquals(listOf("CN"), home1.places.map { it.code })
        assertEquals(listOf(listOf(0)), home1.places.map { it.by })
        assertTrue(rows(work).any { it.text == "db2" })
        assertTrue(rows(work).none { it.text == "Disk is full" })
        assertEquals(listOf("CN", "RU"), work.places.map { it.code })
        assertEquals(State.CRITICAL, home1.state)
        assertEquals(State.OK, work.state)
    }

    @Test fun `all together - each country and row in the colour of its Sentinel, with a legend`() {
        val all = scopes(apart)[0]
        assertEquals(listOf(Place("CN", 35, 105, 9, listOf(0, 1)), Place("RU", 60, 90, 3, listOf(1))), all.places)
        val countries = all.pages.single { it.kind == Kind.COUNTRIES }.cards
        assertEquals(listOf(listOf(Screen.color(0), Screen.color(1)), listOf(Screen.color(1))), countries[0].rows.map { it.marks })
        assertEquals(listOf("Home", "Work", "Lab", "New"), countries[1].rows.map { it.text })
        assertEquals(4, all.pages.single { it.kind == Kind.GLOBE }.cards.single().rows.count { !it.globe })
        assertEquals(Screen.color(0), rows(all).single { it.text.endsWith("· Home") }.color)
        assertEquals(Screen.color(1), rows(all).single { it.text == "Work" && it.size == 12 && it.marks.isEmpty() }.color)
    }

    @Test fun `a Sentinel without data says why in one sentence`() {
        val views = scopes(apart)
        assertEquals(listOf("It only sends notifications, the phone has no numbers of it."), rows(views[3]).map { it.text })
        assertEquals(listOf("Nothing has come from it yet, open Sentinel on the phone."), rows(views[4]).map { it.text })
        val told = apart.copy(sentinels = listOf(home, Sentinel("Lab", 0, 0, 0, notices = true, received = 2, findings = listOf(Finding("n1", "Down", now, "")))))
        val lab = scopes(told)[2]
        assertEquals(State.CRITICAL, lab.state)
        assertTrue(rows(lab).any { it.text == "2 critical" } && rows(lab).any { it.text == "Down" })
    }

    @Test fun `one view only with a single Sentinel or a phone that does not send them apart`() {
        assertEquals(listOf("Home"), scopes(apart.copy(sentinels = apart.sentinels.take(1))).map { it.name })
        val old = scopes(apart.copy(apart = false))
        assertEquals(listOf("All"), old.map { it.name })
        assertTrue(rows(old[0]).all { it.color == null && it.marks.isEmpty() })
        assertEquals(listOf(""), Screen.scopes(Numbers(), null, now, true, zone).map { it.name })
    }

    @Test fun `a swipe to the side turns the view, the first and the last stay`() {
        assertEquals(1, Pager.turn(-200f, 10f, 450, 0, 3))
        assertEquals(0, Pager.turn(200f, 10f, 450, 1, 3))
        assertEquals(0, Pager.turn(200f, 10f, 450, 0, 3))
        assertEquals(2, Pager.turn(-200f, 10f, 450, 2, 3))
        assertEquals(1, Pager.turn(-40f, 0f, 450, 1, 3))
        assertEquals(1, Pager.turn(-200f, 180f, 450, 1, 3))
    }

    @Test fun `what the phone sends for each Sentinel is read`() {
        val d = Details.parse("""{"v":2,"sentinels":[{"n":"Home","c":1,"o":0,"at":5,"f":[["node-1","Disk is full",7]],"d":["node-9"],
            "t":{"l1":"Novak","l2":"","to":9},"u":12,"next":{"from":10,"to":11,"level":"L2"},"a":{"attacks":5,"bans":2,"places":[["CN",35,105,4]]}}]}""")!!
        assertTrue(d.apart)
        val s = d.sentinels.single()
        assertEquals("Disk is full", s.findings.single().title)
        assertEquals(listOf("node-9"), s.down)
        assertEquals("Novak", s.today!!.l1)
        assertEquals(12L, s.dutyUntil)
        assertEquals("L2", s.next!!.level)
        assertEquals(Place("CN", 35, 105, 4), s.alert!!.places.single())
        assertFalse(Details.parse("""{"v":1}""")!!.apart)
    }
}

