package cz.foxikiot.sentinel.wear

import android.content.Context
import java.util.Locale

/** What the phone has sent last, kept for the tile, the complication and the application. */
object Store {
    fun prefs(context: Context) = context.getSharedPreferences("numbers", Context.MODE_PRIVATE)

    fun read(context: Context): Numbers = prefs(context).let {
        Numbers(it.getInt("critical", 0), it.getInt("offline", 0), it.getLong("at", 0), it.getLong("dutyUntil", 0),
            it.getString("lang", null) ?: Locale.getDefault().language) // before the phone has said anything
    }

    fun write(context: Context, n: Numbers) = prefs(context).edit()
        .putInt("critical", n.critical).putInt("offline", n.offline).putLong("at", n.at).putLong("dutyUntil", n.dutyUntil).putString("lang", n.lang)
        .apply()

    fun details(context: Context): Details? = Details.parse(prefs(context).getString("details", null))

    fun writeDetails(context: Context, json: String?) = prefs(context).edit().putString("details", json).apply()

    /** The time of the newest critical finding heard of; null before the first. */
    fun heard(context: Context): Long? = prefs(context).let { if (it.contains("heard")) it.getLong("heard", 0) else null }

    fun hear(context: Context, at: Long) = prefs(context).edit().putLong("heard", maxOf(at, heard(context) ?: 0)).apply()
}
