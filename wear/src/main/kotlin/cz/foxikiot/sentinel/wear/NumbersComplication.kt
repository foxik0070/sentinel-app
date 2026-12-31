package cz.foxikiot.sentinel.wear

import android.graphics.drawable.Icon
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceService
import androidx.wear.watchface.complications.datasource.ComplicationDataTimeline
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.TimeInterval
import androidx.wear.watchface.complications.datasource.TimelineEntry
import java.time.Instant

/** The number of critical findings on the watch face. */
class NumbersComplication : ComplicationDataSourceService() {
    private fun data(text: String, lang: String): ComplicationData {
        val words = (if (lang == "cs") "Sentinel, kritické nálezy: " else "Sentinel, critical findings: ") + text
        return ShortTextComplicationData.Builder(PlainComplicationText.Builder(text).build(), PlainComplicationText.Builder(words).build())
            .setMonochromaticImage(MonochromaticImage.Builder(Icon.createWithResource(this, R.drawable.ic_complication)).build())
            .build()
    }

    override fun getPreviewData(type: ComplicationType): ComplicationData? =
        if (type == ComplicationType.SHORT_TEXT) data("2", "en") else null

    override fun onComplicationRequest(request: ComplicationRequest, listener: ComplicationRequestListener) {
        if (request.complicationType != ComplicationType.SHORT_TEXT) return listener.onComplicationData(null)
        val n = Store.read(this)
        val now = System.currentTimeMillis()
        val old = n.at + Face.OLD_AFTER
        // The number holds until it gets old; after that the watch shows the dash by itself.
        val timed = if (n.at > 0 && old > now)
            listOf(TimelineEntry(TimeInterval(Instant.ofEpochMilli(now), Instant.ofEpochMilli(old)), data(Face.complication(n, now), n.lang)))
        else emptyList()
        listener.onComplicationDataTimeline(ComplicationDataTimeline(data("–", n.lang), timed))
    }
}
