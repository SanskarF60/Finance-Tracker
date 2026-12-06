package com.myexpensebook.app.my_expense_book

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

class QuickExpenseWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val pendingIntent = QuickAccessSnapshotStore.createDeepLinkPendingIntent(
            context = context,
            deepLink = "myexpensebook://quick-add?type=expense",
            requestCode = 1001,
        )
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_quick_expense).apply {
                setOnClickPendingIntent(R.id.widget_quick_expense_root, pendingIntent)
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}

class QuickIncomeWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val pendingIntent = QuickAccessSnapshotStore.createDeepLinkPendingIntent(
            context = context,
            deepLink = "myexpensebook://quick-add?type=income",
            requestCode = 1002,
        )
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_quick_income).apply {
                setOnClickPendingIntent(R.id.widget_quick_income_root, pendingIntent)
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}

class BudgetSummaryWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        val snapshot = QuickAccessSnapshotStore.readSnapshot(context)
        val pendingIntent = QuickAccessSnapshotStore.createDeepLinkPendingIntent(
            context = context,
            deepLink = "myexpensebook://budgets",
            requestCode = 1003,
        )

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_budget_summary)
            views.setOnClickPendingIntent(R.id.widget_budget_summary_root, pendingIntent)

            val summary = snapshot.budgetSummary
            if (summary == null) {
                views.setTextViewText(R.id.widget_budget_title, "Budget Summary")
                views.setTextViewText(R.id.widget_budget_status, "No active budget")
                views.setTextViewText(R.id.widget_budget_remaining, "")
            } else if (snapshot.appLockEnabled || snapshot.hideAmountsInAppSwitcher || summary.isHidden) {
                views.setTextViewText(R.id.widget_budget_title, "Budget Summary")
                views.setTextViewText(R.id.widget_budget_status, "Amounts hidden")
                views.setTextViewText(R.id.widget_budget_remaining, "Unlock app to view")
            } else {
                val pct = summary.utilizationPercent ?: 0
                val remaining = summary.remainingMinor ?: 0L
                views.setTextViewText(R.id.widget_budget_title, summary.ledgerName)
                views.setTextViewText(R.id.widget_budget_status, "$pct% used")
                views.setTextViewText(
                    R.id.widget_budget_remaining,
                    "${QuickAccessSnapshotStore.formatMinor(snapshot.currencyCode, remaining)} left",
                )
            }
            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
