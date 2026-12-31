package cz.foxikiot.sentinel

import android.content.Context
import android.os.Build
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyInfo
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.security.keystore.StrongBoxUnavailableException
import android.util.Base64
import android.util.Log
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.security.KeyFactory
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.spec.ECGenParameterSpec

/**
 * The key that signs superadmin actions: made in Android Keystore, never leaves the secure hardware, every signature
 * needs a strong biometric, and a newly added fingerprint ends it.
 */
class PhoneKey(private val activity: FragmentActivity, messenger: BinaryMessenger) {
    private val store get() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    init {
        MethodChannel(messenger, "sentinel/phonekey").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "supported" -> result.success(supported(activity))
                    "create" -> result.success(create(call.argument<String>("alias")!!))
                    "sign" -> sign(call.argument<String>("alias")!!, call.argument<String>("text")!!, call.argument<String>("title")!!,
                        call.argument<String>("subtitle")!!, call.argument<String>("cancel")!!, result)
                    "delete" -> { store.deleteEntry(call.argument<String>("alias")!!); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                Log.w("Sentinel", "Phone key: ${e.javaClass.simpleName}")
                result.error("unsupported", null, null)
            }
        }
    }

    private fun supported(context: Context) =
        BiometricManager.from(context).canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS

    /** The public half as base64 of its SubjectPublicKeyInfo. */
    private fun create(alias: String): String {
        val public = try {
            generate(alias, Build.VERSION.SDK_INT >= 28)
        } catch (e: Exception) {
            if (Build.VERSION.SDK_INT < 28 || e !is StrongBoxUnavailableException) throw e
            generate(alias, false)
        }
        val private = store.getKey(alias, null) as PrivateKey
        val info = KeyFactory.getInstance(private.algorithm, "AndroidKeyStore").getKeySpec(private, KeyInfo::class.java)
        @Suppress("DEPRECATION")
        if (!info.isInsideSecureHardware) {
            store.deleteEntry(alias)
            throw IllegalStateException("no secure hardware")
        }
        return Base64.encodeToString(public, Base64.NO_WRAP)
    }

    private fun generate(alias: String, strongBox: Boolean): ByteArray {
        val spec = KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_SIGN)
            .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
            .setDigests(KeyProperties.DIGEST_SHA256)
            .setUserAuthenticationRequired(true) // without a validity time: for every single use
            .setInvalidatedByBiometricEnrollment(true)
        if (Build.VERSION.SDK_INT >= 30) spec.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
        if (Build.VERSION.SDK_INT >= 28 && strongBox) spec.setIsStrongBoxBacked(true)
        val generator = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_EC, "AndroidKeyStore")
        generator.initialize(spec.build())
        return generator.generateKeyPair().public.encoded
    }

    /** Errors: `gone` (no such key any more), `cancelled`, `locked` (too many tries), `unsupported`. */
    private fun sign(alias: String, text: String, title: String, subtitle: String, cancel: String, result: MethodChannel.Result) {
        val key = store.getKey(alias, null) as PrivateKey? ?: return result.error("gone", null, null)
        val signature = Signature.getInstance("SHA256withECDSA")
        try {
            signature.initSign(key)
        } catch (e: KeyPermanentlyInvalidatedException) {
            store.deleteEntry(alias)
            return result.error("gone", null, null)
        }
        val callback = object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) {
                try {
                    val unlocked = r.cryptoObject!!.signature!!
                    unlocked.update(text.toByteArray(Charsets.UTF_8))
                    result.success(Base64.encodeToString(unlocked.sign(), Base64.NO_WRAP))
                } catch (e: Exception) {
                    Log.w("Sentinel", "Signature: ${e.javaClass.simpleName}")
                    result.error("unsupported", null, null)
                }
            }

            override fun onAuthenticationError(code: Int, message: CharSequence) {
                val locked = code == BiometricPrompt.ERROR_LOCKOUT || code == BiometricPrompt.ERROR_LOCKOUT_PERMANENT
                result.error(if (locked) "locked" else "cancelled", null, null)
            }
        }
        val prompt = BiometricPrompt.PromptInfo.Builder().setTitle(title).setSubtitle(subtitle).setNegativeButtonText(cancel)
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG).build()
        BiometricPrompt(activity, ContextCompat.getMainExecutor(activity), callback)
            .authenticate(prompt, BiometricPrompt.CryptoObject(signature))
    }
}
