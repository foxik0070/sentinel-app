package cz.foxikiot.sentinel.wear

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import kotlin.math.ln

/** One picture of the globe with the countries attacks came from, seen from the longitude [lon]. */
class GlobePainter(context: Context, private val places: List<Place>) {
    private val land = Globe(GlobeView.land(context))
    private val marks = Globe(places.map { it.lat.toFloat() to it.lon.toFloat() })
    private val dots = FloatArray(GlobeView.land(context).size * 2)
    private val spots = FloatArray(places.size * 2)
    private val which = IntArray(places.size)
    private val top = places.sortedByDescending { it.n }.take(4).map { it.code }.toSet()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)

    fun draw(canvas: Canvas, side: Float, lon: Float) {
        val c = side / 2f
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
            if (p.by.isEmpty()) {
                paint.color = 0xCCFF5C5C.toInt()
                canvas.drawCircle(spots[2 * i], spots[2 * i + 1], size, paint)
            } else {
                // One dot for each Sentinel that was attacked from there, side by side.
                val each = if (p.by.size == 1) size else size * 0.8f
                p.by.forEachIndexed { k, s ->
                    paint.color = Screen.color(s)
                    canvas.drawCircle(spots[2 * i] + (k - (p.by.size - 1) / 2f) * each * 1.6f, spots[2 * i + 1], each, paint)
                }
            }
            if (p.code in top) {
                paint.color = 0xFFFFFFFF.toInt()
                canvas.drawText(p.code, spots[2 * i], spots[2 * i + 1] - size - 3, paint)
            }
        }
    }
}
