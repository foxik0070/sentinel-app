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

/** Two numbers and the time they come from. No names: anybody who looks at the phone sees it. */
class CountsWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = manager.updateAppWidget(ids, draw(context))

    companion object {
        const val STORE = "counts_widget"
        const val OPENED = "counts_widget_opened"
        private const val OLD_AFTER = 45 * 60 * 1000L

        fun ids(context: Context): IntArray =
            AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, CountsWidget::class.java))

        fun update(context: Context) {
            val ids = ids(context)
            if (ids.isNotEmpty()) AppWidgetManager.getInstance(context).updateAppWidget(ids, draw(context))
        }

        private fun draw(context: Context): RemoteViews {
            val store = context.getSharedPreferences(STORE, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, R.layout.counts_widget)
            // From Android 12 the launcher follows the light and the dark look by itself.
            fun colour(view: Int, id: Int) =
                if (Build.VERSION.SDK_INT >= 31) views.setColor(view, "setTextColor", id) else views.setTextColor(view, context.getColor(id))
            val at = store.getLong("at", 0)
            views.setTextViewText(R.id.critical_label, store.getString("criticalLabel", ""))
            views.setTextViewText(R.id.offline_label, store.getString("offlineLabel", ""))
            if (at > 0) {
                val critical = store.getInt("critical", 0)
                views.setTextViewText(R.id.critical, critical.toString())
                views.setTextViewText(R.id.offline, store.getInt("offline", 0).toString())
                val old = System.currentTimeMillis() - at > OLD_AFTER
                colour(R.id.critical, (if (old) R.color.counts_muted else if (critical > 0) R.color.counts_red else R.color.counts_text))
                colour(R.id.offline, (if (old) R.color.counts_muted else R.color.counts_text))
                val time = DateFormat.getTimeFormat(context).format(Date(at))
                val day = if (DateUtils.isToday(at)) "" else DateFormat.format(DateFormat.getBestDateTimePattern(context.resources.configuration.locales[0], "d.M."), at).toString() + " "
                views.setTextViewText(R.id.last, store.getString("last", "{0}")!!.replace("{0}", day + time))
            }
            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
                it.putExtra(OPENED, true)
                it.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
                views.setOnClickPendingIntent(R.id.counts, PendingIntent.getActivity(context, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            }
            return views
        }
    }
}
