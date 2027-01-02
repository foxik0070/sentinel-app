package cz.foxikiot.sentinel.wear

import java.util.TimeZone

/**
 * One row of a card. With [value] it is a row of two columns with a bar of [share]; [globe] stands for the globe. [color]
 * is the one of the Sentinel the row is about, instead of [tone]; [marks] are dots of several of them before the words.
 */
data class Item(val text: String, val size: Int, val tone: Tone = Tone.TEXT, val bold: Boolean = false, val value: String = "",
                val share: Float = 0f, val globe: Boolean = false, val color: Int? = null, val marks: List<Int> = emptyList())

/** Rows that belong together. [dot] is the state of the one Sentinel they are about, [plain] has no background, [chip] is small and quiet. */
data class Card(val rows: List<Item>, val dot: Tone? = null, val plain: Boolean = false, val chip: Boolean = false,
                /** A finding one can ask the phone about; empty for none. */
                val ref: String = "")

enum class Kind { OVERVIEW, SENTINELS, FINDINGS, DUTY, ALERT, GLOBE, COUNTRIES, OFFLINE }

data class Page(val kind: Kind, val title: String, val cards: List<Card>)

/** All Sentinels, or one of them: what the pages are about. [places] are the ones of its globe. */
data class Scope(val name: String, val color: Int?, val state: State, val pages: List<Page>, val places: List<Place>)

/** What the application shows, without anything of Android, so that it can be tested and previewed. Only to read. */
object Screen {
    private const val COUNTRIES = 6

    /**
     * The colours of the Sentinels in the order of the phone, told apart on black also without seeing red and green, and
     * none of them the red, green or amber of a state. After the last one they repeat.
     */
    private val COLORS = intArrayOf(0xFF56B4E9.toInt(), 0xFFE69F00.toInt(), 0xFFCC79A7.toInt(), 0xFFF0E442.toInt(), 0xFFFFFFFF.toInt(), 0xFF9E8CFF.toInt())

    fun color(index: Int) = COLORS[index % COLORS.size]

    private const val PLACES = 40

    /** The places of all Sentinels together, each with the ones that were attacked from there. */
    fun places(d: Details): List<Place> {
        if (d.sentinels.none { it.alert != null }) return d.alert?.places.orEmpty()
        val sum = LinkedHashMap<String, Place>()
        d.sentinels.forEachIndexed { i, s ->
            for (p in s.alert?.places.orEmpty()) {
                val had = sum[p.code]
                sum[p.code] = p.copy(n = p.n + (had?.n ?: 0), by = (had?.by.orEmpty() + i).distinct())
            }
        }
        return sum.values.sortedByDescending { it.n }.take(PLACES)
    }

    /**
     * What a swipe to the side goes through: all Sentinels together first, then each of them. Only one view with a single
     * Sentinel, or with a phone that does not send them apart.
     */
    fun scopes(n: Numbers, details: Details?, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(),
               country: (String) -> String = { it }): List<Scope> {
        val d = Face.useful(n, details)
        val cs = (d?.lang ?: n.lang) == "cs"
        val several = d != null && d.apart && d.sentinels.size > 1
        val whole = if (cs) "Vše" else "All"
        val name = d?.sentinels?.singleOrNull()?.name?.takeIf { it.isNotEmpty() } ?: whole
        val all = Scope(if (d == null) "" else name, null, Face.state(n, details, now),
            pages(n, details, now, h24, zone, country, marked = several), d?.let { if (several) places(it) else it.alert?.places }.orEmpty())
        if (!several) return listOf(all)
        return listOf(all) + d!!.sentinels.mapIndexed { i, s ->
            val own = d.only(i)
            val numbers = Numbers(s.critical, s.offline, s.at, s.dutyUntil, d.lang)
            // The places of one are drawn in its colour.
            val places = s.alert?.places.orEmpty().map { it.copy(by = listOf(i)) }
            val why = when {
                s.notices -> if (cs) "Posílá jen upozornění, čísla o něm telefon nemá." else "It only sends notifications, the phone has no numbers of it."
                s.at <= 0 -> if (cs) "Zatím od něj nic nepřišlo, otevřete Sentinel v telefonu." else "Nothing has come from it yet, open Sentinel on the phone."
                else -> null
            }
            Scope(s.name.ifEmpty { "Sentinel ${i + 1}" }, color(i), Face.state(numbers, own, now),
                if (why == null) pages(numbers, own, now, h24, zone, country) else without(why, s, now, h24, zone, cs), places)
        }
    }

    /** The view of a Sentinel without numbers: why, and the critical notifications of one that only sends them. */
    private fun without(why: String, s: Sentinel, now: Long, h24: Boolean, zone: TimeZone, cs: Boolean): List<Page> {
        val rows = listOfNotNull(Item(why, 15, Tone.GREY),
            if (s.received > 0) Item(Face.critical(s.received, cs), 18, Tone.RED, bold = true) else null)
        val findings = if (s.findings.isEmpty()) null
        else Page(Kind.FINDINGS, if (cs) "Poslední kritické" else "Last critical", s.findings.map { found(it, now, h24, zone, cs, null) })
        return listOfNotNull(Page(Kind.OVERVIEW, "", listOf(Card(rows, plain = true))), findings)
    }

    private fun found(f: Finding, now: Long, h24: Boolean, zone: TimeZone, cs: Boolean, color: Int?) = Card(listOfNotNull(
        Item(f.host.ifEmpty { if (cs) "(skryto)" else "(hidden)" }, 16, bold = true),
        if (f.title.isNotEmpty()) Item(f.title, 14) else null,
        Item(Face.time(f.at, now, h24, zone) + if (f.sentinel.isEmpty()) "" else " · ${f.sentinel}", 12, Tone.GREY, color = color)), ref = f.ref)

    /**
     * The first page says the overall state and of whom it is, the others are the chosen sections in the order of the
     * person. A section that could only say that something is not known is not there at all.
     */
    fun pages(n: Numbers, details: Details?, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(),
              country: (String) -> String = { it }, marked: Boolean = false): List<Page> {
        val d = Face.useful(n, details)
        val cs = (d?.lang ?: n.lang) == "cs"
        fun at(t: Long) = Face.time(t, now, h24, zone)
        fun say(c: String, e: String) = if (cs) c else e
        fun grey(text: String, size: Int = 14) = Item(text, size, Tone.GREY)

        val first = Face.head(n, d, now, h24, zone).map { Item(it.text, it.size, it.tone, it.bold) }.toMutableList()
        if (d == null) {
            if (n.at > 0 && !Face.old(n, now)) first += grey(say("stav z ", "as of ") + at(n.at))
            val cards = mutableListOf(Card(first, plain = true))
            if (n.at > 0) cards += Card(listOf(grey(say("Další údaje pošle Sentinel v telefonu od verze 2026.12.018.",
                "The rest comes from Sentinel on the phone, 2026.12.018 and newer."))))
            return listOf(Page(Kind.OVERVIEW, "", cards))
        }
        val all = d.sentinels
        val fresh = Face.counted(all, now)
        val complete = all.isNotEmpty() && fresh.size == all.size
        // Where several are together, each is said in its own colour.
        fun colorOf(name: String) = if (marked) all.indexOfFirst { it.name == name }.takeIf { it >= 0 }?.let(::color) else null
        val legend = if (!marked) emptyList() else all.mapIndexed { i, s -> Item(s.name, 12, color = color(i), marks = listOf(color(i))) }
        if (fresh.isNotEmpty()) first += grey(say("stav z ", "as of ") + at(fresh.minOf { it.at }), 13)
        if (d.left > 0 && all.isNotEmpty()) first += grey(Face.chosenOnly(cs), 12)
        val chips = Face.quiet(n, d, now, h24, zone).map { line ->
            val who = line.of.takeIf { marked && it >= 0 }
            Card(listOf(Item(line.text, line.size, line.tone, marks = listOfNotNull(who?.let(::color)))), chip = true)
        }
        val pages = mutableListOf(Page(Kind.OVERVIEW, "", listOf(Card(first, plain = true)) + chips))

        fun nothing(text: String) = listOf(Card(listOf(grey(text, 16))))
        for (section in d.order) when (section) {
            "numbers" -> if (all.isNotEmpty()) {
                pages += Page(Kind.SENTINELS, say("Sentinely", "Sentinels"), all.map { s ->
                    val name = Item(s.name, 16, bold = true, color = colorOf(s.name))
                    when {
                        s in fresh -> Card(listOf(name,
                            Item(Face.critical(s.critical, cs) + " · offline " + Face.capped(s.offline), 15),
                            grey(Face.age(s.at, now, cs, h24, zone), 13)), dot = if (s.critical > 0) Tone.RED else Tone.GREEN)
                        s.notices -> Card(listOfNotNull(name, grey(say("jen upozornění", "notifications only")),
                            if (s.received > 0) Item(Face.critical(s.received, cs), 15, Tone.RED) else null),
                            dot = if (s.received > 0) Tone.RED else Tone.GREY)
                        s.at <= 0 -> Card(listOf(name, grey(say("bez údajů", "no data"))), dot = Tone.GREY)
                        else -> Card(listOf(name, grey(say("staré údaje z ", "old data from ") + at(s.at), 13)), dot = Tone.GREY)
                    }
                })
            }
            "findings" -> if (d.findings.isNotEmpty() || complete) pages += Page(Kind.FINDINGS, say("Poslední kritické", "Last critical"),
                if (d.findings.isEmpty()) nothing(say("žádné", "none"))
                else d.findings.map { f -> found(f, now, h24, zone, cs, colorOf(f.sentinel)) })
            "duty" -> {
                val cards = mutableListOf<Card>()
                for (t in d.today.filter { it.to > now && (it.l1.isNotEmpty() || it.l2.isNotEmpty()) }) cards += Card(listOfNotNull(
                    if (t.sentinel.isNotEmpty()) grey(t.sentinel, 13).copy(color = colorOf(t.sentinel)) else null,
                    if (t.l1.isNotEmpty()) Item("L1 ${t.l1}", 16) else null,
                    if (t.l2.isNotEmpty()) Item("L2 ${t.l2}", 16) else null))
                if (d.dutyUntil > now) cards += Card(listOf(Item(say("Sloužím do ", "My duty until ") + at(d.dutyUntil), 15, Tone.GREEN)))
                d.next?.takeIf { it.from > now }?.let {
                    cards += Card(listOf(grey(say("Moje další", "My next"), 13),
                        Item("${it.level}, ${Face.date(it.from, zone)} " + at(it.from).substringAfter(". "), 15)))
                }
                if (cards.isNotEmpty()) pages += Page(Kind.DUTY, say("Služba dnes", "Duty today"), cards)
            }
            "alert" -> d.alert?.let { a ->
                fun stat(value: Int, words: String) = Card(listOf(Item(value.toString(), 28, bold = true), grey(words, 13)))
                val apart = all.mapIndexedNotNull { i, s ->
                    s.alert?.takeIf { marked }?.let { Item(s.name, 14, color = color(i), value = it.attacks.toString(), share = it.attacks.toFloat() / a.attacks.coerceAtLeast(1), marks = listOf(color(i))) }
                }
                pages += Page(Kind.ALERT, "Alert", listOfNotNull(
                    stat(a.attacks, say("útoků dnes", "attacks today")),
                    if (a.bans >= 0) stat(a.bans, say("zablokováno dnes", "blocked today")) else null,
                    if (apart.isEmpty()) null else Card(apart)))
                val places = if (marked) places(d) else a.places
                if (places.isNotEmpty()) {
                    pages += Page(Kind.GLOBE, say("Odkud za 24 h", "Sources, 24 h"),
                        listOf(Card(listOf(Item("", 0, globe = true)) + legend, plain = true)))
                    val top = places.sortedByDescending { it.n }.take(COUNTRIES)
                    val most = top.first().n.coerceAtLeast(1)
                    pages += Page(Kind.COUNTRIES, say("Země za 24 h", "Countries, 24 h"),
                        listOfNotNull(Card(top.map { p -> Item(country(p.code), 14, value = p.n.toString(), share = p.n.toFloat() / most, marks = p.by.map(::color)) }),
                            if (legend.isEmpty()) null else Card(legend, chip = true)))
                }
            }
            "offline" -> {
                val count = fresh.sumOf { it.offline }
                val cards = when {
                    d.down.isNotEmpty() -> d.down.map { (host, sentinel) ->
                        Card(listOfNotNull(Item(host, 15), if (sentinel.isEmpty()) null else grey(sentinel, 12).copy(color = colorOf(sentinel))))
                    }
                    !d.names && count > 0 -> nothing("$count, " + say("jména jsou skrytá", "names are hidden"))
                    // "None" says of whom.
                    fresh.isNotEmpty() && count == 0 -> listOf(Card(listOfNotNull(grey(say("žádný", "none"), 16),
                        if (complete) null else Item(fresh.joinToString(" · ") { it.name }, 13, Tone.ACCENT))))
                    else -> emptyList()
                }
                if (cards.isNotEmpty()) pages += Page(Kind.OFFLINE, say("Stroje offline", "Machines offline"), cards)
            }
        }
        return pages
    }
}
