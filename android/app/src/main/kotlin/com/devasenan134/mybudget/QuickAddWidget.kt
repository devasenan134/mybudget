package com.devasenan134.mybudget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/** Home-screen widget with Expense, Income and Transfer buttons. */
class QuickAddWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = RemoteViews(context.packageName, R.layout.widget_quick_add)
        listOf(
            R.id.add_expense to "expense",
            R.id.add_income to "income",
            R.id.add_transfer to "transfer",
        ).forEachIndexed { i, (id, kind) ->
            views.setOnClickPendingIntent(
                id,
                PendingIntent.getActivity(
                    context, 20 + i, MainActivity.addIntent(context, kind),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                ),
            )
        }
        manager.updateAppWidget(ids, views)
    }
}
