package cz.foxikiot.sentinel.wear

import android.app.PendingIntent
import android.content.Intent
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
    private fun data(text: String, lang: String, state: State = State.NONE, title: String? = null): ComplicationData {
        val words = (if (lang == "cs") "Sentinel, kritické nálezy: " else "Sentinel, critical findings: ") + text + (title?.let { " ($it)" } ?: "")
        return ShortTextComplicationData.Builder(PlainComplicationText.Builder(text).build(), PlainComplicationText.Builder(words).build())
            .setTitle(title?.let { PlainComplicationText.Builder(it).build() })
            .setTapAction(PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE))
            .setMonochromaticImage(MonochromaticImage.Builder(Icon.createWithResource(this, when (state) {
                State.OK -> R.drawable.ic_ok
                State.CRITICAL -> R.drawable.ic_critical
                else -> R.drawable.ic_complication
            })).build())
            .build()
    }

    override fun getPreviewData(type: ComplicationType): ComplicationData? =
        if (type == ComplicationType.SHORT_TEXT) data("2", "en") else null

    override fun onComplicationRequest(request: ComplicationRequest, listener: ComplicationRequestListener) {
        if (request.complicationType != ComplicationType.SHORT_TEXT) return listener.onComplicationData(null)
        val n = Store.read(this)
        val now = System.currentTimeMillis()
        val d = Store.details(this)
        val (stretches, after) = Face.field(n, now, details = d)
        fun data(said: Face.Said) = data(said.text, n.lang, said.state, said.title)
        val timed = stretches.map { (from, to, said) -> TimelineEntry(TimeInterval(Instant.ofEpochMilli(from), Instant.ofEpochMilli(to)), data(said)) }
        listener.onComplicationDataTimeline(ComplicationDataTimeline(data(after), timed))
    }
}
