package cz.foxikiot.sentinel.watchlink

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService

/**
 * What the watch asks for (wear/.../Ask.kt). Only an application of the same id and signature can send it. Opening is a
 * notification to tap, as Android lets nothing open itself from the background; the rest is done by the service of the
 * app in the background, which decides again whether it may.
 */
class AskListener : WearableListenerService() {
    override fun onMessageReceived(message: MessageEvent) {
        if (message.path != "/sentinel/ask") return
        val ask = Asks.parse(message.data) ?: return
        fun answer(code: String) {
            Wearable.getMessageClient(applicationContext).sendMessage(message.sourceNodeId, "/sentinel/answer", code.toByteArray())
        }
        if (ask.what == "open") return answer(if (notice(this, ask.ref)) "notice" else "nonotice")
        val intent = Intent("cz.foxikiot.sentinel.WATCH_ASK").setPackage(packageName).putExtra("ask", "${ask.what}|${ask.ref}|${message.sourceNodeId}")
        sendOrderedBroadcast(intent, null, object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                Asks.queued(ask.what, resultCode == 1)?.let(::answer)
            }
        }, null, 0, null, null)
    }

    private fun notice(context: Context, ref: String): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java)
        if (!manager.areNotificationsEnabled()) return false
        val cs = context.getSharedPreferences("counts_widget", Context.MODE_PRIVATE).getString("lang", "en") == "cs"
        manager.createNotificationChannel(NotificationChannel("watch", if (cs) "Z hodinek" else "From the watch", NotificationManager.IMPORTANCE_HIGH))
        val open = context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return false
        open.putExtra("open", "watch:$ref").addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        manager.notify("watch", 1, Notification.Builder(context, "watch")
            .setSmallIcon(context.resources.getIdentifier("ic_notice", "drawable", context.packageName))
            .setContentTitle(if (cs) "Otevřít nález z hodinek" else "Open the finding from the watch")
            .setAutoCancel(true)
            .setLocalOnly(true)
            .setTimeoutAfter(10 * 60_000L)
            .setContentIntent(PendingIntent.getActivity(context, 7, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
            .build())
        return true
    }
}

/** How "I know about it" ended, as the service in the background says it (lib/services/watch_asks.dart). */
class AnswerSender : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val watch = intent.getStringExtra("watch") ?: return
        val code = intent.getStringExtra("code") ?: return
        val done = goAsync()
        Wearable.getMessageClient(context.applicationContext).sendMessage(watch, "/sentinel/answer", code.toByteArray())
            .addOnCompleteListener { done.finish() }
    }
}
