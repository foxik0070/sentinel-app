package cz.foxikiot.sentinel

import android.content.Context
import android.content.Intent
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver
import cz.foxikiot.sentinel.background.Keeper
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDateTime
import java.time.ZoneId

/**
 * After a start of the phone the library hands its planned notifications over to Android again, and all that are overdue
 * come at once. Of the overdue reminders of one critical finding only the last one is left, and none when it is more than an
 * hour late; the service in the background says in one line how many findings that were. Reminders of the person and the summary come always.
 */
class StartReceiver : ScheduledNotificationBootReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            if (Keeper.wanted(context)) dropOverdue(context)
        } catch (e: Exception) { // better all of them than none
            android.util.Log.w("Sentinel", "Overdue reminders: ${e.javaClass.simpleName}")
        }
        super.onReceive(context, intent)
    }

    private fun dropOverdue(context: Context) {
        val name = "scheduled_notifications" // the store of flutter_local_notifications
        val store = context.getSharedPreferences(name, Context.MODE_PRIVATE)
        val all = JSONArray(store.getString(name, null) ?: return)
        val plans = (0 until all.length()).map { all.getJSONObject(it) }
        val (gone, tags) = overdue(plans, System.currentTimeMillis()) ?: return
        val left = JSONArray(plans.filter { it !in gone })
        store.edit().putString(name, left.toString()).commit()
        Keeper.store(context).edit().putStringSet("overdue", tags).commit()
    }

    companion object {
        /** The plans to take out of the store and the tags of the findings with nothing left; null when none is late. */
        fun overdue(plans: List<JSONObject>, now: Long): Pair<List<JSONObject>, Set<String>>? {
            val late = plans.filter { it.optString("channelId").endsWith("_critical") && !it.has("matchDateTimeComponents") && at(it) < now }.groupBy { it.getString("tag") }
            if (late.isEmpty()) return null
            val gone = late.values.flatMap { of -> of.sortedBy(::at).let { if (at(it.last()) < now - 3600_000) it else it.dropLast(1) } }
            return gone to late.filterValues { of -> of.all { it in gone } }.keys
        }

        private fun at(plan: JSONObject) =
            LocalDateTime.parse(plan.getString("scheduledDateTime")).atZone(ZoneId.of(plan.getString("timeZoneName"))).toInstant().toEpochMilli()
    }
}
