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
