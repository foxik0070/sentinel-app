package cz.foxikiot.sentinel.watchlink

import com.google.android.gms.wearable.ChannelClient.ChannelCallback
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * How the hand-over of a package to a watch ends. The words are said in the log and on the screen "Watch", so they are
 * written here and never taken from the name of a class, which the release build renames.
 */
object Transfer {
    /** The phone has sent everything, but the watch has not closed the channel: it may still be reading. */
    const val UNCONFIRMED = "unconfirmed"
    private const val TRIES = 3

    fun reason(closed: Int): String = when (closed) {
        ChannelCallback.CLOSE_REASON_DISCONNECTED -> "disconnected"
        ChannelCallback.CLOSE_REASON_REMOTE_CLOSE -> "closed-by-watch"
        ChannelCallback.CLOSE_REASON_LOCAL_CLOSE -> "closed-by-phone"
        ChannelCallback.CLOSE_REASON_CONNECTION_TIMEOUT -> "connection-timeout"
        else -> "closed"
    }

    /** Tries [attempt] until it says null (done) or [UNCONFIRMED], at most three times; says how the last one ended. */
    fun deliver(pause: () -> Unit, attempt: (Int) -> String?): String? {
        var left = attempt(1)
        var n = 1
        while (left != null && left != UNCONFIRMED && n < TRIES) {
            pause()
            left = attempt(++n)
        }
        return left
    }

    /** One channel, as its callbacks tell it. */
    class Sending : ChannelCallback() {
        private val output = CountDownLatch(1)
        private val channel = CountDownLatch(1)
        private var sent: Int? = null
        private var gone: Int? = null

        fun outputClosed(why: Int) {
            synchronized(this) { if (sent == null) sent = why }
            output.countDown()
        }

        fun channelClosed(why: Int) {
            synchronized(this) { if (gone == null) gone = why }
            output.countDown()
            channel.countDown()
        }

        override fun onOutputClosed(c: com.google.android.gms.wearable.ChannelClient.Channel, why: Int, error: Int) = outputClosed(why)

        override fun onChannelClosed(c: com.google.android.gms.wearable.ChannelClient.Channel, why: Int, error: Int) = channelClosed(why)

        /**
         * Waits until the file has left the phone and then until the watch closes the channel, which it does once it
         * has read everything. Null: both happened. The channel must not be closed by the phone before that.
         */
        fun result(sendMillis: Long, confirmMillis: Long): String? {
            if (!output.await(sendMillis, TimeUnit.MILLISECONDS)) return "timeout"
            synchronized(this) {
                if (sent != ChannelCallback.CLOSE_REASON_NORMAL) return reason(sent ?: gone ?: -1)
            }
            if (!channel.await(confirmMillis, TimeUnit.MILLISECONDS)) return UNCONFIRMED
            synchronized(this) {
                return gone?.takeIf {
                    it == ChannelCallback.CLOSE_REASON_DISCONNECTED || it == ChannelCallback.CLOSE_REASON_CONNECTION_TIMEOUT
                }?.let(::reason)
            }
        }
    }
}
