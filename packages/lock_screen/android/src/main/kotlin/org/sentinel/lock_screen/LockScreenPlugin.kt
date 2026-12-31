package org.sentinel.lock_screen

import android.app.Notification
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
        manager.notify(tag, id, Notification.Builder.recoverBuilder(context, shown).setPublicVersion(locked).setOnlyAlertOnce(true).build())
        result.success(true)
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
