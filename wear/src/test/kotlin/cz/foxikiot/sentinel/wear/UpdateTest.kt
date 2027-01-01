package cz.foxikiot.sentinel.wear

import android.content.Context
import android.content.ContextWrapper
import java.io.File
import java.util.concurrent.CountDownLatch
import kotlin.concurrent.thread
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder

class UpdateTest {
    @get:Rule val cache = TemporaryFolder()

    /** The context a BroadcastReceiver gets refuses to bind a service; the one of the application does not. */
    @Test fun `tiles are told with the context of the application`() {
        val application = ContextWrapper(null)
        val receiver = object : ContextWrapper(null) {
            override fun getApplicationContext(): Context = application
        }
        var told: Context? = null
        refresh(receiver) { told = it }
        assertSame(application, told)
    }

    @Test fun `awake until the input is closed, and let go however it ends`() {
        val log = mutableListOf<String>()
        fun run(closed: CountDownLatch, millis: Long, receive: () -> Unit) =
            Update.held(closed, millis, { log += "awake" }, { log += "release" },
                { log += "listen"; AutoCloseable { log += "deaf" } }) { log += "receive"; receive() }

        val closed = CountDownLatch(1)
        val waiting = thread { run(closed, 60_000) {} }
        waiting.join(200)
        assertTrue("still held while the input is open", waiting.isAlive)
        assertEquals("listening during the wait", listOf("awake", "listen", "receive"), log.toList())
        closed.countDown()
        waiting.join(5_000)
        assertFalse(waiting.isAlive)
        assertEquals(listOf("awake", "listen", "receive", "deaf", "release"), log)

        log.clear()
        run(CountDownLatch(1), 10) {} // the end never comes
        assertEquals(listOf("awake", "listen", "receive", "deaf", "release"), log)

        log.clear()
        assertThrows(IllegalStateException::class.java) { run(CountDownLatch(1), 60_000) { error("broken") } }
        assertEquals(listOf("awake", "listen", "receive", "deaf", "release"), log)
    }

    @Test fun `megabytes of the package on its way, nothing for an old one`() {
        val since = 1_000_000_000_000L
        fun part(name: String, bytes: Int, at: Long) = File(cache.root, name).apply { writeBytes(ByteArray(bytes)); setLastModified(at) }
        assertEquals(0L, Update.received(cache.root, since, since + 1000))
        part("update-1.part", 7, since - 600_000) // left by an earlier attempt
        assertEquals(0L, Update.received(cache.root, since, since + 1000))
        part("update-2.part", 5, since + 10_000)
        assertEquals(5L, Update.received(cache.root, since, since + 20_000))
        assertNull(Update.received(cache.root, since, since + 200_000))
    }
}
