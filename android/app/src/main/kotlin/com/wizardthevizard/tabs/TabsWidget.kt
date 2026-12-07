package com.wizardthevizard.tabs

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** Home-screen widget: this month's spend and a quick "+" to add an entry. */
class TabsWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        render(context, manager, ids)
    }

    companion object {
        fun updateAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, TabsWidget::class.java))
            if (ids.isNotEmpty()) render(context, manager, ids)
        }

        private fun render(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val prefs = context.getSharedPreferences("tabs", Context.MODE_PRIVATE)
            val open = PendingIntent.getActivity(
                context, 11,
                Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            val add = PendingIntent.getActivity(
                context, 12,
                Intent(context, MainActivity::class.java)
                    .putExtra("openAdd", true)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
            for (id in ids) {
                val v = RemoteViews(context.packageName, R.layout.tabs_widget)
                v.setTextViewText(R.id.w_amount, prefs.getString("w_amount", null) ?: "Open Tabs")
                v.setTextViewText(R.id.w_label, prefs.getString("w_label", null) ?: "Spent this month")
                v.setOnClickPendingIntent(R.id.w_root, open)
                v.setOnClickPendingIntent(R.id.w_add, add)
                manager.updateAppWidget(id, v)
            }
        }
    }
}
