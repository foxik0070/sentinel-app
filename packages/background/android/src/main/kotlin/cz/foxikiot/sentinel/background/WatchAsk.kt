package cz.foxikiot.sentinel.background

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * A request of the watch (android/watchlink), kept until the service in the background takes it. The result says whether
 * that service runs; without it nobody would. Only this app can send to this receiver.
 */
class WatchAskReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val ask = intent.getStringExtra("ask") ?: return
        if (!Keeper.wanted(context) || !NoticeService.running) return
        val store = Keeper.store(context)
        store.edit().putStringSet("watchAsks", store.getStringSet("watchAsks", null).orEmpty() + ask).apply()
        Keeper.hold(context, 20_000)
        BackgroundPlugin.tell(null, "watch", null)
        resultCode = 1
    }
}
