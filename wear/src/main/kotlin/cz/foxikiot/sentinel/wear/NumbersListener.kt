package cz.foxikiot.sentinel.wear

import android.content.ComponentName
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.WearableListenerService

/** Android starts it when the phone has sent other numbers. */
class NumbersListener : WearableListenerService() {
    override fun onDataChanged(events: DataEventBuffer) {
        for (e in events) {
            if (e.dataItem.uri.path != "/sentinel/numbers") continue
            val n = if (e.type == DataEvent.TYPE_DELETED) Numbers() else DataMapItem.fromDataItem(e.dataItem).dataMap.let {
                Numbers(it.getInt("critical"), it.getInt("offline"), it.getLong("at"), it.getLong("dutyUntil"), it.getString("lang", "en"))
            }
            Store.write(this, n)
        }
        TileService.getUpdater(this).requestUpdate(NumbersTile::class.java)
        ComplicationDataSourceUpdateRequester.create(this, ComponentName(this, NumbersComplication::class.java)).requestUpdateAll()
    }
}
