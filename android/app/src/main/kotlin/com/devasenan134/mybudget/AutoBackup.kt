package com.devasenan134.mybudget

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.concurrent.Executors

/**
 * Keeps one user-chosen document up to date with the budget data. The choice
 * and the key stay in app-private storage, outside the backup itself.
 */
internal class AutoBackup(
    private val activity: MainActivity,
    private val pickFile: (String) -> Unit,
) : MethodChannel.MethodCallHandler {
    private val prefs = activity.getSharedPreferences("margin_auto_backup", Context.MODE_PRIVATE)
    private val resolver = activity.applicationContext.contentResolver
    private val access =
        Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
    private var choosing: MethodChannel.Result? = null
    private var password: String? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(mapOf(
                "file" to prefs.getString("name", null),
                "last" to prefs.getLong("last", 0),
                "failed" to prefs.getBoolean("failed", false),
                "encrypted" to prefs.contains("key"),
            ))
            "choose" -> {
                choosing?.success(false)
                choosing = result
                password = call.argument<String>("password")?.takeIf { it.isNotEmpty() }
                try {
                    pickFile("margin-backup.json")
                } catch (_: android.content.ActivityNotFoundException) {
                    choosing = null
                    result.error("picker", null, null)
                }
            }
            "run" -> {
                val data = call.argument<String>("data")!!
                work(result) { save(data.toByteArray()) }
            }
            "off" -> work(result) {
                release(prefs.getString("uri", null))
                prefs.edit().clear().commit()
            }
            "decrypt" -> work(result) {
                val iterations = call.argument<Int>("iterations")!!
                require(iterations in 1..10_000_000)
                val key = BackupCrypto.deriveKey(
                    call.argument<String>("password")!!,
                    BackupCrypto.unhex(call.argument<String>("salt")!!),
                    iterations,
                )
                String(BackupCrypto.open(
                    BackupCrypto.unhex(call.argument<String>("iv")!!),
                    BackupCrypto.unhex(call.argument<String>("data")!!),
                    key,
                ))
            }
            else -> result.notImplemented()
        }
    }

    /** The picker's answer; null when the user backed out. */
    fun chosen(uri: Uri?) {
        val result = choosing ?: return
        val secret = password
        choosing = null
        password = null
        if (uri == null) {
            result.success(false)
            return
        }
        work(result) {
            resolver.takePersistableUriPermission(uri, access)
            val old = prefs.getString("uri", null)
            val edit = prefs.edit().clear().putString("uri", uri.toString())
                .putString("name", displayName(uri))
            if (secret != null) {
                val salt = ByteArray(16).also { SecureRandom().nextBytes(it) }
                val key = BackupCrypto.deriveKey(secret, salt, BackupCrypto.ITERATIONS)
                edit.putString("salt", BackupCrypto.hex(salt))
                    .putString("key", BackupCrypto.hex(key))
            }
            edit.commit()
            if (old != uri.toString()) release(old)
            true
        }
    }

    /** Writes [data] unless the file already holds it; false when that failed. */
    private fun save(data: ByteArray): Boolean {
        val uri = Uri.parse(prefs.getString("uri", null) ?: return false)
        val digest = BackupCrypto.hex(MessageDigest.getInstance("SHA-256").digest(data))
        if (digest == prefs.getString("digest", null)) return true
        val saved = try {
            val bytes = contents(data)
            resolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
            // Some document providers ignore the request to truncate.
            resolver.openInputStream(uri)!!.use { it.readBytes() }.contentEquals(bytes)
        } catch (_: Exception) {
            false
        }
        val edit = prefs.edit().putBoolean("failed", !saved)
        if (saved) edit.putString("digest", digest).putLong("last", System.currentTimeMillis())
        // A failed write may have left the file incomplete.
        else edit.remove("digest")
        edit.commit()
        return saved
    }

    private fun contents(data: ByteArray): ByteArray {
        val key = prefs.getString("key", null) ?: return data
        val (iv, sealed) = BackupCrypto.seal(data, BackupCrypto.unhex(key))
        return JSONObject().put("app", "mybudget").put("encrypted", true)
            .put("iterations", BackupCrypto.ITERATIONS)
            .put("salt", prefs.getString("salt", null))
            .put("iv", BackupCrypto.hex(iv)).put("data", BackupCrypto.hex(sealed))
            .toString().toByteArray()
    }

    private fun displayName(uri: Uri): String = try {
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }
    } catch (_: Exception) {
        null
    } ?: "margin-backup.json"

    private fun release(uri: String?) {
        if (uri == null) return
        try {
            resolver.releasePersistableUriPermission(Uri.parse(uri), access)
        } catch (_: SecurityException) {
            // Already gone, for example because the file was deleted.
        }
    }

    private fun work(result: MethodChannel.Result, body: () -> Any?) {
        worker.execute {
            val answer = runCatching(body)
            activity.runOnUiThread {
                answer.fold(
                    { result.success(it) },
                    { result.error("backup", null, null) },
                )
            }
        }
    }

    private companion object {
        /** One at a time, also when the activity is recreated mid-write. */
        val worker = Executors.newSingleThreadExecutor()
    }
}
