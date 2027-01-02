package cz.foxikiot.sentinel.watchlink

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Bundle
import android.util.Log
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.CapabilityClient
import com.google.android.gms.wearable.ChannelClient
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.PutDataRequest
import com.google.android.gms.wearable.Wearable
import java.io.File
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException
import org.json.JSONArray
import org.json.JSONObject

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
            // Which attempt of the running hand-over this is; does not wait for it.
            "progress" -> Bundle().apply { putString("json", progress) }
            "update" -> Bundle().apply { putString("error", send(context, File(arg ?: return null), extras?.getString("sha256") ?: return null)) }
            else -> null
        }
    }

    /**
     * The package of a newer watch application to every watch that has one. Null when all of them have read it;
     * otherwise "none" (no watch), "unconfirmed" or "transfer:<why>". One hand-over at a time.
     */
    private fun send(context: Context, apk: File, sha256: String): String? = synchronized(SENDING) {
        try {
            val nodes = Tasks.await(Wearable.getCapabilityClient(context).getCapability("sentinel_watch", CapabilityClient.FILTER_REACHABLE), 10, TimeUnit.SECONDS).nodes
            var left: String? = if (nodes.isEmpty()) "none" else null
            for (node in nodes) {
                val told = { attempt: Int, last: String? ->
                    progress = JSONObject().put("watch", node.displayName).put("attempt", attempt).put("of", Transfer.TRIES).put("last", last ?: "").toString()
                }
                val result = Transfer.deliver({ Thread.sleep(5_000) }, told) { attempt ->
                    sendTo(context, node.id, apk, sha256).also { Log.i("Sentinel", "Watch update: attempt $attempt: ${it ?: "done"}") }
                } ?: continue
                // A failure says more than a missing confirmation of another watch.
                if (left == null || left == Transfer.UNCONFIRMED) left = if (result == Transfer.UNCONFIRMED) result else "transfer:$result"
            }
            left
        } catch (e: Exception) {
            val why = why(e)
            Log.i("Sentinel", "Watch update: $why")
            "transfer:$why"
        } finally {
            progress = null
        }
    }

    /** When the watch last said how an update goes, and what; see Update.say of the watch application. */
    private fun said(context: Context, node: String): Pair<Long, String> {
        val uri = Uri.Builder().scheme(PutDataRequest.WEAR_URI_SCHEME).authority(node).path("/sentinel/update").build()
        val items = Tasks.await(Wearable.getDataClient(context).getDataItems(uri), 10, TimeUnit.SECONDS)
        try {
            val map = items.firstOrNull()?.let { DataMapItem.fromDataItem(it).dataMap } ?: return 0L to ""
            return map.getLong("at") to map.getString("state", "")
        } finally {
            items.release()
        }
    }

    /**
     * Google Play services send the file themselves (sendFile) and say when it has left. The watch closes the channel
     * after it has read it, so the phone closes it only when something has failed: closing sooner cuts off what is on
     * the way.
     */
    private fun sendTo(context: Context, node: String, apk: File, sha256: String): String? {
        val channels = Wearable.getChannelClient(context)
        var channel: ChannelClient.Channel? = null
        val sending = Transfer.Sending()
        var result: String? = null
        var step = "open" // for the log: which step has not answered
        try {
            val before = said(context, node).first
            val open = Tasks.await(channels.openChannel(node, "/sentinel/update/$sha256"), 30, TimeUnit.SECONDS)
            channel = open
            step = "register"
            Tasks.await(channels.registerChannelCallback(open, sending), 30, TimeUnit.SECONDS)
            step = "send"
            Tasks.await(channels.sendFile(open, Uri.fromFile(apk)), 30, TimeUnit.SECONDS)
            step = "transfer"
            result = sending.result(SEND_MILLIS, CONFIRM_MILLIS)
            if (result == null) {
                step = "confirm"
                result = Transfer.confirm(before, CONFIRM_SECONDS, { Thread.sleep(1_000) }) { said(context, node) }
            }
        } catch (e: Exception) {
            result = why(e)
        } finally {
            if (result != null) Log.i("Sentinel", "Watch update: failed at step $step")
            channel?.let {
                channels.unregisterChannelCallback(it, sending)
                if (result != null && result != Transfer.UNCONFIRMED) channels.close(it)
            }
        }
        return result
    }

    private fun why(e: Throwable): String {
        val cause = if (e is ExecutionException) e.cause ?: e else e
        return when (cause) {
            is ApiException -> "play-services-${cause.statusCode}"
            is TimeoutException -> "no-answer"
            else -> "error"
        }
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
            // What has arrived on each watch, and whether it has a screen lock, said by the watch itself.
            val got = mutableMapOf<String, JSONObject>()
            val open = mutableSetOf<String>()
            val received = Uri.Builder().scheme(PutDataRequest.WEAR_URI_SCHEME).authority("*").path("/sentinel/received").build()
            val arrived = Tasks.await(Wearable.getDataClient(context).getDataItems(received), 10, TimeUnit.SECONDS)
            for (item in arrived) DataMapItem.fromDataItem(item).dataMap.let {
                got[item.uri.host ?: ""] = JSONObject().put("when", it.getLong("when")).put("data", it.getLong("data")).put("version", it.getString("version", ""))
            }
            arrived.release()
            val abouts = Tasks.await(Wearable.getDataClient(context).getDataItems(about), 10, TimeUnit.SECONDS)
            for (item in abouts) if (!DataMapItem.fromDataItem(item).dataMap.getBoolean("secure", true)) open += item.uri.host ?: ""
            abouts.release()
            // How an update of each watch goes, as it says itself.
            val updates = mutableMapOf<String, String>()
            val update = Uri.Builder().scheme(PutDataRequest.WEAR_URI_SCHEME).authority("*").path("/sentinel/update").build()
            val said = Tasks.await(Wearable.getDataClient(context).getDataItems(update), 10, TimeUnit.SECONDS)
            for (item in said) updates[item.uri.host ?: ""] = DataMapItem.fromDataItem(item).dataMap.getString("state", "")
            said.release()
            val list = JSONArray()
            for (n in nodes) list.put(JSONObject().put("name", n.displayName).put("app", n.id in with).put("version", versions[n.id] ?: "")
                .put("update", updates[n.id] ?: "").put("received", got[n.id]).put("unlocked", n.id in open))
            out.put("nodes", list)
            // Data for a watch are collected only while one is paired, see CountsPlugin.
            context.getSharedPreferences(WatchLink.STORE, Context.MODE_PRIVATE).edit().putBoolean("paired", nodes.isNotEmpty() || with.isNotEmpty()).apply()
        } catch (e: Exception) { // no Google Play services, or they do not answer
            Log.i("Sentinel", "Watch: ${e.javaClass.simpleName}")
            out.put("error", true)
        }
        return out
    }

    private companion object {
        val SENDING = Any()
        @Volatile var progress: String? = null
        const val CONFIRM_SECONDS = 60
        const val SEND_MILLIS = 6 * 60_000L // 11 MB over Bluetooth takes minutes
        const val CONFIRM_MILLIS = 2 * 60_000L
    }

    override fun onCreate() = true
    override fun query(uri: Uri, projection: Array<out String>?, selection: String?, selectionArgs: Array<out String>?, sortOrder: String?) = null
    override fun getType(uri: Uri) = null
    override fun insert(uri: Uri, values: ContentValues?) = null
    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?) = 0
    override fun update(uri: Uri, values: ContentValues?, selection: String?, selectionArgs: Array<out String>?) = 0
}
