package com.myexpensebook.app.my_expense_book

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import org.json.JSONObject
import java.io.File
import java.util.Locale

data class AndroidBudgetSummary(
    val ledgerName: String,
    val remainingMinor: Long?,
    val utilizationPercent: Int?,
    val isHidden: Boolean,
)

data class AndroidQuickSnapshot(
    val currencyCode: String,
    val appLockEnabled: Boolean,
    val hideAmountsInAppSwitcher: Boolean,
    val budgetSummary: AndroidBudgetSummary?,
) {
    companion object {
        val EMPTY = AndroidQuickSnapshot(
            currencyCode = "USD",
            appLockEnabled = false,
            hideAmountsInAppSwitcher = true,
            budgetSummary = null,
        )
    }
}

object QuickAccessSnapshotStore {
    private const val SNAPSHOT_FILE = "quick_access_snapshot.json"
    private const val SNAPSHOT_TMP = "quick_access_snapshot.json.tmp"

    fun writeSnapshotJson(context: Context, rawJson: String) {
        val dir = context.filesDir
        val tmp = File(dir, SNAPSHOT_TMP)
        val target = File(dir, SNAPSHOT_FILE)
        tmp.writeText(rawJson, Charsets.UTF_8)
        if (!tmp.renameTo(target)) {
            target.writeText(rawJson, Charsets.UTF_8)
            tmp.delete()
        }
    }

    fun readSnapshot(context: Context): AndroidQuickSnapshot {
        val file = File(context.filesDir, SNAPSHOT_FILE)
        if (!file.exists()) return AndroidQuickSnapshot.EMPTY
        return try {
            val obj = JSONObject(file.readText(Charsets.UTF_8))
            val budgetObj = obj.optJSONObject("budgetSummary")
            val summary = if (budgetObj != null) {
                val isHidden = budgetObj.optBoolean("isHidden", true)
                val remaining = if (budgetObj.isNull("remainingMinor")) {
                    null
                } else {
                    budgetObj.optLong("remainingMinor")
                }
                val pct = if (budgetObj.isNull("utilizationPercent")) {
                    null
                } else {
                    budgetObj.optInt("utilizationPercent")
                }
                AndroidBudgetSummary(
                    ledgerName = budgetObj.optString("ledgerName", "Budget Summary"),
                    remainingMinor = remaining,
                    utilizationPercent = pct,
                    isHidden = isHidden,
                )
            } else {
                null
            }
            AndroidQuickSnapshot(
                currencyCode = obj.optString("currencyCode", "USD"),
                appLockEnabled = obj.optBoolean("appLockEnabled", false),
                hideAmountsInAppSwitcher = obj.optBoolean("hideAmountsInAppSwitcher", true),
                budgetSummary = summary,
            )
        } catch (_: Exception) {
            AndroidQuickSnapshot.EMPTY
        }
    }

    fun createDeepLinkPendingIntent(
        context: Context,
        deepLink: String,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(deepLink)).apply {
            setClass(context, MainActivity::class.java)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun refreshAllWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val providers = listOf(
            QuickExpenseWidgetProvider::class.java,
            QuickIncomeWidgetProvider::class.java,
            BudgetSummaryWidgetProvider::class.java,
        )
        for (provider in providers) {
            val ids = manager.getAppWidgetIds(ComponentName(context, provider))
            if (ids.isNotEmpty()) {
                val intent = Intent(context, provider).apply {
                    action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
                }
                context.sendBroadcast(intent)
            }
        }
    }

    fun formatMinor(currencyCode: String, minor: Long): String {
        val major = minor / 100.0
        return "$currencyCode ${String.format(Locale.US, "%.2f", major)}"
    }
}
