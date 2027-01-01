package cz.foxikiot.sentinel.wear

import java.util.TimeZone

/** One row of a card. With [value] it is a row of two columns with a bar of [share]; [globe] stands for the globe. */
data class Item(val text: String, val size: Int, val tone: Tone = Tone.TEXT, val bold: Boolean = false, val value: String = "",
                val share: Float = 0f, val globe: Boolean = false)

/** Rows that belong together. [dot] is the state of the one Sentinel they are about, [plain] has no background, [chip] is small and quiet. */
data class Card(val rows: List<Item>, val dot: Tone? = null, val plain: Boolean = false, val chip: Boolean = false)

enum class Kind { OVERVIEW, SENTINELS, FINDINGS, DUTY, ALERT, GLOBE, COUNTRIES, OFFLINE }

data class Page(val kind: Kind, val title: String, val cards: List<Card>)

/** What the application shows, without anything of Android, so that it can be tested and previewed. Only to read. */
object Screen {
    private const val COUNTRIES = 6

    /**
     * The first page says the overall state and of whom it is, the others are the chosen sections in the order of the
     * person. A section that could only say that something is not known is not there at all.
     */
    fun pages(n: Numbers, details: Details?, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(),
              country: (String) -> String = { it }): List<Page> {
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
        if (fresh.isNotEmpty()) first += grey(say("stav z ", "as of ") + at(fresh.minOf { it.at }), 13)
        if (d.left > 0 && all.isNotEmpty()) first += grey(Face.chosenOnly(cs), 12)
        val chips = Face.quiet(n, d, now, h24, zone).map { Card(listOf(Item(it.text, it.size, it.tone)), chip = true) }
        val pages = mutableListOf(Page(Kind.OVERVIEW, "", listOf(Card(first, plain = true)) + chips))

        fun of(s: String) = if (s.isEmpty()) "" else " · $s"
        fun nothing(text: String) = listOf(Card(listOf(grey(text, 16))))
        for (section in d.order) when (section) {
            "numbers" -> if (all.isNotEmpty()) {
                pages += Page(Kind.SENTINELS, say("Sentinely", "Sentinels"), all.map { s ->
                    val name = Item(s.name, 16, bold = true)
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
                else d.findings.map { f ->
                    Card(listOfNotNull(Item(f.host.ifEmpty { say("(skryto)", "(hidden)") }, 16, bold = true),
                        if (f.title.isNotEmpty()) Item(f.title, 14) else null,
                        grey(at(f.at) + of(f.sentinel), 12)))
                })
            "duty" -> {
                val cards = mutableListOf<Card>()
                for (t in d.today.filter { it.to > now && (it.l1.isNotEmpty() || it.l2.isNotEmpty()) }) cards += Card(listOfNotNull(
                    if (t.sentinel.isNotEmpty()) grey(t.sentinel, 13) else null,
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
                pages += Page(Kind.ALERT, "Alert", listOfNotNull(
                    stat(a.attacks, say("útoků dnes", "attacks today")),
                    if (a.bans >= 0) stat(a.bans, say("zablokováno dnes", "blocked today")) else null))
                if (a.places.isNotEmpty()) {
                    pages += Page(Kind.GLOBE, say("Odkud za 24 h", "Sources, 24 h"), listOf(Card(listOf(Item("", 0, globe = true)), plain = true)))
                    val top = a.places.sortedByDescending { it.n }.take(COUNTRIES)
                    val most = top.first().n.coerceAtLeast(1)
                    pages += Page(Kind.COUNTRIES, say("Země za 24 h", "Countries, 24 h"),
                        listOf(Card(top.map { Item(country(it.code), 14, value = it.n.toString(), share = it.n.toFloat() / most) })))
                }
            }
            "offline" -> {
                val count = fresh.sumOf { it.offline }
                val cards = when {
                    d.down.isNotEmpty() -> d.down.map { (host, sentinel) ->
                        Card(listOfNotNull(Item(host, 15), if (sentinel.isEmpty()) null else grey(sentinel, 12)))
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
