package cz.foxikiot.sentinel.wear

/**
 * Where a list of pages comes to rest. A page is at least as high as the screen; a longer one scrolls freely inside
 * itself. [ranges] are the resting positions of each page: its top to its top plus what does not fit.
 */
object Pager {
    /** [y] where the finger or the bezel left the list, going [direction]; a move into a gap shorter than [slack] goes back. */
    fun rest(y: Int, direction: Int, ranges: List<IntRange>, slack: Int): Int {
        if (ranges.isEmpty() || ranges.any { y in it }) return y
        val before = ranges.lastOrNull { it.last < y } ?: return ranges.first().first
        val after = ranges.firstOrNull { it.first > y } ?: return ranges.last().last
        return when {
            direction > 0 -> if (y - before.last <= slack) before.last else after.first
            direction < 0 -> if (after.first - y <= slack) after.first else before.last
            else -> if (y - before.last <= after.first - y) before.last else after.first
        }
    }

    /**
     * The view after a swipe of [dx], [dy] over a screen [width] wide, from [at] of [views]: to the left for the next
     * one, to the right for the one before. A short or rather vertical one changes nothing.
     */
    fun turn(dx: Float, dy: Float, width: Int, at: Int, views: Int): Int {
        if (kotlin.math.abs(dx) < width / 5f || kotlin.math.abs(dx) < 1.5f * kotlin.math.abs(dy)) return at
        return (at + if (dx < 0) 1 else -1).coerceIn(0, maxOf(0, views - 1))
    }

    /** The page that has the middle of the screen at [y]. */
    fun page(y: Int, height: Int, ranges: List<IntRange>): Int = ranges.indexOfLast { it.first <= y + height / 2 }.coerceAtLeast(0)
}
