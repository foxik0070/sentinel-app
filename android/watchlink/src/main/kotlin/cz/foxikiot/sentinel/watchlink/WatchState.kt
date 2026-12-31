package cz.foxikiot.sentinel.watchlink

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.PutDataRequest
import com.google.android.gms.wearable.Wearable
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.util.concurrent.TimeUnit

/**
 * What the screen "Watch" of the app asks: the connected watches, whether they have the application and in which
 * version, and when something was last handed over; and it hands a newer watch application over. A provider of this app only, so that the app has no class of this
 * module in its code: the usual build simply has nobody at this address. To be called off the main thread.
 */
class WatchState : ContentProvider() {
    override fun call(method: String, arg: String?, extras: Bundle?): Bundle? {
        val context = context ?: return null
        return when (method) {
            "state" -> Bundle().apply { putString("json", state(context).toString()) }
            "update" -> Bundle().apply { putString("error", send(context, File(arg ?: return null), extras?.getString("sha256") ?: return null)) }
            else -> null
        }
    }

    /** The package of a newer watch application to every watch that has one; null when all of them have it. */
    private fun send(context: Context, apk: File, sha256: String): String? = try {
        val channels = Wearable.getChannelClient(context)
        val nodes = Tasks.await(Wearable.getCapabilityClient(context).getCapability("sentinel_watch", CapabilityClient.FILTER_REACHABLE), 10, TimeUnit.SECONDS).nodes
        for (node in nodes) {
            val channel = Tasks.await(channels.openChannel(node.id, "/sentinel/update/$sha256"), 30, TimeUnit.SECONDS)
            try {
                Tasks.await(channels.getOutputStream(channel), 30, TimeUnit.SECONDS).use { out -> apk.inputStream().use { it.copyTo(out) } }
            } finally {
                channels.close(channel)
            }
        }
        if (nodes.isEmpty()) "none" else null
    } catch (e: Exception) {
        Log.i("Sentinel", "Watch update: ${e.javaClass.simpleName}")
        "transfer"
    }

    private fun state(context: Context): JSONObject {
        val out = JSONObject().put("sent", context.getSharedPreferences(WatchLink.STORE, Context.MODE_PRIVATE).getLong("sent", 0))
        try {
            val nodes = Tasks.await(Wearable.getNodeClient(context).connectedNodes, 10, TimeUnit.SECONDS)
            val with = Tasks.await(Wearable.getCapabilityClient(context).getCapability("sentinel_watch", CapabilityClient.FILTER_ALL), 10, TimeUnit.SECONDS)
                .nodes.map { it.id }.toSet()
            // Each watch says its version itself, in an item of its own.
            val versions = mutableMapOf<String, String>()
            val about = Uri.Builder().scheme(PutDataRequest.WEAR_URI_SCHEME).authority("*").path("/sentinel/about").build()
            val items = Tasks.await(Wearable.getDataClient(context).getDataItems(about), 10, TimeUnit.SECONDS)
            for (item in items) versions[item.uri.host ?: ""] = DataMapItem.fromDataItem(item).dataMap.getString("version", "")
            items.release()
            // How an update of each watch goes, as it says itself.
            val updates = mutableMapOf<String, String>()
            val update = Uri.Builder().scheme(PutDataRequest.WEAR_URI_SCHEME).authority("*").path("/sentinel/update").build()
            val said = Tasks.await(Wearable.getDataClient(context).getDataItems(update), 10, TimeUnit.SECONDS)
            for (item in said) updates[item.uri.host ?: ""] = DataMapItem.fromDataItem(item).dataMap.getString("state", "")
            said.release()
            val list = JSONArray()
            for (n in nodes) list.put(JSONObject().put("name", n.displayName).put("app", n.id in with).put("version", versions[n.id] ?: "")
                .put("update", updates[n.id] ?: ""))
            out.put("nodes", list)
        } catch (e: Exception) { // no Google Play services, or they do not answer
            Log.i("Sentinel", "Watch: ${e.javaClass.simpleName}")
            out.put("error", true)
        }
        return out
    }

    override fun onCreate() = true
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?) = null
    override fun getType(uri: Uri) = null
    override fun insert(uri: Uri, values: ContentValues?) = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?) = 0
}
