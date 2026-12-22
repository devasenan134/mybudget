package com.devasenan134.mybudget

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Switches the launcher between the classic and Liquid Glass icons by
 *  enabling one activity-alias and disabling the other. */
class AppIcon(private val context: Context) : MethodChannel.MethodCallHandler {
    private fun alias(name: String) = ComponentName(context, "${context.packageName}.$name")

    private fun isGlass(): Boolean =
        context.packageManager.getComponentEnabledSetting(alias("GlassIcon")) ==
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isGlass" -> result.success(isGlass())
            "setGlass" -> {
                val glass = call.arguments as? Boolean ?: return result.error("args", "Expected a bool", null)
                val pm = context.packageManager
                // Enable the new one first so there is always a launcher entry.
                pm.setComponentEnabledSetting(
                    alias(if (glass) "GlassIcon" else "ClassicIcon"),
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                    PackageManager.DONT_KILL_APP,
                )
                pm.setComponentEnabledSetting(
                    alias(if (glass) "ClassicIcon" else "GlassIcon"),
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    PackageManager.DONT_KILL_APP,
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }
}
