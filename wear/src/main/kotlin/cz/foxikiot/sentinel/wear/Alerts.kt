package cz.foxikiot.sentinel.wear

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.SystemClock

/** The watch's own notification of a new critical finding, with buttons the watch can carry out. */
object Alerts {
    private const val CHANNEL = "critical"
    private const val ID = 1
    private const val HOUR = 60 * 60_000L

    fun allowed(context: Context) =
        Build.VERSION.SDK_INT < 33 || context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    /** The newest finding of [d]; without one nothing. */
    fun newest(d: Details) = d.findings.maxByOrNull { it.at }

    fun show(context: Context, d: Details) {
        val f = newest(d) ?: return
        val cs = d.lang == "cs"
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.createNotificationChannel(NotificationChannel(CHANNEL, if (cs) "Kritické nálezy" else "Critical findings",
            NotificationManager.IMPORTANCE_HIGH).apply { enableVibration(true); vibrationPattern = longArrayOf(0, 300, 150, 300, 150, 500) })
        fun open(code: Int) = PendingIntent.getActivity(context, code, Intent(context, MainActivity::class.java)
            .putExtra(TileLayout.PAGE, Kind.FINDINGS.name).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        fun button(words: String, to: PendingIntent) = Notification.Action.Builder(null, words, to).build()
        val later = PendingIntent.getBroadcast(context, 2, Intent(context, LaterReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        manager.notify(ID, Notification.Builder(context, CHANNEL)
            .setSmallIcon(R.drawable.ic_critical)
            .setContentTitle(f.host.ifEmpty { if (cs) "Nový kritický nález" else "New critical finding" })
            .setContentText(f.title)
            .setContentIntent(open(3))
            .setAutoCancel(true)
            .setLocalOnly(true)
            .addAction(button(if (cs) "Za hodinu" else "In an hour", later))
            .addAction(button("Detail", open(4)))
            .build())
    }

    fun later(context: Context) {
        context.getSystemService(NotificationManager::class.java)?.cancel(ID)
        context.getSystemService(AlarmManager::class.java)?.setAndAllowWhileIdle(AlarmManager.ELAPSED_REALTIME_WAKEUP,
            SystemClock.elapsedRealtime() + HOUR, PendingIntent.getBroadcast(context, 5,
                Intent(context, LaterReceiver::class.java).putExtra("show", true), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
    }
}

class LaterReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (!intent.getBooleanExtra("show", false)) return Alerts.later(context)
        // Only while there still is a critical finding and the person still wants it.
        val d = Store.details(context) ?: return
        if (d.own && Alerts.allowed(context)) Alerts.show(context, d)
    }
}
