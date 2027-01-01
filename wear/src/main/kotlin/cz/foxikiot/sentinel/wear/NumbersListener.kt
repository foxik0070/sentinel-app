package cz.foxikiot.sentinel.wear

import android.content.ComponentName
import android.content.Context
import android.net.Uri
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

    /**
     * A newer version of this application. Google Play services write it to a file themselves, so nothing of this
     * application has to stay alive for the minutes it takes; they start it again when the file is there.
     */
    override fun onChannelOpened(channel: ChannelClient.Channel) {
        if (!channel.path.startsWith(UPDATE)) return
        val client = Wearable.getChannelClient(this)
        Update.say(this, "receiving")
        try {
            Tasks.await(client.receiveFile(channel, Uri.fromFile(Update.part(this, channel.hashCode())), false))
        } catch (e: Exception) {
            Update.say(this, "failed:transfer")
            client.close(channel)
        }
    }

    /** The phone has sent everything, or the channel broke; the checksum tells which. Closing says the phone it is read. */
    override fun onInputClosed(channel: ChannelClient.Channel, closeReason: Int, appSpecificErrorCode: Int) {
        if (!channel.path.startsWith(UPDATE)) return
        try {
            Update.receive(this, Update.part(this, channel.hashCode()), channel.path.substringAfterLast('/'),
                closeReason == ChannelClient.ChannelCallback.CLOSE_REASON_NORMAL)
        } finally {
            Wearable.getChannelClient(this).close(channel)
        }
    }

    private companion object {
        const val UPDATE = "/sentinel/update/"
    }
}

fun refresh(context: Context) {
    SentinelTile.update(context)
    ComplicationDataSourceUpdateRequester.create(context, ComponentName(context, NumbersComplication::class.java)).requestUpdateAll()
}
