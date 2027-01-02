package cz.foxikiot.sentinel.wear

import org.json.JSONArray
import org.json.JSONObject

/** One Sentinel chosen for the watch; [at] is 0 when the phone has no numbers of it. */
data class Sentinel(val name: String, val critical: Int, val offline: Int, val at: Long,
                    /** It only sends notifications, so there are no numbers of it; [received] critical ones are unread on the phone. */
                    val notices: Boolean = false, val received: Int = 0,
                    /** The rest is for the view of this one alone, sent when there are several. */
                    val findings: List<Finding> = emptyList(), val down: List<String> = emptyList(), val today: Today? = null,
                    val next: Own? = null, val dutyUntil: Long = 0, val alert: Attacks? = null)

/** [ref] names the finding to the phone without saying what it is; empty from an older phone. */
data class Finding(val host: String, val title: String, val at: Long, val sentinel: String, val ref: String = "")

/** Who has the duty of one Sentinel until [to]. */
data class Today(val sentinel: String, val l1: String, val l2: String, val to: Long)

data class Own(val from: Long, val to: Long, val level: String)

/** [by]: which Sentinels were attacked from there, as their positions among the chosen ones; empty when not said apart. */
data class Place(val code: String, val lat: Int, val lon: Int, val n: Int, val by: List<Int> = emptyList())

/** [bans] is -1 when not known. */
data class Attacks(val attacks: Int, val bans: Int, val places: List<Place>)

/** All that a phone of 2026.12.018 sends besides the numbers, see lib/services/watch.dart. */
data class Details(
    val lang: String = "en",
    val order: List<String> = emptyList(),
    val names: Boolean = true,
    val sentinels: List<Sentinel> = emptyList(),
    val findings: List<Finding> = emptyList(),
    val down: List<Pair<String, String>> = emptyList(),
    val today: List<Today> = emptyList(),
    val next: Own? = null,
    val alert: Attacks? = null,
    val dutyUntil: Long = 0,
    val vibrate: Boolean = false,
    val quietFrom: Int = 0,
    val quietTo: Int = 0,
    val newest: Long = 0,
    /** How many Sentinels the person switched off for the watch. */
    val left: Int = 0,
    /** The phone sends what the view of one Sentinel needs; one of 2027.01.003 and older does not. */
    val apart: Boolean = false,
    /** After how many hours without the phone names are erased; 0 never. */
    val wipeHours: Int = 24,
    val lockOnly: Boolean = false,
    /** The person allowed "I know about it" from the watch. */
    val ack: Boolean = false,
    /** The watch shows its own notification of a new critical finding. */
    val own: Boolean = false,
) {
    /** What the watch knows of the Sentinel at [index] alone. */
    fun only(index: Int): Details {
        val s = sentinels[index]
        return copy(sentinels = listOf(s), findings = s.findings, down = s.down.map { it to "" }, today = listOfNotNull(s.today),
            next = s.next, dutyUntil = s.dutyUntil, alert = s.alert, left = 0)
    }

    companion object {
        private fun <T> JSONArray?.list(of: JSONArray.(Int) -> T): List<T> = if (this == null) emptyList() else (0 until length()).map { of(it) }

        private fun own(o: JSONObject) = Own(o.optLong("from"), o.optLong("to"), o.optString("level"))

        private fun attacks(a: JSONObject) = Attacks(a.optInt("attacks"), a.optInt("bans", -1),
            a.optJSONArray("places").list { i -> getJSONArray(i).let { Place(it.optString(0), it.optInt(1), it.optInt(2), it.optInt(3)) } })

        private fun sentinel(o: JSONObject) = Sentinel(o.optString("n"), o.optInt("c"), o.optInt("o"), o.optLong("at"), o.optBoolean("q"), o.optInt("k"),
            findings = o.optJSONArray("f").list { i -> getJSONArray(i).let { Finding(it.optString(0), it.optString(1), it.optLong(2), "", it.optString(3)) } },
            down = o.optJSONArray("d").list { getString(it) },
            today = o.optJSONObject("t")?.let { Today("", it.optString("l1"), it.optString("l2"), it.optLong("to")) },
            next = o.optJSONObject("next")?.let(::own),
            dutyUntil = o.optLong("u"),
            alert = o.optJSONObject("a")?.let(::attacks))

        /** Null for anything that is not readable: the watch then shows the numbers alone. */
        fun parse(text: String?): Details? = try {
            val j = JSONObject(text!!)
            Details(
                lang = j.optString("lang", "en"),
                order = j.optJSONArray("order").list { getString(it) },
                names = j.optBoolean("names", true),
                sentinels = j.optJSONArray("sentinels").list { sentinel(getJSONObject(it)) },
                findings = j.optJSONArray("findings").list { i -> getJSONArray(i).let { Finding(it.optString(0), it.optString(1), it.optLong(2), it.optString(3), it.optString(4)) } },
                down = j.optJSONArray("down").list { i -> getJSONArray(i).let { it.optString(0) to it.optString(1) } },
                today = j.optJSONArray("today").list { i -> getJSONObject(i).let { Today(it.optString("s"), it.optString("l1"), it.optString("l2"), it.optLong("to")) } },
                next = j.optJSONObject("next")?.let(::own),
                alert = j.optJSONObject("alert")?.let(::attacks),
                dutyUntil = j.optLong("dutyUntil"),
                vibrate = j.optBoolean("vibrate"),
                quietFrom = j.optJSONArray("quiet")?.optInt(0) ?: 0,
                quietTo = j.optJSONArray("quiet")?.optInt(1) ?: 0,
                newest = j.optLong("newest"),
                left = j.optInt("left"),
                apart = j.optInt("v") >= 2,
                wipeHours = j.optInt("wipe", 24),
                lockOnly = j.optBoolean("lockOnly"),
                ack = j.optBoolean("ack"),
                own = j.optBoolean("own"),
            )
        } catch (e: Exception) {
            null
        }
    }
}
