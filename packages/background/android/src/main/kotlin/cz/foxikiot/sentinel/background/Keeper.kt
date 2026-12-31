package cz.foxikiot.sentinel.background

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log

/** What is wanted, when the service was last alive, and the alarm that looks after it. */
object Keeper {
    const val EVERY = 15 * 60_000L

    private const val SOON = 60_000L

    /** A pause longer than this is told to the person; the check itself may come a few minutes late. */
    const val GAP = 25 * 60_000L

    fun store(context: Context) = context.getSharedPreferences("sentinel_background", Context.MODE_PRIVATE)
    fun wanted(context: Context) = store(context).getBoolean("wanted", false)

    private fun alarm(context: Context) = PendingIntent.getBroadcast(
        context, 1, Intent(context, CheckReceiver::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

    /** The next check. An exact alarm: only then does Android let the service start from the background. */
    fun plan(context: Context, after: Long = EVERY) {
        val manager = context.getSystemService(AlarmManager::class.java)
        val at = SystemClock.elapsedRealtime() + after
        if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) {
            manager.setExactAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, alarm(context))
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP, at, alarm(context))
        }
    }

    private var quiet = 0L

    /** An attempt after a change of the network failed: the next one is the alarm in a minute. */
    fun soon(context: Context) {
        quiet = SystemClock.elapsedRealtime() + SOON
        plan(context, SOON)
    }

    fun isQuiet() = SystemClock.elapsedRealtime() < quiet

    /** The network changed in that minute. */
    private var changed = false

    fun changed() {
        changed = true
    }

    fun forget(context: Context) {
        context.getSystemService(AlarmManager::class.java).cancel(alarm(context))
        store(context).edit().remove("alive").remove("gapFrom").remove("gapTo").apply()
    }

    fun alive(context: Context) = store(context).edit().putLong("alive", System.currentTimeMillis()).apply()

    /** The service starts: was there a time without it while the phone was on? */
    fun started(context: Context) {
        val now = System.currentTimeMillis()
        val alive = store(context).getLong("alive", 0)
        val from = maxOf(alive, now - SystemClock.elapsedRealtime())
        if (alive > 0 && now - from > GAP) store(context).edit().putLong("gapFrom", from).putLong("gapTo", now).apply()
        alive(context)
    }

    fun start(context: Context) {
        try {
            context.startForegroundService(Intent(context, NoticeService::class.java))
        } catch (e: IllegalStateException) { // Android does not let it start now; the next check tries again
            Log.w("Sentinel", "The service was not started: ${e.javaClass.simpleName}")
        }
    }

    /** The service looks at its connections now. */
    fun check(context: Context, network: Boolean = changed) {
        changed = false
        hold(context, 10_000)
        BackgroundPlugin.tell(null, if (network) "network" else "check", null)
    }

    private var lock: PowerManager.WakeLock? = null

    /** Keeps the processor awake for one message or one attempt, never longer than [millis]. */
    @Synchronized
    fun hold(context: Context, millis: Long) {
        val l = lock ?: context.applicationContext.getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sentinel:message").apply { setReferenceCounted(false) }
        lock = l
        l.acquire(millis)
    }

    @Synchronized
    fun release() {
        lock?.let { if (it.isHeld) it.release() }
    }
}

/** Every quarter of an hour, after a restart of the phone and after an update of the app. */
class CheckReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!Keeper.wanted(context)) return
        Keeper.plan(context)
        if (NoticeService.running) {
            Keeper.alive(context)
            Keeper.check(context)
        } else {
            Keeper.start(context)
        }
    }
}
