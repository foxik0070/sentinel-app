package org.sentinel.lock_screen

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.app.NotificationManager
import android.content.Context
import android.media.AudioManager
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class LockScreenPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "sentinel/lock_screen")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) = channel.setMethodCallHandler(null)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "zone") return result.success(java.util.TimeZone.getDefault().id)
        if (call.method == "locked") return result.success(context.getSystemService(KeyguardManager::class.java).isDeviceLocked)
        if (call.method == "ringer") return result.success(when (context.getSystemService(AudioManager::class.java).ringerMode) {
            AudioManager.RINGER_MODE_SILENT -> "silent"
            AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
            else -> null
        })
        val manager = context.getSystemService(NotificationManager::class.java)
        if (call.method == "active") {
            return result.success(manager.activeNotifications.map {
                mapOf("id" to it.id, "tag" to it.tag, "channel" to it.notification.channelId, "at" to it.postTime,
                    "own" to (it.notification.flags and (Notification.FLAG_GROUP_SUMMARY or Notification.FLAG_FOREGROUND_SERVICE) == 0))
            })
        }
        if (call.method == "muted") return result.success(muted(manager, call.arguments as String))
        if (call.method == "alarm") return result.success(alarm(manager, call.argument<String>("title")!!, call.argument<String>("open")!!, call.argument<String>("close")!!))
        if (call.method == "canAlarm") return result.success(Build.VERSION.SDK_INT < 34 || manager.canUseFullScreenIntent())
        if (call.method == "askAlarm") {
            if (Build.VERSION.SDK_INT >= 34) context.startActivity(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                Uri.parse("package:${context.packageName}")).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            return result.success(null)
        }
        if (call.method != "set") return result.notImplemented()
        val tag = call.argument<String>("tag")
        val id = call.argument<Int>("id")!!
        val shown = manager.activeNotifications.firstOrNull { it.id == id && it.tag == tag }?.notification
            ?: return result.success(false)
        val locked = Notification.Builder(context, shown.channelId)
            .setSmallIcon(shown.smallIcon)
            .setColor(shown.color)
            .setContentTitle(call.argument<String>("title"))
            .build()
        // the same notification again, without a second sound
        val again = Notification.Builder.recoverBuilder(context, shown).setPublicVersion(locked).setOnlyAlertOnce(true)
        // A written answer is sent only after the unlock.
        val actions = shown.actions
        if (Build.VERSION.SDK_INT >= 31 && actions != null && actions.any { !it.remoteInputs.isNullOrEmpty() }) {
            again.setActions(*actions.map { a -> Notification.Action.Builder(a.getIcon(), a.title, a.actionIntent).apply {
                a.remoteInputs?.forEach { addRemoteInput(it) }
                setAuthenticationRequired(!a.remoteInputs.isNullOrEmpty())
                setAllowGeneratedReplies(a.allowGeneratedReplies) // no suggested answers to be sent with one tap
            }.build() }.toTypedArray())
        }
        manager.notify(tag, id, again.build())
        result.success(true)
    }

    /**
     * The whole screen for a critical finding during the person's duty, over the lock too: it says only what a locked
     * phone may, and "open" goes through the unlock and the lock of the app. The sound is the one of the notification of
     * the finding; this one makes none.
     */
    private fun alarm(manager: NotificationManager, title: String, open: String, close: String): Boolean {
        manager.createNotificationChannel(NotificationChannel("alarm", title, NotificationManager.IMPORTANCE_HIGH).apply {
            setSound(null, null)
            enableVibration(false)
        })
        val screen = PendingIntent.getActivity(context, 11, Intent(context, AlarmActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra("title", title).putExtra("open", open).putExtra("close", close), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        manager.notify("alarm", 1, Notification.Builder(context, "alarm")
            .setSmallIcon(context.resources.getIdentifier("ic_notice", "drawable", context.packageName))
            .setContentTitle(title)
            .setCategory(Notification.CATEGORY_ALARM)
            .setLocalOnly(true) // the finding has its own notification, which is copied to a watch or not as chosen
            .setFullScreenIntent(screen, true)
            .setContentIntent(screen)
            .setAutoCancel(true)
            .setTimeoutAfter(2 * 60_000L)
            .build())
        return true
    }

    /** Why a notification of [channel] would make no sound now, or null. */
    private fun muted(manager: NotificationManager, channel: String): String? {
        if (!manager.areNotificationsEnabled()) return "app"
        val c = manager.getNotificationChannel(channel) ?: return null
        if (Build.VERSION.SDK_INT >= 28 && c.group != null && manager.getNotificationChannelGroup(c.group)?.isBlocked == true) return "group"
        if (c.importance == NotificationManager.IMPORTANCE_NONE) return "off"
        if (c.importance < NotificationManager.IMPORTANCE_DEFAULT || c.sound == null && !c.shouldVibrate()) return "silent"
        val filter = manager.currentInterruptionFilter
        val all = filter == NotificationManager.INTERRUPTION_FILTER_ALL || filter == NotificationManager.INTERRUPTION_FILTER_UNKNOWN
        return if (all || c.canBypassDnd() && filter == NotificationManager.INTERRUPTION_FILTER_PRIORITY) null else "dnd"
    }
}
