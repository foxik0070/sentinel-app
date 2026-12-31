package cz.foxikiot.sentinel

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneOffset

/** Which overdue reminders are left out after a start of the phone. The fields are the ones the library stores. */
class StartReceiverTest {
    private val now = Instant.parse("2026-12-30T12:00:00Z").toEpochMilli()

    private fun plan(tag: String, minutes: Long, channel: String = "home_critical", repeats: Boolean = false) = JSONObject()
        .put("tag", tag).put("channelId", channel).put("timeZoneName", "UTC")
        .put("scheduledDateTime", LocalDateTime.ofEpochSecond(now / 1000 + minutes * 60, 0, ZoneOffset.UTC).toString())
        .apply { if (repeats) put("matchDateTimeComponents", 0) }

    private fun left(vararg plans: JSONObject): Pair<List<Int>, Set<String>>? =
        StartReceiver.overdue(plans.toList(), now)?.let { (gone, tags) -> plans.indices.filter { plans[it] !in gone } to tags }

    @Test fun ofSeveralLateOnesOnlyTheLastStays() {
        assertEquals(listOf(1) to emptySet<String>(), left(plan("a", -50), plan("a", -10)))
    }

    @Test fun moreThanAnHourLateNoneStaysAndTheFindingIsNamed() {
        assertEquals(listOf(2) to setOf("a"), left(plan("a", -200), plan("a", -90), plan("a", 30)))
    }

    @Test fun otherRemindersComeAlways() {
        assertNull(left(plan("own", -500, channel = "reminders"), plan("sum", -500, repeats = true), plan("a", 30)))
    }
}
