package cz.foxikiot.sentinel.watchlink

import com.google.android.gms.wearable.ChannelClient.ChannelCallback.CLOSE_REASON_DISCONNECTED
import com.google.android.gms.wearable.ChannelClient.ChannelCallback.CLOSE_REASON_NORMAL
import com.google.android.gms.wearable.ChannelClient.ChannelCallback.CLOSE_REASON_REMOTE_CLOSE
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TransferTest {
    private fun ended(tell: Transfer.Sending.() -> Unit) = Transfer.Sending().apply(tell).result(20, 20)

    @Test fun `done only when the file has left and the watch has closed the channel`() {
        assertNull(ended { outputClosed(CLOSE_REASON_NORMAL); channelClosed(CLOSE_REASON_REMOTE_CLOSE) })
        assertEquals(Transfer.UNCONFIRMED, ended { outputClosed(CLOSE_REASON_NORMAL) })
        assertEquals("timeout", ended {})
    }

    @Test fun `a broken channel is said by its reason`() {
        assertEquals("disconnected", ended { outputClosed(CLOSE_REASON_DISCONNECTED) })
        assertEquals("closed-by-watch", ended { channelClosed(CLOSE_REASON_REMOTE_CLOSE) })
        assertEquals("disconnected", ended { outputClosed(CLOSE_REASON_NORMAL); channelClosed(CLOSE_REASON_DISCONNECTED) })
    }

    @Test fun `each attempt is announced with why the one before failed`() {
        val told = mutableListOf<Pair<Int, String?>>()
        Transfer.deliver({}, { n, last -> told += n to last }) { if (it == 1) "no-answer" else null }
        assertEquals(listOf(1 to null, 2 to "no-answer"), told)
    }

    @Test fun `only what the watch says after the attempt began confirms it has the file`() {
        fun after(vararg said: Pair<Long, String>): String? {
            var n = 0
            return Transfer.confirm(5, 3, {}) { said[minOf(n++, said.size - 1)] }
        }
        // The application was stopped while it received: it says nothing more, or only what it said before.
        assertEquals("not-confirmed", after(5L to "done"))
        assertEquals("not-confirmed", after(6L to "receiving"))
        assertNull(after(6L to "receiving", 7L to "installing"))
        assertNull(after(7L to "allow"))
        assertNull(after(7L to "failed:signer"))
        assertEquals("watch-transfer", after(7L to "failed:transfer"))
        assertEquals("watch-checksum", after(7L to "failed:checksum"))
    }

    @Test fun `a failure is tried three times, an unconfirmed send is not sent again`() {
        var pauses = 0
        var tries = 0
        assertEquals("disconnected", Transfer.deliver({ pauses++ }) { tries++; "disconnected" })
        assertEquals(3, tries)
        assertEquals(2, pauses)
        assertNull(Transfer.deliver({}) { if (it == 1) "disconnected" else null })
        tries = 0
        assertEquals(Transfer.UNCONFIRMED, Transfer.deliver({}) { tries++; Transfer.UNCONFIRMED })
        assertEquals(1, tries)
    }
}
