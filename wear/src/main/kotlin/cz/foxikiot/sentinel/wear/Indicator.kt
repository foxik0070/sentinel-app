package cz.foxikiot.sentinel.wear

import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.view.View

/**
 * Drawn over the pages along the round edge: one short arc per page on the right, the current one white, and on the
 * first page the ring in the colour of the overall state. Nothing here moves by itself.
 */
class Indicator(context: Context) : View(context) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND }
    private var count = 0
    private var at = 0
    private var ring: Int? = null

    fun show(pages: Int, page: Int, ringColor: Int?) {
        if (pages == count && page == at && ringColor == ring) return
        count = pages
        at = page
        ring = ringColor
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        val d = resources.displayMetrics.density
        val inset = 5 * d
        paint.strokeWidth = 4 * d
        ring?.let {
            paint.color = it
            // Open on the right, where the pages are counted.
            canvas.drawArc(inset, inset, width - inset, height - inset, 34f, 292f, false, paint)
        }
        if (count < 2) return
        val step = minOf(7f, 52f / count)
        for (i in 0 until count) {
            paint.color = if (i == at) 0xFFFFFFFF.toInt() else 0xFF55595F.toInt()
            canvas.drawArc(inset, inset, width - inset, height - inset, -step * count / 2 + step * (i + 0.3f), step * 0.4f, false, paint)
        }
    }
}
