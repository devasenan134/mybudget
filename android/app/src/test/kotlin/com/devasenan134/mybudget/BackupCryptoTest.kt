package com.devasenan134.mybudget

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BackupCryptoTest {
    private val salt = ByteArray(16) { it.toByte() }
    private val data = "{\"name\":\"Café\"}".repeat(50).toByteArray()

    @Test
    fun opensOnlyWithThePasswordAndUnchangedData() {
        val key = BackupCrypto.deriveKey("correct horse", salt, 1000)
        val (iv, sealed) = BackupCrypto.seal(data, key)
        assertFalse(String(sealed).contains("Caf"))
        val again = BackupCrypto.deriveKey("correct horse", salt, 1000)
        assertArrayEquals(data, BackupCrypto.open(iv, sealed, again))
        val wrong = BackupCrypto.deriveKey("correct house", salt, 1000)
        assertTrue(runCatching { BackupCrypto.open(iv, sealed, wrong) }.isFailure)
        sealed[3] = (sealed[3] + 1).toByte()
        assertTrue(runCatching { BackupCrypto.open(iv, sealed, key) }.isFailure)
    }

    @Test
    fun hexRoundTrips() {
        val bytes = ByteArray(256) { it.toByte() }
        assertArrayEquals(bytes, BackupCrypto.unhex(BackupCrypto.hex(bytes)))
    }
}
