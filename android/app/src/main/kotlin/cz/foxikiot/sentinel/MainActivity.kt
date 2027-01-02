package cz.foxikiot.sentinel

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.Settings
import android.util.Log
import android.view.WindowManager
import android.webkit.CookieManager
import android.webkit.WebStorage
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.renderer.FlutterUiDisplayListener
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

class MainActivity: FlutterFragmentActivity() {
    // local_auth needs a FlutterFragmentActivity; with another one it crashes.

    /** Who waits for the QR code from a picture. */
    private var asked: MethodChannel.Result? = null

    private val picker = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { r ->
        val result = asked
        asked = null
        val uri = r.data?.data.takeIf { r.resultCode == Activity.RESULT_OK }
        if (uri == null) result?.success(null)
        else if (result != null) thread {
            var text: String? = null
            var error: String? = null
            try {
                text = QrPicture.read(applicationContext, uri)
                if (text == null) error = "none"
            } catch (e: Throwable) { // the memory can run out too
                Log.w("Sentinel", "Picture: ${e.javaClass.simpleName}")
                error = "unreadable"
            }
            runOnUiThread { if (error == null) result.success(text) else result.error(error, null, null) }
        }
    }

    /** The picker of Android gives the app only the one picture: no permission for the others. */
    private fun pick(result: MethodChannel.Result) {
        asked?.success(null)
        asked = result
        val document = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*")
        try {
            picker.launch(if (Build.VERSION.SDK_INT >= 33) Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*") else document)
        } catch (e: ActivityNotFoundException) {
            try {
                picker.launch(document)
            } catch (e: ActivityNotFoundException) {
                asked = null
                result.error("unreadable", null, null)
            }
        }
    }

    /** The sealed settings on their way to a file, and who waits for it. */
    private var toSave: ByteArray? = null
    private var saving: MethodChannel.Result? = null
    private var loading: Pair<String, MethodChannel.Result>? = null

    private val creator = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { r ->
        val result = saving
        val bytes = toSave
        saving = null
        toSave = null
        val uri = r.data?.data.takeIf { r.resultCode == Activity.RESULT_OK }
        if (result == null) return@registerForActivityResult
        if (uri == null || bytes == null) result.success(false)
        else try {
            contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
            result.success(true)
        } catch (e: Exception) {
            result.error("write", null, null)
        }
    }

    private val opener = registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { r ->
        val (password, result) = loading ?: return@registerForActivityResult
        loading = null
        val uri = r.data?.data.takeIf { r.resultCode == Activity.RESULT_OK }
        if (uri == null) return@registerForActivityResult result.success(null)
        thread {
            val text = runCatching {
                contentResolver.openInputStream(uri)!!.use { input ->
                    val bytes = ByteArray(1 shl 20)
                    var size = 0
                    while (size < bytes.size) size += input.read(bytes, size, bytes.size - size).takeIf { it > 0 } ?: break
                    Sealed.open(bytes.copyOf(size), password)
                }
            }.getOrNull()
            runOnUiThread { if (text == null) result.error("password", null, null) else result.success(text) }
        }
    }

    private var shortcuts: Shortcuts? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        shortcuts?.opened(intent)
    }

    // Only opens the settings of the system; the person decides there.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        shortcuts = Shortcuts(this, flutterEngine.dartExecutor.binaryMessenger)
        PhoneKey(this, flutterEngine.dartExecutor.binaryMessenger)
        // The picture of the start stays behind the app only until it has drawn: it must not show beside the keyboard.
        flutterEngine.renderer.addIsDisplayingFlutterUiListener(object : FlutterUiDisplayListener {
            override fun onFlutterUiDisplayed() = window.setBackgroundDrawableResource(R.color.start_background)
            override fun onFlutterUiNoLongerDisplayed() {}
        })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sentinel/system").setMethodCallHandler { call, result ->
            when (call.method) {
                // The build with a watch has its receiver (android/watchlink): it must be offered updates of the same build.
                "watch" -> result.success(packageManager.queryBroadcastReceivers(Intent("cz.foxikiot.sentinel.NUMBERS").setPackage(packageName), 0).isNotEmpty())
                // Which phone this is, said to the person's own Sentinels for their list of clients.
                "device" -> result.success(mapOf("name" to Build.MODEL, "platform" to "Android ${Build.VERSION.RELEASE}"))
                // Whether what is downloaded counts, as with mobile data.
                "metered" -> result.success(getSystemService(android.net.ConnectivityManager::class.java).isActiveNetworkMetered)
                // The watch, asked at android/watchlink; the usual build has nobody there.
                "watchState" -> thread {
                    val json = try {
                        contentResolver.call(Uri.parse("content://$packageName.watchlink"), "state", null, null)?.getString("json")
                    } catch (e: IllegalArgumentException) {
                        null
                    }
                    runOnUiThread { result.success(json) }
                }
                // Which attempt of the hand-over runs; null when none does.
                "watchProgress" -> result.success(try {
                    contentResolver.call(Uri.parse("content://$packageName.watchlink"), "progress", null, null)?.getString("json")
                } catch (e: IllegalArgumentException) {
                    null
                })
                // A newer watch application, downloaded and checked by the app.
                "watchUpdate" -> thread {
                    val extras = android.os.Bundle().apply { putString("sha256", call.argument<String>("sha256")) }
                    val error = try {
                        contentResolver.call(Uri.parse("content://$packageName.watchlink"), "update", call.argument<String>("path"), extras)?.getString("error")
                    } catch (e: IllegalArgumentException) {
                        "none"
                    }
                    runOnUiThread { result.success(error) }
                }
                "batteryFree" -> result.success(getSystemService(PowerManager::class.java).isIgnoringBatteryOptimizations(packageName))
                "battery" -> { startActivity(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))); result.success(null) }
                "notifications" -> {
                    startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                    result.success(null)
                }
                // The screen of Do not disturb; a phone without it gets the notification settings of the app.
                "dnd" -> {
                    try {
                        startActivity(Intent("android.settings.ZEN_MODE_SETTINGS"))
                    } catch (e: ActivityNotFoundException) {
                        startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                    }
                    result.success(null)
                }
                // One channel with its sound and the exception for Do not disturb.
                "channel" -> {
                    startActivity(Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        .putExtra(Settings.EXTRA_CHANNEL_ID, call.arguments as String))
                    result.success(null)
                }
                // Chosen by the person: no screenshots, no recording, nothing in the overview of apps.
                "secure" -> {
                    if (call.arguments as Boolean) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    result.success(null)
                }
                // Not FLAG_SECURE: the person may take screenshots. Before Android 13 there is nothing like it.
                "hideInRecents" -> {
                    if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(!(call.arguments as Boolean))
                    result.success(null)
                }
                // Findings, messages and logs: Android 13 hides them in the preview of the clipboard.
                "copyPrivate" -> {
                    val clip = ClipData.newPlainText("Sentinel", call.arguments as String)
                    clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
                    getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
                    result.success(null)
                }
                // The accents of the wallpaper for the light and the dark look; Android has them since 12.
                "wallpaper" -> result.success(
                    if (Build.VERSION.SDK_INT >= 31) listOf(getColor(android.R.color.system_accent1_600), getColor(android.R.color.system_accent1_200)) else null)
                // A text the person has read and chosen to send to another app.
                "share" -> {
                    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, call.arguments as String)
                    startActivity(Intent.createChooser(send, null))
                    result.success(null)
                }
                "hasCamera" -> result.success(packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY))
                "qrFromPicture" -> pick(result)
                // A newer version of this app, downloaded and checked by the app.
                "install" -> {
                    val apk = java.io.File(call.arguments as String)
                    thread {
                        val error = try {
                            Update.check(applicationContext, apk) ?: run { Update.install(applicationContext, apk); null }
                        } catch (e: Exception) { e.javaClass.simpleName }
                        runOnUiThread { if (error == null) result.success(null) else result.error("install", error, null) }
                    }
                }
                "forgetPages" -> {
                    CookieManager.getInstance().removeAllCookies(null)
                    WebStorage.getInstance().deleteAllData()
                    result.success(null)
                }
                "credit" -> { startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://db-ip.com"))); result.success(null) }
                // A link in a message between people.
                "open" -> {
                    val link = Uri.parse(call.arguments as String).normalizeScheme()
                    if (link.scheme != "http" && link.scheme != "https") result.error("scheme", null, null)
                    else try {
                        startActivity(Intent(Intent.ACTION_VIEW, link).addCategory(Intent.CATEGORY_BROWSABLE))
                        result.success(null)
                    } catch (e: ActivityNotFoundException) {
                        result.error("nothing", null, null)
                    }
                }
                // How the last installation ended when it did not happen; told once.
                "installFailure" -> {
                    val store = getSharedPreferences(Update.STORE, MODE_PRIVATE)
                    result.success(store.getString("failed", null))
                    store.edit().remove("failed").apply()
                }
                // While a question is on the screen: nothing of another app over it, and no touch through one (AP-079).
                "guard" -> {
                    val on = call.arguments as Boolean
                    window.decorView.filterTouchesWhenObscured = on
                    if (Build.VERSION.SDK_INT >= 31) window.setHideOverlayWindows(on)
                    result.success(null)
                }
                // The person's settings, encrypted with their password, to a file they choose and back.
                "saveSettings" -> {
                    val text = call.argument<String>("text")!!
                    val password = call.argument<String>("password")!!
                    thread {
                        val bytes = Sealed.seal(text, password)
                        runOnUiThread {
                            toSave = bytes
                            saving = result
                            creator.launch(Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                                .setType("application/octet-stream").putExtra(Intent.EXTRA_TITLE, "sentinel-settings.sent"))
                        }
                    }
                }
                "loadSettings" -> {
                    loading = (call.arguments as String) to result
                    opener.launch(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"))
                }
                else -> result.notImplemented()
            }
        }
    }
}
