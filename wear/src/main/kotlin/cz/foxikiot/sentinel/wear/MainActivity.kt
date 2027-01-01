package cz.foxikiot.sentinel.wear

import android.app.Activity
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.text.SpannableString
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
    private val again = Runnable { show() }
    private var coming: TextView? = null
    private var comingCs = false
    private val grow = Runnable { received() }

    private val screenWidth get() = resources.displayMetrics.widthPixels
    private val screenHeight get() = resources.displayMetrics.heightPixels
    private fun dp(value: Int) = (value * resources.displayMetrics.density).toInt()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        pager = PagerView(this) { mark() }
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
        if (resumed) show()
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        Store.prefs(this).registerOnSharedPreferenceChangeListener(this)
        show() // the numbers may have got old meanwhile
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
        indicator.show(kinds.size, page, if (kinds.getOrNull(page) == Kind.OVERVIEW) ring.tone.argb else null)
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
        val pages = Screen.pages(numbers, details, now, DateFormat.is24HourFormat(this)) {
            Locale("", it).getDisplayCountry(Locale(lang)).ifEmpty { it }
        }
        kinds = pages.map { it.kind }
        ring = Face.state(numbers, details, now)
        for (page in pages) pager.pages.addView(
            if (page.kind == Kind.GLOBE) globePage(page, details?.alert?.places.orEmpty()) else listPage(page, lang == "cs"))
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

    private fun listPage(page: Page, cs: Boolean): View = LinearLayout(this).apply {
        val first = page.kind == Kind.OVERVIEW
        orientation = LinearLayout.VERTICAL
        gravity = if (first) Gravity.CENTER else Gravity.CENTER_HORIZONTAL
        minimumHeight = screenHeight
        layoutParams = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
        // The sides of a round screen are narrower at the top and at the bottom.
        setPadding(screenWidth / 10, screenHeight / if (first) 14 else 9, screenWidth / 10, screenHeight / if (first) 12 else 6)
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
        for (card in page.cards) addView(card(card), LinearLayout.LayoutParams(
            if (card.chip) LinearLayout.LayoutParams.WRAP_CONTENT else LinearLayout.LayoutParams.MATCH_PARENT,
            LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = if (card.plain) 0 else dp(if (card.chip) 4 else 5) })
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
                    addView(text(row.text, row.size, row.tone).apply { gravity = Gravity.START; maxLines = 1; ellipsize = TextUtils.TruncateAt.END },
                        LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
                    addView(text(row.value, row.size, row.tone, bold = true))
                }, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))
                addView(View(this@MainActivity).apply { background = GradientDrawable().apply { setColor(BAR); cornerRadius = dp(2).toFloat() } },
                    LinearLayout.LayoutParams(maxOf(dp(4), ((screenWidth * 0.8f - dp(24)) * row.share).toInt()), dp(3)).apply { bottomMargin = dp(3) })
            } else {
                val view = text(row.text, row.size, row.tone, row.bold)
                // The name of a Sentinel with the dot of its state.
                if (i == 0 && card.dot != null) view.text = SpannableString("●  ${row.text}").apply { setSpan(ForegroundColorSpan(card.dot.argb), 0, 1, 0) }
                addView(view, LinearLayout.LayoutParams(full, LinearLayout.LayoutParams.WRAP_CONTENT))
            }
        }
    }

    /** The globe over the whole screen, its few words over its lower edge. */
    private fun globePage(page: Page, places: List<Place>): View = FrameLayout(this).apply {
        val view = GlobeView(this@MainActivity, places)
        globe = view
        addView(view, FrameLayout.LayoutParams(screenWidth, screenHeight))
        addView(text(page.title, 13, Tone.TEXT, bold = true).apply { setShadowLayer(6f, 0f, 0f, Color.BLACK) },
            FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM).apply { bottomMargin = dp(14) })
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
