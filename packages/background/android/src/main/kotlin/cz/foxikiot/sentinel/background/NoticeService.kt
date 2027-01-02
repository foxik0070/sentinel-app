package cz.foxikiot.sentinel.background

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.ConnectivityManager
import android.net.Network
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor

/** Holds the engine that runs the connections. START_STICKY: when Android kills the process, it starts the service again. */
class NoticeService : Service() {
    companion object {
        @Volatile var running = false
        const val OPENED = "sentinel_connection_opened"
        private const val ID = 888
        private const val SETTLE = 2500L
        private const val CHANNEL = "sentinel_bg"
        /** Until 2026.12.010: it put a number on the icon of the app, and an existing channel keeps that. */
        private const val OLD_CHANNEL = "sentinel_bg_service"

        @SuppressLint("DiscouragedApi") // the icon belongs to the app, this is a plugin; res/raw/keep.xml keeps it
        private fun notification(context: Context): Notification {
            val store = Keeper.store(context)
            val manager = context.getSystemService(NotificationManager::class.java)
            // It is always there: a number on the icon would say that something waits.
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, store.getString("channel", "Sentinel"), NotificationManager.IMPORTANCE_LOW).apply { setShowBadge(false) })
            try {
                manager.deleteNotificationChannel(OLD_CHANNEL)
            } catch (e: SecurityException) {
                // Still in use by a service of the old version; gone at the next start.
                Log.i("Sentinel", "Old channel kept")
            }
            // A tap says where it came from: the app shows the connection.
            val open = context.packageManager.getLaunchIntentForPackage(context.packageName)
                ?.putExtra(OPENED, true)?.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            return Notification.Builder(context, CHANNEL)
                .setSmallIcon(context.resources.getIdentifier("ic_notice", "drawable", context.packageName))
                .setContentTitle(title ?: "Sentinel")
                .setContentText(store.getString("text", ""))
                .setOngoing(true)
                .setContentIntent(open?.let { PendingIntent.getActivity(context, 1, it, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT) })
                .build()
        }

        /** Not stored: after a restart of the service it could be about a duty that is over. */
        private var title: String? = null

        fun say(context: Context, text: String, first: String?) {
            title = first
            Keeper.store(context).edit().putString("text", text).apply()
            if (running) context.getSystemService(NotificationManager::class.java).notify(ID, notification(context))
        }
    }

    private var engine: FlutterEngine? = null
    private val networks get() = getSystemService(ConnectivityManager::class.java)
    private var network: Network? = null

    private val main = Handler(Looper.getMainLooper())
    private val settled = Runnable { if (networks.activeNetwork != null) Keeper.check(this, true) }

    /**
     * The network is back, or it is another one and the old connections are dead. Android says so also in its sleep. It
     * gets a while to settle: at the edge of two networks they change every few seconds.
     */
    private val networkBack = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(now: Network) {
            if (now == network) return
            network = now
            if (Keeper.isQuiet()) return Keeper.changed()
            Keeper.hold(this@NoticeService, SETTLE + 1000)
            main.removeCallbacks(settled)
            main.postDelayed(settled, SETTLE)
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        try {
            if (Build.VERSION.SDK_INT >= 34) startForeground(ID, notification(this), ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
            else startForeground(ID, notification(this))
        } catch (e: IllegalStateException) { // started again by the system at a moment when it must not be in the foreground
            Log.w("Sentinel", "The service cannot run now: ${e.javaClass.simpleName}")
            Keeper.plan(this, 60_000)
            stopSelf()
            return
        }
        running = true
        Keeper.hold(this, 30_000) // until the connections are being made
        Keeper.started(this)
        Keeper.plan(this)
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        engine = FlutterEngine(this).also {
            it.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "package:sentinel_client/services/background_service.dart", "onStart"))
        }
        network = networks.activeNetwork
        networks.registerDefaultNetworkCallback(networkBack, main)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Switched off in between: a service started by Android again has nothing to do.
        if (Keeper.wanted(this)) return START_STICKY
        stopSelf()
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        running = false
        title = null
        main.removeCallbacks(settled)
        if (engine != null) networks.unregisterNetworkCallback(networkBack)
        engine?.destroy()
        engine = null
        Keeper.release()
        super.onDestroy()
    }
}
