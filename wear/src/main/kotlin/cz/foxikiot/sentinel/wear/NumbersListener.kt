package cz.foxikiot.sentinel.wear

import android.content.ComponentName
import android.content.Context
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.ChannelClient
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService

/** Android starts it when the phone has sent something else. */
class NumbersListener : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        for (e in events) {
            val gone = e.type == DataEvent.TYPE_DELETED
            when (e.dataItem.uri.path) {
                "/sentinel/numbers" -> Store.write(this, if (gone) Numbers() else DataMapItem.fromDataItem(e.dataItem).dataMap.let {
                    Numbers(it.getInt("critical"), it.getInt("offline"), it.getLong("at"), it.getLong("dutyUntil"), it.getString("lang", "en"))
                })
                "/sentinel/details" -> {
                    val text = if (gone) null else DataMapItem.fromDataItem(e.dataItem).dataMap.getString("json")
                    Store.writeDetails(this, text)
                    Details.parse(text)?.let {
                        if (Buzz.wanted(it, Store.heard(this), System.currentTimeMillis())) Buzz.now(this)
                        Store.hear(this, it.newest)
                    }
                    About.send(this)
                }
            }
        }
        refresh(this)
    }

    /** A newer version of this application. Read here, on the thread of the listener, so that the service stays alive. */
    override fun onChannelOpened(channel: ChannelClient.Channel) {
        val path = channel.path
        if (!path.startsWith("/sentinel/update/")) return
        val client = Wearable.getChannelClient(this)
        try {
            Tasks.await(client.getInputStream(channel)).use { Update.receive(this, it, path.substringAfterLast('/')) }
        } catch (e: Exception) {
            Update.say(this, "failed:transfer")
        } finally {
            client.close(channel)
        }
    }
}

fun refresh(context: Context) {
    TileService.getUpdater(context).requestUpdate(NumbersTile::class.java)
    ComplicationDataSourceUpdateRequester.create(context, ComponentName(context, NumbersComplication::class.java)).requestUpdateAll()
}
