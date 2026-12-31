package cz.foxikiot.sentinel.wear

import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders as L
import androidx.wear.protolayout.ModifiersBuilders as M
import androidx.wear.protolayout.TimelineBuilders

/** The rows of [Face] drawn for a tile: centred on black; a tap opens the application. */
object TileLayout {
    fun id(icon: Icon) = icon.name.lowercase()

    private fun row(line: Line): L.LayoutElement {
        val style = L.FontStyle.Builder().setSize(sp(line.size.toFloat())).setColor(argb(line.tone.argb))
        if (line.bold) style.setWeight(L.FONT_WEIGHT_BOLD)
        val text = L.Text.Builder().setText(line.text).setFontStyle(style.build()).setMaxLines(1).setOverflow(L.TEXT_OVERFLOW_ELLIPSIZE_END).build()
        val icon = line.icon ?: return text
        val side = dp(line.size * if (line.size > 20) 0.75f else 0.85f)
        return L.Row.Builder().setVerticalAlignment(L.VERTICAL_ALIGN_CENTER)
            .addContent(L.Image.Builder().setResourceId(id(icon)).setWidth(side).setHeight(side).build())
            .addContent(L.Spacer.Builder().setWidth(dp(if (line.size > 20) 10f else 6f)).build())
            .addContent(text)
            .build()
    }

    fun root(lines: List<Line>, app: String = "cz.foxikiot.sentinel"): L.LayoutElement {
        val open = ActionBuilders.LaunchAction.Builder().setAndroidActivity(
            ActionBuilders.AndroidActivity.Builder().setPackageName(app).setClassName("cz.foxikiot.sentinel.wear.MainActivity").build()).build()
        val column = L.Column.Builder().setHorizontalAlignment(L.HORIZONTAL_ALIGN_CENTER)
        lines.forEach { column.addContent(row(it)) }
        return L.Box.Builder().setWidth(expand()).setHeight(expand())
            .setModifiers(M.Modifiers.Builder().setBackground(M.Background.Builder().setColor(argb(0xFF000000.toInt())).build())
                .setClickable(M.Clickable.Builder().setId("open").setOnClick(open).build())
                .setPadding(M.Padding.Builder().setStart(dp(14f)).setEnd(dp(14f)).build()).build())
            .addContent(column.build())
            .build()
    }

    /** One entry for every stretch of time in which the tile says the same; the last one has no end. */
    fun timeline(n: Numbers, now: Long, h24: Boolean, d: Details? = null, app: String = "cz.foxikiot.sentinel"): TimelineBuilders.Timeline {
        val starts = listOf(now) + Face.changes(n, now, details = d)
        val timeline = TimelineBuilders.Timeline.Builder()
        starts.forEachIndexed { i, from ->
            val entry = TimelineBuilders.TimelineEntry.Builder().setLayout(L.Layout.Builder().setRoot(root(Face.tile(n, from, h24, details = d), app)).build())
            if (i + 1 < starts.size) entry.setValidity(TimelineBuilders.TimeInterval.Builder().setStartMillis(from).setEndMillis(starts[i + 1]).build())
            timeline.addTimelineEntry(entry.build())
        }
        return timeline.build()
    }
}
