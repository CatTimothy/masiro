package com.qingnovel.masiro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.widget.Toast
import androidx.core.app.NotificationCompat
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import java.util.ArrayDeque

/**
 * 后台 TTS 启动器。
 *
 * 桌面卡片在没有 Activity 时也创建（或复用）与 AudioServiceActivity 相同的
 * FlutterEngine，这样卡片播放键不需要打开首页或阅读页。
 */
object TtsBackgroundBridge {
    @Volatile
    var ready: Boolean = false
        private set

    @Volatile
    var headlessEngine: Boolean = false

    @Volatile
    private var ttsActive: Boolean = false
    @Volatile
    private var starting: Boolean = false
    private var startingToast: Toast? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var startingToastRunnable: Runnable? = null
    private var startingTimeoutRunnable: Runnable? = null

    private var showUiRequested = false
    private var uiChannel: MethodChannel? = null

    private var registeredEngine: FlutterEngine? = null
    private var channel: MethodChannel? = null
    private val pendingCommands = ArrayDeque<String>()

    var onTtsActive: (() -> Unit)? = null

    fun register(engine: FlutterEngine) {
        if (registeredEngine === engine && channel != null) {
            return
        }
        registeredEngine = engine
        ready = false
        uiChannel = MethodChannel(
            engine.dartExecutor.binaryMessenger,
            "com.qingnovel.masiro/ui",
        )
        channel = MethodChannel(
            engine.dartExecutor.binaryMessenger,
            "com.qingnovel.masiro/tts_background",
        )
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    ready = true
                    result.success(true)
                    flush()
                    maybeShowUi()
                }
                "active" -> {
                    val active = call.arguments == true
                    ttsActive = active
                    if (active) {
                        clearStarting()
                        onTtsActive?.invoke()
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        // 引擎可能已经在跑（或 Dart 的 ready 早于通道注册），主动询问一次。
        channel?.invokeMethod("checkReady", null, object : MethodChannel.Result {
            override fun success(result: Any?) {}
            override fun error(code: String, message: String?, details: Any?) {}
            override fun notImplemented() {}
        })
    }

    fun requestShowUi(engine: FlutterEngine) {
        if (!headlessEngine) return
        register(engine)
        showUiRequested = true
        maybeShowUi()
    }

    private fun maybeShowUi() {
        if (!headlessEngine || !ready || !showUiRequested) return
        showUiRequested = false
        uiChannel?.invokeMethod("showUi", null, object : MethodChannel.Result {
            override fun success(result: Any?) {}
            override fun error(code: String, message: String?, details: Any?) {}
            override fun notImplemented() {}
        })
    }

    /// 启动期间锁住全部卡片/快捷方式输入；600ms 后仍没开始播放才弹底部提示。
    fun tryBeginCommand(context: Context, command: String): Boolean {
        if (starting) return false
        if ((command == "toggle" || command == "play" || command == "resume") &&
            !ttsActive
        ) {
            starting = true
            val appContext = context.applicationContext
            val toastRunnable = Runnable {
                if (starting && startingToast == null) {
                    startingToast = Toast.makeText(
                        appContext,
                        "正在启动听书，请稍候…",
                        Toast.LENGTH_SHORT,
                    ).also { it.show() }
                }
            }
            startingToastRunnable = toastRunnable
            mainHandler.postDelayed(toastRunnable, 600)
            val timeoutRunnable = Runnable {
                if (starting) clearStarting()
            }
            startingTimeoutRunnable = timeoutRunnable
            mainHandler.postDelayed(timeoutRunnable, 30_000)
        }
        return true
    }

    private fun clearStarting() {
        starting = false
        startingToastRunnable?.let { mainHandler.removeCallbacks(it) }
        startingTimeoutRunnable?.let { mainHandler.removeCallbacks(it) }
        startingToastRunnable = null
        startingTimeoutRunnable = null
        startingToast?.cancel()
        startingToast = null
    }

    fun enqueue(command: String) {
        pendingCommands.addLast(command)
        flush()
    }

    fun flush() {
        if (!ready) return
        while (pendingCommands.isNotEmpty()) {
            TtsWidgetActions.dispatch(pendingCommands.removeFirst())
        }
    }
}

class TtsBackgroundService : Service() {
    private val handler = Handler(Looper.getMainLooper())

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
        startForeground(NOTIFICATION_ID, buildNotification())
        // TTS 已开始后，媒体通知由 audio_service 接管；启动通知必须退出，
        // 否则停止播放时“正在准备听书”会残留。
        TtsBackgroundBridge.onTtsActive = {
            handler.postDelayed({
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    stopForeground(STOP_FOREGROUND_REMOVE)
                } else {
                    @Suppress("DEPRECATION")
                    stopForeground(true)
                }
                stopSelf()
            }, 500)
        }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        val command = intent?.getStringExtra(EXTRA_COMMAND) ?: "toggle"
        TtsBackgroundBridge.enqueue(command)
        ensureEngine()
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed({ stopSelf() }, 60_000)
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        TtsBackgroundBridge.onTtsActive = null
        handler.removeCallbacksAndMessages(null)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun ensureEngine() {
        val engineId = AudioServicePlugin.getFlutterEngineId()
        val cache = FlutterEngineCache.getInstance()
        var engine = cache.get(engineId)
        if (engine == null) {
            engine = FlutterEngine(applicationContext)
            // 自定义通道必须在执行 Dart 前注册，Dart 的 main 会立即调用 ready。
            TtsWidgets.register(applicationContext, engine.dartExecutor.binaryMessenger)
            TtsWidgetActions.attach(engine)
            TtsBackgroundBridge.register(engine)
            cache.put(engineId, engine)
            TtsBackgroundBridge.headlessEngine = true
            engine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(
                    FlutterInjector.instance().flutterLoader().findAppBundlePath(),
                    "ttsBackgroundMain",
                ),
            )
        } else {
            TtsWidgetActions.attach(engine)
            TtsBackgroundBridge.register(engine)
        }
        TtsBackgroundBridge.flush()
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            getString(R.string.tts_widget_name),
            NotificationManager.IMPORTANCE_LOW,
        )
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(): Notification {
        val open = PendingIntent.getActivity(
            this,
            8001,
            Intent(this, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_listening)
            .setContentTitle(getString(R.string.tts_widget_name))
            .setContentText(getString(R.string.tts_background_preparing))
            .setOngoing(true)
            .setSilent(true)
            .setContentIntent(open)
            .build()
    }

    companion object {
        const val EXTRA_COMMAND = "command"
        private const val CHANNEL_ID = "com.qingnovel.masiro.tts_background"
        private const val NOTIFICATION_ID = 1125
    }
}
