package cz.foxikiot.sentinel.wear

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Erases names and texts on time also when nobody looks at the watch. */
class WipeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Store.details(context) // erases what is due
        refresh(context)
    }

    companion object {
        /** Moved forward by every hand-over of the phone. */
        fun plan(context: Context) {
            val hours = Store.details(context)?.wipeHours ?: return
            val alarms = context.getSystemService(AlarmManager::class.java) ?: return
            val to = PendingIntent.getBroadcast(context, 6, Intent(context, WipeReceiver::class.java),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            if (hours > 0) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, System.currentTimeMillis() + hours * 3_600_000L + 60_000, to)
            else alarms.cancel(to)
        }
    }
}
