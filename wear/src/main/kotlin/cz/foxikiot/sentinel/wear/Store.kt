package cz.foxikiot.sentinel.wear

import android.app.KeyguardManager
import android.content.Context
import android.net.Uri
import com.google.android.gms.wearable.Wearable
import java.util.Locale

/** What the phone has sent last, kept for the tile, the complication and the application. */
object Store {
    fun prefs(context: Context) = context.getSharedPreferences("numbers", Context.MODE_PRIVATE)

    fun read(context: Context): Numbers = prefs(context).let {
        Numbers(it.getInt("critical", 0), it.getInt("offline", 0), it.getLong("at", 0), it.getLong("dutyUntil", 0),
            it.getString("lang", null) ?: Locale.getDefault().language) // before the phone has said anything
    }

    fun write(context: Context, n: Numbers) = prefs(context).edit()
        .putLong("received", System.currentTimeMillis())
        .putInt("critical", n.critical).putInt("offline", n.offline).putLong("at", n.at).putLong("dutyUntil", n.dutyUntil).putString("lang", n.lang)
        .apply()

    /**
     * What the phone sent, without names and texts when it asks for that and the watch has no screen lock, or when the
     * phone has not been heard of for too long; then they are also erased, here and in the Data Layer, from which the
     * phone's next hand-over brings them back.
     */
    fun details(context: Context): Details? {
        val json = Vault.device.open(prefs(context).getString("details", null)) ?: return null
        val d = Details.parse(json) ?: return null
        val gone = Privacy.expired(prefs(context).getLong("received", 0), d.wipeHours, System.currentTimeMillis())
        val open = d.lockOnly && context.getSystemService(KeyguardManager::class.java)?.isDeviceSecure == false
        if (!gone && !open) return d
        val bare = Privacy.hidden(json) ?: return null
        if (gone && d.names) erase(context, bare)
        return Details.parse(bare)
    }

    private fun erase(context: Context, bare: String) {
        prefs(context).edit().putString("details", Vault.device.seal(bare)).putBoolean("erased", true).apply()
        Wearable.getDataClient(context).deleteDataItems(Uri.parse("wear://*/sentinel/details"))
    }

    fun writeDetails(context: Context, json: String?) = prefs(context).edit()
        .putString("details", json?.let { Vault.device.seal(it) }).putLong("received", System.currentTimeMillis()).putBoolean("erased", false).apply()

    /** Whether a deletion in the Data Layer is the watch's own erasing, which must not take the rest away. */
    fun erased(context: Context) = prefs(context).getBoolean("erased", false)

    /** The time of the newest critical finding heard of; null before the first. */
    fun heard(context: Context): Long? = prefs(context).let { if (it.contains("heard")) it.getLong("heard", 0) else null }

    fun hear(context: Context, at: Long) = prefs(context).edit().putLong("heard", maxOf(at, heard(context) ?: 0)).apply()
}
