package com.losfer.wb_panel

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.widget.RemoteViews
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.NetworkType
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.Worker
import androidx.work.WorkerParameters
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.concurrent.TimeUnit
import kotlin.math.max

/** 原生侧配置（站点、刷新频率、提醒阈值）。 */
object WbPrefs {
    private const val CONFIG = "wb_config"
    private const val DATA = "wb_widget_data"

    private fun cfg(context: Context): SharedPreferences =
        context.getSharedPreferences(CONFIG, Context.MODE_PRIVATE)

    private fun data(context: Context): SharedPreferences =
        context.getSharedPreferences(DATA, Context.MODE_PRIVATE)

    fun saveConfig(
        context: Context,
        url: String,
        key: String,
        name: String,
        interval: Int,
        background: Boolean,
        notify: Boolean,
        rate: Int,
        mode: String = "workbuddy2api-panel",
        authType: String = "bearer",
        token: String = ""
    ) {
        cfg(context).edit()
            .putString("url", url.trimEnd('/'))
            .putString("key", key)
            .putString("name", name)
            .putInt("interval", interval)
            .putBoolean("background", background)
            .putBoolean("notify", notify)
            .putInt("rate", rate)
            .putString("mode", mode)
            .putString("authType", authType)
            .putString("token", token)
            .apply()
    }

    fun url(context: Context): String = cfg(context).getString("url", "") ?: ""
    fun key(context: Context): String = cfg(context).getString("key", "") ?: ""
    fun siteName(context: Context): String = cfg(context).getString("name", "") ?: ""
    fun interval(context: Context): Int = cfg(context).getInt("interval", 30)
    fun background(context: Context): Boolean = cfg(context).getBoolean("background", true)
    fun notifyEnabled(context: Context): Boolean = cfg(context).getBoolean("notify", true)
    fun rate(context: Context): Int = cfg(context).getInt("rate", 80)
    fun mode(context: Context): String = cfg(context).getString("mode", "workbuddy2api-panel") ?: "workbuddy2api-panel"
    fun authType(context: Context): String = cfg(context).getString("authType", "bearer") ?: "bearer"
    fun token(context: Context): String = cfg(context).getString("token", "") ?: ""

    fun saveSnapshot(context: Context, json: JSONObject) {
        data(context).edit().putString("snapshot", json.toString()).apply()
    }

    fun snapshot(context: Context): JSONObject? {
        val raw = data(context).getString("snapshot", null) ?: return null
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            null
        }
    }

    fun lastAlert(context: Context): Pair<String, Long> {
        val p = data(context)
        return Pair(p.getString("alert_key", "") ?: "", p.getLong("alert_at", 0L))
    }

    fun saveAlert(context: Context, key: String) {
        data(context).edit()
            .putString("alert_key", key)
            .putLong("alert_at", System.currentTimeMillis())
            .apply()
    }
}

object WbFormat {
    fun tokens(value: Double): String {
        return when {
            value >= 1e8 -> String.format(Locale.CHINA, "%.2f亿", value / 1e8)
            value >= 1e4 -> String.format(Locale.CHINA, "%.1f万", value / 1e4)
            value >= 1e3 -> String.format(Locale.CHINA, "%.1fk", value / 1e3)
            else -> String.format(Locale.CHINA, "%.0f", value)
        }
    }

    fun time(iso: String?): String {
        if (iso.isNullOrEmpty()) return "--:--"
        return try {
            val parser = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.CHINA)
            val date: Date = parser.parse(iso.substring(0, 19)) ?: return "--:--"
            SimpleDateFormat("HH:mm", Locale.CHINA).format(date)
        } catch (_: Exception) {
            "--:--"
        }
    }
}

object WbWidgetUpdater {
    fun updateAll(context: Context) {
        updateOverview(context)
        updateUsage(context)
        updateCapacity(context)
    }

    private fun ids(context: Context, cls: Class<*>): IntArray {
        val manager = AppWidgetManager.getInstance(context)
        return manager.getAppWidgetIds(ComponentName(context, cls))
    }

    private fun openIntent(context: Context): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getActivity(context, 0, intent, flags)
    }

    private fun base(context: Context, layout: Int): RemoteViews =
        RemoteViews(context.packageName, layout).also {
            it.setOnClickPendingIntent(R.id.widget_root, openIntent(context))
        }

    fun updateOverview(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val appWidgetIds = ids(context, OverviewWidget::class.java)
        if (appWidgetIds.isEmpty()) return
        val snap = WbPrefs.snapshot(context)
        val views = base(context, R.layout.widget_overview)

        val total = snap?.optInt("total", 0) ?: 0
        val healthy = snap?.optInt("healthy", 0) ?: 0
        val cooling = snap?.optInt("cooling", 0) ?: 0
        val disabled = snap?.optInt("disabled", 0) ?: 0
        val paused = snap?.optInt("paused", 0) ?: 0

        views.setTextViewText(R.id.widget_site, snap?.optString("site", "") ?: "未连接")
        views.setTextViewText(R.id.widget_updated, "更新 " + WbFormat.time(snap?.optString("updated_at")))
        views.setTextViewText(R.id.widget_big, "$healthy")
        views.setTextViewText(R.id.widget_total, "/ $total 健康")
        views.setTextViewText(
            R.id.widget_sub,
            "冷却 $cooling · 暂停 $paused · 禁用 $disabled"
        )
        views.setProgressBar(
            R.id.widget_progress,
            max(1, total),
            healthy.coerceAtMost(max(1, total)),
            false
        )

        for (id in appWidgetIds) manager.updateAppWidget(id, views)
    }

    fun updateUsage(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val appWidgetIds = ids(context, UsageWidget::class.java)
        if (appWidgetIds.isEmpty()) return
        val snap = WbPrefs.snapshot(context)
        val views = base(context, R.layout.widget_usage)

        val tokens = snap?.optDouble("today_tokens", 0.0) ?: 0.0
        val requests = snap?.optInt("today_requests", 0) ?: 0
        val rate = snap?.optDouble("success_rate", 0.0) ?: 0.0
        val errors = snap?.optInt("today_errors", 0) ?: 0

        views.setTextViewText(R.id.widget_site, snap?.optString("site", "") ?: "未连接")
        views.setTextViewText(R.id.widget_updated, "更新 " + WbFormat.time(snap?.optString("updated_at")))
        views.setTextViewText(R.id.widget_big, WbFormat.tokens(tokens))
        views.setTextViewText(R.id.widget_total, "token 今日")
        views.setTextViewText(
            R.id.widget_sub,
            "$requests 次请求 · 成功率 ${String.format(Locale.CHINA, "%.1f", rate)}% · $errors 失败"
        )
        views.setProgressBar(R.id.widget_progress, 100, rate.toInt().coerceIn(0, 100), false)

        for (id in appWidgetIds) manager.updateAppWidget(id, views)
    }

    fun updateCapacity(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val appWidgetIds = ids(context, CapacityWidget::class.java)
        if (appWidgetIds.isEmpty()) return
        val snap = WbPrefs.snapshot(context)
        val views = base(context, R.layout.widget_capacity)

        val capacity = snap?.optDouble("capacity", 0.0) ?: 0.0
        val used = snap?.optDouble("used", 0.0) ?: 0.0
        val model = snap?.optString("model", "") ?: ""
        val pct = if (capacity > 0) (used / capacity * 100).coerceIn(0.0, 100.0) else 0.0
        val isManager = WbPrefs.mode(context) == "workbuddy-manager"

        views.setTextViewText(R.id.widget_site, if (model.isEmpty()) "模型可用量" else model)
        views.setTextViewText(R.id.widget_updated, "更新 " + WbFormat.time(snap?.optString("updated_at")))
        views.setTextViewText(
            R.id.widget_big,
            if (capacity > 0) WbFormat.tokens(capacity) else "—"
        )
        views.setTextViewText(R.id.widget_total, "token 预计")
        views.setTextViewText(
            R.id.widget_sub,
            if (isManager && capacity <= 0) {
                "该模式不支持可用量估算"
            } else if (capacity > 0) {
                String.format(Locale.CHINA, "今日已用 %.2f%%", pct)
            } else {
                "等待真实请求样本"
            }
        )
        views.setProgressBar(R.id.widget_progress, 1000, (pct * 10).toInt(), false)

        for (id in appWidgetIds) manager.updateAppWidget(id, views)
    }
}

class OverviewWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        WbWidgetUpdater.updateOverview(context)
    }

    override fun onEnabled(context: Context) {
        WbWorker.schedule(context)
    }
}

class UsageWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        WbWidgetUpdater.updateUsage(context)
    }

    override fun onEnabled(context: Context) {
        WbWorker.schedule(context)
    }
}

class CapacityWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        WbWidgetUpdater.updateCapacity(context)
    }

    override fun onEnabled(context: Context) {
        WbWorker.schedule(context)
    }
}

/** 后台定时任务：拉数据 → 更新小组件 → 异常通知。 */
class WbWorker(context: Context, params: WorkerParameters) : Worker(context, params) {

    override fun doWork(): Result {
        val context = applicationContext
        if (!WbPrefs.background(context)) return Result.success()
        val base = WbPrefs.url(context)
        if (base.isBlank()) return Result.success()

        return try {
            val previous = WbPrefs.snapshot(context)
            val snapshot = if (WbPrefs.mode(context) == "workbuddy-manager") {
                val authType = WbPrefs.authType(context)
                val token = WbPrefs.token(context).ifEmpty { WbPrefs.key(context) }
                val summary = httpGet("$base/api/stats/summary", authType, token)
                val accounts = httpGet("$base/api/accounts", authType, token)
                val daily = httpGetArray("$base/api/stats/daily?days=1", authType, token)
                val versions = try {
                    httpGet("$base/api/system/versions", authType, token)
                } catch (_: Exception) {
                    JSONObject()
                }
                buildManagerSnapshot(context, summary, accounts, daily, versions)
            } else {
                val key = WbPrefs.key(context)
                val overview = httpGet("$base/panel/api/overview", "bearer", key)
                val midnight = Calendar.getInstance().apply {
                    set(Calendar.HOUR_OF_DAY, 0)
                    set(Calendar.MINUTE, 0)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis / 1000
                val usage = httpGet("$base/panel/api/usage?from=$midnight", "bearer", key)
                buildSnapshot(context, overview, usage, previous)
            }
            WbPrefs.saveSnapshot(context, snapshot)
            WbWidgetUpdater.updateAll(context)
            maybeNotify(context, snapshot)
            Result.success()
        } catch (e: Exception) {
            Result.success()
        }
    }

    /** manager 分支：按状态映射并归一化为与 buildSnapshot 完全一致的快照键集。 */
    private fun buildManagerSnapshot(
        context: Context,
        summary: JSONObject,
        accounts: JSONObject,
        daily: JSONArray,
        versions: JSONObject
    ): JSONObject {
        val list = accounts.optJSONArray("accounts") ?: JSONArray()
        val series = daily
        var healthy = 0
        var cooling = 0
        var disabled = 0
        var paused = 0
        var inFlight = 0
        for (i in 0 until list.length()) {
            val a = list.optJSONObject(i) ?: continue
            val isDisabled = a.optBoolean("disabled", false) ||
                a.optBoolean("manual_disabled", false) ||
                a.optBoolean("disabled_by_panel", false)
            if (isDisabled) {
                disabled++
            } else if (a.optBoolean("paused", false)) {
                paused++
            } else if (a.optBoolean("cooling", false)) {
                cooling++
            } else {
                healthy++
            }
            inFlight += a.optInt("in_flight", 0)
        }
        val total = if (accounts.has("total")) accounts.optInt("total", list.length()) else list.length()
        val todayTokens = summary.optDouble("today_tokens", 0.0)
        val todayRequests = summary.optInt("today_requests", 0)
        val failures = summary.optJSONObject("failures") ?: JSONObject()
        val todayErrors = failures.optInt("today_4xx", 0) + failures.optInt("today_5xx", 0)
        val rate = if (todayRequests > 0) {
            (todayRequests - todayErrors) * 100.0 / todayRequests
        } else {
            0.0
        }
        var dailyTokens = 0.0
        for (i in 0 until series.length()) {
            val row = series.optJSONObject(i) ?: continue
            dailyTokens += row.optDouble("prompt_tokens", 0.0) + row.optDouble("completion_tokens", 0.0)
        }
        val used = if (dailyTokens > 0) dailyTokens else todayTokens
        return JSONObject().apply {
            put("site", WbPrefs.siteName(context))
            put("url", WbPrefs.url(context))
            put("total", total)
            put("healthy", healthy)
            put("cooling", cooling)
            put("disabled", disabled)
            put("paused", paused)
            put("in_flight", inFlight)
            put("today_tokens", todayTokens)
            put("today_requests", todayRequests)
            put("today_errors", todayErrors)
            put("success_rate", rate)
            put("model", "")
            put("capacity", 0.0)
            put("used", used)
            put("unlimited", 0)
            put("version", versions.optString("manager", ""))
            put("updated_at", SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.CHINA).format(Date()))
        }
    }

    private fun buildSnapshot(
        context: Context,
        overview: JSONObject,
        usage: JSONObject,
        previous: JSONObject?
    ): JSONObject {
        val totals = usage.optJSONObject("totals") ?: JSONObject()
        val accounts = overview.optJSONArray("accounts") ?: JSONArray()
        val byModel = usage.optJSONArray("by_model") ?: JSONArray()

        var model = previous?.optString("model", "") ?: ""
        if (model.isEmpty() && byModel.length() > 0) {
            val first = byModel.optJSONObject(0)
            model = (first?.optString("key", "") ?: "").substringAfter(':')
        }

        var used = 0.0
        for (i in 0 until byModel.length()) {
            val row = byModel.optJSONObject(i) ?: continue
            val k = row.optString("key", "").substringAfter(':')
            if (k == model) used = row.optDouble("total_tokens", 0.0)
        }

        // 估算：剩余积分 ÷ 实测单价 × 1000，没有样本的号用中位单价补
        var unlimited = 0
        val credits = ArrayList<Pair<Double, Double?>>()
        val costs = ArrayList<Double>()
        for (i in 0 until accounts.length()) {
            val a = accounts.optJSONObject(i) ?: continue
            if (a.optBoolean("disabled", false)) continue
            val c = if (a.has("credits") && !a.isNull("credits")) a.optDouble("credits", 0.0) else null
            var cost: Double? = null
            val mc = a.optJSONArray("model_costs")
            if (mc != null) {
                for (j in 0 until mc.length()) {
                    val m = mc.optJSONObject(j) ?: continue
                    val name = m.optString("model", "").substringAfter(':')
                    if (name == model) {
                        val v = m.optDouble("cost_per_1k", 0.0)
                        if (v > 0) {
                            cost = v
                            costs.add(v)
                        }
                        break
                    }
                }
            }
            if (c != null && c > 0) credits.add(Pair(c, cost))
            if (a.has("credits_total") && a.optDouble("credits_total", 0.0) < 0) unlimited++
        }

        val median: Double? = if (costs.isEmpty()) null else {
            costs.sort()
            val mid = costs.size / 2
            if (costs.size % 2 == 0) (costs[mid - 1] + costs[mid]) / 2 else costs[mid]
        }
        var capacity = 0.0
        for ((credit, cost) in credits) {
            val c = cost ?: median ?: continue
            if (c <= 0) continue
            capacity += credit / c * 1000
        }

        val requests = totals.optInt("requests", 0)
        val errors = totals.optInt("errors", 0)
        val rate = if (requests > 0) (requests - errors) * 100.0 / requests else 0.0

        return JSONObject().apply {
            put("site", WbPrefs.siteName(context))
            put("url", WbPrefs.url(context))
            put("total", overview.optInt("total", 0))
            put("healthy", overview.optInt("healthy", 0))
            put("cooling", overview.optInt("cooling", 0))
            put("disabled", overview.optInt("disabled", 0))
            put("paused", overview.optInt("paused", 0))
            put("in_flight", overview.optInt("in_flight_full", 0))
            put("today_tokens", totals.optDouble("total_tokens", 0.0))
            put("today_requests", requests)
            put("today_errors", errors)
            put("success_rate", rate)
            put("model", model)
            put("capacity", capacity)
            put("used", used)
            put("unlimited", unlimited)
            put("version", overview.optString("version", ""))
            put(
                "updated_at",
                SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss", Locale.CHINA).format(Date())
            )
        }
    }

    private fun maybeNotify(context: Context, snap: JSONObject) {
        if (!WbPrefs.notifyEnabled(context)) return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            !NotificationManagerCompat.from(context).areNotificationsEnabled()
        ) return

        val total = snap.optInt("total", 0)
        val healthy = snap.optInt("healthy", 0)
        val cooling = snap.optInt("cooling", 0)
        val requests = snap.optInt("today_requests", 0)
        val rate = snap.optDouble("success_rate", 100.0)
        val threshold = WbPrefs.rate(context).toDouble()

        var key: String? = null
        var title = ""
        var body = ""

        if (total > 0 && healthy == 0) {
            key = "dead"
            title = "所有账号都不可用"
            body = "$total 个账号全部处于冷却或禁用状态，请求会失败。"
        } else if (requests >= 5 && rate < threshold) {
            key = "rate"
            title = "请求成功率跌至 ${String.format(Locale.CHINA, "%.1f", rate)}%"
            body = "今日 $requests 次请求，低于阈值 ${threshold.toInt()}%，请检查账号与上游。"
        } else if (total > 0 && cooling * 100 / total >= 60) {
            key = "cooling"
            title = "多数账号进入冷却"
            body = "$cooling / $total 个账号在冷却，可用容量下降。"
        }

        if (key == null) return
        val (lastKey, lastAt) = WbPrefs.lastAlert(context)
        val now = System.currentTimeMillis()
        if (lastKey == key && now - lastAt < 30 * 60 * 1000) return

        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pending = PendingIntent.getActivity(context, 1, intent, flags)

        val notification = NotificationCompat.Builder(context, WbNotifications.CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_wb)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pending)
            .build()

        try {
            NotificationManagerCompat.from(context).notify(1001, notification)
            WbPrefs.saveAlert(context, key)
        } catch (_: SecurityException) {
        }
    }

    private fun httpRead(url: String, authType: String, token: String): String {
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.connectTimeout = 15000
        conn.readTimeout = 20000
        conn.requestMethod = "GET"
        conn.setRequestProperty("Accept", "application/json")
        if (token.isNotEmpty()) {
            if (authType == "cookie") {
                val cookie = if (token.startsWith("wb_session=")) token else "wb_session=$token"
                conn.setRequestProperty("Cookie", cookie)
            } else {
                conn.setRequestProperty("Authorization", "Bearer $token")
            }
        }
        try {
            val code = conn.responseCode
            val stream = if (code in 200..299) conn.inputStream else conn.errorStream
            val text = stream?.bufferedReader()?.use { it.readText() } ?: ""
            if (code !in 200..299) throw IllegalStateException("HTTP $code")
            return text
        } finally {
            conn.disconnect()
        }
    }

    private fun httpGet(url: String, authType: String, token: String): JSONObject =
        JSONObject(httpRead(url, authType, token))

    private fun httpGetArray(url: String, authType: String, token: String): JSONArray =
        JSONArray(httpRead(url, authType, token))

    companion object {
        private const val UNIQUE_NAME = "wb_periodic"

        fun schedule(context: Context) {
            val wm = WorkManager.getInstance(context)
            if (!WbPrefs.background(context) || WbPrefs.url(context).isEmpty()) {
                wm.cancelUniqueWork(UNIQUE_NAME)
                return
            }
            val minutes = WbPrefs.interval(context).coerceAtLeast(15).toLong()
            val request = PeriodicWorkRequestBuilder<WbWorker>(minutes, TimeUnit.MINUTES)
                .setConstraints(
                    Constraints.Builder()
                        .setRequiredNetworkType(NetworkType.CONNECTED)
                        .build()
                )
                .build()
            wm.enqueueUniquePeriodicWork(
                UNIQUE_NAME,
                ExistingPeriodicWorkPolicy.UPDATE,
                request
            )
        }
    }
}
