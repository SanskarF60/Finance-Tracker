package com.myexpensebook.app.my_expense_book

import android.Manifest
import android.app.Activity
import android.app.NotificationManager
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.ContactsContract
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    companion object {
        private const val QUICK_ACCESS_CHANNEL = "com.myexpensebook.app/quick_access"
        private const val CONTACTS_CHANNEL = "com.myexpensebook.app/contacts"
        private const val BIOMETRICS_CHANNEL = "my_expense_book/biometrics"
        private const val NOTIFICATIONS_CHANNEL = "my_expense_book/local_notifications"
        private const val PICK_CONTACT_REQUEST_CODE = 4001
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 4002
    }

    private var quickAccessChannel: MethodChannel? = null
    private var notificationsChannel: MethodChannel? = null
    private var initialDeepLink: String? = null
    private var pendingContactResult: MethodChannel.Result? = null
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        extractDeepLink(intent)?.let { initialDeepLink = it }
        intent?.getStringExtra(LocalNotificationReceiver.EXTRA_ROUTE)?.let { route ->
            if (route.isNotEmpty()) {
                initialDeepLink = "myexpensebook://app$route"
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val notifRoute = intent.getStringExtra(LocalNotificationReceiver.EXTRA_ROUTE)
        if (!notifRoute.isNullOrEmpty()) {
            notificationsChannel?.invokeMethod("onNotificationTap", notifRoute)
        }
        val url = extractDeepLink(intent) ?: return
        val channel = quickAccessChannel
        if (channel != null) {
            channel.invokeMethod("onDeepLink", url)
        } else {
            initialDeepLink = url
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            QUICK_ACCESS_CHANNEL,
        )
        quickAccessChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "writeWidgetSnapshot" -> {
                    val json = call.argument<String>("snapshot")
                    if (json == null) {
                        result.error("INVALID_ARGS", "Missing snapshot", null)
                        return@setMethodCallHandler
                    }
                    try {
                        QuickAccessSnapshotStore.writeSnapshotJson(applicationContext, json)
                        QuickAccessSnapshotStore.refreshAllWidgets(applicationContext)
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("SNAPSHOT_WRITE_FAILED", e.localizedMessage, null)
                    }
                }

                "readPendingOperations" -> {
                    // Android widgets/shortcuts open QuickEntrySheet via deep links
                    // so Flutter remains the single authoritative writer.
                    result.success(emptyList<String>())
                }

                "acknowledgeOperation" -> result.success(null)

                "getInitialDeepLink" -> {
                    val pending = initialDeepLink
                    initialDeepLink = null
                    result.success(pending)
                }

                "pinShortcut" -> {
                    val type = call.argument<String>("type") ?: "expense"
                    if (!ShortcutManagerCompat.isRequestPinShortcutSupported(this)) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val isIncome = type == "income"
                    val id = if (isIncome) "pin_add_income" else "pin_add_expense"
                    val label = if (isIncome) "Add Income" else "Add Expense"
                    val uri = Uri.parse(
                        if (isIncome) {
                            "myexpensebook://app/quick-add?type=income"
                        } else {
                            "myexpensebook://app/quick-add?type=expense"
                        },
                    )
                    val shortcutIntent = Intent(Intent.ACTION_VIEW, uri, this, MainActivity::class.java)
                    val shortcut = ShortcutInfoCompat.Builder(this, id)
                        .setShortLabel(label)
                        .setLongLabel(label)
                        .setIcon(IconCompat.createWithResource(this, R.mipmap.ic_launcher))
                        .setIntent(shortcutIntent)
                        .build()
                    val ok = ShortcutManagerCompat.requestPinShortcut(this, shortcut, null)
                    result.success(ok)
                }

                "pinWidget" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        val manager = AppWidgetManager.getInstance(this)
                        if (manager.isRequestPinAppWidgetSupported) {
                            val provider = ComponentName(this, QuickExpenseWidgetProvider::class.java)
                            val ok = manager.requestPinAppWidget(provider, null, null)
                            result.success(ok)
                            return@setMethodCallHandler
                        }
                    }
                    result.success(false)
                }

                else -> result.notImplemented()
            }
        }

        val contactsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CONTACTS_CHANNEL,
        )
        contactsChannel.setMethodCallHandler { call, result ->
            if (call.method != "pickPhoneContact") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            if (pendingContactResult != null) {
                result.success(null)
                return@setMethodCallHandler
            }
            pendingContactResult = result
            val intent = Intent(
                Intent.ACTION_PICK,
                ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            )
            @Suppress("DEPRECATION")
            startActivityForResult(intent, PICK_CONTACT_REQUEST_CODE)
        }

        val biometricsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BIOMETRICS_CHANNEL,
        )
        biometricsChannel.setMethodCallHandler { call, result ->
            val authenticators =
                BiometricManager.Authenticators.BIOMETRIC_STRONG or
                    BiometricManager.Authenticators.BIOMETRIC_WEAK
            when (call.method) {
                "isAvailable" -> {
                    val status = BiometricManager.from(this).canAuthenticate(authenticators)
                    result.success(status == BiometricManager.BIOMETRIC_SUCCESS)
                }

                "authenticate" -> {
                    val status = BiometricManager.from(this).canAuthenticate(authenticators)
                    if (status != BiometricManager.BIOMETRIC_SUCCESS) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val reason = call.argument<String>("reason") ?: "Unlock My Expense Book"
                    var replied = false
                    val executor = ContextCompat.getMainExecutor(this)
                    val prompt = BiometricPrompt(
                        this,
                        executor,
                        object : BiometricPrompt.AuthenticationCallback() {
                            override fun onAuthenticationSucceeded(
                                authResult: BiometricPrompt.AuthenticationResult,
                            ) {
                                if (!replied) {
                                    replied = true
                                    result.success(true)
                                }
                            }

                            override fun onAuthenticationError(
                                errorCode: Int,
                                errString: CharSequence,
                            ) {
                                if (!replied) {
                                    replied = true
                                    result.success(false)
                                }
                            }

                            override fun onAuthenticationFailed() {
                                // Keep prompt open for retry until user cancels or succeeds.
                            }
                        },
                    )
                    val promptInfo = BiometricPrompt.PromptInfo.Builder()
                        .setTitle("My Expense Book")
                        .setSubtitle(reason)
                        .setAllowedAuthenticators(authenticators)
                        .setNegativeButtonText("Use Password / PIN")
                        .build()
                    prompt.authenticate(promptInfo)
                }

                else -> result.notImplemented()
            }
        }

        val notifChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NOTIFICATIONS_CHANNEL,
        )
        notificationsChannel = notifChannel
        notifChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> {
                    LocalNotificationReceiver.ensureChannel(applicationContext)
                    if (Build.VERSION.SDK_INT >= 33) {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.POST_NOTIFICATIONS,
                        ) == PackageManager.PERMISSION_GRANTED
                        if (granted) {
                            result.success(true)
                        } else {
                            pendingNotificationPermissionResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                NOTIFICATION_PERMISSION_REQUEST_CODE,
                            )
                        }
                    } else {
                        result.success(
                            NotificationManagerCompat.from(this).areNotificationsEnabled(),
                        )
                    }
                }

                "show" -> {
                    val id = call.argument<Int>("id") ?: 0
                    val title = call.argument<String>("title") ?: "My Expense Book"
                    val body = call.argument<String>("body") ?: ""
                    val routePayload = call.argument<String>("routePayload") ?: ""
                    LocalNotificationReceiver.showNotification(
                        applicationContext,
                        id,
                        title,
                        body,
                        routePayload,
                    )
                    result.success(null)
                }

                "schedule" -> {
                    val id = call.argument<Int>("id") ?: 0
                    val title = call.argument<String>("title") ?: "My Expense Book"
                    val body = call.argument<String>("body") ?: ""
                    val routePayload = call.argument<String>("routePayload") ?: ""
                    val scheduledEpochMs =
                        call.argument<Number>("scheduledEpochMs")?.toLong()
                            ?: (System.currentTimeMillis() + 60_000L)
                    val repeatDaily = call.argument<Boolean>("repeatDaily") ?: false
                    val repeatWeekly = call.argument<Boolean>("repeatWeekly") ?: false
                    LocalNotificationReceiver.scheduleAlarm(
                        applicationContext,
                        id,
                        title,
                        body,
                        routePayload,
                        scheduledEpochMs,
                        repeatDaily,
                        repeatWeekly,
                    )
                    result.success(null)
                }

                "cancel" -> {
                    val id = call.argument<Int>("id") ?: 0
                    LocalNotificationReceiver.cancelAlarm(applicationContext, id)
                    result.success(null)
                }

                "cancelAll" -> {
                    val manager =
                        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                    manager.cancelAll()
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val callback = pendingNotificationPermissionResult
            pendingNotificationPermissionResult = null
            val granted =
                grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            callback?.success(granted)
        }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_CONTACT_REQUEST_CODE) return
        val callback = pendingContactResult
        pendingContactResult = null
        if (callback == null) return

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            callback.success(null)
            return
        }

        try {
            val uri = data.data!!
            val projection = arrayOf(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER,
            )
            contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIdx = cursor.getColumnIndex(
                        ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                    )
                    val phoneIdx = cursor.getColumnIndex(
                        ContactsContract.CommonDataKinds.Phone.NUMBER,
                    )
                    val name = if (nameIdx >= 0) cursor.getString(nameIdx) ?: "" else ""
                    val phone = if (phoneIdx >= 0) cursor.getString(phoneIdx) ?: "" else ""
                    callback.success(
                        mapOf(
                            "name" to name,
                            "phone" to phone,
                            "email" to "",
                        ),
                    )
                    return
                }
            }
            callback.success(null)
        } catch (_: Exception) {
            callback.success(null)
        }
    }

    private fun extractDeepLink(intent: Intent?): String? {
        val data = intent?.data ?: return null
        return if (data.scheme == "myexpensebook") data.toString() else null
    }
}
