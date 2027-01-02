package cz.foxikiot.sentinel.wear

import android.app.KeyguardManager
import android.content.Context
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable

/** Says the phone which version is on this watch; the screen "Watch" of the phone shows it. */
object About {
    fun send(context: Context) {
        val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: return
        val secure = context.getSystemService(KeyguardManager::class.java)?.isDeviceSecure != false
        val item = PutDataMapRequest.create("/sentinel/about").apply {
            dataMap.putString("version", version)
            dataMap.putBoolean("secure", secure)
        }.asPutDataRequest()
        Wearable.getDataClient(context).putDataItem(item)
    }

    /** What has arrived, so that the phone can say it: when, the time of the numbers and this version. */
    fun received(context: Context) {
        val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName ?: return
        val item = PutDataMapRequest.create("/sentinel/received").apply {
            dataMap.putLong("when", System.currentTimeMillis())
            dataMap.putLong("data", Store.read(context).at)
            dataMap.putString("version", version)
        }.asPutDataRequest().setUrgent()
        Wearable.getDataClient(context).putDataItem(item)
    }
}
