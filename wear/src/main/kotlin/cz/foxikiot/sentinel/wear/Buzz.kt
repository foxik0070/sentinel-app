package cz.foxikiot.sentinel.wear

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import java.util.Calendar
import java.util.TimeZone

/** The vibration for a new critical finding, when the person has asked for it on the phone. */
object Buzz {
    private const val LATE = 2 * 60 * 60 * 1000L

    fun quiet(from: Int, to: Int, now: Long, zone: TimeZone = TimeZone.getDefault()): Boolean {
        if (from == to) return false
        val c = Calendar.getInstance(zone).apply { timeInMillis = now }
        val m = c.get(Calendar.HOUR_OF_DAY) * 60 + c.get(Calendar.MINUTE)
        return if (from < to) m >= from && m < to else m >= from || m < to
    }

    /** [last]: the newest finding the watch has heard of, null before the first one; old news do not vibrate. */
    fun wanted(d: Details, last: Long?, now: Long, zone: TimeZone = TimeZone.getDefault()) =
        d.vibrate && last != null && d.newest > last && now - d.newest < LATE && !quiet(d.quietFrom, d.quietTo, now, zone)

    fun now(context: Context) {
        val vibrator = context.getSystemService(Vibrator::class.java) ?: return
        val effect = VibrationEffect.createWaveform(longArrayOf(0, 300, 150, 300, 150, 500), -1)
        // As a notification: Android drops a vibration of an application in the background otherwise.
        if (Build.VERSION.SDK_INT >= 33) vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_NOTIFICATION))
        else @Suppress("DEPRECATION") vibrator.vibrate(effect, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION).build())
    }
}
