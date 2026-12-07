package com.wizardthevizard.tabs

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Telephony

/**
 * Wakes the app when an SMS arrives. Parsing happens in Dart (it reads the
 * inbox on resume); here we only post a "categorise it" notification for
 * messages that look like a payment.
 */
class SmsReceiver : BroadcastReceiver() {

    companion object {
        private const val CHANNEL_ID = "payments"
        private val money = Regex("(?i)(?:rs\\.?|inr|₹)\\s*[:.]?\\s*([0-9][0-9,]*(?:\\.[0-9]{1,2})?)")
        private val debit = Regex("(?i)\\b(debited|sent|paid|spent|withdrawn|purchase)\\b")
        private val credit = Regex("(?i)\\b(credited|received|deposited|refund)\\b")
        private val skip = Regex("(?i)\\b(otp|one time password|will be debited|is due|due on|requested|offer|pre-?approved)\\b")
        private val phone = Regex("^\\+?[0-9 ]{7,}$")
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) return
        val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent) ?: return
        if (parts.isEmpty()) return
        val sender = parts[0].originatingAddress ?: ""
        val body = parts.joinToString("") { it.messageBody ?: "" }

        MainActivity.notifySmsArrived()

        if (phone.matches(sender.trim())) return
        if (skip.containsMatchIn(body)) return
        val d = debit.find(body)
        val c = credit.find(body)
        if (d == null && c == null) return
        val amount = money.find(body)?.groupValues?.get(1) ?: return
        val isDebit = c == null || (d != null && d.range.first < c.range.first)

        val prefs = context.getSharedPreferences("tabs", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("notify", true)) return
        if (MainActivity.channel != null) return // app is open; it will show the entry itself
        if (Build.VERSION.SDK_INT >= 33 &&
            context.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) return

        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Payments from SMS", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        val open = Intent(context, MainActivity::class.java).apply {
            putExtra("openReview", true)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pi = PendingIntent.getActivity(
            context, 0, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        val title = if (isDebit) "₹$amount went out" else "₹$amount came in"
        val n = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_tabs)
            .setContentTitle(title)
            .setContentText("Tap to check and categorise it in Tabs")
            .setContentIntent(pi)
            .setAutoCancel(true)
            .build()
        nm.notify((System.currentTimeMillis() % 100000).toInt(), n)
    }
}
