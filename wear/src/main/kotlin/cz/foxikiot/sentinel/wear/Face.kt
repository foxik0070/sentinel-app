package cz.foxikiot.sentinel.wear

import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** What the phone sends, the whole of it. [at] is the time of the numbers in ms, 0 when the phone has none. */
data class Numbers(val critical: Int = 0, val offline: Int = 0, val at: Long = 0, val dutyUntil: Long = 0, val lang: String = "en")

enum class Icon { CRITICAL, OK, OFFLINE }

enum class Tone(val argb: Int) { TEXT(0xFFFFFFFF.toInt()), RED(0xFFFF7878.toInt()), ACCENT(0xFF8AB4F8.toInt()), GREEN(0xFF6EC878.toInt()), GREY(0xFFAAAAAA.toInt()), AMBER(0xFFFFB74D.toInt()) }

/**
 * The overall state: the colour of the ring of the application and of the tiles. It is about the Sentinels that have
 * current numbers and about the critical notifications of the others, and whatever shows it names the ones it counts.
 */
enum class State(val tone: Tone) { CRITICAL(Tone.RED), OK(Tone.GREEN), OLD(Tone.AMBER), NONE(Tone.GREY) }

/** One row of the tile, centred. Sizes are in sp; a watch of 450 px has two pixels to one. */
/** [of]: which Sentinel a line speaks of, by its place among them; -1 for none. Its colour is found by this, not by the words. */
data class Line(val text: String, val size: Int, val tone: Tone = Tone.TEXT, val icon: Icon? = null, val bold: Boolean = false, val of: Int = -1)

/**
 * What the tile and the complication say, without anything of Android, so that it can be tested. The rules above all: old
 * numbers never say that all is well, and "all is well" always says of whom. A Sentinel without numbers is said quietly,
 * one that only sends notifications is no fault.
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

    /** The Sentinels as far as they are known one by one; an older phone sends only the sum of them. */
    private fun all(n: Numbers, d: Details?) = d?.sentinels ?: if (n.at > 0) listOf(Sentinel("", n.critical, n.offline, n.at)) else emptyList()

    private fun cs(n: Numbers, d: Details?) = (d?.lang ?: n.lang) == "cs"

    /** The ones whose numbers are counted. */
    fun counted(all: List<Sentinel>, now: Long) = all.filter { !it.notices && current(it, now) }

    /** Critical findings of the counted ones and critical notifications of those that only send them. */
    private fun alarm(all: List<Sentinel>, now: Long) = counted(all, now).sumOf { it.critical } + all.filter { it.notices }.sumOf { it.received }

    /** The ones the headline is about. */
    private fun named(all: List<Sentinel>, now: Long) = counted(all, now) + all.filter { it.notices && it.received > 0 }

    private fun names(list: List<Sentinel>): String {
        val names = list.map { it.name }.filter { it.isNotEmpty() }
        return names.take(2).joinToString(" · ") + if (names.size > 2) " +${names.size - 2}" else ""
    }

    /** Those whose numbers are old now and had critical findings then: nothing says the findings are gone. */
    private fun unsure(all: List<Sentinel>, now: Long) = all.filter { !it.notices && it.at > 0 && !current(it, now) && it.critical > 0 }

    fun state(n: Numbers, details: Details?, now: Long): State {
        val all = all(n, useful(n, details))
        return when {
            alarm(all, now) > 0 -> State.CRITICAL
            counted(all, now).isNotEmpty() && unsure(all, now).isEmpty() -> State.OK
            all.any { it.at > 0 } -> State.OLD
            else -> State.NONE
        }
    }

    /** How old numbers of [t] are, in words. */
    fun age(t: Long, now: Long, cs: Boolean, h24: Boolean, zone: TimeZone = TimeZone.getDefault()): String {
        val minutes = (now - t) / 60_000
        return when {
            minutes < 1 -> if (cs) "právě teď" else "just now"
            minutes < 60 -> if (cs) "před $minutes min" else "$minutes min ago"
            else -> (if (cs) "z " else "from ") + time(t, now, h24, zone)
        }
    }

    /** Said wherever a total could be taken for all of them, when some were switched off on the phone. */
    fun chosenOnly(cs: Boolean) = if (cs) "jen vybrané Sentinely" else "chosen Sentinels only"

    private fun criticalLabel(c: Int, cs: Boolean) =
        if (cs) form(c, "kritický nález", "kritické nálezy", "kritických nálezů") else if (c == 1) "critical finding" else "critical findings"

    internal fun critical(c: Int, cs: Boolean) = "${capped(c)} " + if (cs) form(c, "kritický", "kritické", "kritických") else "critical"

    /**
     * Names cut to [max] characters that still tell the Sentinels apart: the start, when no other one starts the same;
     * otherwise the start and the end; and where even those are alike, the start and the place in the list.
     */
    internal fun labels(names: List<String>, max: Int): List<String> {
        fun clash(all: List<String>, i: Int) = all.indices.any { it != i && all[it] == all[i] }
        val starts = names.map { it.take(max) }
        val ends = names.map { if (it.length <= max) it else it.take((max - 1) / 2) + "…" + it.takeLast(max / 2) }
        return names.indices.map { i ->
            when {
                !clash(starts, i) -> starts[i]
                !clash(ends, i) -> ends[i]
                else -> names[i].take(max - 2) + " ${i + 1}"
            }
        }
    }

    /** One quiet line for every Sentinel that is not among the numbers. */
    fun quiet(n: Numbers, details: Details?, now: Long, h24: Boolean, zone: TimeZone = TimeZone.getDefault()): List<Line> {
        val d = useful(n, details)
        val cs = cs(n, d)
        val all = all(n, d)
        val unsure = unsure(all, now)
        // The ones that had critical findings first: a tile has room for only a few of these lines.
        val short = labels(all.map { it.name }, 10)
        return (all - counted(all, now).toSet()).filter { it.name.isNotEmpty() }.sortedByDescending { it in unsure }.map { s ->
            val i = all.indexOfFirst { it === s }
            val line = when {
                s.notices -> Line(s.name + " · " + if (s.received > 0) critical(s.received, cs) else if (cs) "jen upozornění" else "notifications only",
                    12, if (s.received > 0) Tone.RED else Tone.GREY)
                // The count before the time: a long line is cut at its end.
                s in unsure -> Line(short[i] + ": " + critical(s.critical, cs) + (if (cs) ", staré " else ", old ") + time(s.at, now, h24, zone), 12, Tone.AMBER)
                s.at > 0 -> Line(s.name + " · " + (if (cs) "staré, " else "old, ") + time(s.at, now, h24, zone), 12, Tone.GREY)
                else -> Line(s.name + " · " + if (cs) "bez údajů" else "no data", 12, Tone.GREY)
            }
            line.copy(of = i)
        }
    }

    /** The big number, its words and of which Sentinels it is. */
    fun head(n: Numbers, d: Details?, now: Long, h24: Boolean, zone: TimeZone): List<Line> {
        val cs = cs(n, d)
        val all = all(n, d)
        val counted = counted(all, now)
        val c = alarm(all, now)
        if (d != null && d.left > 0 && all.isEmpty()) return listOf(
            Line(if (cs) "Nic není vybráno" else "Nothing chosen", 16, bold = true),
            Line(if (cs) "vyberte v telefonu" else "choose on the phone", 12, Tone.GREY),
        )
        if (counted.isEmpty() && c == 0) {
            val known = all.filter { it.at > 0 }
            return when {
                known.isNotEmpty() -> listOf(
                    Line("–", 32, Tone.GREY, bold = true),
                    Line(if (cs) "Staré údaje" else "Old data", 18, bold = true),
                    Line((if (cs) "z " else "from ") + time(known.minOf { it.at }, now, h24, zone), 14, Tone.GREY),
                    Line((if (cs) "tehdy kritické: " else "critical then: ") + capped(known.sumOf { it.critical }), 13),
                )
                all.any { it.notices } -> listOf(
                    Line(if (cs) "Jen upozornění" else "Notifications only", 16, bold = true),
                    Line(if (cs) "žádné kritické nepřišlo" else "no critical one came", 12, Tone.GREY),
                )
                else -> listOf(
                    Line(if (cs) "Zatím bez údajů" else "Nothing here yet", 16, bold = true),
                    Line(if (cs) "otevřete Sentinel" else "open Sentinel", 12, Tone.GREY),
                    Line(if (cs) "v telefonu" else "on the phone", 12, Tone.GREY),
                )
            }
        }
        val number = when {
            c > 0 -> Line(capped(c), 44, Tone.TEXT, Icon.CRITICAL, bold = true)
            unsure(all, now).isNotEmpty() -> Line("0", 44, Tone.AMBER, bold = true)
            else -> Line("0", 44, Tone.GREEN, Icon.OK, bold = true)
        }
        val of = names(named(all, now))
        return listOfNotNull(number, Line(criticalLabel(c, cs), 15, bold = true), if (of.isEmpty()) null else Line(of, 14, Tone.ACCENT, bold = true))
    }

    internal fun offlineLine(off: Int, cs: Boolean): Line =
        if (off > 0) Line("${capped(off)} " + if (cs) form(off, "stroj offline", "stroje offline", "strojů offline") else if (off == 1) "machine offline" else "machines offline",
            13, icon = Icon.OFFLINE)
        else Line(if (cs) "žádný stroj offline" else "no machine offline", 13)

    /** The one line a section has on the tile; null when it has nothing to say there. */
    private fun short(section: String, d: Details, fresh: List<Sentinel>, now: Long, h24: Boolean, zone: TimeZone): Line? {
        val cs = d.lang == "cs"
        return when (section) {
            "offline" -> offlineLine(fresh.sumOf { it.offline }, cs)
            "duty" -> if (d.dutyUntil > now) dutyLine(d.dutyUntil, cs, now, h24, zone)
            else d.today.firstOrNull { it.to > now && (it.l1.isNotEmpty() || it.l2.isNotEmpty()) }?.let { t ->
                Line(listOf("L1" to t.l1, "L2" to t.l2).filter { it.second.isNotEmpty() }.joinToString(" · ") { "${it.first} ${it.second}" }, 13)
            }
            "alert" -> d.alert?.let { Line((if (cs) "Útoky dnes: " else "Attacks today: ") + it.attacks, 13) }
            "numbers" -> if (fresh.size < 2) null else Line(labels(fresh.map { it.name }, 8).zip(fresh).joinToString(" · ") { (name, s) -> "$name ${capped(s.critical)}" }, 13)
            "findings" -> d.findings.firstOrNull { it.title.isNotEmpty() }?.let { Line("${it.host}: ${it.title}", 12) }
            else -> null
        }
    }

    private fun dutyLine(until: Long, cs: Boolean, now: Long, h24: Boolean, zone: TimeZone) =
        Line((if (cs) "Služba do " else "On duty until ") + time(until, now, h24, zone), 13, Tone.GREEN)

    fun tile(n: Numbers, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(), details: Details? = null): List<Line> {
        val d = useful(n, details)
        val cs = cs(n, d)
        val all = all(n, d)
        val fresh = counted(all, now)
        val head = head(n, d, now, h24, zone)
        val quiet = quiet(n, d, now, h24, zone)
        val others = quiet.take(2) + if (quiet.size > 2) listOf(Line((if (cs) "a další: " else "and more: ") + (quiet.size - 2), 11, Tone.GREY)) else emptyList()
        val some = d != null && d.left > 0 && d.sentinels.isNotEmpty()
        if (fresh.isEmpty()) return head + others + listOfNotNull(if (some) Line(chosenOnly(cs), 11, Tone.GREY) else null)
        // The chosen sections in their order, as many as the round screen has room for.
        val rows = if (d == null) listOfNotNull(offlineLine(n.offline, cs), if (n.dutyUntil > now) dutyLine(n.dutyUntil, cs, now, h24, zone) else null)
        else d.order.mapNotNull { short(it, d, fresh, now, h24, zone) }.take((5 - head.size - others.size).coerceAtLeast(1))
        val since = time(fresh.minOf { it.at }, now, h24, zone)
        val last = if (some) chosenOnly(cs) + " · " + since else (if (cs) "stav z " else "as of ") + since
        return head + others + rows + Line(last, 12, Tone.GREY)
    }

    private fun title(words: String) = Line(words, 13, Tone.ACCENT, bold = true)

    /** Under every other tile: how old it is and that only chosen ones are counted. */
    private fun foot(n: Numbers, d: Details?, now: Long, h24: Boolean, zone: TimeZone): List<Line> {
        val cs = cs(n, d)
        val all = all(n, d)
        val fresh = counted(all, now)
        val out = mutableListOf<Line>()
        if (fresh.isNotEmpty()) out += Line((if (cs) "stav z " else "as of ") + time(fresh.minOf { it.at }, now, h24, zone), 12, Tone.GREY)
        else all.filter { it.at > 0 }.minOfOrNull { it.at }?.let {
            out += Line((if (cs) "staré údaje z " else "old data from ") + time(it, now, h24, zone), 12, Tone.AMBER)
        }
        if (d != null && d.left > 0 && d.sentinels.isNotEmpty()) out += Line(chosenOnly(cs), 11, Tone.GREY)
        return out
    }

    private fun nothingYet(cs: Boolean) = Line(if (cs) "zatím nic" else "nothing yet", 14, Tone.GREY)

    fun sentinelsTile(n: Numbers, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(), details: Details? = null): List<Line> {
        val d = useful(n, details)
        val cs = cs(n, d)
        val all = d?.sentinels.orEmpty()
        val head = listOf(title(if (cs) "Sentinely" else "Sentinels"))
        if (all.isEmpty()) return head + nothingYet(cs)
        val fresh = counted(all, now)
        val short = labels(all.map { it.name }, 10)
        val rows = fresh.take(3).map { s ->
            Line("${short[all.indexOfFirst { it === s }]}: " + critical(s.critical, cs) + if (s.offline > 0) " · off ${capped(s.offline)}" else "",
                14, if (s.critical > 0) Tone.RED else Tone.TEXT)
        }
        val others = quiet(n, d, now, h24, zone)
        val shown = rows + others.take((4 - rows.size).coerceAtLeast(1))
        val left = fresh.size + others.size - shown.size
        val more = if (left > 0) listOf(Line((if (cs) "a další: " else "and more: ") + left, 11, Tone.GREY)) else emptyList()
        return head + shown + more + foot(n, d, now, h24, zone)
    }

    fun findingsTile(n: Numbers, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(), details: Details? = null): List<Line> {
        val d = useful(n, details)
        val cs = cs(n, d)
        val head = listOf(title(if (cs) "Poslední kritické" else "Last critical"))
        if (d == null) return head + nothingYet(cs)
        val rows = d.findings.take(2).flatMap { f ->
            listOfNotNull(Line(f.host.ifEmpty { if (cs) "(skryto)" else "(hidden)" } + " · " + time(f.at, now, h24, zone), 13, bold = true),
                if (f.title.isEmpty()) null else Line(f.title, 12))
        }
        if (rows.isNotEmpty()) return head + rows + foot(n, d, now, h24, zone)
        val of = names(counted(d.sentinels, now))
        if (of.isEmpty()) return head + nothingYet(cs)
        // "None" is only of the ones that are named under it.
        return head + Line(if (cs) "žádné" else "none", 15, Tone.GREY) + Line(of, 13, Tone.ACCENT) + foot(n, d, now, h24, zone)
    }

    /** Only what is known of the duty; without anything the tile says so in one line, and only there. */
    fun dutyTile(n: Numbers, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(), details: Details? = null): List<Line> {
        val d = useful(n, details)
        val cs = cs(n, d)
        val rows = mutableListOf<Line>()
        for (t in d?.today.orEmpty().filter { it.to > now && (it.l1.isNotEmpty() || it.l2.isNotEmpty()) }.take(2)) {
            if (t.sentinel.isNotEmpty()) rows += Line(t.sentinel, 12, Tone.GREY)
            if (t.l1.isNotEmpty()) rows += Line("L1 ${t.l1}", 15)
            if (t.l2.isNotEmpty()) rows += Line("L2 ${t.l2}", 15)
        }
        val until = d?.dutyUntil ?: n.dutyUntil
        if (until > now) rows += Line((if (cs) "Sloužím do " else "My duty until ") + time(until, now, h24, zone), 13, Tone.GREEN)
        else d?.next?.takeIf { it.from > now }?.let {
            rows += Line((if (cs) "Moje další " else "My next ") + "${it.level} ${date(it.from, zone)}", 13)
        }
        val head = listOf(title(if (cs) "Služba dnes" else "Duty today"))
        if (rows.isEmpty()) return head + Line(if (cs) "není co zobrazit" else "nothing to show", 13, Tone.GREY)
        return head + rows
    }

    /** The words over the globe: today's numbers and the countries most attacks came from. */
    fun attacksTile(n: Numbers, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(), details: Details? = null): Pair<List<Line>, List<Line>> {
        val d = useful(n, details)
        val cs = cs(n, d)
        val a = d?.alert ?: return listOf(title(if (cs) "Útoky" else "Attacks"), Line(if (cs) "žádné údaje" else "no data", 14, Tone.GREY)) to emptyList()
        val top = listOf(title((if (cs) "Útoky dnes: " else "Attacks today: ") + a.attacks)) +
            listOfNotNull(if (a.bans >= 0) Line((if (cs) "zablokováno: " else "blocked: ") + a.bans, 12) else null)
        // Codes, as on the globe: names of countries do not fit across the lower edge of a round screen.
        val names = a.places.sortedByDescending { it.n }.take(3).joinToString(" · ") { "${it.code} ${it.n}" }
        return top to (listOfNotNull(if (names.isEmpty()) null else Line(names, 11, bold = true)) + foot(n, d, now, h24, zone))
    }

    /** The field on the watch face: critical findings, a dash without any numbers. */
    fun complication(n: Numbers, now: Long, details: Details? = null): String {
        val all = all(n, useful(n, details))
        val c = alarm(all, now)
        return if (c == 0 && counted(all, now).isEmpty()) "–" else capped(c)
    }

    /** Of whom the number is, when it is not of all of them: the name of the one, or how many of how many. */
    fun complicationTitle(n: Numbers, now: Long, details: Details? = null): String? {
        val d = useful(n, details)
        val all = all(n, d)
        val of = named(all, now)
        val total = all.size + (d?.left ?: 0)
        if (of.isEmpty() || of.size == total) return null
        return if (of.size == 1 && of[0].name.isNotEmpty()) labels(all.map { it.name }, 7)[all.indexOfFirst { it === of[0] }] else "${of.size}/$total"
    }

    /** What the field on the watch face says at one moment. */
    data class Said(val text: String, val state: State, val title: String?)

    /**
     * The field over time: each stretch between two changes with what it says, and what holds after the last change, for
     * as long as the phone sends nothing new.
     */
    fun field(n: Numbers, now: Long, zone: TimeZone = TimeZone.getDefault(), details: Details? = null): Pair<List<Triple<Long, Long, Said>>, Said> {
        fun said(t: Long) = Said(complication(n, t, details), state(n, details, t), complicationTitle(n, t, details))
        val starts = listOf(now) + changes(n, now, zone, details)
        return starts.zipWithNext().map { (from, to) -> Triple(from, to, said(from)) } to said(starts.last())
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
