package cz.foxikiot.sentinel.wear

import cz.foxikiot.sentinel.wear.Incoming.Reaction
import java.io.File
import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Test

class IncomingTest {
    private val utc = TimeZone.getTimeZone("UTC")
    private val d = Details(vibrate = true, newest = 1000)

    @Test fun aDeletedItemIsNoData() {
        assertEquals(Numbers(), Incoming.numbers(true) { error("a deleted item is not read") })
        assertEquals(Numbers(1, 2, 3), Incoming.numbers(false) { Numbers(1, 2, 3) })
    }

    @Test fun onlyANewFindingVibratesOrNotifies() {
        assertEquals(Reaction.NOTHING, Incoming.react(d, null, 2000, true, utc))
        assertEquals(Reaction.NOTHING, Incoming.react(d, 1000, 2000, true, utc))
        assertEquals(Reaction.VIBRATE, Incoming.react(d, 1, 2000, true, utc))
        assertEquals(Reaction.NOTIFY, Incoming.react(d.copy(own = true), 1, 2000, true, utc))
        assertEquals(Reaction.VIBRATE, Incoming.react(d.copy(own = true), 1, 2000, false, utc))
    }

    /** AP-055: the same file the test of the phone builds from its payload (test/watch_contract_test.dart). */
    @Test fun theContractWithThePhone() {
        val d = Details.parse(File("../test/data/watch_contract.json").readText())!!
        assertEquals(listOf("Home", "Work"), d.sentinels.map { it.name })
        assertEquals(3, d.sentinels[0].critical + d.sentinels[1].critical)
        assertEquals("node-1", d.findings.first().host)
        assertEquals(16, d.findings.first().ref.length)
        assertEquals("L1 Novak", "L1 " + d.today.first().l1)
        assertEquals(10, d.alert!!.attacks)
        assertEquals("CN", d.alert!!.places.single().code)
        assertEquals(listOf("node-9", "node-9"), d.down.map { it.first })
        assertEquals(6, d.wipeHours)
        assertEquals(true, d.ack && d.own && d.lockOnly && d.vibrate && d.apart)
    }
}
