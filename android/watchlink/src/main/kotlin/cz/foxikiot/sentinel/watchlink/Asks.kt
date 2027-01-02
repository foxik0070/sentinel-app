package cz.foxikiot.sentinel.watchlink

import org.json.JSONObject

data class Ask(val what: String, val ref: String)

object Asks {
    private val REF = Regex("[0-9a-f]{0,32}")

    /** What the watch is told at once; [taken]: the service in the background has the request. "I know about it" says
     *  nothing then: only the answer of the Sentinel does. */
    fun queued(what: String, taken: Boolean): String? = when {
        !taken -> "nobackground"
        what == "ack" -> null
        else -> "done"
    }

    /** Only what the watch application of this version says; anything else is nothing. */
    fun parse(data: ByteArray): Ask? = runCatching {
        val j = JSONObject(String(data))
        Ask(j.getString("do"), j.optString("ref")).takeIf {
            it.what in setOf("open", "ack", "refresh") && REF.matches(it.ref) && (it.what == "refresh" || it.ref.isNotEmpty())
        }
    }.getOrNull()
}
