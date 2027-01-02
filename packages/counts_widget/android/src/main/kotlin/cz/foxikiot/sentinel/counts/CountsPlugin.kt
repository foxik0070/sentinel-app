package cz.foxikiot.sentinel.counts

import android.content.Context
import android.content.Intent
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

private const val NUMBERS = "cz.foxikiot.sentinel.NUMBERS"

/** Works in the app and in its background service, which has an engine of its own. */
class CountsPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware, PluginRegistry.NewIntentListener {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private var activity: ActivityPluginBinding? = null
    private var opened = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "sentinel/counts")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) = channel.setMethodCallHandler(null)

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "placed" -> result.success(CountsWidget.placed(context) || watchWanted())
            "watch" -> result.success(watchWanted())
            "dutyPlaced" -> result.success(CountsWidget.dutyPlaced(context))
            "opened" -> { result.success(opened); opened = false }
            "show" -> {
                context.getSharedPreferences(CountsWidget.STORE, Context.MODE_PRIVATE).edit()
                    .putInt("critical", call.argument<Int>("critical")!!)
                    .putInt("offline", call.argument<Int>("offline")!!)
                    .putBoolean("partial", call.argument<Boolean>("partial") ?: false)
                    .putLong("at", call.argument<Number>("at")?.toLong() ?: 0)
                    .putString("criticalLabel", call.argument<String>("criticalLabel"))
                    .putString("offlineLabel", call.argument<String>("offlineLabel"))
                    .putString("last", call.argument<String>("last"))
                    .putString("finding", call.argument<String>("finding"))
                    .putLong("dutyUntil", call.argument<Number>("dutyUntil")?.toLong() ?: 0)
                    .putString("lang", call.argument<String>("lang"))
                    .putString("watch", call.argument<String>("watch"))
                    .putString("duty", call.argument<String>("duty"))
                    .putLong("dutyAt", call.argument<Number>("dutyAt")?.toLong() ?: 0)
                    .apply()
                CountsWidget.update(context)
                if (watch()) context.sendBroadcast(Intent(NUMBERS).setPackage(context.packageName))
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** The build with a watch, unless the phone has found out that no watch is paired (unknown counts as one). */
    private fun watchWanted() = watchWanted(watch(), context.getSharedPreferences("watch_link", Context.MODE_PRIVATE).getBoolean("paired", true))

    /** Only the build with a watch (android/watchlink) has a receiver for this. */
    private fun watch() = context.packageManager.queryBroadcastReceivers(Intent(NUMBERS).setPackage(context.packageName), 0).isNotEmpty()

    private fun take(intent: Intent?): Boolean {
        if (intent?.getBooleanExtra(CountsWidget.OPENED, false) != true) return false
        intent.removeExtra(CountsWidget.OPENED) // a turn of the phone gives the same intent again
        return true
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
}
