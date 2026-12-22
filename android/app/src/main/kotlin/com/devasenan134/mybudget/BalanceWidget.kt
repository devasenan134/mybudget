package com.devasenan134.mybudget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** Home-screen widget with this month's balance. The app sends the text,
 *  already hidden when Hide balances, Hide income or App lock are on. */
class BalanceWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val views = RemoteViews(context.packageName, R.layout.widget_balance).apply {
            setTextViewText(R.id.widget_label, prefs.getString("label", null) ?: "Margin")
            setTextViewText(R.id.widget_balance, prefs.getString("balance", null) ?: "—")
            setTextViewText(
                R.id.widget_detail,
                prefs.getString("detail", null) ?: "Open Margin to load your balance",
            )
            setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(
                    context, 10,
                    Intent(context, MainActivity::class.java)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
        }
        manager.updateAppWidget(ids, views)
    }

    companion object {
        private const val PREFS = "margin_widget"

        fun save(context: Context, label: String, balance: String, detail: String) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("label", label)
                .putString("balance", balance)
                .putString("detail", detail)
                .apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, BalanceWidget::class.java))
            if (ids.isNotEmpty()) BalanceWidget().onUpdate(context, manager, ids)
        }
    }
}
