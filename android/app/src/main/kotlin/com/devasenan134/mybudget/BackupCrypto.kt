package com.devasenan134.mybudget

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

/** Password protection for the automatic backup: PBKDF2, gzip, AES-256-GCM. */
internal object BackupCrypto {
    // OWASP's figure for HMAC-SHA1, the strongest variant before Android 8.
    const val ITERATIONS = 1_300_000

    fun deriveKey(password: String, salt: ByteArray, iterations: Int): ByteArray =
        SecretKeyFactory.getInstance("PBKDF2WithHmacSHA1")
            .generateSecret(PBEKeySpec(password.toCharArray(), salt, iterations, 256)).encoded

    /** Returns the random IV and the encrypted, compressed [data]. */
    fun seal(data: ByteArray, key: ByteArray): Pair<ByteArray, ByteArray> {
        val zipped = ByteArrayOutputStream()
        GZIPOutputStream(zipped).use { it.write(data) }
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(key, "AES"))
        return cipher.iv to cipher.doFinal(zipped.toByteArray())
    }

    /** Throws when the key is wrong or the data was changed. */
    fun open(iv: ByteArray, sealed: ByteArray, key: ByteArray): ByteArray {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, SecretKeySpec(key, "AES"), GCMParameterSpec(128, iv))
        return GZIPInputStream(ByteArrayInputStream(cipher.doFinal(sealed))).use { it.readBytes() }
    }

    fun hex(bytes: ByteArray) = bytes.joinToString("") { "%02x".format(it) }

    fun unhex(text: String): ByteArray {
        require(text.length % 2 == 0)
        return ByteArray(text.length / 2) { text.substring(2 * it, 2 * it + 2).toInt(16).toByte() }
    }
}
