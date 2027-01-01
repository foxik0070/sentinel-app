package cz.foxikiot.sentinel

import android.app.Activity
import android.content.Intent
import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.drawable.Icon
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** The shortcuts under the icon. They carry only the name of a screen to read; the app's lock stays in front of it. */
class Shortcuts(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "sentinel/shortcuts").apply {
        setMethodCallHandler { call, result ->
            when (call.method) {
                "publish" -> {
                    publish(call.arguments as Map<*, *>)
                    result.success(null)
                }
                "opened" -> result.success(take(activity.intent))
                else -> result.notImplemented()
            }
        }
    }

    fun opened(intent: Intent) {
        take(intent)?.let { channel.invokeMethod("opened", it) }
    }

    /** Once only: a later rebuild of the screen must not open it again. */
    private fun take(intent: Intent): String? {
        // From the overview of running apps the old intent comes again: that is no new tap.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        val id = intent.getStringExtra(EXTRA)
        intent.removeExtra(EXTRA)
        return id
    }

    private fun publish(labels: Map<*, *>) {
        val shortcuts = labels.entries.mapIndexed { rank, (id, label) ->
            ShortcutInfo.Builder(activity, id as String)
                .setShortLabel(label as String)
                .setRank(rank)
                .setIcon(Icon.createWithResource(activity, R.mipmap.launcher_icon))
                .setIntent(Intent(activity, MainActivity::class.java).setAction(Intent.ACTION_VIEW).putExtra(EXTRA, id))
                .build()
        }
        activity.getSystemService(ShortcutManager::class.java)?.dynamicShortcuts = shortcuts
    }

    private companion object {
        const val EXTRA = "open"
    }
}
