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
    const val TRIES = 3

    fun reason(closed: Int): String = when (closed) {
        ChannelCallback.CLOSE_REASON_DISCONNECTED -> "disconnected"
        ChannelCallback.CLOSE_REASON_REMOTE_CLOSE -> "closed-by-watch"
        ChannelCallback.CLOSE_REASON_LOCAL_CLOSE -> "closed-by-phone"
        ChannelCallback.CLOSE_REASON_CONNECTION_TIMEOUT -> "connection-timeout"
        else -> "closed"
    }

    /**
     * Tries [attempt] until it says null (done) or [UNCONFIRMED], at most three times; says how the last one ended.
     * [starting] is told the number of each attempt and why the one before it failed, for the screen.
     */
    fun deliver(pause: () -> Unit, starting: (Int, String?) -> Unit = { _, _ -> }, attempt: (Int) -> String?): String? {
        starting(1, null)
        var left = attempt(1)
        var n = 1
        while (left != null && left != UNCONFIRMED && n < TRIES) {
            pause()
            starting(++n, left)
            left = attempt(n)
        }
        return left
    }

    /**
     * A closed channel does not say the watch has the file: it closes also when Android stops the application there.
     * Only what the watch says itself does. [read] is when it last said something and what; [before] the time of that
     * before this attempt (times of the watch, compared only with each other). Null: it has the file, and what the
     * installation does with it is said by the watch. The application of 2026.12.018 says the same.
     */
    fun confirm(before: Long, tries: Int, pause: () -> Unit, read: () -> Pair<Long, String>): String? {
        repeat(tries) {
            val (at, state) = read()
            if (at != before && state != "receiving") {
                return if (state == "failed:transfer" || state == "failed:checksum") "watch-" + state.substringAfter(':') else null
            }
            pause()
        }
        return "not-confirmed"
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
