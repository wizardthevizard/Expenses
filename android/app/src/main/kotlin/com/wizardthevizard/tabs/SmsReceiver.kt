package com.wizardthevizard.tabs

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.os.Build
import android.provider.Telephony
import org.json.JSONArray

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
        private val reversal = Regex("(?i)revers(ed|al)|credited back|refunded back|failed|unsuccessful|declined")
        private val skip = Regex("(?i)\\b(otp|one time password|will be debited|is due|due on|requested|offer|pre-?approved)\\b")
        private val phone = Regex("^\\+?[0-9 ]{7,}$")
        private val minBal = Regex("(?i)non[\\s-]*maint|min(imum)?\\.?\\s*(avg\\.?|average|monthly|quarterly)?\\s*bal|\\bm\\.?a\\.?b\\b|\\ba\\.?m\\.?b\\b|\\baqb\\b")
        private val fee = Regex("(?i)penal(ty)?|service charge|sms (alert )?charge|annual (maintenance )?fee|bounce charge|return charge|gst on|\\bchgs?\\b|charges? (debited|levied|deducted|recovered|applied)|levied|\\bfine\\b")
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

        // Spending alerts work whether or not the app is open.
        if (isDebit && !reversal.containsMatchIn(body)) {
            Alerts.toPaise(amount)?.let { Alerts.onDebit(context, it) }
        }

        val prefs = context.getSharedPreferences("tabs", Context.MODE_PRIVATE)
        if (!prefs.getBoolean("notify", true)) return
        val isFee = isDebit && (minBal.containsMatchIn(body) || fee.containsMatchIn(body))
        // Bank fines are logged without review, so always tell the user about them.
        if (MainActivity.channel != null && !isFee) return // app is open; it will show the entry itself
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
        val title = when {
            isFee && minBal.containsMatchIn(body) -> "Minimum balance fine: ₹$amount"
            isFee -> "Bank charged you ₹$amount"
            isDebit -> "₹$amount went out"
            else -> "₹$amount came in"
        }
        val text = if (isFee) "Logged in Tabs automatically under Bank charges & fines." else "Tap to check and categorise it in Tabs"
        val id = (System.currentTimeMillis() % 100000).toInt()
        val b = Notification.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_tabs)
            .setContentTitle(title)
            .setContentText(if (isFee) text else "Pick a category, or tap to check it in Tabs")
            .setContentIntent(pi)
            .setAutoCancel(true)
        if (!isFee) {
            // Up to three buttons fit: the two categories used most, then "More…".
            val cats = try {
                JSONArray(prefs.getString(if (isDebit) "quick_out" else "quick_in", "[]") ?: "[]")
            } catch (e: Exception) {
                JSONArray()
            }
            val key = body.hashCode().toString()
            for (i in 0 until minOf(2, cats.length())) {
                val o = cats.optJSONObject(i) ?: continue
                val pick = Intent(context, QuickPickReceiver::class.java).apply {
                    putExtra("key", key)
                    putExtra("cat", o.optInt("id", -1))
                    putExtra("name", o.optString("name"))
                    putExtra("notif", id)
                    putExtra("title", title)
                }
                val ppi = PendingIntent.getBroadcast(
                    context, id * 4 + i, pick, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                b.addAction(Notification.Action.Builder(null as Icon?, o.optString("name"), ppi).build())
            }
            b.addAction(Notification.Action.Builder(null as Icon?, "More…", pi).build())
        }
        nm.notify(id, b.build())
    }
}
