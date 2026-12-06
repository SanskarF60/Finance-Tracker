package com.myexpensebook.app.my_expense_book

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat

class LocalNotificationReceiver : BroadcastReceiver() {
    companion object {
        const val CHANNEL_ID = "my_expense_book_reminders"
        const val EXTRA_ID = "notif_id"
        const val EXTRA_TITLE = "notif_title"
        const val EXTRA_BODY = "notif_body"
        const val EXTRA_ROUTE = "notif_route"
        const val EXTRA_REPEAT_DAILY = "notif_repeat_daily"
        const val EXTRA_REPEAT_WEEKLY = "notif_repeat_weekly"

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val manager =
                    context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                val existing = manager.getNotificationChannel(CHANNEL_ID)
                if (existing == null) {
                    val channel = NotificationChannel(
                        CHANNEL_ID,
                        "Reminders & Budget Alerts",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "Daily reminders, recurring bill alerts, and budget threshold alerts"
                    }
                    manager.createNotificationChannel(channel)
                }
            }
        }

        fun showNotification(
            context: Context,
            id: Int,
            title: String,
            body: String,
            routePayload: String,
        ) {
            ensureChannel(context)
            val tapIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(EXTRA_ROUTE, routePayload)
            }
            val tapPendingIntent = PendingIntent.getActivity(
                context,
                id,
                tapIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val notification = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.mipmap.ic_launcher)
                .setContentTitle(title)
                .setContentText(body)
                .setStyle(NotificationCompat.BigTextStyle().bigText(body))
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .setContentIntent(tapPendingIntent)
                .build()

            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(id, notification)
        }

        fun scheduleAlarm(
            context: Context,
            id: Int,
            title: String,
            body: String,
            routePayload: String,
            triggerAtMillis: Long,
            repeatDaily: Boolean,
            repeatWeekly: Boolean,
        ) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, LocalNotificationReceiver::class.java).apply {
                putExtra(EXTRA_ID, id)
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_BODY, body)
                putExtra(EXTRA_ROUTE, routePayload)
                putExtra(EXTRA_REPEAT_DAILY, repeatDaily)
                putExtra(EXTRA_REPEAT_WEEKLY, repeatWeekly)
            }
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent,
                )
            } else {
                alarmManager.set(AlarmManager.RTC_WAKEUP, triggerAtMillis, pendingIntent)
            }
        }

        fun cancelAlarm(context: Context, id: Int) {
            val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(context, LocalNotificationReceiver::class.java)
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                id,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            if (pendingIntent != null) {
                alarmManager.cancel(pendingIntent)
                pendingIntent.cancel()
            }
            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.cancel(id)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(EXTRA_ID, 0)
        val title = intent.getStringExtra(EXTRA_TITLE) ?: "My Expense Book"
        val body = intent.getStringExtra(EXTRA_BODY) ?: ""
        val route = intent.getStringExtra(EXTRA_ROUTE) ?: ""
        val repeatDaily = intent.getBooleanExtra(EXTRA_REPEAT_DAILY, false)
        val repeatWeekly = intent.getBooleanExtra(EXTRA_REPEAT_WEEKLY, false)

        showNotification(context, id, title, body, route)

        if (repeatDaily || repeatWeekly) {
            val intervalMs = if (repeatWeekly) 7L * 24L * 60L * 60L * 1000L else 24L * 60L * 60L * 1000L
            scheduleAlarm(
                context = context,
                id = id,
                title = title,
                body = body,
                routePayload = route,
                triggerAtMillis = System.currentTimeMillis() + intervalMs,
                repeatDaily = repeatDaily,
                repeatWeekly = repeatWeekly,
            )
        }
    }
}
