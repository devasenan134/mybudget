package com.devasenan134.mybudget

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

/**
 * Stages a downloaded MyBudget APK in the app cache, checks it, and hands it to
 * the Android package installer. Android still enforces signing on install.
 * Errors carry only a code, never file paths or exception text.
 */
class AppUpdates(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val stagingDir get() = File(activity.cacheDir, "updates")
    private val stagedApk get() = File(stagingDir, "update.apk")

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "installedBuild" -> {
                val info = installedInfo(0)
                result.success(
                    mapOf("versionName" to info.versionName, "versionCode" to versionCode(info)),
                )
            }
            "prepareStaging" -> {
                stagingDir.deleteRecursively()
                if (stagingDir.mkdirs()) result.success(stagingDir.path)
                else result.error("staging", null, null)
            }
            "openInstallSettings" -> {
                try {
                    activity.startActivity(
                        Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:${activity.packageName}"),
                        ),
                    )
                    result.success(null)
                } catch (_: ActivityNotFoundException) {
                    result.error("settings", null, null)
                }
            }
            "install" -> {
                val expected = call.argument<Number>("versionCode")?.toLong()
                val digest = call.argument<String>("sha256")
                if (expected == null) {
                    result.error("arguments", null, null)
                    return
                }
                Thread {
                    val failure = try {
                        verify(expected, digest)
                    } catch (_: Exception) {
                        "invalid"
                    }
                    activity.runOnUiThread {
                        if (failure != null) {
                            stagedApk.delete()
                            result.error(failure, null, null)
                        } else {
                            launchInstaller(result)
                        }
                    }
                }.start()
            }
            else -> result.notImplemented()
        }
    }

    private fun verify(expected: Long, digest: String?): String? {
        val file = stagedApk
        if (!file.isFile) return "missing"
        if (digest != null && sha256(file) != digest) return "digest"
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else 0
        @Suppress("DEPRECATION")
        val archive = activity.packageManager.getPackageArchiveInfo(file.path, flags)
            ?: return "invalid"
        if (archive.packageName != activity.packageName) return "package"
        if (versionCode(archive) != expected) return "version"
        if (Build.VERSION.SDK_INT >= 28 && !sameSigner(archive)) return "signature"
        return null
    }

    /** True when the archive is signed by this app's key or a rotation of it. */
    private fun sameSigner(archive: PackageInfo): Boolean {
        if (Build.VERSION.SDK_INT < 28) return true
        val installed = installedInfo(PackageManager.GET_SIGNING_CERTIFICATES).signingInfo
            ?: return false
        val incoming = archive.signingInfo ?: return false
        val accepted: Array<Signature> = if (incoming.hasMultipleSigners()) {
            incoming.apkContentsSigners
        } else {
            incoming.signingCertificateHistory
        } ?: return false
        val current = installed.apkContentsSigners ?: return false
        return current.isNotEmpty() && accepted.toSet().containsAll(current.toList())
    }

    private fun launchInstaller(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 26 && !activity.packageManager.canRequestPackageInstalls()) {
            result.error("permission", null, null)
            return
        }
        try {
            val uri = FileProvider.getUriForFile(
                activity,
                "${activity.packageName}.updates",
                stagedApk,
            )
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            activity.startActivity(intent)
            result.success(null)
        } catch (_: ActivityNotFoundException) {
            result.error("installer", null, null)
        } catch (_: IllegalArgumentException) {
            result.error("invalid", null, null)
        }
    }

    @Suppress("DEPRECATION")
    private fun installedInfo(flags: Int): PackageInfo =
        activity.packageManager.getPackageInfo(activity.packageName, flags)

    private fun versionCode(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode
        else @Suppress("DEPRECATION") info.versionCode.toLong()

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val read = input.read(buffer)
                if (read < 0) break
                digest.update(buffer, 0, read)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) }
    }
}
