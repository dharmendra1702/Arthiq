package com.dws.arthiq

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.net.HttpURLConnection
import java.net.URL

/**
 * Looks for a newer Arthiq about once a day, even when the app is closed, and
 * posts one notification per new version. Plain HTTPS to your own Supabase
 * project, the same call the app makes when it opens. Nothing about the person
 * is sent. If the phone is offline when the alarm fires, the next day's alarm
 * (or the next time the app opens) tries again.
 */
object UpdateCheck {
    private const val PREFS = "arthiq_update"
    private const val CHANNEL = "arthiq_updates"
    private const val REQUEST = 4417
    private const val NOTE_ID = 4418

    /** Saves what the check needs and sets the daily alarm. Safe to call often. */
    fun schedule(
        ctx: Context, url: String, key: String,
        title: String, body: String, channel: String,
    ) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString("url", url).putString("key", key)
            .putString("title", title).putString("body", body)
            .putString("channel", channel)
            .apply()
        arm(ctx)
    }

    /** Sets the alarm again from what was saved (after a restart or an update). */
    fun arm(ctx: Context) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if ((p.getString("url", "") ?: "").isEmpty()) return
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.setInexactRepeating(
            AlarmManager.RTC,
            System.currentTimeMillis() + 3L * 60 * 60 * 1000,
            AlarmManager.INTERVAL_DAY,
            pending(ctx),
        )
    }

    fun cancel(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(pending(ctx))
    }

    private fun pending(ctx: Context): PendingIntent = PendingIntent.getBroadcast(
        ctx, REQUEST, Intent(ctx, UpdateReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Runs on a background thread. */
    fun check(ctx: Context) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val base = (p.getString("url", "") ?: "").trimEnd('/')
        val key = p.getString("key", "") ?: ""
        if (base.isEmpty() || key.isEmpty()) return
        val reply = latest(base, key) ?: return
        val version = reply.optString("version", "").trim()
        if (version.isEmpty()) return
        val installed = try {
            ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName ?: ""
        } catch (ignored: Exception) {
            ""
        }
        if (installed.isEmpty() || compare(version, installed) <= 0) return
        if (p.getString("notified", "") == version) return
        // Notifications switched off: try again tomorrow instead of losing it.
        if (!NotificationManagerCompat.from(ctx).areNotificationsEnabled()) return
        notify(ctx, p, version)
        p.edit().putString("notified", version).apply()
    }

    private fun latest(base: String, key: String): JSONObject? {
        var c: HttpURLConnection? = null
        return try {
            c = URL("$base/rest/v1/rpc/latest_release").openConnection() as HttpURLConnection
            c.requestMethod = "POST"
            c.connectTimeout = 10000
            c.readTimeout = 10000
            c.doOutput = true
            c.setRequestProperty("Content-Type", "application/json")
            c.setRequestProperty("apikey", key)
            // New style publishable keys go in `apikey` only.
            if (!key.startsWith("sb_")) c.setRequestProperty("Authorization", "Bearer $key")
            c.outputStream.use { it.write("{}".toByteArray()) }
            if (c.responseCode !in 200..299) return null
            val text = c.inputStream.bufferedReader().use { it.readText() }
            if (text.length > 200000) return null
            when (val v = JSONTokener(text).nextValue()) {
                is JSONArray -> v.optJSONObject(0)
                is JSONObject -> v
                else -> null
            }
        } catch (ignored: Exception) {
            null
        } finally {
            c?.disconnect()
        }
    }

    private fun notify(ctx: Context, p: android.content.SharedPreferences, version: String) {
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    p.getString("channel", "App updates"),
                    NotificationManager.IMPORTANCE_DEFAULT,
                )
            )
        }
        val open = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
            ?.apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP) }
        val tap = PendingIntent.getActivity(
            ctx, REQUEST, open ?: Intent(),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val title = (p.getString("title", "Arthiq {} is ready") ?: "").replace("{}", version)
        val n = NotificationCompat.Builder(ctx, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_arthiq)
            .setContentTitle(title)
            .setContentText(p.getString("body", "Tap to see what is new and update."))
            .setContentIntent(tap)
            .setAutoCancel(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()
        try {
            NotificationManagerCompat.from(ctx).notify(NOTE_ID, n)
        } catch (ignored: SecurityException) {
            // Permission was taken away a moment ago; nothing to do.
        }
    }

    /** "1.2.10" style comparison; anything after a "+" is ignored. */
    private fun compare(a: String, b: String): Int {
        fun parts(v: String) = v.substringBefore('+').split('.').map { it.trim().toIntOrNull() ?: 0 }
        val x = parts(a)
        val y = parts(b)
        for (i in 0 until 3) {
            val p = x.getOrElse(i) { 0 }
            val q = y.getOrElse(i) { 0 }
            if (p != q) return p.compareTo(q)
        }
        return 0
    }
}

/** Fires from the daily alarm. */
class UpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val pending = goAsync()
        val app = context.applicationContext
        Thread {
            try {
                UpdateCheck.check(app)
            } catch (ignored: Exception) {
            } finally {
                pending.finish()
            }
        }.start()
    }
}

/** Alarms are lost on restart and on app update; set the daily one again. */
class UpdateBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        UpdateCheck.arm(context.applicationContext)
    }
}
