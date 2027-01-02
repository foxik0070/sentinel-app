package cz.foxikiot.sentinel.watchlink

import org.json.JSONObject

/** What goes on /sentinel/numbers, the item every version of the watch application reads. */
data class Numbers(val critical: Int, val offline: Int, val at: Long, val dutyUntil: Long, val lang: String)

/** The numbers kept for the widget, used when the app has prepared nothing else. */
data class Kept(val critical: Int = 0, val offline: Int = 0, val at: Long = 0, val dutyUntil: Long = 0, val lang: String = "en")

/**
 * The numbers of the chosen Sentinels; without them (nothing prepared, or not readable), the ones of the widget. A watch
 * application that knows only the numbers must not say "all well" without one of the Sentinels: then it gets none.
 */
fun numbersOf(details: String?, kept: Kept): Numbers {
    val chosen = details?.let { runCatching { JSONObject(it) }.getOrNull() }
    val unknown = chosen != null && chosen.optInt("missing") > 0 && chosen.optInt("critical") == 0
    val at = if (unknown) 0L else chosen?.optLong("at") ?: kept.at
    return Numbers(
        if (at <= 0) 0 else chosen?.optInt("critical") ?: kept.critical,
        if (at <= 0) 0 else chosen?.optInt("offline") ?: kept.offline,
        at, chosen?.optLong("dutyUntil") ?: kept.dutyUntil, kept.lang)
}
