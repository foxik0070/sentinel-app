package cz.foxikiot.sentinel.wear

import org.json.JSONArray
import org.json.JSONObject

/** One Sentinel chosen for the watch; [at] is 0 when the phone has no numbers of it. */
data class Sentinel(val name: String, val critical: Int, val offline: Int, val at: Long,
                    /** It only sends notifications, so there are no numbers of it; [received] critical ones are unread on the phone. */
                    val notices: Boolean = false, val received: Int = 0)

data class Finding(val host: String, val title: String, val at: Long, val sentinel: String)

/** Who has the duty of one Sentinel until [to]. */
data class Today(val sentinel: String, val l1: String, val l2: String, val to: Long)

data class Own(val from: Long, val to: Long, val level: String)

data class Place(val code: String, val lat: Int, val lon: Int, val n: Int)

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
) {
    companion object {
        private fun <T> JSONArray?.list(of: JSONArray.(Int) -> T): List<T> = if (this == null) emptyList() else (0 until length()).map { of(it) }

        /** Null for anything that is not readable: the watch then shows the numbers alone. */
        fun parse(text: String?): Details? = try {
            val j = JSONObject(text!!)
            Details(
                lang = j.optString("lang", "en"),
                order = j.optJSONArray("order").list { getString(it) },
                names = j.optBoolean("names", true),
                sentinels = j.optJSONArray("sentinels").list { i -> getJSONObject(i).let { Sentinel(it.optString("n"), it.optInt("c"), it.optInt("o"), it.optLong("at"), it.optBoolean("q"), it.optInt("k")) } },
                findings = j.optJSONArray("findings").list { i -> getJSONArray(i).let { Finding(it.optString(0), it.optString(1), it.optLong(2), it.optString(3)) } },
                down = j.optJSONArray("down").list { i -> getJSONArray(i).let { it.optString(0) to it.optString(1) } },
                today = j.optJSONArray("today").list { i -> getJSONObject(i).let { Today(it.optString("s"), it.optString("l1"), it.optString("l2"), it.optLong("to")) } },
                next = j.optJSONObject("next")?.let { Own(it.optLong("from"), it.optLong("to"), it.optString("level")) },
                alert = j.optJSONObject("alert")?.let { a ->
                    Attacks(a.optInt("attacks"), a.optInt("bans", -1),
                        a.optJSONArray("places").list { i -> getJSONArray(i).let { Place(it.optString(0), it.optInt(1), it.optInt(2), it.optInt(3)) } })
                },
                dutyUntil = j.optLong("dutyUntil"),
                vibrate = j.optBoolean("vibrate"),
                quietFrom = j.optJSONArray("quiet")?.optInt(0) ?: 0,
                quietTo = j.optJSONArray("quiet")?.optInt(1) ?: 0,
                newest = j.optLong("newest"),
                left = j.optInt("left"),
            )
        } catch (e: Exception) {
            null
        }
    }
}
