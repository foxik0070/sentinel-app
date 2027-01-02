package cz.foxikiot.sentinel.wear

import android.content.Context
import android.graphics.Canvas
import android.graphics.Rect
import android.os.SystemClock
import android.view.Display
import android.view.View
import java.io.DataInputStream
import kotlin.math.min

/**
 * The globe with the countries attacks came from. It turns at ten pictures a second, and only while it can be seen: not
 * behind the edge of the list, not with the screen off or in the ambient mode, not while the application is left, and
 * for a minute after the last touch.
 */
class GlobeView(context: Context, private val places: List<Place>, country: (String) -> String = { it }) : View(context) {
    private val painter = GlobePainter(context, places)
    private val visible = Rect()
    private var lon = places.maxByOrNull { it.n }?.lon?.toFloat() ?: 15f
    private var running = false
    private var until = 0L
    private var last = 0L

    private val tick = object : Runnable {
        override fun run() {
            if (!running) return
            val now = SystemClock.uptimeMillis()
            if (now > until || display?.state != Display.STATE_ON) {
                running = false
                return
            }
            // Behind the edge of the list nothing is drawn; only this cheap look goes on.
            if (getGlobalVisibleRect(visible)) {
                lon += DEGREES * min(now - last, 500L) / 1000f
                if (lon > 180f) lon -= 360f
                invalidate()
            }
            last = now
            postDelayed(this, FRAME)
        }
    }

    init {
        setOnClickListener { start() }
        contentDescription = describe(places, country)
    }

    fun start() {
        until = SystemClock.uptimeMillis() + TURNING
        if (running) return
        running = true
        last = SystemClock.uptimeMillis()
        postDelayed(tick, FRAME)
    }

    fun stop() {
        running = false
        removeCallbacks(tick)
    }

    override fun onDetachedFromWindow() {
        stop()
        super.onDetachedFromWindow()
    }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) {
        val side = MeasureSpec.getSize(widthSpec)
        setMeasuredDimension(side, side)
    }

    override fun onDraw(canvas: Canvas) = painter.draw(canvas, width.toFloat(), lon)

    companion object {
        private const val FRAME = 100L
        private const val TURNING = 60_000L
        private const val DEGREES = 8f // a turn in 45 seconds

        /** For a screen reader: whole names of the countries, not their codes. */
        fun describe(places: List<Place>, country: (String) -> String) = places.joinToString { "${country(it.code)} ${it.n}" }

        private var points: List<Pair<Float, Float>>? = null

        /** Pairs of latitude and longitude in hundredths of a degree, made by tool/land.py. */
        fun land(context: Context): List<Pair<Float, Float>> = points ?: context.resources.openRawResource(R.raw.land).use { raw ->
            val bytes = raw.readBytes()
            val data = DataInputStream(bytes.inputStream())
            List(bytes.size / 4) { data.readShort() / 100f to data.readShort() / 100f }.also { points = it }
        }
    }
}
