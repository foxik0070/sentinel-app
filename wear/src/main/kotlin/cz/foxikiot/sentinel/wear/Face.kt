package cz.foxikiot.sentinel.wear

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** What the phone sends, the whole of it. [at] is the time of the numbers in ms, 0 when the phone has none. */
data class Numbers(val critical: Int = 0, val offline: Int = 0, val at: Long = 0, val dutyUntil: Long = 0, val lang: String = "en")

enum class Icon { CRITICAL, OK, OFFLINE }

enum class Tone(val argb: Int) { TEXT(0xFFFFFFFF.toInt()), RED(0xFFFF7878.toInt()), ACCENT(0xFF8AB4F8.toInt()), GREEN(0xFF6EC878.toInt()), GREY(0xFFAAAAAA.toInt()) }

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

    /** Czech has three forms: 1, 2 to 4, and the others. */
    private fun form(count: Int, one: String, few: String, many: String) = if (count == 1) one else if (count in 2..4) few else many

    internal fun capped(count: Int) = if (count > 999) "999+" else count.toString()

    private fun sameDay(a: Long, b: Long, zone: TimeZone): Boolean {
        val x = Calendar.getInstance(zone).apply { timeInMillis = a }
        val y = Calendar.getInstance(zone).apply { timeInMillis = b }
        return x.get(Calendar.YEAR) == y.get(Calendar.YEAR) && x.get(Calendar.DAY_OF_YEAR) == y.get(Calendar.DAY_OF_YEAR)
    }

    fun date(t: Long, zone: TimeZone = TimeZone.getDefault()): String = SimpleDateFormat("d.M.", Locale.US).apply { timeZone = zone }.format(Date(t))

    /** The hour, with the day when it is not the day of [now]. */
    fun time(t: Long, now: Long, h24: Boolean, zone: TimeZone = TimeZone.getDefault()): String {
        val day = if (sameDay(t, now, zone)) "" else "d.M. "
        return SimpleDateFormat(day + if (h24) "H:mm" else "h:mm a", Locale.US).apply { timeZone = zone }.format(Date(t))
    }

    /** The details of the phone, unless newer numbers show that the phone does not send them any more. */
    fun useful(n: Numbers, d: Details?): Details? =
        d?.takeIf { x -> x.sentinels.all { it.at <= 0 } || n.at <= x.sentinels.maxOf { it.at } + OLD_AFTER }

    fun current(s: Sentinel, now: Long) = s.at > 0 && now - s.at < OLD_AFTER

    /** "Work: no data" or "Work: old, 11:00", for a Sentinel without current numbers. */
    private fun missing(s: Sentinel, cs: Boolean, now: Long, h24: Boolean, zone: TimeZone) = s.name + ": " +
        if (s.at <= 0) (if (cs) "bez údajů" else "no data")
        else (if (cs) "staré, " else "old, ") + time(s.at, now, h24, zone)

    private fun criticalLabel(c: Int, cs: Boolean) =
        if (cs) form(c, "kritický nález", "kritické nálezy", "kritických nálezů") else if (c == 1) "critical finding" else "critical findings"

    private fun offlineLine(off: Int, unsure: Boolean, cs: Boolean): Line? = when {
        off > 0 -> Line("${capped(off)} " + if (cs) form(off, "stroj offline", "stroje offline", "strojů offline") else if (off == 1) "machine offline" else "machines offline",
            13, icon = Icon.OFFLINE)
        unsure -> null // "no machine offline" would cover a Sentinel nothing is known of
        else -> Line(if (cs) "žádný stroj offline" else "no machine offline", 13)
    }

    /** The Sentinels as far as they are known one by one; an older phone sends only the sum of them. */
    private fun all(n: Numbers, d: Details?) = d?.sentinels ?: if (n.at > 0) listOf(Sentinel("", n.critical, n.offline, n.at)) else emptyList()

    private fun cs(n: Numbers, d: Details?) = (d?.lang ?: n.lang) == "cs"

    /**
     * The big number, its words and the Sentinels without current numbers. Only the current ones are counted, and with
     * one missing nothing is green.
     */
    fun head(n: Numbers, d: Details?, now: Long, h24: Boolean, zone: TimeZone): List<Line> {
        val cs = cs(n, d)
        val all = all(n, d)
        val fresh = all.filter { current(it, now) }
        val bad = all - fresh.toSet()
        if (fresh.isEmpty()) {
            val known = all.filter { it.at > 0 }
            if (known.isEmpty()) return listOf(
                Line("–", 32, Tone.GREY, bold = true),
                Line(if (cs) "Žádné údaje" else "No data", 16, bold = true),
                Line(if (cs) "otevřete Sentinel" else "open Sentinel", 12, Tone.GREY),
                Line(if (cs) "v telefonu" else "on the phone", 12, Tone.GREY),
            )
            return listOf(
                Line("–", 32, Tone.GREY, bold = true),
                Line(if (cs) "Staré údaje" else "Old data", 18, bold = true),
                Line((if (cs) "z " else "from ") + time(known.minOf { it.at }, now, h24, zone), 14, Tone.GREY),
                Line((if (cs) "tehdy kritické: " else "critical then: ") + capped(known.sumOf { it.critical }), 13),
            )
        }
        val c = fresh.sumOf { it.critical }
        val unsure = bad.isNotEmpty()
        val number = when {
            c > 0 -> Line(capped(c), 44, Tone.TEXT, Icon.CRITICAL, bold = true)
            unsure -> Line("?", 40, Tone.GREY, bold = true)
            else -> Line("0", 44, Tone.GREEN, Icon.OK, bold = true)
        }
        val label = if (c == 0 && unsure) (if (cs) "stav není celý" else "not all is known") else criticalLabel(c, cs)
        val named = bad.take(2).map { Line(missing(it, cs, now, h24, zone), 13, Tone.GREY) }
        val more = if (bad.size > 2) Line((if (cs) "další bez údajů: " else "more without data: ") + (bad.size - 2), 12, Tone.GREY) else null
        return listOf(number, Line(label, 15, bold = true)) + named + listOfNotNull(more)
    }

    /** The one line a section has on the tile; null when it has nothing to say there. */
    private fun short(section: String, d: Details, fresh: List<Sentinel>, now: Long, h24: Boolean, zone: TimeZone): Line? {
        val cs = d.lang == "cs"
        return when (section) {
            "offline" -> offlineLine(fresh.sumOf { it.offline }, fresh.size < d.sentinels.size, cs)
            "duty" -> if (d.dutyUntil > now) dutyLine(d.dutyUntil, cs, now, h24, zone)
            else d.today.firstOrNull { it.to > now }?.let { t ->
                Line(listOf("L1" to t.l1, "L2" to t.l2).filter { it.second.isNotEmpty() }.joinToString(" · ") { "${it.first} ${it.second}" }, 13)
            }
            "alert" -> d.alert?.let { Line((if (cs) "Útoky dnes: " else "Attacks today: ") + it.attacks, 13) }
            "numbers" -> if (d.sentinels.size < 2) null
            else Line(d.sentinels.joinToString(" · ") { it.name.take(8) + " " + if (current(it, now)) capped(it.critical) else "?" }, 13)
            "findings" -> d.findings.firstOrNull { it.title.isNotEmpty() }?.let { Line("${it.host}: ${it.title}", 12) }
            else -> null
        }
    }

    private fun dutyLine(until: Long, cs: Boolean, now: Long, h24: Boolean, zone: TimeZone) =
        Line((if (cs) "Služba do " else "On duty until ") + time(until, now, h24, zone), 13, Tone.GREEN)

    fun tile(n: Numbers, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(), details: Details? = null): List<Line> {
        val d = useful(n, details)
        val head = head(n, d, now, h24, zone)
        val fresh = all(n, d).filter { current(it, now) }
        if (fresh.isEmpty()) return head
        val cs = cs(n, d)
        // The chosen sections in their order, as many as the round screen has room for next to the missing Sentinels.
        val rows = if (d == null) listOfNotNull(offlineLine(n.offline, false, cs), if (n.dutyUntil > now) dutyLine(n.dutyUntil, cs, now, h24, zone) else null)
        else d.order.mapNotNull { short(it, d, fresh, now, h24, zone) }.take((5 - head.size).coerceAtLeast(1))
        return head + rows + Line((if (cs) "stav z " else "as of ") + time(fresh.minOf { it.at }, now, h24, zone), 12, Tone.GREY)
    }

    /** The field on the watch face: critical findings; "?" instead of 0 when a Sentinel is not known, a dash without any. */
    fun complication(n: Numbers, now: Long, details: Details? = null): String {
        val all = all(n, useful(n, details))
        val fresh = all.filter { current(it, now) }
        if (fresh.isEmpty()) return "–"
        val c = fresh.sumOf { it.critical }
        return if (c == 0 && fresh.size < all.size) "?" else capped(c)
    }

    /**
     * The moments at which the same numbers are to be said otherwise: they get old, the duty ends, a new day begins.
     * With them in advance the watch never has to wake up to look.
     */
    fun changes(n: Numbers, now: Long, zone: TimeZone = TimeZone.getDefault(), details: Details? = null): List<Long> {
        val d = useful(n, details)
        val times = all(n, d).map { it.at }.filter { it > 0 }
        if (times.isEmpty()) return emptyList()
        val midnight = Calendar.getInstance(zone).apply {
            timeInMillis = times.max()
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        return (times.map { it + OLD_AFTER } + listOf(d?.dutyUntil ?: n.dutyUntil, midnight)).filter { it > now }.distinct().sorted()
    }
}
