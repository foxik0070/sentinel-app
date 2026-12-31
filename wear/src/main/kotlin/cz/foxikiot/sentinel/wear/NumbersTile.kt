package cz.foxikiot.sentinel.wear

import android.text.format.DateFormat
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.ListenableFuture

class NumbersTile : TileService() {
    private fun <T> now(value: T): ListenableFuture<T> = CallbackToFutureAdapter.getFuture { it.set(value); "tile" }

    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> = now(
        TileBuilders.Tile.Builder()
            .setResourcesVersion("1")
            .setTileTimeline(TileLayout.timeline(Store.read(this), System.currentTimeMillis(), DateFormat.is24HourFormat(this), Store.details(this), packageName))
            .build())

    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest): ListenableFuture<ResourceBuilders.Resources> {
        val resources = ResourceBuilders.Resources.Builder().setVersion("1")
        for ((icon, drawable) in listOf(Icon.CRITICAL to R.drawable.ic_critical, Icon.OK to R.drawable.ic_ok, Icon.OFFLINE to R.drawable.ic_offline)) {
            resources.addIdToImageMapping(TileLayout.id(icon), ResourceBuilders.ImageResource.Builder()
                .setAndroidResourceByResId(ResourceBuilders.AndroidImageResourceByResId.Builder().setResourceId(drawable).build())
                .build())
        }
        return now(resources.build())
    }
}
