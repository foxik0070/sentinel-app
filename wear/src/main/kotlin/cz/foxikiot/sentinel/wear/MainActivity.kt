package cz.foxikiot.sentinel.wear

import android.app.Activity
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.Typeface
import android.os.Bundle
import android.text.format.DateFormat
import android.util.TypedValue
import android.view.Gravity
import android.view.InputDevice
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.widget.Button
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.util.Locale

/** The rows of [Screen] in a list that scrolls, for a round screen. Nothing of a Sentinel can be changed from here. */
class MainActivity : Activity(), SharedPreferences.OnSharedPreferenceChangeListener {
    private lateinit var scroll: ScrollView
    private lateinit var list: LinearLayout
    private var globe: GlobeView? = null
    private var resumed = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        list = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        // The sides of a round screen are narrower at the top and at the bottom.
        val width = resources.displayMetrics.widthPixels
        list.setPadding(width / 10, width / 6, width / 10, width / 4)
        scroll = ScrollView(this).apply {
            setBackgroundColor(Color.BLACK)
            isFocusable = true
            isFocusableInTouchMode = true
            addView(list)
        }
        scroll.setOnGenericMotionListener { view, event ->
            if (event.action != MotionEvent.ACTION_SCROLL || !event.isFromSource(InputDevice.SOURCE_ROTARY_ENCODER)) return@setOnGenericMotionListener false
            val by = -event.getAxisValue(MotionEvent.AXIS_SCROLL) * ViewConfiguration.get(this).scaledVerticalScrollFactor
            (view as ScrollView).scrollBy(0, by.toInt())
            true
        }
        setContentView(scroll)
        scroll.requestFocus()
        About.send(this)
    }

    override fun onResume() {
        super.onResume()
        resumed = true
        Store.prefs(this).registerOnSharedPreferenceChangeListener(this)
        show() // the numbers may have got old meanwhile
    }

    override fun onPause() {
        resumed = false
        globe?.stop()
        Store.prefs(this).unregisterOnSharedPreferenceChangeListener(this)
        super.onPause()
    }

    override fun onSharedPreferenceChanged(prefs: SharedPreferences, key: String?) {
        if (key == "at" || key == "details" || key == "update") show()
    }

    private fun show() {
        globe?.stop()
        globe = null
        list.removeAllViews()
        updateRows()
        val details = Store.details(this)
        val lang = details?.lang ?: Store.read(this).lang
        val items = Screen.items(Store.read(this), details, System.currentTimeMillis(), DateFormat.is24HourFormat(this)) {
            Locale("", it).getDisplayCountry(Locale(lang)).ifEmpty { it }
        }
        for (item in items) {
            val params = LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT)
            if (item.gap) params.topMargin = (resources.displayMetrics.density * 10).toInt()
            if (item.globe) {
                val view = GlobeView(this, details?.alert?.places ?: continue)
                globe = view
                list.addView(view, params)
                if (resumed) view.start()
            } else {
                list.addView(text(item.text, item.size, item.tone, item.bold), params)
            }
        }
    }

    private fun text(words: String, size: Int, tone: Tone = Tone.TEXT, bold: Boolean = false) = TextView(this).apply {
        text = words
        setTextSize(TypedValue.COMPLEX_UNIT_SP, size.toFloat())
        setTextColor(tone.argb)
        gravity = Gravity.CENTER_HORIZONTAL
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    /** What an update of the application waits for from the person, on the top. */
    private fun updateRows() {
        val cs = (Store.details(this)?.lang ?: Store.read(this).lang) == "cs"
        fun button(words: String, tap: () -> Unit) = list.addView(Button(this).apply {
            text = words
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
                else list.addView(text(if (cs) "Aktualizaci je nutné jednou povolit přes adb, viz README." else "Allow updates once with adb, see the README.", 14, Tone.RED))
            }
            "installing" -> list.addView(text(if (cs) "Instaluje se aktualizace" else "Installing an update", 14, Tone.ACCENT))
        }
    }
}
