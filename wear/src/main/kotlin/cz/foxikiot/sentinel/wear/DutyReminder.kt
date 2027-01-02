package cz.foxikiot.sentinel.wear

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.util.Calendar
import java.util.TimeZone

/** The watch vibrates the evening before the person's own duty and when it starts, with the vibration switched on. */
object DutyReminder {
    private const val EVENING = 19

    /** The times still ahead for the next duty: 19:00 of the day before and its start. */
    fun times(d: Details, now: Long, zone: TimeZone = TimeZone.getDefault()): List<Long> {
        val from = d.next?.from ?: return emptyList()
        if (!d.vibrate) return emptyList()
        val evening = Calendar.getInstance(zone).apply {
            timeInMillis = from
            add(Calendar.DAY_OF_MONTH, -1)
            set(Calendar.HOUR_OF_DAY, EVENING)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        return listOf(evening, from).filter { it > now }
    }

    /** Whether an alarm set for [at] is still about a duty the phone says: it may have been moved or taken away. */
    fun still(d: Details, at: Long, zone: TimeZone = TimeZone.getDefault()) =
        d.vibrate && (at in times(d, at - 1, zone) || d.dutyUntil > at)

    fun plan(context: Context, d: Details) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        for (at in times(d, System.currentTimeMillis())) {
            val intent = Intent(context, DutyReceiver::class.java).putExtra("at", at)
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, PendingIntent.getBroadcast(context, (at / 60_000).toInt(), intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        }
    }
}

class DutyReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val d = Store.details(context) ?: return
        if (DutyReminder.still(d, intent.getLongExtra("at", 0))) Buzz.now(context)
    }
}
