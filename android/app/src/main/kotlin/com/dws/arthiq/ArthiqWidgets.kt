package com.dws.arthiq

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray

/**
 * Opens Arthiq. With [quick] set, the app opens straight on the Add screen for
 * that kind of entry. Each button gets its own request code so the three
 * PendingIntents never replace one another.
 */
private fun openApp(context: Context, quick: String?, code: Int): PendingIntent? {
    val intent = context.packageManager.getLaunchIntentForPackage(context.packageName)
        ?: return null
    intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
    if (quick != null) intent.putExtra("arthiq_quick", quick)
    return PendingIntent.getActivity(
        context, code, intent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
}

/** Three buttons: Expense, Income, Transfer. Shows no amounts at all. */
class ArthiqQuickWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context))
    }

    companion object {
        private const val PREFS = "arthiq_quick"

        fun save(
            context: Context, title: String, expense: String, income: String,
            transfer: String, bg: Int, fg: Int, muted: Int, accent: Int,
            expenseColor: Int, incomeColor: Int
        ) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("title", title)
                .putString("expense", expense)
                .putString("income", income)
                .putString("transfer", transfer)
                .putInt("bg", bg).putInt("fg", fg).putInt("muted", muted)
                .putInt("accent", accent)
                .putInt("expenseColor", expenseColor).putInt("incomeColor", incomeColor)
                .apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, ArthiqQuickWidget::class.java))
            for (id in ids) manager.updateAppWidget(id, build(context))
        }

        private fun build(context: Context): RemoteViews {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val v = RemoteViews(context.packageName, R.layout.arthiq_quick_widget)
            val fg = p.getInt("fg", 0xFFEDE8DA.toInt())
            v.setInt(R.id.q_bg, "setColorFilter", p.getInt("bg", 0xFF15181B.toInt()))
            v.setTextViewText(R.id.q_title, p.getString("title", "Add to Arthiq"))
            v.setTextColor(R.id.q_title, p.getInt("muted", 0xFF9A958A.toInt()))

            val accent = p.getInt("accent", 0xFFD4AF37.toInt())
            val buttons = listOf(
                Triple("expense", p.getString("expense", "Expense"), p.getInt("expenseColor", 0xFFD64550.toInt())),
                Triple("income", p.getString("income", "Income"), p.getInt("incomeColor", 0xFF1E9E6A.toInt())),
                Triple("transfer", p.getString("transfer", "Transfer"), accent),
            )
            val roots = intArrayOf(R.id.q_exp, R.id.q_inc, R.id.q_trf)
            val discs = intArrayOf(R.id.q_exp_disc, R.id.q_inc_disc, R.id.q_trf_disc)
            val icons = intArrayOf(R.id.q_exp_ic, R.id.q_inc_ic, R.id.q_trf_ic)
            val labels = intArrayOf(R.id.q_exp_label, R.id.q_inc_label, R.id.q_trf_label)
            for (i in buttons.indices) {
                val (kind, label, color) = buttons[i]
                v.setInt(discs[i], "setColorFilter", color)
                v.setInt(discs[i], "setImageAlpha", 48)
                v.setInt(icons[i], "setColorFilter", color)
                v.setTextViewText(labels[i], label)
                v.setTextColor(labels[i], fg)
                openApp(context, kind, 100 + i)?.let { v.setOnClickPendingIntent(roots[i], it) }
            }
            return v
        }
    }
}

/** The top budgets as slim bars. Amounts show only if the person allowed it. */
class ArthiqBudgetWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, build(context))
    }

    companion object {
        private const val PREFS = "arthiq_budget"

        fun save(
            context: Context, title: String, month: String, empty: String,
            rows: String, bg: Int, fg: Int, muted: Int, track: Int
        ) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("title", title).putString("month", month)
                .putString("empty", empty).putString("rows", rows)
                .putInt("bg", bg).putInt("fg", fg).putInt("muted", muted).putInt("track", track)
                .apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, ArthiqBudgetWidget::class.java))
            for (id in ids) manager.updateAppWidget(id, build(context))
        }

        private fun bar(frac: Float, fill: Int, track: Int): Bitmap {
            val w = 480
            val h = 18
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            paint.color = track
            c.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), h / 2f, h / 2f, paint)
            val filled = w * frac.coerceIn(0f, 1f)
            if (filled > 0f) {
                paint.color = fill
                c.drawRoundRect(
                    RectF(0f, 0f, maxOf(filled, h.toFloat()), h.toFloat()),
                    h / 2f, h / 2f, paint
                )
            }
            return bmp
        }

        private fun build(context: Context): RemoteViews {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val v = RemoteViews(context.packageName, R.layout.arthiq_budget_widget)
            val fg = p.getInt("fg", 0xFFEDE8DA.toInt())
            val muted = p.getInt("muted", 0xFF9A958A.toInt())
            val track = p.getInt("track", 0xFF2A2F33.toInt())
            v.setInt(R.id.b_bg, "setColorFilter", p.getInt("bg", 0xFF15181B.toInt()))
            v.setTextViewText(R.id.b_title, p.getString("title", "Budgets"))
            v.setTextColor(R.id.b_title, fg)
            v.setTextViewText(R.id.b_month, p.getString("month", ""))
            v.setTextColor(R.id.b_month, muted)

            val rowIds = intArrayOf(R.id.b_row1, R.id.b_row2, R.id.b_row3, R.id.b_row4)
            val nameIds = intArrayOf(R.id.b_name1, R.id.b_name2, R.id.b_name3, R.id.b_name4)
            val subIds = intArrayOf(R.id.b_sub1, R.id.b_sub2, R.id.b_sub3, R.id.b_sub4)
            val barIds = intArrayOf(R.id.b_bar1, R.id.b_bar2, R.id.b_bar3, R.id.b_bar4)

            val rows = try {
                JSONArray(p.getString("rows", "[]"))
            } catch (ignored: Exception) {
                JSONArray()
            }
            for (i in rowIds.indices) {
                val o = rows.optJSONObject(i)
                if (o == null) {
                    v.setViewVisibility(rowIds[i], View.GONE)
                    continue
                }
                v.setViewVisibility(rowIds[i], View.VISIBLE)
                v.setTextViewText(nameIds[i], o.optString("name"))
                v.setTextColor(nameIds[i], fg)
                v.setTextViewText(subIds[i], o.optString("sub"))
                v.setTextColor(subIds[i], muted)
                val color = o.optInt("color", 0xFFD4AF37.toInt())
                val frac = o.optDouble("pct", 0.0).toFloat()
                v.setImageViewBitmap(barIds[i], bar(frac, color, track))
            }
            if (rows.length() == 0) {
                v.setViewVisibility(R.id.b_empty, View.VISIBLE)
                v.setTextViewText(R.id.b_empty, p.getString("empty", ""))
                v.setTextColor(R.id.b_empty, muted)
            } else {
                v.setViewVisibility(R.id.b_empty, View.GONE)
            }
            openApp(context, null, 200)?.let { v.setOnClickPendingIntent(R.id.b_root, it) }
            return v
        }
    }
}
