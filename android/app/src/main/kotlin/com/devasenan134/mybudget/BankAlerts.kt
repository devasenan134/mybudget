package com.devasenan134.mybudget

import android.app.Notification
import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.provider.Telephony
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

class BankAlerts : NotificationListenerService() {
    override fun onNotificationPosted(posted: StatusBarNotification) {
        val prefs = alertsPreferences(this)
        val notification = posted.notification
        if (notification.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        if (notification.visibility == Notification.VISIBILITY_SECRET) return
        val sender = prefs.getString("smsSender", "") ?: ""
        val fromSms = sender.isNotEmpty() &&
            posted.packageName == Telephony.Sms.getDefaultSmsPackage(this)
        if (!fromSms && posted.packageName !in selectedApps(this)) return
        val extras = notification.extras
        val source: String
        val title: String
        val body: String
        val timestamp: Long
        if (fromSms) {
            val message = NotificationCompat.MessagingStyle
                .extractMessagingStyleFromNotification(notification)?.messages?.lastOrNull()
            val displayedSender = message?.person?.name?.toString()
            val address = displayedSender ?: extras.getCharSequence(Notification.EXTRA_TITLE)
                ?.toString() ?: return
            if (normalizeSender(address) != sender) return
            source = "SMS · $sender"
            title = ""
            body = message?.text?.toString()
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
                ?: return
            timestamp = message?.timestamp?.takeIf { it > 0 } ?: posted.postTime
        } else {
            source = posted.packageName
            title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty()
            body = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
                ?.takeIf { it.isNotBlank() }
                ?: extras.getCharSequence(Notification.EXTRA_TEXT)?.toString().orEmpty()
            timestamp = notification.`when`.takeIf { it > 0 } ?: posted.postTime
        }
        val alert = parseBankAlert(title, body, source)
            ?: guessBankAlert(title, body, source) ?: return
        val key = if (fromSms) source else posted.key
        synchronized(queueLock) {
            val queue = queue(this)
            val seen = seenAlerts(this)
            if ((0 until seen.length()).any {
                    val row = seen.getJSONObject(it)
                    row.getString("key") == key && row.getLong("time") == timestamp
                }) return
            val fingerprint = JSONObject().put("key", key).put("time", timestamp)
            seen.put(fingerprint)
            if (seen.length() > 1000) seen.remove(0)
            if (queue.length() >= 500) queue.remove(0)
            queue.put(JSONObject()
                .put("id", UUID.randomUUID().toString())
                .put("source", source)
                .put("time", timestamp)
                .put("amount", alert.amount)
                .put("currency", alert.currency)
                .put("description", alert.description)
                .put("kind", alert.kind)
                .put("accountSuffix", alert.accountSuffix)
                .put("postedDate", alert.postedDate)
                .put("posted", alert.posted)
                .put("movement", alert.movement)
                .put("certain", alert.certain)
                .put("text", alertText(title, body).trim()))
            prefs.edit().putString("queue", queue.toString())
                .putString("seen", seen.toString()).apply()
            if (prefs.getBoolean("notify", false)) notifyWaiting(this, queue.length())
        }
    }
}

private const val WAITING_ID = 100

/**
 * One silent notification for the whole inbox: the bank's own alert already
 * made a sound. It names no amount or merchant.
 */
private fun notifyWaiting(context: Context, count: Int) {
    val manager = NotificationManagerCompat.from(context)
    if (!manager.areNotificationsEnabled()) return
    val channel = "bank_alerts"
    manager.createNotificationChannel(
        NotificationChannelCompat.Builder(channel, NotificationManagerCompat.IMPORTANCE_LOW)
            .setName("Bank alerts to add")
            .setDescription("Shown when a bank alert is waiting in Margin")
            .build(),
    )
    val open = PendingIntent.getActivity(
        context, WAITING_ID, MainActivity.addIntent(context, "alerts"),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
    try {
        manager.notify(WAITING_ID, NotificationCompat.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_notification)
            .setContentTitle(
                if (count == 1) "1 bank alert waiting" else "$count bank alerts waiting")
            .setContentText("Open Margin to add or review")
            .setContentIntent(open)
            .setAutoCancel(true)
            .build())
    } catch (_: SecurityException) {
        // Permission was withdrawn in between; the inbox still has the alert.
    }
}

private fun normalizeSender(sender: String) = sender.replace(Regex("[\\s()-]"), "")

private val queueLock = Any()

private fun alertsPreferences(context: Context) =
    context.getSharedPreferences("margin_bank_alerts", Context.MODE_PRIVATE)

private fun selectedApps(context: Context): Set<String> =
    alertsPreferences(context).getStringSet("apps", emptySet()) ?: emptySet()

private fun queue(context: Context) = JSONArray(
    alertsPreferences(context).getString("queue", "[]")
)

private fun seenAlerts(context: Context) = JSONArray(
    alertsPreferences(context).getString("seen", "[]")
)

internal class BankAlertsChannel(private val activity: MainActivity) :
    MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val prefs = alertsPreferences(activity)
        when (call.method) {
            "status" -> {
                // Margin is open, so the inbox speaks for itself.
                NotificationManagerCompat.from(activity).cancel(WAITING_ID)
                result.success(mapOf(
                "notify" to (prefs.getBoolean("notify", false) &&
                    NotificationManagerCompat.from(activity).areNotificationsEnabled()),
                "allowed" to (activity.packageName in
                    NotificationManagerCompat.getEnabledListenerPackages(activity)),
                "apps" to selectedApps(activity).toList(),
                "smsSender" to prefs.getString("smsSender", ""),
                "alerts" to synchronized(queueLock) { queue(activity).toString() },
                ))
            }
            "notify" -> {
                prefs.edit().putBoolean("notify", call.arguments == true).apply()
                result.success(null)
            }
            "apps" -> result.success(launchableApps())
            "sources" -> {
                val installed = launchableApps().mapNotNull { it["id"] }.toSet()
                val requested = call.argument<List<String>>("apps").orEmpty().toSet()
                val old = selectedApps(activity)
                val sender = normalizeSender(call.argument<String>("smsSender").orEmpty())
                if (sender.isNotEmpty() && !sender.matches(Regex("[+]?[0-9]{3,15}"))) {
                    result.error("invalid_sender", "Enter the number shown as the text sender.", null)
                    return
                }
                prefs.edit().putStringSet("apps", requested.intersect(installed + old))
                    .putString("smsSender", sender).apply()
                result.success(null)
            }
            "settings" -> {
                val component = ComponentName(activity, BankAlerts::class.java)
                val detail = Intent(Settings.ACTION_NOTIFICATION_LISTENER_DETAIL_SETTINGS)
                    .putExtra(Settings.EXTRA_NOTIFICATION_LISTENER_COMPONENT_NAME,
                        component.flattenToString())
                try {
                    if (android.os.Build.VERSION.SDK_INT >= 30) activity.startActivity(detail)
                    else activity.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                } catch (_: android.content.ActivityNotFoundException) {
                    try {
                        activity.startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                        result.success(null)
                    } catch (_: android.content.ActivityNotFoundException) {
                        result.error("settings_unavailable", "Notification access settings are unavailable.", null)
                    }
                }
            }
            // Android blocks notification access for apps installed outside a
            // store until "Allow restricted settings" is chosen on this page.
            "appInfo" -> try {
                activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", activity.packageName, null)))
                result.success(null)
            } catch (_: android.content.ActivityNotFoundException) {
                result.error("settings_unavailable", "App info is unavailable.", null)
            }
            "dismiss" -> {
                val id = call.argument<String>("id")
                synchronized(queueLock) {
                    val queue = queue(activity)
                    for (index in 0 until queue.length()) {
                        if (queue.getJSONObject(index).getString("id") == id) {
                            queue.remove(index)
                            prefs.edit().putString("queue", queue.toString()).apply()
                            break
                        }
                    }
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun launchableApps(): List<Map<String, String>> {
        val pm = activity.packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        return pm.queryIntentActivities(intent, 0)
            .map { it.activityInfo }
            .filter { it.packageName != activity.packageName &&
                it.packageName != Telephony.Sms.getDefaultSmsPackage(activity) }
            .distinctBy { it.packageName }
            .map { mapOf("id" to it.packageName, "name" to it.applicationInfo.loadLabel(pm).toString()) }
            .sortedBy { it["name"]?.lowercase() }
    }
}
