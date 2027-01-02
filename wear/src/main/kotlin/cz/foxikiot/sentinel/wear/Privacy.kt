package cz.foxikiot.sentinel.wear

import org.json.JSONArray
import org.json.JSONObject

/** When the watch must not keep names and texts, and how they are taken out of what the phone sent. */
object Privacy {
    /** [received]: when the phone was last heard of; [hours] 0 is never. */
    fun expired(received: Long, hours: Int, now: Long) = hours > 0 && received > 0 && now - received >= hours * 3_600_000L

    fun hidden(json: String): String? = runCatching {
        val j = JSONObject(json)
        j.put("names", false)
        fun blank(rows: JSONArray?) {
            for (i in 0 until (rows?.length() ?: 0)) rows!!.getJSONArray(i).put(0, "").put(1, "")
        }
        blank(j.optJSONArray("findings"))
        j.put("down", JSONArray())
        j.put("today", JSONArray())
        val all = j.optJSONArray("sentinels")
        for (i in 0 until (all?.length() ?: 0)) {
            val s = all!!.getJSONObject(i)
            blank(s.optJSONArray("f"))
            s.remove("d")
            s.remove("t")
        }
        j.toString()
    }.getOrNull()
}
