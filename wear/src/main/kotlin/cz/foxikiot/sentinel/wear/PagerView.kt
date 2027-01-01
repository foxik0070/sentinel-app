package cz.foxikiot.sentinel.wear

import android.content.Context
import android.view.InputDevice
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.widget.LinearLayout
import android.widget.ScrollView
import kotlin.math.sign

/** Pages under each other, scrolled by a swipe or the bezel, that come to rest on a page, see [Pager]. */
class PagerView(context: Context, private val moved: () -> Unit) : ScrollView(context) {
    val pages = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }
    private var direction = 0
    private var slack = 0
    private val settle = Runnable { rest() }

    init {
        addView(pages)
        isVerticalScrollBarEnabled = false
        overScrollMode = OVER_SCROLL_NEVER
        isFocusable = true
        isFocusableInTouchMode = true
    }

    private fun ranges() = (0 until pages.childCount).map { pages.getChildAt(it) }.map { it.top..it.top + maxOf(0, it.height - height) }

    val page get() = Pager.page(scrollY, height, ranges())

    private fun rest() {
        val to = Pager.rest(scrollY, direction, ranges(), slack)
        if (to != scrollY) smoothScrollTo(0, to)
    }

    override fun onScrollChanged(x: Int, y: Int, oldX: Int, oldY: Int) {
        super.onScrollChanged(x, y, oldX, oldY)
        if (y != oldY) direction = (y - oldY).sign
        moved()
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_DOWN) removeCallbacks(settle)
        val up = event.actionMasked == MotionEvent.ACTION_UP || event.actionMasked == MotionEvent.ACTION_CANCEL
        if (up) {
            slack = height / 8
            removeCallbacks(settle)
            postDelayed(settle, 30) // a fling below takes this back and decides by itself
        }
        return super.onTouchEvent(event)
    }

    override fun fling(velocityY: Int) {
        removeCallbacks(settle)
        val ranges = ranges()
        val here = ranges.firstOrNull { scrollY in it }
        val way = velocityY.sign
        // Inside a long page the fling moves through it, at its edge it turns to the next one.
        val to = if (here != null && (if (way > 0) scrollY < here.last else scrollY > here.first)) (scrollY + velocityY / 5).coerceIn(here.first, here.last)
        else Pager.rest(scrollY + way, way, ranges, 0)
        post { smoothScrollTo(0, to) }
    }

    override fun onGenericMotionEvent(event: MotionEvent): Boolean {
        if (event.action != MotionEvent.ACTION_SCROLL || !event.isFromSource(InputDevice.SOURCE_ROTARY_ENCODER)) return super.onGenericMotionEvent(event)
        val by = -event.getAxisValue(MotionEvent.AXIS_SCROLL) * ViewConfiguration.get(context).scaledVerticalScrollFactor
        scrollBy(0, by.toInt())
        slack = 0
        removeCallbacks(settle)
        postDelayed(settle, 150)
        return true
    }
}
