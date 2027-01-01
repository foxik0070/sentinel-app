package cz.foxikiot.sentinel.wear

import android.content.Context
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable

/** Says the phone which version is on this watch; the screen "Watch" of the phone shows it. */
object About {
    fun send(context: Context) {
        val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: return
        val item = PutDataMapRequest.create("/sentinel/about").apply { dataMap.putString("version", version) }.asPutDataRequest()
        Wearable.getDataClient(context).putDataItem(item)
    }
}
