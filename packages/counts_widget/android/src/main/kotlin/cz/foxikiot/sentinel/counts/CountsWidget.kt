package cz.foxikiot.sentinel.counts

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.text.format.DateFormat
import android.text.format.DateUtils
import android.widget.RemoteViews
import java.util.Date

/**
 * Two numbers and the time they come from; the larger size adds the last critical finding. Anybody who looks at the
 * phone sees it: the app sends no words of the finding while its lock is on.
 */
open class CountsWidget : AppWidgetProvider() {
    protected open val layout: Int get() = R.layout.counts_widget

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = manager.updateAppWidget(ids, draw(context, layout))

    companion object {
        const val STORE = "counts_widget"
        const val OPENED = "counts_widget_opened"
        private const val OLD_AFTER = 45 * 60 * 1000L

        private fun sizes() = listOf(CountsWidget(), CountsWidgetLarge(), DutyWidget())

        private fun ids(context: Context, size: CountsWidget): IntArray =
            AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, size.javaClass))

        fun placed(context: Context): Boolean = sizes().any { ids(context, it).isNotEmpty() }

        fun dutyPlaced(context: Context) = ids(context, DutyWidget()).isNotEmpty()

        fun update(context: Context) {
            for (size in sizes()) {
                val ids = ids(context, size)
                if (ids.isNotEmpty()) AppWidgetManager.getInstance(context).updateAppWidget(ids, draw(context, size.layout))
            }
        }

        private fun draw(context: Context, layout: Int): RemoteViews {
            val store = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, layout)
            // From Android 12 the launcher follows the light and the dark look by itself.
            fun colour(view: Int, id: Int) =
                if (Build.VERSION.SDK_INT >= 31) views.setColor(view, "setTextColor", id) else views.setTextColor(view, context.getColor(id))
            if (layout == R.layout.duty_widget) {
                val at = store.getLong("dutyAt", 0)
                val duty = store.getString("duty", "")!!
                if (duty.isNotEmpty()) views.setTextViewText(R.id.duty, duty)
                views.setTextViewText(R.id.last, if (at > 0) DateFormat.getTimeFormat(context).format(Date(at)) else "")
                colour(R.id.duty, if (System.currentTimeMillis() - at > DUTY_OLD_AFTER) R.color.counts_muted else R.color.counts_text)
                open(context, views)
                return views
            }
            val at = store.getLong("at", 0)
            views.setTextViewText(R.id.critical_label, store.getString("criticalLabel", ""))
            views.setTextViewText(R.id.offline_label, store.getString("offlineLabel", ""))
            shown(at, store.getInt("critical", 0), store.getInt("offline", 0), store.getBoolean("partial", false), System.currentTimeMillis(), OLD_AFTER)?.let {
                views.setTextViewText(R.id.critical, it.critical)
                views.setTextViewText(R.id.offline, it.offline)
                colour(R.id.critical, (if (it.old) R.color.counts_muted else if (it.alarm) R.color.counts_red else R.color.counts_text))
                colour(R.id.offline, (if (it.old) R.color.counts_muted else R.color.counts_text))
                val time = DateFormat.getTimeFormat(context).format(Date(at))
                val day = if (DateUtils.isToday(at)) "" else DateFormat.format(DateFormat.getBestDateTimePattern(context.resources.configuration.locales[0], "d.M."), at).toString() + " "
                views.setTextViewText(R.id.last, store.getString("last", "{0}")!!.replace("{0}", day + time))
            }
            if (layout == R.layout.counts_widget_large) {
                views.setTextViewText(R.id.finding, store.getString("finding", ""))
                colour(R.id.finding, if (System.currentTimeMillis() - at > OLD_AFTER) R.color.counts_muted else R.color.counts_text)
            }
            open(context, views)
            return views
        }

        private const val DUTY_OLD_AFTER = 12 * 60 * 60 * 1000L

        private fun open(context: Context, views: RemoteViews) {
            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
                it.putExtra(OPENED, true)
                it.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
                views.setOnClickPendingIntent(R.id.counts, PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            }
        }
    }
}

/** Who has the duty of each Sentinel and when the person's own comes; the words are made by the app. */
class DutyWidget : CountsWidget() {
    override val layout: Int get() = R.layout.duty_widget
}

/** The second size in the list of widgets, with room for the last critical finding. */
class CountsWidgetLarge : CountsWidget() {
    override val layout: Int get() = R.layout.counts_widget_large
}
