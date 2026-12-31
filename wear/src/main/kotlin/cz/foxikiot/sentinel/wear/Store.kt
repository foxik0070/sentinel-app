package cz.foxikiot.sentinel.wear

import android.content.Context
import java.util.Locale

/** The last numbers of the phone, kept for the tile and the complication. */
object Store {
    private fun prefs(context: Context) = context.getSharedPreferences("numbers", Context.MODE_PRIVATE)

    fun read(context: Context): Numbers = prefs(context).let {
        Numbers(it.getInt("critical", 0), it.getInt("offline", 0), it.getLong("at", 0), it.getLong("dutyUntil", 0),
            it.getString("lang", null) ?: Locale.getDefault().language) // before the phone has said anything
    }

    fun write(context: Context, n: Numbers) = prefs(context).edit()
        .putInt("critical", n.critical).putInt("offline", n.offline).putLong("at", n.at).putLong("dutyUntil", n.dutyUntil).putString("lang", n.lang)
        .apply()
}
