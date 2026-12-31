package cz.foxikiot.sentinel.wear

import java.util.TimeZone

/** One thing of the screen of the application, from top to bottom; [globe] stands for the globe. */
data class Item(val text: String, val size: Int, val tone: Tone = Tone.TEXT, val bold: Boolean = false, val gap: Boolean = false, val globe: Boolean = false)

/** What the application shows, without anything of Android, so that it can be tested and previewed. Only to read. */
object Screen {
    private const val COUNTRIES = 6

    private fun title(text: String) = Item(text, 15, Tone.ACCENT, bold = true, gap = true)

    fun items(n: Numbers, details: Details?, now: Long, h24: Boolean = true, zone: TimeZone = TimeZone.getDefault(),
              country: (String) -> String = { it }): List<Item> {
        val d = Face.useful(n, details)
        val cs = (d?.lang ?: n.lang) == "cs"
        fun at(t: Long) = Face.time(t, now, h24, zone)
        fun say(c: String, e: String) = if (cs) c else e
        val out = Face.head(n, d, now, h24, zone).map { Item(it.text, it.size, it.tone, it.bold) }.toMutableList()
        if (d == null) {
            if (n.at > 0 && !Face.old(n, now)) out += Item(say("stav z ", "as of ") + at(n.at), 14, Tone.GREY)
            if (n.at > 0) out += Item(say("Další údaje pošle Sentinel v telefonu od verze 2026.12.018.",
                "The rest comes from Sentinel on the phone, 2026.12.018 and newer."), 14, Tone.GREY, gap = true)
            return out
        }
        val all = d.sentinels
        val fresh = all.filter { Face.current(it, now) }
        val complete = all.isNotEmpty() && fresh.size == all.size
        if (fresh.isNotEmpty()) out += Item(say("stav z ", "as of ") + at(fresh.minOf { it.at }), 14, Tone.GREY)
        fun of(s: String) = if (s.isEmpty()) "" else " · $s"
        for (section in d.order) when (section) {
            "numbers" -> if (all.isNotEmpty()) {
                out += title(say("Sentinely", "Sentinels"))
                for (s in all) {
                    out += Item(s.name, 17, bold = true)
                    out += if (Face.current(s, now)) Item(say("kritické ", "critical ") + Face.capped(s.critical) + " · offline " + Face.capped(s.offline), 16)
                    else if (s.at <= 0) Item(say("bez údajů", "no data"), 16, Tone.GREY)
                    else Item(say("staré údaje z ", "old data from ") + at(s.at), 16, Tone.GREY)
                }
            }
            "findings" -> {
                out += title(say("Poslední kritické", "Last critical"))
                if (d.findings.isEmpty()) out += Item(if (complete) say("žádné", "none") else say("nejsou známé", "not known"), 16, Tone.GREY)
                for (f in d.findings) {
                    out += Item(f.host.ifEmpty { say("(skryto)", "(hidden)") }, 17, bold = true, gap = true)
                    if (f.title.isNotEmpty()) out += Item(f.title, 16)
                    out += Item(at(f.at) + of(f.sentinel), 13, Tone.GREY)
                }
            }
            "duty" -> {
                out += title(say("Služba dnes", "Duty today"))
                val running = d.today.filter { it.to > now }
                if (running.isEmpty()) out += Item(if (!d.names) say("jména jsou skrytá", "names are hidden") else say("není známá", "not known"), 16, Tone.GREY)
                for (t in running) {
                    if (t.sentinel.isNotEmpty()) out += Item(t.sentinel, 14, Tone.GREY)
                    if (t.l1.isNotEmpty()) out += Item("L1 ${t.l1}", 17)
                    if (t.l2.isNotEmpty()) out += Item("L2 ${t.l2}", 17)
                }
                if (d.dutyUntil > now) out += Item(say("Sloužím do ", "My duty until ") + at(d.dutyUntil), 16, Tone.GREEN)
                d.next?.takeIf { it.from > now }?.let {
                    out += Item(say("Moje další: ", "My next: ") + "${it.level}, ${Face.date(it.from, zone)} " + at(it.from).substringAfter(". "), 16, gap = true)
                }
            }
            "alert" -> d.alert?.let { a ->
                out += title("Alert")
                out += Item(say("Útoky dnes: ", "Attacks today: ") + a.attacks, 17)
                if (a.bans >= 0) out += Item(say("Zablokováno dnes: ", "Blocked today: ") + a.bans, 17)
                if (a.places.isNotEmpty()) {
                    out += Item("", 0, globe = true)
                    out += Item(say("Odkud za 24 h", "Sources, 24 h"), 13, Tone.GREY)
                    for (p in a.places.sortedByDescending { it.n }.take(COUNTRIES)) out += Item("${country(p.code)}  ${p.n}", 16)
                }
            }
            "offline" -> {
                out += title(say("Stroje offline", "Machines offline"))
                val count = fresh.sumOf { it.offline }
                for ((host, sentinel) in d.down) out += Item(host + of(sentinel), 16)
                if (d.down.isEmpty()) out += when {
                    !d.names && count > 0 -> Item("$count, " + say("jména jsou skrytá", "names are hidden"), 16, Tone.GREY)
                    complete && count == 0 -> Item(say("žádný", "none"), 16, Tone.GREY)
                    else -> Item(say("nejsou známé", "not known"), 16, Tone.GREY)
                }
            }
        }
        return out
    }
}
