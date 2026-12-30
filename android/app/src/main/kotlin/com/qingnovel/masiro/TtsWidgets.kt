package com.qingnovel.masiro

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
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
    private const val ACTION_CONTROL = "com.qingnovel.masiro.action.TTS_WIDGET_CONTROL"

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
        val ids = manager.getAppWidgetIds(
            ComponentName(context, TtsWidgetProvider::class.java),
        )
        if (ids.isEmpty()) return
        val data = snapshot(context)
        ids.forEach { render(context, manager, it, data) }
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
    ) {
        val views = RemoteViews(context.packageName, R.layout.tts_widget)
        val title = data?.optString("title", "")?.ifEmpty { context.getString(R.string.tts_widget_name) }
            ?: context.getString(R.string.tts_widget_name)
        val chapter = data?.optString("chapter", "") ?: ""
        val rate = data?.optDouble("rate", 1.0) ?: 1.0
        val playing = data?.optBoolean("playing", false) == true
        val active = data?.optBoolean("active", false) == true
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
            val radius = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                context.resources.getDimension(
                    android.R.dimen.system_app_widget_background_radius,
                )
            } else {
                18f * context.resources.displayMetrics.density
            }
            views.setImageViewBitmap(
                R.id.tts_widget_cover,
                roundedBitmap(cover, radius),
            )
        }

        fun controlFor(command: String, requestCode: Int): PendingIntent {
            if (active) return controlIntent(context, command, requestCode)
            // 冷启动时走和封面相同的 Activity 深链，命令不会因为
            // 广播接收器未送达或 Flutter 引擎未启动而消失。
            val target = if (command == "toggle") {
                if (hasBookmark) "masiro://tts/resume" else
                    "masiro://tts/control?command=$command"
            } else {
                "masiro://tts/control?command=$command"
            }
            return openIntent(
                context,
                target,
                7001 + requestCode,
            )
        }
        views.setOnClickPendingIntent(R.id.tts_widget_root, openIntent(context, route))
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

    private fun roundedBitmap(source: Bitmap, radius: Float): Bitmap {
        val output = Bitmap.createBitmap(
            source.width,
            source.height,
            Bitmap.Config.ARGB_8888,
        )
        val canvas = Canvas(output)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val bounds = RectF(
            0f,
            0f,
            source.width.toFloat(),
            source.height.toFloat(),
        )
        canvas.drawRoundRect(bounds, radius, radius, paint)
        paint.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
        canvas.drawBitmap(source, 0f, 0f, paint)
        return output
    }

    fun controlIntentForTest(): String = ACTION_CONTROL
}

class TtsWidgetProvider : AppWidgetProvider() {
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
        if (TtsWidgetActions.dispatch(command)) return
        // 卡片按钮只控制正在运行的 TTS；没有引擎时不要偷偷打开阅读页。
        // 卡片主体区域才负责打开阅读页。
        if (command == "resume" || command == "toggle") {
            val launch = Intent(
                Intent.ACTION_VIEW,
                Uri.parse("masiro://tts/resume"),
                context,
                MainActivity::class.java,
            )
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            context.startActivity(launch)
        }
    }
}
