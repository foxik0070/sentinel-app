package cz.foxikiot.sentinel.wear

import javax.crypto.KeyGenerator
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PrivacyTest {
    private val sent = """{"names":true,"findings":[["node-1","Disk is full",5,"Home","abc"]],"down":[["node-9",""]],
        "today":[{"s":"","l1":"Novak","l2":"","to":9}],"sentinels":[{"n":"Home","c":1,"f":[["node-1","Disk is full",5,"abc"]],"d":["node-9"],"t":{"l1":"Novak"}}]}"""

    @Test fun namesAndTextsAreTakenOutAndTheRestStays() {
        val bare = Privacy.hidden(sent)!!
        for (never in listOf("node-1", "node-9", "Disk", "Novak")) assertFalse(never, bare.contains(never))
        val d = Details.parse(bare)!!
        assertFalse(d.names)
        assertEquals("Home", d.sentinels.single().name)
        assertEquals("abc", d.findings.single().ref)
        assertNull(Privacy.hidden("nonsense"))
    }

    @Test fun theyExpireOnlyAfterTheChosenTime() {
        val day = 24 * 3_600_000L
        assertTrue(Privacy.expired(1, 24, 1 + day))
        assertFalse(Privacy.expired(1, 24, day))
        assertFalse(Privacy.expired(1, 0, 100 * day))
        assertFalse("nothing has come yet", Privacy.expired(0, 24, day))
    }

    @Test fun keptDetailsAreEncryptedAndOldPlainOnesStillRead() {
        val key = KeyGenerator.getInstance("AES").apply { init(256) }.generateKey()
        val vault = Vault { key }
        val sealed = vault.seal(sent)!!
        assertFalse(sealed.contains("node-1"))
        assertEquals(sent, vault.open(sealed))
        assertEquals("""{"names":true}""", vault.open("""{"names":true}""")) // stored by an older version
        assertNull(vault.open("v1:AAAA"))
        assertNull(Vault { throw IllegalStateException() }.seal(sent))
    }

    /** What a phone and a watch of before this version have stored must still be read, with the careful defaults. */
    @Test fun anOlderPhoneGetsTheDefaults() {
        val d = Details.parse("""{"lang":"cs","vibrate":true,"findings":[["a","b",1,""]]}""")!!
        assertEquals(24, d.wipeHours)
        assertFalse(d.ack || d.own || d.lockOnly)
        assertEquals("", d.findings.single().ref)
    }

    @Test fun theWatchRemindsOfTheOwnDuty() {
        val zone = TimeZone.getTimeZone("UTC")
        val hour = 3_600_000L
        val from = 2 * 24 * hour + 8 * hour
        val d = Details(vibrate = true, next = Own(from, from + hour, "L1"))
        assertEquals(listOf(24 * hour + 19 * hour, from), DutyReminder.times(d, 0, zone))
        assertEquals(listOf(from), DutyReminder.times(d, from - hour, zone))
        assertTrue(DutyReminder.times(d.copy(vibrate = false), 0, zone).isEmpty())
        assertTrue(DutyReminder.still(d, 24 * hour + 19 * hour, zone))
        assertFalse("the duty was moved", DutyReminder.still(d.copy(next = Own(from + 24 * hour, from + 25 * hour, "L1")), from, zone))
    }

    @Test fun theBarOfALongPage() {
        assertNull(Pager.bar(0, 100, 0, 100))
        assertEquals(0f to 0.5f, Pager.bar(0, 100, 0, 200))
        assertEquals(0.5f to 0.5f, Pager.bar(200, 100, 100, 300))
        assertEquals(0.5f to 0.5f, Pager.bar(999, 100, 100, 300))
    }

    @Test fun theGlobeSaysWholeNamesOfCountries() =
        assertEquals("China 4", GlobeView.describe(listOf(Place("CN", 35, 105, 4))) { if (it == "CN") "China" else it })

    @Test fun whatTheWatchAsks() {
        val sent = org.json.JSONObject(String(Ask.message(Ask.ACK, "abc")))
        assertEquals("ack abc", sent.getString("do") + " " + sent.getString("ref"))
        assertEquals("The phone is on it.", Ask.answer("done", false))
        assertEquals("Taken over.", Ask.answer("acked", false))
        for (code in listOf("ack_key", "ack_off", "ack_gone", "ack_net", "ack_denied", "ack_refused", "ack_unknown")) {
            for (cs in listOf(true, false)) assertTrue(code, Ask.answer(code, cs).startsWith(if (cs) "Nep" else "Not "))
        }
        assertTrue(Ask.answer("", true).contains("neběží"))
    }
}
