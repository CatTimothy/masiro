package com.qingnovel.masiro

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.widget.RemoteViews
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import org.json.JSONObject

/** 原生侧接收 Flutter 的 TTS 状态并刷新桌面卡片。 */
object TtsWidgets {
    const val UPDATE_CHANNEL = "com.qingnovel.masiro/tts_widget"

    private const val PREFS = "tts_widget"
    private const val SNAPSHOT_KEY = "snapshot"
    const val ACTION_CONTROL = "com.qingnovel.masiro.action.TTS_WIDGET_CONTROL"

    fun register(context: Context, messenger: BinaryMessenger) {
        val appContext = context.applicationContext
        MethodChannel(
            messenger,
            UPDATE_CHANNEL,
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            if (call.method != "update") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val json = call.arguments as? String
            if (json == null) {
                result.error("INVALID_SNAPSHOT", "TTS widget data must be a JSON string.", null)
                return@setMethodCallHandler
            }
            try {
                appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .edit()
                    .putString(SNAPSHOT_KEY, json)
                    .apply()
                updateAll(appContext)
                result.success(null)
            } catch (error: Exception) {
                result.error("WIDGET_UPDATE_FAILED", error.message, null)
            }
        }
    }

    private fun snapshot(context: Context): JSONObject? {
        val raw = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(SNAPSHOT_KEY, null) ?: return null
        return try {
            JSONObject(raw)
        } catch (_: Exception) {
            null
        }
    }

    fun updateAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        val data = snapshot(context)
        listOf(
            TtsWidgetProvider::class.java to "gradient",
            TtsMaskWidgetProvider::class.java to "mask",
        ).forEach { (provider, style) ->
            val ids = manager.getAppWidgetIds(ComponentName(context, provider))
            ids.forEach { render(context, manager, it, data, style) }
        }
    }

    private fun pendingFlags(immutable: Boolean): Int {
        var flags = PendingIntent.FLAG_UPDATE_CURRENT
        if (immutable && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        return flags
    }

    private fun openIntent(
        context: Context,
        route: String,
        requestCode: Int = 7001,
    ): PendingIntent {
        val intent = Intent(Intent.ACTION_VIEW, Uri.parse(route), context, MainActivity::class.java)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(context, requestCode, intent, pendingFlags(true))
    }

    private fun controlIntent(context: Context, command: String, requestCode: Int): PendingIntent {
        val intent = Intent(context, TtsWidgetActionReceiver::class.java)
            .setAction(ACTION_CONTROL)
            .putExtra("command", command)
        return PendingIntent.getBroadcast(
            context,
            7100 + requestCode,
            intent,
            pendingFlags(true),
        )
    }

    private fun render(
        context: Context,
        manager: AppWidgetManager,
        widgetId: Int,
        data: JSONObject?,
        styleOverride: String? = null,
    ) {
        val views = RemoteViews(context.packageName, R.layout.tts_widget)
        val title = data?.optString("title", "")?.ifEmpty { context.getString(R.string.tts_widget_name) }
            ?: context.getString(R.string.tts_widget_name)
        val chapter = data?.optString("chapter", "") ?: ""
        val rate = data?.optDouble("rate", 1.0) ?: 1.0
        val playing = data?.optBoolean("playing", false) == true
        val active = data?.optBoolean("active", false) == true
        val style = styleOverride ?: data?.optString("style", "gradient") ?: "gradient"
        val hasBookmark = data?.optBoolean("hasBookmark", false) == true
        val route = if (hasBookmark) {
            "masiro://tts/resume"
        } else {
            data?.optString("route", "")?.ifEmpty {
                "masiro://tts/resume"
            } ?: "masiro://tts/resume"
        }

        views.setTextViewText(R.id.tts_widget_title, title)
        views.setTextColor(R.id.tts_widget_title, Color.WHITE)
        views.setTextViewText(R.id.tts_widget_chapter, chapter)
        views.setTextColor(R.id.tts_widget_chapter, Color.WHITE)
        views.setTextViewText(
            R.id.tts_widget_rate,
            String.format(java.util.Locale.US, "%.1f×", rate),
        )
        views.setTextColor(R.id.tts_widget_rate, Color.WHITE)
        views.setImageViewResource(
            R.id.tts_widget_play,
            if (playing) R.drawable.tts_control_pause else R.drawable.tts_control_play,
        )

        if (style == "mask") {
            views.setViewVisibility(R.id.tts_widget_scrim_full, android.view.View.GONE)
            views.setViewVisibility(R.id.tts_widget_mask, android.view.View.VISIBLE)
        } else {
            views.setViewVisibility(R.id.tts_widget_scrim_full, android.view.View.VISIBLE)
            views.setViewVisibility(R.id.tts_widget_mask, android.view.View.GONE)
        }

        // 桌面卡片始终显示完整控制，未激活时速度按钮也可以修改默认倍速。
        views.setViewVisibility(R.id.tts_widget_speed_down, android.view.View.VISIBLE)
        views.setViewVisibility(R.id.tts_widget_speed_up, android.view.View.VISIBLE)
        views.setViewVisibility(R.id.tts_widget_stop, android.view.View.VISIBLE)
        views.setViewVisibility(R.id.tts_widget_rate, android.view.View.VISIBLE)

        val coverPath = data?.optString("coverPath", "") ?: ""
        val cover = if (coverPath.isNotEmpty()) {
            BitmapFactory.decodeFile(coverPath)
                ?: BitmapFactory.decodeResource(
                    context.resources,
                    R.drawable.home_widget_placeholder,
                )
        } else {
            BitmapFactory.decodeResource(
                context.resources,
                R.drawable.home_widget_placeholder,
            )
        }
        if (cover != null) {
            views.setImageViewBitmap(R.id.tts_widget_cover, cover)
        }

        fun controlFor(command: String, requestCode: Int): PendingIntent {
            // 按钮永远走广播/后台服务，不打开 Activity。App 未运行时由
            // TtsBackgroundService 创建后台 FlutterEngine。
            return controlIntent(context, command, requestCode)
        }
        views.setBoolean(android.R.id.background, "setClipToOutline", true)
        views.setOnClickPendingIntent(android.R.id.background, openIntent(context, route))
        views.setOnClickPendingIntent(
            R.id.tts_widget_play,
            controlFor("toggle", 1),
        )
        views.setOnClickPendingIntent(
            R.id.tts_widget_speed_down,
            controlFor("speedDown", 2),
        )
        views.setOnClickPendingIntent(
            R.id.tts_widget_speed_up,
            controlFor("speedUp", 3),
        )
        views.setOnClickPendingIntent(
            R.id.tts_widget_stop,
            controlFor("stop", 4),
        )
        manager.updateAppWidget(widgetId, views)
    }

    fun controlIntentForTest(): String = ACTION_CONTROL
}

class TtsMaskWidgetProvider : TtsWidgetProvider()

open class TtsWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        TtsWidgets.updateAll(context)
    }

    override fun onEnabled(context: Context) {
        TtsWidgets.updateAll(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        TtsWidgets.updateAll(context)
    }
}

/** 控件按钮从 Widget 所在进程转发给正在运行的 Flutter TTS 服务。 */
object TtsWidgetActions {
    private const val CHANNEL = "com.qingnovel.masiro/tts_actions"
    private var channel: MethodChannel? = null

    fun attach(engine: FlutterEngine) {
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
    }

    fun dispatch(command: String): Boolean {
        val target = channel ?: return false
        return try {
            target.invokeMethod("command", command)
            true
        } catch (_: Exception) {
            false
        }
    }
}

class TtsWidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context?, intent: Intent?) {
        if (context == null || intent == null) return
        val command = intent.getStringExtra("command") ?: "resume"
        if (!TtsBackgroundBridge.tryBeginCommand(context, command)) return
        if (TtsBackgroundBridge.ready && TtsWidgetActions.dispatch(command)) {
            return
        }
        // 没有主引擎时启动后台引擎。按钮不能先打开首页或阅读页。
        val service = Intent(context, TtsBackgroundService::class.java)
            .putExtra(TtsBackgroundService.EXTRA_COMMAND, command)
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(service)
            } else {
                context.startService(service)
            }
        } catch (_: Exception) {
            // 部分系统禁止从后台启动服务时，保留已经发出的卡片更新；
            // 不在这里偷偷打开阅读页。
        }
    }
}
