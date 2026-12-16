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
import org.json.JSONObject
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Spending alerts (daily limit, big payments) and other notifications posted
 * outside the Dart side. Limits and today's spend live in SharedPreferences so
 * the SMS receiver can check them while the app is closed.
 */
object Alerts {
    private const val PREFS = "tabs"
    const val CHANNEL = "alerts"

    fun today(): String = SimpleDateFormat("yyyyMMdd", Locale.US).format(Date())

    fun rupees(paise: Long): String {
        val f = NumberFormat.getNumberInstance(Locale("en", "IN"))
        f.minimumFractionDigits = if (paise % 100 == 0L) 0 else 2
        f.maximumFractionDigits = f.minimumFractionDigits
        return "₹" + f.format(paise / 100.0)
    }

    fun toPaise(s: String): Long? = s.replace(",", "").trimEnd('.').toDoubleOrNull()?.let { Math.round(it * 100) }

    /** Called from Dart with the user's limits and the exact spend for today. */
    fun configure(ctx: Context, daily: Long, big: Long, day: String, spent: Long) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        p.edit().putLong("a_daily", daily).putLong("a_big", big).putString("a_day", day).putLong("a_spent", spent).apply()
        checkDaily(ctx)
    }

    /** Called from the SMS receiver for every payment going out. */
    fun onDebit(ctx: Context, paise: Long) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val t = today()
        val spent = (if (p.getString("a_day", "") == t) p.getLong("a_spent", 0) else 0L) + paise
        p.edit().putString("a_day", t).putLong("a_spent", spent).apply()
        val big = p.getLong("a_big", 0)
        if (big > 0 && paise >= big) {
            post(ctx, 9100 + (System.currentTimeMillis() % 100).toInt(), "Big payment: ${rupees(paise)}",
                "That's above your ${rupees(big)} alert.", null)
        }
        checkDaily(ctx)
    }

    private fun checkDaily(ctx: Context) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val daily = p.getLong("a_daily", 0)
        val t = today()
        if (daily <= 0 || p.getString("a_day", "") != t) return
        val spent = p.getLong("a_spent", 0)
        if (spent < daily || p.getString("a_alerted", "") == t) return
        p.edit().putString("a_alerted", t).apply()
        post(ctx, 9001, "You've spent ${rupees(spent)} today", "That's over your daily limit of ${rupees(daily)}.", null)
    }

    fun canPost(ctx: Context) = Build.VERSION.SDK_INT < 33 ||
        ctx.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    fun post(ctx: Context, id: Int, title: String, text: String, open: String?) {
        if (!canPost(ctx)) return
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Spending alerts", NotificationManager.IMPORTANCE_DEFAULT))
        }
        val intent = Intent(ctx, MainActivity::class.java).apply {
            if (open != null) putExtra("openTarget", open)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pi = PendingIntent.getActivity(ctx, id, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val n = Notification.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_tabs)
            .setContentTitle(title)
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(pi)
            .setAutoCancel(true)
            .build()
        nm.notify(id, n)
    }

    // Quick category picks from payment notifications -----------------------
    fun savePick(ctx: Context, key: String, categoryId: Int) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val o = try { JSONObject(p.getString("picks", "{}") ?: "{}") } catch (e: Exception) { JSONObject() }
        o.put(key, categoryId)
        // Keep the list short; the app picks them up the next time it opens.
        while (o.length() > 60) o.remove(o.keys().next())
        p.edit().putString("picks", o.toString()).apply()
    }

    fun takePick(ctx: Context, key: String): Int? {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val o = try { JSONObject(p.getString("picks", "{}") ?: "{}") } catch (e: Exception) { return null }
        if (!o.has(key)) return null
        val v = o.optInt(key, -1)
        o.remove(key)
        p.edit().putString("picks", o.toString()).apply()
        return if (v < 0) null else v
    }
}

/** A category button on a payment notification was tapped. */
class QuickPickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val key = intent.getStringExtra("key") ?: return
        val cat = intent.getIntExtra("cat", -1)
        if (cat < 0) return
        Alerts.savePick(context, key, cat)
        val id = intent.getIntExtra("notif", 0)
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!Alerts.canPost(context)) return
        val open = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pi = PendingIntent.getActivity(context, id, open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val n = Notification.Builder(context, "payments")
            .setSmallIcon(R.drawable.ic_stat_tabs)
            .setContentTitle(intent.getStringExtra("title") ?: "Saved")
            .setContentText("Saved as ${intent.getStringExtra("name") ?: "that category"} ✓")
            .setContentIntent(pi)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setTimeoutAfter(6000)
            .build()
        nm.notify(id, n)
    }
}
