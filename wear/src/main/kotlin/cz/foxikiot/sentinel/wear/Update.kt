package cz.foxikiot.sentinel.wear

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.util.Log
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

/**
 * The application updates itself with the package the phone sends. It installs only a package of its own name, signed
 * by its own key and of a higher version; Android checks the signature once more. Without a question from Android 12 on,
 * once the person has allowed this application to install packages (on many watches only adb can do that).
 */
object Update {
    private const val MAX = 50L * 1024 * 1024
    private const val STALE = 60 * 60_000L
    private const val QUIET = 2 * 60_000L

    /** The question of Android that waits for the person, while the process lives. */
    var confirm: Intent? = null

    private fun apk(context: Context) = File(context.cacheDir, "update.apk")

    /** Why a package is not installed; null when it may be. */
    fun refusal(name: String?, own: String, code: Long, ownCode: Long, signers: Set<String>, ownSigners: Set<String>): String? = when {
        name != own -> "package"
        signers.isEmpty() || signers != ownSigners -> "signer"
        code <= ownCode -> "older"
        else -> null
    }

    /** Where one channel writes: two of them never into the same file. Older leftovers are removed. */
    fun part(context: Context, channel: Int): File {
        val part = File(context.cacheDir, "update-$channel.part")
        context.cacheDir.listFiles { f -> f.name.endsWith(".part") && f != part && System.currentTimeMillis() - f.lastModified() > STALE }
            ?.forEach { it.delete() }
        return part
    }

    /**
     * Bytes of the package that are here of the one said to be coming since [since], for the screen: the size of the
     * file Google Play services write. Null when nothing has come for a while, so nothing is on the way any more.
     */
    fun received(cache: File, since: Long, now: Long): Long? {
        val part = cache.listFiles { f -> f.name.endsWith(".part") && f.lastModified() >= since - 2000 }?.maxByOrNull { it.lastModified() }
        return if (now - (part?.lastModified() ?: since) > QUIET) null else part?.length() ?: 0
    }

    /**
     * Starts [receive] and waits until [closed], at most [millis], between [awake] and [release]; [release] however it
     * ends. [listen] takes over, for the time of the wait, what would otherwise wait for its end; what it returns stops it.
     */
    fun held(closed: CountDownLatch, millis: Long, awake: () -> Unit, release: () -> Unit, listen: () -> AutoCloseable, receive: () -> Unit) {
        try {
            awake()
            listen().use {
                receive()
                closed.await(millis, TimeUnit.MILLISECONDS)
            }
        } finally {
            release()
        }
    }

    fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { from ->
            val buffer = ByteArray(65536)
            while (true) {
                val n = from.read(buffer)
                if (n < 0) break
                digest.update(buffer, 0, n)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }

    /** Moves [part] to [to] when it is the announced package; otherwise why not. [complete]: the sender ended it. */
    fun accept(part: File, to: File, sha256: String, complete: Boolean): String? = try {
        when {
            !part.isFile -> "transfer"
            part.length() > MAX || sha256(part) != sha256 -> if (complete) "checksum" else "transfer"
            !part.renameTo(to) -> "transfer"
            else -> null
        }
    } catch (e: Exception) {
        "transfer"
    } finally {
        part.delete()
    }

    fun receive(context: Context, part: File, sha256: String, complete: Boolean) {
        accept(part, apk(context), sha256, complete)?.let { return say(context, "failed:$it") }
        install(context)
    }

    @Suppress("DEPRECATION")
    private fun signers(info: PackageInfo?): Set<String> =
        (if (Build.VERSION.SDK_INT >= 28) info?.signingInfo?.apkContentsSigners else info?.signatures)?.map { it.toCharsString() }?.toSet() ?: emptySet()

    @Suppress("DEPRECATION")
    fun install(context: Context) {
        val file = apk(context)
        if (!file.isFile) return
        val manager = context.packageManager
        val flags = PackageManager.GET_SIGNING_CERTIFICATES
        val new = manager.getPackageArchiveInfo(file.path, flags)
        val own = manager.getPackageInfo(context.packageName, flags)
        refusal(new?.packageName, context.packageName, new?.longVersionCode ?: 0, own.longVersionCode, signers(new), signers(own))?.let {
            file.delete()
            // The phone sends to every watch it can reach, also to one that has this version already.
            return say(context, if (it == "older") "done" else "failed:$it")
        }
        if (!manager.canRequestPackageInstalls()) return say(context, "allow")
        try {
            val installer = manager.packageInstaller
            val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
            params.setAppPackageName(context.packageName)
            if (Build.VERSION.SDK_INT >= 31) params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
            val id = installer.createSession(params)
            installer.openSession(id).use { session ->
                session.openWrite("app", 0, file.length()).use { out ->
                    file.inputStream().use { it.copyTo(out) }
                    session.fsync(out)
                }
                say(context, "installing")
                // Mutable: the installer adds its answer to the intent, which is explicit and stays inside the app.
                val mutable = PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                session.commit(PendingIntent.getBroadcast(context, id, Intent(context, UpdateReceiver::class.java), mutable).intentSender)
            }
        } catch (e: Exception) {
            Log.w("Sentinel", "Update: ${e.javaClass.simpleName}")
            say(context, "failed:install")
        }
    }

    /** The screen of Android where this application is allowed to install; null where the watch has none. */
    fun allow(context: Context): Intent? = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${context.packageName}"))
        .takeIf { it.resolveActivity(context.packageManager) != null }

    /** For the screen of this application and for the screen "Watch" of the phone. */
    fun say(context: Context, state: String) {
        Store.prefs(context).edit().putString("update", state).putLong("updateAt", System.currentTimeMillis()).apply()
        val item = PutDataMapRequest.create("/sentinel/update").apply {
            dataMap.putString("state", state)
            dataMap.putLong("at", System.currentTimeMillis())
        }.asPutDataRequest().setUrgent()
        Wearable.getDataClient(context).putDataItem(item)
    }
}

/** The answer of the installer. */
class UpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                @Suppress("DEPRECATION")
                Update.confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                Update.say(context, "confirm") // the open application shows the button for it
            }
            PackageInstaller.STATUS_SUCCESS -> Unit
            else -> Update.say(context, "failed:status $status")
        }
    }
}

/** After an update: nothing of the old process is left to say which version is here now. */
class ReplacedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        File(context.cacheDir, "update.apk").delete()
        Update.say(context, "done")
        About.send(context)
        refresh(context)
    }
}
