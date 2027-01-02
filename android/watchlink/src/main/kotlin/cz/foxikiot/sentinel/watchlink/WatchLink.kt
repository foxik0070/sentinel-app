package cz.foxikiot.sentinel.watchlink

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable

/**
 * Hands the watch what the app has prepared (lib/services/watch.dart): the numbers on /sentinel/numbers, which every
 * version of the watch application reads, and all the rest as JSON on /sentinel/details. The Data Layer passes on only
 * what has changed.
 */
class WatchLink : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val store = context.getSharedPreferences("counts_widget", Context.MODE_PRIVATE) // CountsWidget.STORE
        val details = store.getString("watch", null)
        val n = numbersOf(details, Kept(store.getInt("critical", 0), store.getInt("offline", 0), store.getLong("at", 0),
            store.getLong("dutyUntil", 0), store.getString("lang", "en")!!))
        val numbers = PutDataMapRequest.create("/sentinel/numbers").apply {
            dataMap.putInt("critical", n.critical)
            dataMap.putInt("offline", n.offline)
            dataMap.putLong("at", n.at)
            dataMap.putLong("dutyUntil", n.dutyUntil)
            dataMap.putString("lang", n.lang)
        }.asPutDataRequest().setUrgent() // otherwise it may wait half an hour, and the watch calls 45 minutes old
        val client = Wearable.getDataClient(context)
        val done = goAsync()
        var put = client.putDataItem(numbers)
        if (details != null) {
            val rest = PutDataMapRequest.create("/sentinel/details").apply { dataMap.putString("json", details) }.asPutDataRequest().setUrgent()
            put = put.continueWithTask { client.putDataItem(rest) }
        }
        put.addOnCompleteListener {
            // A phone without Google Play services: no watch, the rest of the app works.
            if (it.isSuccessful) context.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit().putLong("sent", System.currentTimeMillis()).apply()
            else Log.i("Sentinel", "Watch: ${it.exception?.javaClass?.simpleName}")
            done.finish()
        }
    }

    companion object {
        const val STORE = "watch_link"
    }
}
