package cz.foxikiot.sentinel.background

import android.content.Context
import android.content.Intent
import android.os.SystemClock
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.CopyOnWriteArrayList

/** One is in the engine of the app and one in the engine of the service; what one sends the other gets. */
class BackgroundPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware, PluginRegistry.NewIntentListener {
    companion object {
        private val all = CopyOnWriteArrayList<BackgroundPlugin>()

        /** Who told what, and when. All calls come on the main thread. */
        private val told = HashMap<String, Long>()

        private fun first(what: String): Boolean {
            val now = SystemClock.elapsedRealtime()
            told.values.removeAll { now - it > 60_000 }
            return told.putIfAbsent(what, now) == null
        }

        fun tell(from: BackgroundPlugin?, name: String, data: Any?) {
            for (p in all) if (p !== from) p.channel.invokeMethod("message", mapOf("name" to name, "data" to data))
        }
    }

    private lateinit var context: Context
    private lateinit var channel: MethodChannel

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "sentinel/background")
        channel.setMethodCallHandler(this)
        all.add(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        all.remove(this)
        channel.setMethodCallHandler(null)
    }

    private var activity: ActivityPluginBinding? = null
    private var opened = false

    /** A tap on the permanent notification; not one that the list of recent apps repeats. */
    private fun take(intent: Intent?): Boolean {
        if (intent?.getBooleanExtra(NoticeService.OPENED, false) != true) return false
        intent.removeExtra(NoticeService.OPENED) // a turn of the phone gives the same intent again
        return intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding
        binding.addOnNewIntentListener(this)
        opened = take(binding.activity.intent)
    }

    override fun onNewIntent(intent: Intent): Boolean {
        if (take(intent)) channel.invokeMethod("opened", null)
        return false
    }

    override fun onDetachedFromActivity() {
        activity?.removeOnNewIntentListener(this)
        activity = null
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val store = Keeper.store(context)
        when (call.method) {
            "opened" -> { result.success(opened); opened = false; return }
            "running" -> return result.success(NoticeService.running)
            "start" -> {
                val edit = store.edit().putBoolean("wanted", true).putString("channel", call.argument<String>("channel"))
                if (!NoticeService.running) edit.putString("text", call.argument<String>("text"))
                edit.apply()
                Keeper.plan(context) // whatever happens to this start, the next check looks after it
                if (!NoticeService.running) Keeper.start(context)
            }
            "stop" -> {
                store.edit().putBoolean("wanted", false).apply()
                Keeper.forget(context)
                // One that is still starting ends itself in onStartCommand: stopped before it is in the foreground, Android
                // would end the whole app.
                if (NoticeService.running) {
                    NoticeService.running = false // Android ends it a moment later; a start in between has to start a new one
                    context.stopService(Intent(context, NoticeService::class.java))
                }
            }
            "first" -> return result.success(first(call.arguments as String))
            "say" -> NoticeService.say(context, call.argument<String>("text")!!, call.argument<String>("title"))
            "send" -> tell(this, call.argument<String>("name")!!, call.argument<Any>("data"))
            "soon" -> Keeper.soon(context)
            "next" -> Keeper.plan(context, (call.arguments as Number).toLong())
            "folder" -> return result.success(context.noBackupFilesDir.path)
            "overdue" -> {
                val tags = store.getStringSet("overdue", null).orEmpty().toList()
                store.edit().remove("overdue").apply()
                return result.success(tags)
            }
            "watchAsks" -> {
                val asks = store.getStringSet("watchAsks", null).orEmpty().toList()
                store.edit().remove("watchAsks").apply()
                return result.success(asks)
            }
            "watchAnswer" -> context.sendBroadcast(Intent("cz.foxikiot.sentinel.WATCH_ANSWER").setPackage(context.packageName)
                .putExtra("watch", call.argument<String>("watch")).putExtra("code", call.argument<String>("code")))
            "hold" -> Keeper.hold(context, (call.arguments as Number).toLong())
            "release" -> Keeper.release()
            // When the service did not run although the phone was on; told once.
            "gap" -> {
                val from = store.getLong("gapFrom", 0)
                val to = store.getLong("gapTo", 0)
                store.edit().remove("gapFrom").remove("gapTo").apply()
                return result.success(if (from == 0L) null else listOf(from, to))
            }
            else -> return result.notImplemented()
        }
        result.success(null)
    }
}
