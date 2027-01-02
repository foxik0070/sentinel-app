package cz.foxikiot.sentinel

import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/** A file encrypted with a password: "SENT1", 16 bytes of salt, 12 of the nonce, then AES-256-GCM of the text. */
object Sealed {
    private val MAGIC = "SENT1".toByteArray()
    private const val SALT = 16
    private const val IV = 12
    private const val ROUNDS = 600_000

    private fun cipher(mode: Int, password: String, salt: ByteArray, iv: ByteArray): Cipher {
        val key = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256").generateSecret(PBEKeySpec(password.toCharArray(), salt, ROUNDS, 256))
        return Cipher.getInstance("AES/GCM/NoPadding").apply { init(mode, SecretKeySpec(key.encoded, "AES"), GCMParameterSpec(128, iv)) }
    }

    fun seal(text: String, password: String): ByteArray {
        val random = SecureRandom()
        val salt = ByteArray(SALT).also(random::nextBytes)
        val iv = ByteArray(IV).also(random::nextBytes)
        return MAGIC + salt + iv + cipher(Cipher.ENCRYPT_MODE, password, salt, iv).doFinal(text.toByteArray())
    }

    /** Null for a wrong password, a changed file or another file. */
    fun open(bytes: ByteArray, password: String): String? = runCatching {
        val head = MAGIC.size + SALT + IV
        require(bytes.size > head && bytes.copyOf(MAGIC.size).contentEquals(MAGIC))
        val salt = bytes.copyOfRange(MAGIC.size, MAGIC.size + SALT)
        val iv = bytes.copyOfRange(MAGIC.size + SALT, head)
        String(cipher(Cipher.DECRYPT_MODE, password, salt, iv).doFinal(bytes, head, bytes.size - head))
    }.getOrNull()
}
