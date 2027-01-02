package cz.foxikiot.sentinel.wear

import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import java.security.KeyStore
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Names and texts are kept encrypted with a key that never leaves the Android Keystore. What an older version stored
 * plain is still read, and encrypted at its next write. Without a usable key nothing is stored.
 */
class Vault(private val key: () -> SecretKey) {
    fun seal(text: String): String? = runCatching {
        val c = Cipher.getInstance(MODE).apply { init(Cipher.ENCRYPT_MODE, key()) }
        PREFIX + Base64.getEncoder().encodeToString(c.iv + c.doFinal(text.toByteArray()))
    }.getOrNull()

    fun open(stored: String?): String? {
        if (stored == null || !stored.startsWith(PREFIX)) return stored?.takeIf { it.startsWith("{") }
        return runCatching {
            val bytes = Base64.getDecoder().decode(stored.substring(PREFIX.length))
            val c = Cipher.getInstance(MODE).apply { init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, IV)) }
            String(c.doFinal(bytes, IV, bytes.size - IV))
        }.getOrNull()
    }

    companion object {
        private const val MODE = "AES/GCM/NoPadding"
        private const val PREFIX = "v1:"
        private const val IV = 12
        private const val ALIAS = "sentinel-details"

        val device = Vault {
            val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
            store.getKey(ALIAS, null) as SecretKey? ?: KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").run {
                init(KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE).build())
                generateKey()
            }
        }
    }
}
