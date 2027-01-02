package cz.foxikiot.sentinel

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import java.io.File

/** Hands a downloaded package of this app to Android. The person confirms the installation in Android's own dialog. */
object Update {
    const val STORE = "update"

    /**
     * Why a downloaded package is not installed, said before Android is asked: the same rules as the watch has. Android
     * checks the signature once more.
     */
    fun refusal(name: String?, own: String, code: Long, ownCode: Long, signers: Set<String>, ownSigners: Set<String>): String? = when {
        name != own -> "package"
        // Some Androids cannot read the signer of a file; Android itself refuses another one at the installation.
        signers.isNotEmpty() && signers != ownSigners -> "signer"
        code <= ownCode -> "older"
        else -> null
    }

    /** [refusal] of the file [apk] against the installed app. */
    fun check(context: Context, apk: File): String? {
        val manager = context.packageManager
        @Suppress("DEPRECATION")
        // Both: Android 9 and some later ones read the signer of a file only for the old flag.
        val flags = PackageManager.GET_SIGNATURES or (if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else 0)
        val new = manager.getPackageArchiveInfo(apk.path, flags) ?: return "package"
        val own = manager.getPackageInfo(context.packageName, flags)
        return refusal(new.packageName, context.packageName, code(new), code(own), signers(new), signers(own))
    }

    @Suppress("DEPRECATION")
    private fun code(p: PackageInfo) = if (Build.VERSION.SDK_INT >= 28) p.longVersionCode else p.versionCode.toLong()

    @Suppress("DEPRECATION")
    private fun signers(p: PackageInfo): Set<String> =
        ((if (Build.VERSION.SDK_INT >= 28) p.signingInfo?.apkContentsSigners else null) ?: p.signatures).orEmpty().map { it.toCharsString() }.toSet()

    /** What the app says about an installation that did not happen, at its next look; null for one to say nothing about. */
    fun failure(status: Int): String? = when (status) {
        PackageInstaller.STATUS_SUCCESS, PackageInstaller.STATUS_PENDING_USER_ACTION -> null
        PackageInstaller.STATUS_FAILURE_ABORTED -> "aborted"
        PackageInstaller.STATUS_FAILURE_BLOCKED -> "blocked"
        PackageInstaller.STATUS_FAILURE_CONFLICT -> "conflict"
        PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> "incompatible"
        PackageInstaller.STATUS_FAILURE_INVALID -> "invalid"
        PackageInstaller.STATUS_FAILURE_STORAGE -> "storage"
        else -> "other"
    }

    fun install(context: Context, apk: File) {
        val installer = context.packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        val id = installer.createSession(params)
        installer.openSession(id).use { session ->
            session.openWrite("app", 0, apk.length()).use { out ->
                apk.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            // Mutable: the installer adds its answer to the intent, which is explicit and stays inside the app.
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
            val answer = PendingIntent.getBroadcast(context, id, Intent(context, UpdateReceiver::class.java), flags)
            session.commit(answer.intentSender)
        }
    }
}

class UpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        if (status != PackageInstaller.STATUS_PENDING_USER_ACTION) {
            Log.i("Sentinel", "Update: status $status")
            Update.failure(status)?.let { context.getSharedPreferences(Update.STORE, Context.MODE_PRIVATE).edit().putString("failed", it).apply() }
            return
        }
        @Suppress("DEPRECATION")
        val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: return
        context.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}
