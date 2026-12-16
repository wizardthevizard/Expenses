package com.wizardthevizard.tabs

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import org.json.JSONArray

/**
 * Local reminders (dues, EMIs, backups). Dart sends the full list as JSON
 * [{id, title, text, at}] whenever data changes; we keep one inexact alarm for
 * the next item and post notifications when it fires. Works with the app closed.
 */
object Reminders {
    private const val PREFS = "tabs"
    private const val KEY = "reminders"
    private const val DONE = "reminded"
    private const val CHANNEL = "reminders"

    fun save(ctx: Context, json: String) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, json).apply()
        schedule(ctx)
    }

    private fun items(ctx: Context): JSONArray = try {
        JSONArray(ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, "[]") ?: "[]")
    } catch (e: Exception) {
        JSONArray()
    }

    fun schedule(ctx: Context) {
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val done = prefs.getStringSet(DONE, emptySet()) ?: emptySet()
        val arr = items(ctx)
        val now = System.currentTimeMillis()
        var next = Long.MAX_VALUE
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            if (done.contains(o.optString("id"))) continue
            val at = maxOf(o.optLong("at"), now + 60_000L)
            if (at < next) next = at
        }
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = PendingIntent.getBroadcast(
            ctx, 7, Intent(ctx, ReminderReceiver::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        am.cancel(pi)
        if (next != Long.MAX_VALUE) am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, pi)
    }

    fun fire(ctx: Context) {
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val arr = items(ctx)
        val ids = HashSet<String>()
        for (i in 0 until arr.length()) arr.optJSONObject(i)?.optString("id")?.let { ids.add(it) }
        // Forget ids that are no longer in the list so the set stays small.
        val done = HashSet((prefs.getStringSet(DONE, emptySet()) ?: emptySet()).filter { ids.contains(it) })
        val now = System.currentTimeMillis()
        val canPost = Build.VERSION.SDK_INT < 33 ||
            ctx.checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (nm.getNotificationChannel(CHANNEL) == null) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Reminders", NotificationManager.IMPORTANCE_DEFAULT))
        }
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val id = o.optString("id")
            if (id.isEmpty() || done.contains(id) || o.optLong("at") > now + 60_000L) continue
            if (canPost) {
                val target = o.optString("open", "")
                val open = Intent(ctx, MainActivity::class.java).apply {
                    if (target.isNotEmpty()) putExtra("openTarget", target)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                }
                val pi = PendingIntent.getActivity(
                    ctx, 3 + (id.hashCode() and 0xffff), open, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
                val n = Notification.Builder(ctx, CHANNEL)
                    .setSmallIcon(R.drawable.ic_stat_tabs)
                    .setContentTitle(o.optString("title"))
                    .setContentText(o.optString("text"))
                    .setStyle(Notification.BigTextStyle().bigText(o.optString("text")))
                    .setContentIntent(pi)
                    .setAutoCancel(true)
                    .build()
                nm.notify(id.hashCode(), n)
            }
            done.add(id)
        }
        prefs.edit().putStringSet(DONE, done).apply()
        schedule(ctx)
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        Reminders.fire(context)
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) Reminders.schedule(context)
    }
}
