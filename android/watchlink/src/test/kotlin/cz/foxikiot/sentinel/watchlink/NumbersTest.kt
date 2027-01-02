package cz.foxikiot.sentinel.watchlink

import org.junit.Assert.assertEquals
import org.junit.Test

class NumbersTest {
    private val kept = Kept(critical = 4, offline = 2, at = 100, dutyUntil = 7, lang = "cs")

    @Test fun nothingPreparedOrNotReadableIsTheWidget() {
        for (details in listOf(null, "nonsense")) assertEquals(Numbers(4, 2, 100, 7, "cs"), numbersOf(details, kept))
        assertEquals(Numbers(0, 0, 0, 0, "en"), numbersOf(null, Kept())) // the data were removed
    }

    /** Also with a machine offline: "0 critical" with a time would read as checked on an older watch. */
    @Test fun aMissingSentinelWithoutCriticalFindingsSaysNothing() {
        for (offline in listOf(0, 3)) assertEquals(Numbers(0, 0, 0, 0, "cs"),
            numbersOf("""{"missing":1,"critical":0,"offline":$offline,"at":50,"dutyUntil":0}""", kept))
    }

    @Test fun criticalFindingsAreSaidAlsoWithASentinelMissing() =
        assertEquals(Numbers(2, 1, 50, 9, "cs"), numbersOf("""{"missing":1,"critical":2,"offline":1,"at":50,"dutyUntil":9}""", kept))

    @Test fun allPresentAreTheChosenOnes() =
        assertEquals(Numbers(0, 1, 50, 0, "cs"), numbersOf("""{"missing":0,"critical":0,"offline":1,"at":50,"dutyUntil":0}""", kept))
}
