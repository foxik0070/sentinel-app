package cz.foxikiot.sentinel.wear

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.widget.Toast
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.tasks.Tasks
import com.google.android.gms.wearable.ChannelClient
import com.google.android.gms.wearable.DataClient
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.Wearable
import com.google.android.gms.wearable.WearableListenerService
import java.util.concurrent.CountDownLatch

/** Android starts it when the phone has sent something else. */
class NumbersListener : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        for (e in events) {
            val gone = e.type == DataEvent.TYPE_DELETED
            when (e.dataItem.uri.path) {
                "/sentinel/numbers" -> Store.write(this, Incoming.numbers(gone) {
                    DataMapItem.fromDataItem(e.dataItem).dataMap.let {
                        Numbers(it.getInt("critical"), it.getInt("offline"), it.getLong("at"), it.getLong("dutyUntil"), it.getString("lang", "en"))
                    }
                })
                "/sentinel/details" -> if (!(gone && Store.erased(this))) {
                    val text = if (gone) null else DataMapItem.fromDataItem(e.dataItem).dataMap.getString("json")
                    Store.writeDetails(this, text)
                    Details.parse(text)?.let {
                        when (Incoming.react(it, Store.heard(this), System.currentTimeMillis(), Alerts.allowed(this))) {
                            Incoming.Reaction.NOTIFY -> Alerts.show(this, Store.details(this) ?: it)
                            Incoming.Reaction.VIBRATE -> Buzz.now(this)
                            Incoming.Reaction.NOTHING -> Unit
                        }
                        Store.hear(this, it.newest)
                        DutyReminder.plan(this, it)
                    }
                    About.send(this)
                }
            }
        }
        refresh(this)
        About.received(this)
        WipeReceiver.plan(this)
    }

    override fun onMessageReceived(message: MessageEvent) {
        if (message.path != "/sentinel/answer") return
        val cs = (Store.details(this)?.lang ?: Store.read(this).lang) == "cs"
        Ask.answered()
        val words = Ask.answer(String(message.data), cs)
        Handler(Looper.getMainLooper()).post { Toast.makeText(applicationContext, words, Toast.LENGTH_LONG).show() }
    }

    /**
     * A newer version of this application. Google Play services write it to a file themselves, but the transfer breaks
     * when Android stops this process. So this method does not return before the input is closed, with the processor
     * kept awake, for at most [HOLD]. The callbacks of the service itself wait behind it, so the end is learned from a
     * callback registered for this channel, and new numbers and findings from a listener of the data client, which is
     * called on the main thread. The service gets the same events once more afterwards; a finding vibrates only once.
     */
    override fun onChannelOpened(channel: ChannelClient.Channel) {
        if (!channel.path.startsWith(UPDATE)) return
        val client = Wearable.getChannelClient(this)
        Update.say(this, "receiving")
        val closed = CountDownLatch(1)
        val end = object : ChannelClient.ChannelCallback() {
            override fun onInputClosed(c: ChannelClient.Channel, closeReason: Int, appSpecificErrorCode: Int) = closed.countDown()
            override fun onChannelClosed(c: ChannelClient.Channel, closeReason: Int, appSpecificErrorCode: Int) = closed.countDown()
        }
        val lock = getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "sentinel:update")
        lock.setReferenceCounted(false)
        val data = Wearable.getDataClient(this)
        val meanwhile = DataClient.OnDataChangedListener { onDataChanged(it) }
        val listen = {
            data.addListener(meanwhile)
            AutoCloseable { data.removeListener(meanwhile) }
        }
        try {
            Update.held(closed, HOLD, { lock.acquire(HOLD) }, { if (lock.isHeld) lock.release() }, listen) {
                Tasks.await(client.registerChannelCallback(channel, end))
                Tasks.await(client.receiveFile(channel, Uri.fromFile(Update.part(this, channel.hashCode())), false))
            }
        } catch (e: Exception) {
            Update.say(this, "failed:transfer")
            client.close(channel)
        } finally {
            client.unregisterChannelCallback(channel, end)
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
        const val HOLD = 10 * 60_000L
    }
}

/**
 * Tells the tiles and the complication. Also called by a BroadcastReceiver, whose own context may not bind a service,
 * which asking a tile to update does: always with the context of the application.
 */
fun refresh(context: Context, tell: (Context) -> Unit = ::surfaces) = tell(context.applicationContext)

private fun surfaces(context: Context) {
    SentinelTile.update(context)
    ComplicationDataSourceUpdateRequester.create(context, ComponentName(context, NumbersComplication::class.java)).requestUpdateAll()
}
