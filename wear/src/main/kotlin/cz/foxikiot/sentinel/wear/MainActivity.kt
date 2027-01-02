package cz.foxikiot.sentinel.wear

import android.app.Activity
import android.app.AlertDialog
import android.os.Build
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.text.SpannableString
import android.text.SpannableStringBuilder
import android.text.TextUtils
import android.text.format.DateFormat
import android.text.style.ForegroundColorSpan
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import java.util.Locale

/** The pages of [Screen] drawn for a round screen. Nothing of a Sentinel can be changed from here. */
class MainActivity : Activity(), SharedPreferences.OnSharedPreferenceChangeListener {
    private lateinit var pager: PagerView
    private lateinit var indicator: Indicator
    private var kinds: List<Kind> = emptyList()
    private var ring = State.NONE
    private var globe: GlobeView? = null
    private var turning = false
    private var resumed = false
    private var wanted: String? = null
    /** Which view is shown: 0 all Sentinels, then each of them. */
    private var view = 0
    private var askedToNotify = false
    private val again = Runnable { show() }
    private var coming: TextView? = null
    private var comingCs = false
    private val grow = Runnable { received() }

    private val screenWidth get() = resources.displayMetrics.widthPixels
    private val screenHeight get() = resources.displayMetrics.heightPixels
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pager = PagerView(this, { mark() }) { turn(it) }
        indicator = Indicator(this)
        setContentView(FrameLayout(this).apply {
            setBackgroundColor(Color.BLACK)
            addView(pager)
            addView(indicator)
        })
        pager.requestFocus()
        wanted = intent.getStringExtra(TileLayout.PAGE)
        About.send(this)
    }

    /** A tap on a tile while the application is open. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        wanted = intent.getStringExtra(TileLayout.PAGE)
        view = 0 // a tile and the field on the watch face are about all of them
        if (resumed) show()
    }

    private fun turn(to: Int) {
        wanted = kinds.getOrNull(pager.page)?.name // the same section of the other view, where it has one
        view = to
        pager.scrollTo(0, 0) // the top, unless the other view has the same section
        show()
    }

    /** Back, by the button or a swipe Android turns into it, goes one view back before it closes the application. */
    @Deprecated("the target of the application has no other")
    @Suppress("DEPRECATION")
    override fun onBackPressed() {
        if (view > 0) turn(view - 1) else super.onBackPressed()
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        Store.prefs(this).registerOnSharedPreferenceChangeListener(this)
        show() // the numbers may have got old meanwhile
        if (Build.VERSION.SDK_INT >= 33 && !askedToNotify && Store.details(this)?.own == true && !Alerts.allowed(this)) {
            askedToNotify = true
            requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 1)
        }
    }

    override fun onPause() {
        resumed = false
        turning = false
        globe?.stop()
        pager.removeCallbacks(again)
        pager.removeCallbacks(grow)
        Store.prefs(this).unregisterOnSharedPreferenceChangeListener(this)
        super.onPause()
    }

    override fun onSharedPreferenceChanged(prefs: SharedPreferences, key: String?) {
        if (key == "at" || key == "details" || key == "update") show()
    }

    /** The position, and the globe turns only while its page is the current one. */
    private fun mark() {
        val page = pager.page
        indicator.show(kinds.size, page, if (kinds.getOrNull(page) == Kind.OVERVIEW) ring.tone.argb else null, pager.bar)
        val on = resumed && kinds.getOrNull(page) == Kind.GLOBE
        if (on == turning) return
        turning = on
        if (on) globe?.start() else globe?.stop()
    }

    private fun show() {
        globe?.stop()
        globe = null
        turning = false
        coming = null
        pager.removeCallbacks(grow)
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        pager.pages.removeAllViews()
        val numbers = Store.read(this)
        val details = Store.details(this)
        val lang = details?.lang ?: numbers.lang
        val now = System.currentTimeMillis()
        val scopes = Screen.scopes(numbers, details, now, DateFormat.is24HourFormat(this)) {
            Locale("", it).getDisplayCountry(Locale(lang)).ifEmpty { it }
        }
        view = view.coerceIn(0, scopes.size - 1)
        pager.view = view
        pager.views = scopes.size
        val scope = scopes[view]
        kinds = scope.pages.map { it.kind }
        ring = scope.state
        for (page in scope.pages) pager.pages.addView(
            if (page.kind == Kind.GLOBE) globePage(page, scope, lang) else listPage(page, scope, lang == "cs"))
        val to = wanted?.let { name -> kinds.indexOfFirst { it.name == name } } ?: -1
        wanted = null
        pager.post {
            if (to >= 0) pager.pages.getChildAt(to)?.let { pager.scrollTo(0, it.top) }
            mark()
        }
        // Without waking anything: only while the application is open, it says itself anew when numbers get old.
        pager.removeCallbacks(again)
        if (resumed) Face.changes(numbers, now, details = details).firstOrNull()?.let { pager.postDelayed(again, it - now + 1000) }
    }

    /** The name of the view, on the top of every page. */
    private fun label(scope: Scope) = text(scope.name, 12, bold = true).apply {
        setTextColor(scope.color ?: Tone.TEXT.argb)
        maxLines = 1
        ellipsize = TextUtils.TruncateAt.END
    }

    private fun listPage(page: Page, scope: Scope, cs: Boolean): View = LinearLayout(this).apply {
        val first = page.kind == Kind.OVERVIEW
        orientation = LinearLayout.VERTICAL
        gravity = if (first) Gravity.CENTER else Gravity.CENTER_HORIZONTAL
        minimumHeight = screenHeight
        layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        // The sides of a round screen are narrower at the top and at the bottom.
        setPadding(screenWidth / 10, screenHeight / if (first) 14 else 9, screenWidth / 10, screenHeight / if (first) 12 else 6)
        if (scope.name.isNotEmpty()) addView(label(scope))
        if (first) {
            updateRows(this, cs)
            addView(icon(when (ring) {
                State.OK -> R.drawable.ic_ok
                State.CRITICAL -> R.drawable.ic_critical
                State.OLD -> R.drawable.ic_unknown
                State.NONE -> R.drawable.ic_shield
            }, ring.tone.argb), LinearLayout.LayoutParams(dp(24), dp(24)))
        } else {
            addView(icon(SECTION.getValue(page.kind), Tone.ACCENT.argb), LinearLayout.LayoutParams(dp(20), dp(20)))
            addView(text(page.title, 14, Tone.ACCENT, bold = true))
        }
        for (card in page.cards) addView(card(card).apply { if (card.ref.isNotEmpty()) setOnClickListener { choose(card.ref, cs) } }, LinearLayout.LayoutParams(
            if (card.chip) LinearLayout.LayoutParams.WRAP_CONTENT else LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = if (card.plain) 0 else dp(if (card.chip) 4 else 5) })
        if (first && Store.read(this@MainActivity).at > 0) addView(Button(this@MainActivity).apply {
            text = if (cs) "Obnovit teď" else "Refresh now"
            isAllCaps = false
            setOnClickListener { Ask.send(this@MainActivity, Ask.REFRESH, "", cs) }
        })
    }

    /** What the watch can ask the phone to do with one finding. Taking it over is asked once more. */
    private fun choose(ref: String, cs: Boolean) {
        val open = if (cs) "Otevřít v telefonu" else "Open on the phone"
        val ack = if (cs) "Beru na vědomí" else "I know about it"
        val choices = if (Store.details(this)?.ack == true) arrayOf(open, ack) else arrayOf(open)
        AlertDialog.Builder(this).setItems(choices) { _, which ->
            if (which == 0) Ask.send(this, Ask.OPEN, ref, cs)
            else AlertDialog.Builder(this).setMessage(if (cs) "Převzít tento nález?" else "Take this finding over?")
                .setPositiveButton(if (cs) "Ano" else "Yes") { _, _ -> Ask.send(this, Ask.ACK, ref, cs) }
                .setNegativeButton(if (cs) "Ne" else "No", null).show()
        }.show()
    }

    private fun card(card: Card) = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        if (!card.plain) {
            background = GradientDrawable().apply { setColor(CARD); cornerRadius = dp(20).toFloat() }
            if (card.chip) setPadding(dp(10), dp(3), dp(10), dp(3)) else setPadding(dp(12), dp(8), dp(12), dp(8))
        }
        val full = if (card.chip) LinearLayout.LayoutParams.WRAP_CONTENT else LinearLayout.LayoutParams.MATCH_PARENT
        card.rows.forEachIndexed { i, row ->
            if (row.value.isNotEmpty()) {
                addView(LinearLayout(this@MainActivity).apply {
                    addView(text(row.text, row.size, row.tone).apply {
                        gravity = Gravity.START; maxLines = 1; ellipsize = TextUtils.TruncateAt.END
                        row.color?.let(::setTextColor)
                        if (row.marks.isNotEmpty()) text = marked(row)
                    },
                        LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
                    addView(text(row.value, row.size, row.tone, bold = true))
                }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
                addView(View(this@MainActivity).apply { background = GradientDrawable().apply { setColor(BAR); cornerRadius = dp(2).toFloat() } },
                    LinearLayout.LayoutParams(maxOf(dp(4), ((screenWidth * 0.8f - dp(24)) * row.share).toInt()), dp(3)).apply { bottomMargin = dp(3) })
            } else {
                val view = text(row.text, row.size, row.tone, row.bold)
                row.color?.let(view::setTextColor)
                if (row.marks.isNotEmpty()) view.text = marked(row)
                // The name of a Sentinel with the dot of its state.
                if (i == 0 && card.dot != null) view.text = SpannableString("●  ${row.text}").apply { setSpan(ForegroundColorSpan(card.dot.argb), 0, 1, 0) }
                addView(view, LinearLayout.LayoutParams(full, LinearLayout.LayoutParams.WRAP_CONTENT))
            }
        }
    }

    /** The words of a row with a dot of each Sentinel before them. */
    private fun marked(row: Item) = SpannableString("●".repeat(row.marks.size) + " " + row.text).apply {
        row.marks.forEachIndexed { i, color -> setSpan(ForegroundColorSpan(color), i, i + 1, 0) }
    }

    /** The globe over the whole screen, the name of the view over its upper edge, its few words and the legend over the lower. */
    private fun globePage(page: Page, scope: Scope, lang: String): View = FrameLayout(this).apply {
        val view = GlobeView(this@MainActivity, scope.places) { Locale("", it).getDisplayCountry(Locale(lang)).ifEmpty { it } }
        globe = view
        addView(view, FrameLayout.LayoutParams(screenWidth, screenHeight))
        fun over(gravity: Int) = FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, gravity)
        fun TextView.shadowed() = apply { setShadowLayer(6f, 0f, 0f, Color.BLACK) }
        if (scope.name.isNotEmpty()) addView(label(scope).shadowed(), over(Gravity.TOP).apply { topMargin = dp(12) })
        val legend = page.cards.flatMap { it.rows }.filter { !it.globe }
        addView(LinearLayout(this@MainActivity).apply {
            orientation = LinearLayout.VERTICAL
            addView(text(page.title, 13, Tone.TEXT, bold = true).shadowed())
            // One line: the names beside each other, each behind its dot.
            if (legend.isNotEmpty()) addView(text("", 11).shadowed().apply {
                text = SpannableStringBuilder().apply { legend.forEach { if (isNotEmpty()) append("  "); append(marked(it)) } }
                maxLines = 2
                setPadding(screenWidth / 6, 0, screenWidth / 6, 0)
            })
        }, over(Gravity.BOTTOM).apply { bottomMargin = dp(12) })
        layoutParams = LinearLayout.LayoutParams(screenWidth, screenHeight)
    }

    private fun icon(drawable: Int, color: Int) = ImageView(this).apply {
        setImageResource(drawable)
        setColorFilter(color)
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    private fun text(words: String, size: Int, tone: Tone = Tone.TEXT, bold: Boolean = false) = TextView(this).apply {
        text = words
        setTextSize(TypedValue.COMPLEX_UNIT_SP, size.toFloat())
        setTextColor(tone.argb)
        gravity = Gravity.CENTER_HORIZONTAL
        includeFontPadding = false
        setPadding(0, dp(1), 0, dp(1))
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    /** What an update of the application waits for from the person, on the top of the first page. */
    private fun updateRows(list: LinearLayout, cs: Boolean) {
        fun button(words: String, tap: () -> Unit) = list.addView(Button(this).apply {
            text = words
            isAllCaps = false
            setOnClickListener { tap() }
        })
        when (Store.prefs(this).getString("update", null)) {
            "confirm" -> Update.confirm?.let { ask ->
                button(if (cs) "Potvrdit aktualizaci" else "Confirm the update") { startActivity(ask) }
            }
            "allow" -> {
                val settings = Update.allow(this)
                if (packageManager.canRequestPackageInstalls()) button(if (cs) "Nainstalovat aktualizaci" else "Install the update") { Update.install(this) }
                else if (settings != null) button(if (cs) "Povolit aktualizace" else "Allow updates") { startActivity(settings) }
                else list.addView(text(if (cs) "Aktualizaci je nutné jednou povolit přes adb, viz README." else "Allow updates once with adb, see the README.", 12, Tone.RED))
            }
            "installing" -> list.addView(text(if (cs) "Instaluje se aktualizace" else "Installing an update", 12, Tone.ACCENT))
            "receiving" -> {
                comingCs = cs
                coming = text("", 12, Tone.ACCENT).also { list.addView(it) }
                received()
            }
        }
    }

    /**
     * How much of the update is here, again every second while the application is seen; the whole size is not known.
     * The screen stays on meanwhile: a watch stops an application that is not seen, and the transfer with it.
     */
    private fun received() {
        val line = coming ?: return
        val bytes = Update.received(cacheDir, Store.prefs(this).getLong("updateAt", 0), System.currentTimeMillis())
        line.visibility = if (bytes == null) View.GONE else View.VISIBLE
        if (bytes == null) return window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        val words = if (comingCs) "Přijímá se aktualizace" else "Receiving an update"
        line.text = if (bytes == 0L) words else String.format(Locale(if (comingCs) "cs" else "en"), "%s: %.1f MB", words, bytes / 1e6)
        pager.removeCallbacks(grow)
        if (resumed) pager.postDelayed(grow, 1000)
    }

    private companion object {
        const val CARD = 0xFF1C2027.toInt()
        const val BAR = 0xFFFF5C5C.toInt()
        val SECTION = mapOf(Kind.SENTINELS to R.drawable.ic_shield, Kind.FINDINGS to R.drawable.ic_warning, Kind.DUTY to R.drawable.ic_person,
            Kind.ALERT to R.drawable.ic_bolt, Kind.COUNTRIES to R.drawable.ic_flag, Kind.OFFLINE to R.drawable.ic_offline)
    }
}
