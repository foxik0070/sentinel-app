package cz.foxikiot.sentinel.watchlink

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable

/**
 * Hands the numbers of the home screen widget to the watch: two counts, their time, the end of the own duty and the
 * language. Never a name or a text of a finding. The Data Layer passes on only what has changed.
 */
class WatchLink : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val store = context.getSharedPreferences("counts_widget", Context.MODE_PRIVATE) // CountsWidget.STORE
        val item = PutDataMapRequest.create("/sentinel/numbers").apply {
            val at = store.getLong("at", 0)
            dataMap.putInt("critical", if (at > 0) store.getInt("critical", 0) else 0)
            dataMap.putInt("offline", if (at > 0) store.getInt("offline", 0) else 0)
            dataMap.putLong("at", at)
            dataMap.putLong("dutyUntil", store.getLong("dutyUntil", 0))
            dataMap.putString("lang", store.getString("lang", "en")!!)
        }.asPutDataRequest().setUrgent() // otherwise it may wait half an hour, and the watch calls 45 minutes old
        val done = goAsync()
        Wearable.getDataClient(context).putDataItem(item).addOnCompleteListener {
            // A phone without Google Play services: no watch, the rest of the app works.
            if (!it.isSuccessful) Log.i("Sentinel", "Watch: ${it.exception?.javaClass?.simpleName}")
            done.finish()
        }
    }
}
