package cz.foxikiot.sentinel.wear

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** What the phone sends, the whole of it. [at] is the time of the numbers in ms, 0 when the phone has none. */
data class Numbers(val critical: Int = 0, val offline: Int = 0, val at: Long = 0, val dutyUntil: Long = 0, val lang: String = "en")

enum class Icon { CRITICAL, OK, OFFLINE }

enum class Tone(val argb: Int) { TEXT(0xFFFFFFFF.toInt()), RED(0xFFFF7878.toInt()), GREEN(0xFF6EC878.toInt()), GREY(0xFFAAAAAA.toInt()) }

/** One row of the tile, centred. Sizes are in sp; a watch of 450 px has two pixels to one. */
data class Line(val text: String, val size: Int, val tone: Tone = Tone.TEXT, val icon: Icon? = null, val bold: Boolean = false)

/**
 * What the tile and the complication say, without anything of Android, so that it can be tested. The rule above all: old
 * numbers never say that all is well.
 */
object Face {
    /** The same as the widget on the home screen of the phone. */
    const val OLD_AFTER = 45 * 60 * 1000L

    fun old(n: Numbers, now: Long) = now - n.at >= OLD_AFTER

    private fun cs(n: Numbers) = n.lang == "cs"

    /** Czech has three forms: 1, 2 to 4, and the others. */
    private fun form(count: Int, one: String, few: String, many: String) = if (count == 1) one else if (count in 2..4) few else many

    private fun capped(count: Int) = if (count > 999) "999+" else count.toString()

    private fun sameDay(a: Long, b: Long, zone: TimeZone): Boolean {
        val x = Calendar.getInstance(zone).apply { timeInMillis = a }
        val y = Calendar.getInstance(zone).apply { timeInMillis = b }
        return x.get(Calendar.YEAR) == y.get(Calendar.YEAR) && x.get(Calendar.DAY_OF_YEAR) == y.get(Calendar.DAY_OF_YEAR)
    }

    /** The hour, with the day when it is not the day of [now]. */
    fun time(t: Long, now: Long, h24: Boolean, zone: TimeZone = TimeZone.getDefault()): String {
        val day = if (sameDay(t, now, zone)) "" else "d.M. "
        return SimpleDateFormat(day + if (h24) "H:mm" else "h:mm a", Locale.US).apply { timeZone = zone }.format(Date(t))
    }

    fun tile(n: Numbers, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault()): List<Line> {
        val cs = cs(n)
        if (n.at <= 0) return listOf(
            Line("–", 32, Tone.GREY, bold = true),
            Line(if (cs) "Žádné údaje" else "No data", 16, bold = true),
            Line(if (cs) "otevřete Sentinel" else "open Sentinel", 12, Tone.GREY),
            Line(if (cs) "v telefonu" else "on the phone", 12, Tone.GREY),
        )
        if (old(n, now)) return listOf(
            Line("–", 32, Tone.GREY, bold = true),
            Line(if (cs) "Staré údaje" else "Old data", 18, bold = true),
            Line((if (cs) "z " else "from ") + time(n.at, now, h24, zone), 14, Tone.GREY),
            Line((if (cs) "tehdy kritické: " else "critical then: ") + capped(n.critical), 13),
        )
        val c = n.critical
        val label = if (cs) form(c, "kritický nález", "kritické nálezy", "kritických nálezů") else if (c == 1) "critical finding" else "critical findings"
        val off = if (n.offline == 0) (if (cs) "žádný stroj offline" else "no machine offline")
        else "${capped(n.offline)} " + if (cs) form(n.offline, "stroj offline", "stroje offline", "strojů offline") else if (n.offline == 1) "machine offline" else "machines offline"
        return listOfNotNull(
            Line(capped(c), 44, if (c > 0) Tone.TEXT else Tone.GREEN, if (c > 0) Icon.CRITICAL else Icon.OK, bold = true),
            Line(label, 15, bold = true),
            Line(off, 13, icon = if (n.offline > 0) Icon.OFFLINE else null),
            if (n.dutyUntil > now) Line((if (cs) "Služba do " else "On duty until ") + time(n.dutyUntil, now, h24, zone), 13, Tone.GREEN) else null,
            Line((if (cs) "stav z " else "as of ") + time(n.at, now, h24, zone), 12, Tone.GREY),
        )
    }

    /** The field on the watch face: the number of critical findings, a dash when it is old or missing. */
    fun complication(n: Numbers, now: Long) = if (n.at <= 0 || old(n, now)) "–" else capped(n.critical)

    /**
     * The moments at which the same numbers are to be said otherwise: they get old, the duty ends, a new day begins.
     * With them in advance the watch never has to wake up to look.
     */
    fun changes(n: Numbers, now: Long, zone: TimeZone = TimeZone.getDefault()): List<Long> {
        if (n.at <= 0) return emptyList()
        val midnight = Calendar.getInstance(zone).apply {
            timeInMillis = n.at
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        return listOf(n.at + OLD_AFTER, n.dutyUntil, midnight).filter { it > now }.distinct().sorted()
    }
}
