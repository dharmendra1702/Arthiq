package com.dws.arthiq

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** Home-screen widget. Shows only what the app last pushed (never reads data itself). */
class ArthiqWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context))
    }

    companion object {
        private const val PREFS = "arthiq_widget"

        fun save(context: Context, title: String, amount: String, sub: String, accent: Int) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("title", title)
                .putString("amount", amount)
                .putString("sub", sub)
                .putInt("accent", accent)
                .apply()
            refresh(context)
        }

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, ArthiqWidgetProvider::class.java))
            for (id in ids) manager.updateAppWidget(id, build(context))
        }

        private fun build(context: Context): RemoteViews {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, R.layout.arthiq_widget)
            val accent = p.getInt("accent", 0xFFD4AF37.toInt())
            views.setTextViewText(R.id.w_title, p.getString("title", "ARTHIQ"))
            views.setTextViewText(R.id.w_amount, p.getString("amount", "Arthiq"))
            views.setTextViewText(R.id.w_sub, p.getString("sub", "Tap to open"))
            views.setTextColor(R.id.w_title, accent)
            views.setTextColor(R.id.w_amount, accent)
            val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            if (launch != null) {
                val pi = PendingIntent.getActivity(
                    context, 0, launch,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                views.setOnClickPendingIntent(R.id.w_root, pi)
            }
            return views
        }
    }
}
