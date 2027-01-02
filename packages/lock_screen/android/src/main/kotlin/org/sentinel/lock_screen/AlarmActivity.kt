package org.sentinel.lock_screen

import android.app.Activity
import android.app.KeyguardManager
import android.app.NotificationManager
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.WindowManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/** Without a lock on the screen Android answers a request to dismiss it with an error, and nothing would open. */
internal fun mustUnlock(sdk: Int, locked: Boolean) = sdk >= 26 && locked

/** The screen of a critical finding during the duty: the words of the locked notification and two buttons. */
class AlarmActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        setContentView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            setBackgroundColor(Color.BLACK)
            addView(TextView(context).apply {
                text = intent.getStringExtra("title")
                textSize = 28f
                gravity = Gravity.CENTER
                setTextColor(Color.rgb(255, 120, 120))
                setPadding(48, 48, 48, 96)
            })
            fun button(words: String?, tap: () -> Unit) = addView(Button(context).apply {
                text = words
                isAllCaps = false
                textSize = 18f
                setOnClickListener { tap() }
            })
            button(intent.getStringExtra("open")) { open() }
            button(intent.getStringExtra("close")) { done() }
        })
    }

    private fun done() {
        getSystemService(NotificationManager::class.java).cancel("alarm", 1)
        finish()
    }

    private fun open() {
        val app = packageManager.getLaunchIntentForPackage(packageName) ?: return done()
        fun go() {
            startActivity(app)
            done()
        }
        val keyguard = getSystemService(KeyguardManager::class.java)
        if (!mustUnlock(Build.VERSION.SDK_INT, keyguard.isKeyguardLocked)) return go()
        keyguard.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
            override fun onDismissSucceeded() = go()
        })
    }
}
