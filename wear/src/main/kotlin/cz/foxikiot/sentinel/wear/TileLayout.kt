package cz.foxikiot.sentinel.wear

import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.ColorBuilders.argb
import androidx.wear.protolayout.DimensionBuilders.degrees
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.sp
import androidx.wear.protolayout.LayoutElementBuilders as L
import androidx.wear.protolayout.ModifiersBuilders as M
import androidx.wear.protolayout.TimelineBuilders

/** The rows of [Face] drawn for a tile: centred on black inside the ring of the state; a tap opens the matching page. */
object TileLayout {
    /** The picture of the globe among the resources of the attacks tile. */
    const val GLOBE = "globe"

    /** The extra of the intent that says which page of the application to show. */
    const val PAGE = "page"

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

    private fun column(lines: List<Line>, side: Float = 0f): L.Column {
        val column = L.Column.Builder().setHorizontalAlignment(L.HORIZONTAL_ALIGN_CENTER)
        lines.forEach { column.addContent(row(it)) }
        if (side > 0) column.setModifiers(M.Modifiers.Builder().setPadding(M.Padding.Builder().setStart(dp(side)).setEnd(dp(side)).build()).build())
        return column.build()
    }

    private fun box(app: String, page: Kind?): L.Box.Builder {
        val activity = ActionBuilders.AndroidActivity.Builder().setPackageName(app).setClassName("cz.foxikiot.sentinel.wear.MainActivity")
        if (page != null) activity.addKeyToExtraMapping(PAGE, ActionBuilders.AndroidStringExtra.Builder().setValue(page.name).build())
        val open = ActionBuilders.LaunchAction.Builder().setAndroidActivity(activity.build()).build()
        return L.Box.Builder().setWidth(expand()).setHeight(expand())
            .setModifiers(M.Modifiers.Builder().setBackground(M.Background.Builder().setColor(argb(0xFF000000.toInt())).build())
                .setClickable(M.Clickable.Builder().setId("open").setOnClick(open).build())
                .build())
    }

    /** The same ring of the state as around the first page of the application. */
    private fun ring(state: State) = L.Arc.Builder()
        .addContent(L.ArcLine.Builder().setLength(degrees(360f)).setThickness(dp(4f)).setColor(argb(state.tone.argb)).build())
        .build()

    fun root(lines: List<Line>, app: String = "cz.foxikiot.sentinel", state: State = State.NONE, page: Kind? = null): L.LayoutElement =
        box(app, page).addContent(ring(state)).addContent(column(lines, 14f)).build()

    /** The globe over the whole tile with words above and below it. */
    fun globe(top: List<Line>, bottom: List<Line>, app: String = "cz.foxikiot.sentinel", state: State = State.NONE): L.LayoutElement {
        fun words(lines: List<Line>, align: Int) = L.Box.Builder().setWidth(expand()).setHeight(expand()).setVerticalAlignment(align)
            .setModifiers(M.Modifiers.Builder().setPadding(M.Padding.Builder().setTop(dp(14f)).setBottom(dp(12f)).build()).build())
            .addContent(column(lines, 30f)).build()
        val out = box(app, Kind.GLOBE)
        if (bottom.isNotEmpty()) out.addContent(L.Image.Builder().setResourceId(GLOBE).setWidth(dp(150f)).setHeight(dp(150f)).build())
        out.addContent(ring(state)).addContent(words(top, L.VERTICAL_ALIGN_TOP))
        if (bottom.isNotEmpty()) out.addContent(words(bottom, L.VERTICAL_ALIGN_BOTTOM))
        return out.build()
    }

    /** One entry for every stretch of time in which the tile says the same; the last one has no end. */
    fun timeline(n: Numbers, now: Long, d: Details?, layout: (Long) -> L.LayoutElement): TimelineBuilders.Timeline {
        val starts = listOf(now) + Face.changes(n, now, details = d)
        val timeline = TimelineBuilders.Timeline.Builder()
        starts.forEachIndexed { i, from ->
            val entry = TimelineBuilders.TimelineEntry.Builder().setLayout(L.Layout.Builder().setRoot(layout(from)).build())
            if (i + 1 < starts.size) entry.setValidity(TimelineBuilders.TimeInterval.Builder().setStartMillis(from).setEndMillis(starts[i + 1]).build())
            timeline.addTimelineEntry(entry.build())
        }
        return timeline.build()
    }

    /** The first tile: the overall state. */
    fun timeline(n: Numbers, now: Long, h24: Boolean, d: Details? = null, app: String = "cz.foxikiot.sentinel") =
        timeline(n, now, d) { root(Face.tile(n, it, h24, details = d), app, Face.state(n, d, it)) }
}
