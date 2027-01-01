package cz.foxikiot.sentinel.wear

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.text.format.DateFormat
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.ListenableFuture
import java.nio.ByteBuffer

/** What all tiles have in common: they are drawn from what the phone sent last and never wake the watch by themselves. */
abstract class SentinelTile : TileService() {
    private fun <T> now(value: T): ListenableFuture<T> = CallbackToFutureAdapter.getFuture { it.set(value); "tile" }

    internal abstract fun timeline(n: Numbers, d: Details?, now: Long, h24: Boolean): TimelineBuilders.Timeline

    /** Changes when a picture of the tile does. */
    internal open fun version(): String = "1"

    internal open fun pictures(resources: ResourceBuilders.Resources.Builder) {}

    override fun onTileRequest(requestParams: RequestBuilders.TileRequest): ListenableFuture<TileBuilders.Tile> = now(
        TileBuilders.Tile.Builder()
            .setResourcesVersion(version())
            .setTileTimeline(timeline(Store.read(this), Store.details(this), System.currentTimeMillis(), DateFormat.is24HourFormat(this)))
            .build())

    override fun onTileResourcesRequest(requestParams: RequestBuilders.ResourcesRequest): ListenableFuture<ResourceBuilders.Resources> {
        val resources = ResourceBuilders.Resources.Builder().setVersion(requestParams.version)
        for ((icon, drawable) in listOf(Icon.CRITICAL to R.drawable.ic_critical, Icon.OK to R.drawable.ic_ok, Icon.OFFLINE to R.drawable.ic_offline)) {
            resources.addIdToImageMapping(TileLayout.id(icon), ResourceBuilders.ImageResource.Builder()
                .setAndroidResourceByResId(ResourceBuilders.AndroidImageResourceByResId.Builder().setResourceId(drawable).build())
                .build())
        }
        pictures(resources)
        return now(resources.build())
    }

    companion object {
        /** Every tile the person may have added is drawn anew. */
        fun update(context: Context) {
            val updater = getUpdater(context)
            for (tile in listOf(NumbersTile::class.java, AttacksTile::class.java, SentinelsTile::class.java, FindingsTile::class.java, DutyTile::class.java))
                updater.requestUpdate(tile)
        }
    }
}

/** The overall state. */
class NumbersTile : SentinelTile() {
    override fun timeline(n: Numbers, d: Details?, now: Long, h24: Boolean) = TileLayout.timeline(n, now, h24, d, packageName)
}

/** A tile that is only rows of words. */
abstract class RowsTile(private val page: Kind, private val rows: (Numbers, Long, Boolean, Details?) -> List<Line>) : SentinelTile() {
    override fun timeline(n: Numbers, d: Details?, now: Long, h24: Boolean) = TileLayout.timeline(n, now, d) {
        TileLayout.root(rows(n, it, h24, d), packageName, Face.state(n, d, it), page)
    }
}

class SentinelsTile : RowsTile(Kind.SENTINELS, { n, now, h24, d -> Face.sentinelsTile(n, now, h24, details = d) })

class FindingsTile : RowsTile(Kind.FINDINGS, { n, now, h24, d -> Face.findingsTile(n, now, h24, details = d) })

class DutyTile : RowsTile(Kind.DUTY, { n, now, h24, d -> Face.dutyTile(n, now, h24, details = d) })

/** The globe with where the attacks came from, a still picture; the turning one is in the application. */
class AttacksTile : SentinelTile() {
    private fun places() = Store.details(this)?.alert?.places.orEmpty()

    override fun version() = "g" + places().hashCode()

    override fun timeline(n: Numbers, d: Details?, now: Long, h24: Boolean) = TileLayout.timeline(n, now, d) {
        val (top, bottom) = Face.attacksTile(n, it, h24, details = d)
        TileLayout.globe(top, bottom, packageName, Face.state(n, d, it))
    }

    override fun pictures(resources: ResourceBuilders.Resources.Builder) {
        val places = places()
        // Two bytes a pixel and small: a tile is handed over to the system whole.
        val bitmap = Bitmap.createBitmap(SIDE, SIDE, Bitmap.Config.RGB_565)
        GlobePainter(this, places).draw(Canvas(bitmap), SIDE.toFloat(), places.maxByOrNull { it.n }?.lon?.toFloat() ?: 15f)
        val bytes = ByteBuffer.allocate(bitmap.byteCount)
        bitmap.copyPixelsToBuffer(bytes)
        resources.addIdToImageMapping(TileLayout.GLOBE, ResourceBuilders.ImageResource.Builder()
            .setInlineResource(ResourceBuilders.InlineImageResource.Builder().setData(bytes.array()).setWidthPx(SIDE).setHeightPx(SIDE)
                .setFormat(ResourceBuilders.IMAGE_FORMAT_RGB_565).build())
            .build())
    }

    private companion object {
        const val SIDE = 300
    }
}
