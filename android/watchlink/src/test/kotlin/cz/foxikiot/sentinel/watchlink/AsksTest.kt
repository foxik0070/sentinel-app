package cz.foxikiot.sentinel.watchlink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AsksTest {
    @Test fun onlyTheKnownRequestsWithAPlainReference() {
        assertEquals(Ask("ack", "0af1"), Asks.parse("""{"do":"ack","ref":"0af1"}""".toByteArray()))
        assertEquals(Ask("refresh", ""), Asks.parse("""{"do":"refresh"}""".toByteArray()))
        for (bad in listOf("""{"do":"delete","ref":"0a"}""", """{"do":"ack","ref":""}""", """{"do":"ack","ref":"a|b"}""", "x"))
            assertNull(bad, Asks.parse(bad.toByteArray()))
    }

    @Test fun takingOverIsNotCalledDoneBeforeTheSentinelAnswers() {
        assertNull(Asks.queued("ack", true))
        assertEquals("done", Asks.queued("refresh", true))
        assertEquals("nobackground", Asks.queued("ack", false))
    }
}
