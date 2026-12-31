package cz.foxikiot.sentinel.wear

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.os.SystemClock
import android.view.Display
import android.view.View
import java.io.DataInputStream
import kotlin.math.ln
import kotlin.math.min

/**
 * The globe with the countries attacks came from. It turns at ten pictures a second, and only while it can be seen: not
 * behind the edge of the list, not with the screen off or in the ambient mode, not while the application is left, and
 * for a minute after the last touch.
 */
class GlobeView(context: Context, private val places: List<Place>) : View(context) {
    private val land = Globe(land(context))
    private val marks = Globe(places.map { it.lat.toFloat() to it.lon.toFloat() })
    private val dots = FloatArray(land(context).size * 2)
    private val spots = FloatArray(places.size * 2)
    private val which = IntArray(places.size)
    private val top = places.sortedByDescending { it.n }.take(4).map { it.code }.toSet()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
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
        contentDescription = places.joinToString { "${it.code} ${it.n}" }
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

    override fun onDraw(canvas: Canvas) {
        val c = width / 2f
        val r = c * 0.96f
        paint.style = Paint.Style.FILL
        paint.color = 0xFF10202E.toInt()
        canvas.drawCircle(c, c, r, paint)
        paint.color = 0xFF5B87A8.toInt()
        paint.strokeWidth = r / 45f
        paint.strokeCap = Paint.Cap.ROUND
        canvas.drawPoints(dots, 0, land.project(lon, c, c, r, dots), paint)
        val n = marks.project(lon, c, c, r, spots, which)
        paint.textSize = r / 8f
        paint.textAlign = Paint.Align.CENTER
        for (i in 0 until n / 2) {
            val p = places[which[i]]
            val size = r * (0.025f + 0.008f * ln(1f + p.n))
            paint.color = 0xCCFF5C5C.toInt()
            canvas.drawCircle(spots[2 * i], spots[2 * i + 1], size, paint)
            if (p.code in top) {
                paint.color = 0xFFFFFFFF.toInt()
                canvas.drawText(p.code, spots[2 * i], spots[2 * i + 1] - size - 3, paint)
            }
        }
    }

    companion object {
        private const val FRAME = 100L
        private const val TURNING = 60_000L
        private const val DEGREES = 8f // a turn in 45 seconds

        private var points: List<Pair<Float, Float>>? = null

        /** Pairs of latitude and longitude in hundredths of a degree, made by tool/land.py. */
        fun land(context: Context): List<Pair<Float, Float>> = points ?: context.resources.openRawResource(R.raw.land).use { raw ->
            val bytes = raw.readBytes()
            val data = DataInputStream(bytes.inputStream())
            List(bytes.size / 4) { data.readShort() / 100f to data.readShort() / 100f }.also { points = it }
        }
    }
}
