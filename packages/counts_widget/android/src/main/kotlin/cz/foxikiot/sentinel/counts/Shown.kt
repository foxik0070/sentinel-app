package cz.foxikiot.sentinel.counts

/** What the numbers of the widget say. */
data class Shown(val critical: String, val offline: String, val old: Boolean, val alarm: Boolean)

/** Null without any numbers. [partial]: a Sentinel has none, so "2+" is at least two and "?" stands for an unsure zero. */
fun shown(at: Long, critical: Int, offline: Int, partial: Boolean, now: Long, oldAfter: Long = 45 * 60 * 1000L): Shown? {
    if (at <= 0) return null
    fun number(n: Int) = if (!partial) n.toString() else if (n > 0) "$n+" else "?"
    val old = now - at > oldAfter
    return Shown(number(critical), number(offline), old, !old && critical > 0)
}

/** Whether data for a watch are collected: the build with one, unless the phone has found no paired watch. */
fun watchWanted(build: Boolean, paired: Boolean) = build && paired
