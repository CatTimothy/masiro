package com.qingnovel.masiro

import android.app.Activity
import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.app.Notification
import android.app.NotificationManager
import android.service.notification.StatusBarNotification
import android.speech.tts.TextToSpeech
import android.Manifest
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.app.PendingIntent
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.content.pm.verify.domain.DomainVerificationManager
import android.content.pm.verify.domain.DomainVerificationUserState
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import android.view.KeyEvent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlin.text.RegexOption
import androidx.core.content.FileProvider
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat

class MainActivity : AudioServiceActivity() {
    private val channelName = "com.qingnovel.masiro/files"
    private val backChannelName = "com.qingnovel.masiro/back"
    private var backChannel: MethodChannel? = null
    private val deepLinkChannelName = "com.qingnovel.masiro/deeplink"
    private var deepLinkChannel: MethodChannel? = null
    private val shareChannelName = "com.qingnovel.masiro/share"
    private val shortcutChannelName = "com.qingnovel.masiro/shortcut"
    private val volumeChannelName = "com.qingnovel.masiro/volume"
    private val ttsChannelName = "com.qingnovel.masiro/tts"
    private var volumeChannel: EventChannel? = null
    /** Dart 侧订阅时置 true，退订置 false（与 VeneraX 的做法一致）。 */
    private var volumeListening = false

    private var volumeSink: EventChannel.EventSink? = null
    private var pendingDeepLink: String? = null

    private var pendingResult: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null
    private var pendingBatteryOptimizationPrompt = false
    private var pendingInstallPath: String? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        installCrashHandler()
        super.onCreate(savedInstanceState)
        logPreviousExitInfo()
    }

    /// 写入与 Dart LogStore 同目录、同命名规则的日志，应用内导出即可看到。
    private fun appendDiagLog(message: String) {
        try {
            val dir = File(applicationContext.filesDir, "logs")
            if (!dir.exists()) dir.mkdirs()
            val day = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
            val stamp = SimpleDateFormat("HH:mm:ss.SSS", Locale.US).format(Date())
            File(dir, "app-$day.log").appendText("$stamp I $message\n")
        } catch (_: Throwable) {
            // 日志失败不能再触发崩溃。
        }
    }

    private fun isTtsNotification(notification: StatusBarNotification): Boolean {
        val content = notification.notification
        return notification.id == 1124 ||
            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                content.channelId == "com.qingnovel.masiro.tts") ||
            content.category == Notification.CATEGORY_TRANSPORT
    }

    private fun cancelActiveTtsNotifications(manager: NotificationManager): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            manager.cancel(1124)
            return -1
        }
        for (notification in manager.activeNotifications) {
            if (!isTtsNotification(notification)) continue
            val tag = notification.tag
            val channelId = notification.notification.channelId
            appendDiagLog(
                "tts-notification: cancel id=${notification.id} " +
                    "tag=$tag channel=$channelId",
            )
            if (tag != null) {
                manager.cancel(tag, notification.id)
            } else {
                manager.cancel(notification.id)
            }
        }
        manager.cancel(1124)
        return manager.activeNotifications.count { isTtsNotification(it) }
    }

    /// Android 11+ 的退出原因，用来区分 Java 崩溃、native 崩溃、ANR、系统杀进程。
    private fun logPreviousExitInfo() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        try {
            val manager = getSystemService(ActivityManager::class.java) ?: return
            val reasons = manager.getHistoricalProcessExitReasons(packageName, 0, 5)
            if (reasons.isEmpty()) return
            val report = reasons.joinToString("\n") { info ->
                val reason = when (info.reason) {
                    ApplicationExitInfo.REASON_CRASH -> "CRASH"
                    ApplicationExitInfo.REASON_CRASH_NATIVE -> "CRASH_NATIVE"
                    ApplicationExitInfo.REASON_ANR -> "ANR"
                    ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED"
                    ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY"
                    ApplicationExitInfo.REASON_USER_REQUESTED -> "USER_REQUESTED"
                    ApplicationExitInfo.REASON_USER_STOPPED -> "USER_STOPPED"
                    ApplicationExitInfo.REASON_EXIT_SELF -> "EXIT_SELF"
                    ApplicationExitInfo.REASON_OTHER -> "OTHER"
                    else -> "reason=${info.reason}"
                }
                "android-exit-info ts=${info.timestamp} reason=$reason " +
                    "status=${info.status} importance=${info.importance} " +
                    "description=${info.description ?: ""}"
            }
            appendDiagLog(report)
        } catch (_: Throwable) {
            // 老系统/厂商限制时不记录，不影响启动。
        }
    }

    /// Java 未捕获异常落盘。native(SIGSEGV 等) 不会被这里捕获，只能靠退出原因判断。
    private fun installCrashHandler() {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            try {
                val trace = throwable.stackTraceToString().take(24_000)
                appendDiagLog(
                    "android-java-crash thread=${thread.name} " +
                        "type=${throwable.javaClass.name}\n$trace",
                )
            } catch (_: Throwable) {
                // 记录失败时继续让系统处理崩溃。
            }
            if (previous != null) {
                previous.uncaughtException(thread, throwable)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 桌面小组件的数据与刷新通道；JSON 解析和封面解码放在后台任务队列。
        try {
            HomeWidgets.register(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        TtsWidgets.register(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        TtsWidgetActions.attach(flutterEngine)
            TtsBackgroundBridge.register(flutterEngine)
            TtsBackgroundBridge.requestShowUi(flutterEngine)
        } catch (error: Exception) {
            Log.e("MasiroWidgets", "register widget channel failed", error)
        }
        // 返回键交给 Dart 决定：是否要「连按两次」才退出。
        backChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, backChannelName)
        deepLinkChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deepLinkChannelName)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            shareChannelName,
        ).setMethodCallHandler { call, result ->
            if (call.method != "shareText") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val text = call.argument<String>("text") ?: ""
            if (text.isEmpty()) {
                result.success(false)
                return@setMethodCallHandler
            }
            try {
                val send = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, text)
                }
                val chooser = Intent.createChooser(send, null).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(chooser)
                result.success(true)
            } catch (error: Exception) {
                result.error("share_error", error.message, null)
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            shortcutChannelName,
        ).setMethodCallHandler { call, result ->
            if (call.method != "pinShortcut") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val shortcutId = call.argument<String>("shortcutId") ?: ""
            val label = call.argument<String>("label") ?: ""
            val route = call.argument<String>("route") ?: ""
            val iconPath = call.argument<String>("iconPath") ?: ""
            if (shortcutId.isEmpty() || label.isEmpty() || route.isEmpty()) {
                result.success(false)
                return@setMethodCallHandler
            }
            try {
                if (!ShortcutManagerCompat.isRequestPinShortcutSupported(this)) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(route)).apply {
                    setClass(this@MainActivity, MainActivity::class.java)
                }
                val customIcon = decodeShortcutIcon(iconPath)
                val icon = customIcon?.let { IconCompat.createWithBitmap(it) }
                    ?: IconCompat.createWithResource(this, R.mipmap.launcher_icon)
                val shortcut = ShortcutInfoCompat.Builder(this, shortcutId)
                    .setShortLabel(label.take(80))
                    .setLongLabel(label.take(120))
                    .setIcon(icon)
                    .setIntent(intent)
                    .build()
                result.success(ShortcutManagerCompat.requestPinShortcut(this, shortcut, null))
            } catch (error: Exception) {
                result.error("shortcut_error", error.message, null)
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ttsChannelName,
        ).setMethodCallHandler { call, result ->
            if (call.method == "ttsEngineLabels") {
                val packages = call.argument<List<String>>("packages") ?: emptyList()
                fun fallbackLabel(pkg: String): String = try {
                    val info = packageManager.getApplicationInfo(pkg, 0)
                    packageManager.getApplicationLabel(info).toString()
                        .trim()
                        .ifEmpty { pkg }
                } catch (_: Exception) {
                    pkg
                }

                val labels = linkedMapOf<String, String>()
                try {
                    var engineTts: TextToSpeech? = null
                    engineTts = TextToSpeech(this) { status ->
                        if (status == TextToSpeech.SUCCESS) {
                            engineTts?.engines?.forEach { engine ->
                                val pkg = engine.name
                                if (packages.contains(pkg)) {
                                    val label = engine.label?.trim().orEmpty()
                                    if (label.isNotEmpty()) labels[pkg] = label
                                }
                            }
                        }
                        packages.forEach { pkg ->
                            labels.putIfAbsent(pkg, fallbackLabel(pkg))
                        }
                        result.success(labels)
                        engineTts?.shutdown()
                    }
                } catch (_: Exception) {
                    packages.forEach { pkg ->
                        labels[pkg] = fallbackLabel(pkg)
                    }
                    result.success(labels)
                }
                return@setMethodCallHandler
            }
            if (call.method != "cancelNotification") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val finalize = call.argument<Boolean>("finalize") ?: true
            try {
                val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                // audio_service 的媒体卡片由前台服务持有；只 cancel 通知不够，
                // 还要先退出前台并释放媒体会话，否则停播后卡片仍会被服务保留。
                try {
                    val audioServiceClass =
                        Class.forName("com.ryanheise.audioservice.AudioService")
                    val instanceField = audioServiceClass
                        .getDeclaredField("instance")
                        .apply { isAccessible = true }
                    val audioService = instanceField.get(null) as? android.app.Service
                    if (audioService != null) {
                        try {
                            audioServiceClass
                                .getDeclaredField("notificationCreated")
                                .apply { isAccessible = true }
                                .setBoolean(audioService, false)
                            appendDiagLog("tts-notification: notificationCreated=false")
                        } catch (error: Exception) {
                            appendDiagLog(
                                "tts-notification: suppress flag failed ${error.message}",
                            )
                        }
                        if (finalize) {
                        try {
                            val mediaSession = audioServiceClass
                                .getDeclaredField("mediaSession")
                                .apply { isAccessible = true }
                                .get(audioService)
                            if (mediaSession != null) {
                                val stateBuilderClass = Class.forName(
                                    "android.support.v4.media.session.PlaybackStateCompat\$Builder",
                                )
                                val stateBuilder = stateBuilderClass
                                    .getDeclaredConstructor()
                                    .newInstance()
                                stateBuilderClass.getMethod(
                                    "setState",
                                    Int::class.javaPrimitiveType!!,
                                    Long::class.javaPrimitiveType!!,
                                    Float::class.javaPrimitiveType!!,
                                    Long::class.javaPrimitiveType!!,
                                ).invoke(stateBuilder, 1, -1L, 0f, 0L)
                                val stoppedState = stateBuilderClass
                                    .getMethod("build")
                                    .invoke(stateBuilder)
                                mediaSession.javaClass.getMethod(
                                    "setPlaybackState",
                                    Class.forName(
                                        "android.support.v4.media.session.PlaybackStateCompat",
                                    ),
                                ).invoke(mediaSession, stoppedState)
                                mediaSession.javaClass.getMethod(
                                    "setMetadata",
                                    Class.forName("android.support.v4.media.MediaMetadataCompat"),
                                ).invoke(mediaSession, null)
                                mediaSession.javaClass.getMethod(
                                    "setQueue",
                                    List::class.java,
                                ).invoke(mediaSession, emptyList<Any>())
                                mediaSession.javaClass.getMethod(
                                    "setActive",
                                    Boolean::class.javaPrimitiveType!!,
                                ).invoke(mediaSession, false)
                                appendDiagLog("tts-notification: media session stopped")
                            }
                        } catch (error: Exception) {
                            appendDiagLog(
                                "tts-notification: media session stop failed ${error.message}",
                            )
                        }
                        }
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                            audioService.stopForeground(
                                android.app.Service.STOP_FOREGROUND_REMOVE,
                            )
                        } else {
                            @Suppress("DEPRECATION")
                            audioService.stopForeground(true)
                        }
                        try {
                            val deactivate = audioServiceClass
                                .getDeclaredMethod("deactivateMediaSession")
                                .apply { isAccessible = true }
                            deactivate.invoke(audioService)
                        } catch (error: Exception) {
                            appendDiagLog(
                                "tts-notification: deactivate session failed ${error.message}",
                            )
                        }
                        appendDiagLog("tts-notification: stopForeground done")
                    } else {
                        appendDiagLog("tts-notification: service instance null")
                    }
                } catch (error: Exception) {
                    appendDiagLog("tts-notification: stopForeground failed ${error.message}")
                }
                // 以实际活动通知为准取消，兼容带 tag 的媒体通知。
                val remaining = cancelActiveTtsNotifications(manager)
                appendDiagLog("tts-notification: cancel requested remaining=$remaining")
                result.success(remaining)
            } catch (error: Exception) {
                appendDiagLog("tts-notification: cancel failed ${error.message}")
                result.error("tts_notification_error", error.message, null)
            }
        }
        // 冷启动进来的快捷方式、外部链接或系统分享。
        pendingDeepLink = extractDeepLink(intent)
        deepLinkChannel?.setMethodCallHandler { call, result ->
            if (call.method == "getInitialLink") {
                result.success(pendingDeepLink)
                pendingDeepLink = null
                // 消费掉启动 intent，避免下次冷启动复用旧链接。
                intent = Intent()
            } else {
                result.notImplemented()
            }
        }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, volumeChannelName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    volumeListening = true
                    volumeSink = events
                    Log.i("MasiroVolume", "listening=true")
                }

                override fun onCancel(arguments: Any?) {
                    volumeListening = false
                    volumeSink = null
                    Log.i("MasiroVolume", "listening=false")
                }
            })
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.qingnovel.masiro/sync",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "startSyncCard" -> {
                    try {
                        startSyncForegroundService()
                        result.success(true)
                    } catch (error: Exception) {
                        result.error("SYNC_CARD_START_FAILED", error.message, null)
                    }
                }
                "updateSyncCard" -> {
                    val direction = call.argument<String>("direction") ?: ""
                    try {
                        updateSyncForegroundService(direction)
                        result.success(true)
                    } catch (error: Exception) {
                        result.error("SYNC_CARD_UPDATE_FAILED", error.message, null)
                    }
                }
                "stopSyncCard" -> {
                    stopService(Intent(this, SyncForegroundService::class.java))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "saveWithPicker" -> {
                        val name = call.argument<String>("name")
                        val bytes = call.argument<ByteArray>("bytes")
                        val mimeType = call.argument<String>("mimeType")
                        if (name == null || bytes == null) {
                            result.error("BAD_ARGS", "name and bytes are required", null)
                            return@setMethodCallHandler
                        }
                        saveWithPicker(name, bytes, mimeType, result)
                    }
                    "appLinksEnabled" -> {
                        result.success(appLinksEnabled())
                    }
                    "openAppLinksSettings" -> {
                        result.success(openAppLinksSettings())
                    }
                    "sideInsets" -> {
                        // 两侧安全区（刘海/挖孔/手势区），单位 px
                        result.success(sideInsetsPx())
                    }
                    "bottomInset" -> {
                        // 沉浸式下 Flutter 的 padding/viewPadding 都是 0，
                        // 这里直接问系统要导航栏/手势区高度（单位：px）。
                        result.success(bottomInsetPx())
                    }
                    "startBackgroundDownload" -> {
                        try {
                            startDownloadForegroundService(
                                call.argument<String>("text") ?: "正在后台下载小说",
                                call.argument<Int>("progress") ?: -1,
                            )
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("BACKGROUND_START_FAILED", error.message, null)
                        }
                    }
                    "updateBackgroundDownload" -> {
                        try {
                            startDownloadForegroundService(
                                call.argument<String>("text") ?: "正在后台下载小说",
                                call.argument<Int>("progress") ?: -1,
                            )
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("BACKGROUND_UPDATE_FAILED", error.message, null)
                        }
                    }
                    "stopBackgroundDownload" -> {
                        stopService(Intent(this, DownloadForegroundService::class.java))
                        result.success(true)
                    }
                    "deviceIdentity" -> {
                        // 只在本机用来识别墨水屏设备，不上传。
                        result.success(
                            mapOf(
                                "manufacturer" to Build.MANUFACTURER,
                                "brand" to Build.BRAND,
                                "model" to Build.MODEL,
                            )
                        )
                    }
                    "webViewUserAgent" -> {
                        result.success(
                            try {
                                android.webkit.WebSettings.getDefaultUserAgent(this)
                            } catch (_: Exception) {
                                // 系统 WebView 缺失或正在更新时保留 Dart 侧的 UA。
                                null
                            }
                        )
                    }
                    "androidAbi" -> {
                        result.success(Build.SUPPORTED_ABIS.firstOrNull())
                    }
                    "openFile" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("BAD_ARGS", "path is required", null)
                            return@setMethodCallHandler
                        }
                        try {
                            openDownloadedFile(path)
                            result.success(true)
                        } catch (error: Exception) {
                            result.error("OPEN_FILE_FAILED", error.message, null)
                        }
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("BAD_ARGS", "path is required", null)
                            return@setMethodCallHandler
                        }
                        startUpdateInstall(path, result)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * 站点链接是否已允许由本应用打开。Android 12 以下由系统弹「打开方式」，
     * 查不到状态，返回 null。
     */
    private fun appLinksEnabled(): Boolean? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return null
        }
        return try {
            val state = getSystemService(DomainVerificationManager::class.java)
                .getDomainVerificationUserState(packageName) ?: return null
            state.isLinkHandlingAllowed && listOf("masiro.me", "masi.ro").all { host ->
                val value = state.hostToStateMap[host]
                value != null && value != DomainVerificationUserState.DOMAIN_STATE_NONE
            }
        } catch (error: Exception) {
            Log.w("MasiroLinks", "query link state failed", error)
            null
        }
    }

    /** 打开「默认打开」设置页；系统没有该页面时退回应用信息页。 */
    private fun openAppLinksSettings(): Boolean {
        val uri = Uri.parse("package:$packageName")
        val actions = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                add(Settings.ACTION_APP_OPEN_BY_DEFAULT_SETTINGS)
            }
            add(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
        }
        return actions.any { action ->
            try {
                startActivity(Intent(action, uri))
                true
            } catch (error: Exception) {
                Log.w("MasiroLinks", "open $action failed", error)
                false
            }
        }
    }

    override fun onResume() {
        super.onResume()
        val path = pendingInstallPath ?: return
        if (canInstallPackages()) {
            pendingInstallPath = null
            Thread {
                try {
                    installApkWithPackageInstaller(File(path))
                } catch (error: Exception) {
                    Log.e("MasiroUpdateInstall", "resume install failed", error)
                }
            }.start()
        } else {
            pendingInstallPath = null
        }
    }

    private fun canInstallPackages(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
            packageManager.canRequestPackageInstalls()
    }

    private fun startUpdateInstall(path: String, result: MethodChannel.Result) {
        val file = File(path)
        if (!file.exists()) {
            result.error("INSTALL_FILE_MISSING", "file not found: $path", null)
            return
        }
        if (!canInstallPackages()) {
            pendingInstallPath = path
            try {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:$packageName"),
                    ),
                )
                result.success(true)
            } catch (error: Exception) {
                pendingInstallPath = null
                result.error("INSTALL_PERMISSION_FAILED", error.message, null)
            }
            return
        }
        pendingInstallPath = null
        Thread {
            try {
                installApkWithPackageInstaller(file)
                runOnUiThread { result.success(true) }
            } catch (error: Exception) {
                runOnUiThread {
                    result.error("INSTALL_FAILED", error.message, null)
                }
            }
        }.start()
    }

    private fun installApkWithPackageInstaller(file: File) {
        val installer = packageManager.packageInstaller
        val params = PackageInstaller.SessionParams(
            PackageInstaller.SessionParams.MODE_FULL_INSTALL,
        )
        params.setSize(file.length())
        val sessionId = installer.createSession(params)
        val session = installer.openSession(sessionId)
        try {
            FileInputStream(file).use { input ->
                session.openWrite("base.apk", 0, file.length()).use { output ->
                    input.copyTo(output)
                    session.fsync(output)
                }
            }
            val resultIntent = Intent(this, UpdateInstallReceiver::class.java)
            var flags = PendingIntent.FLAG_UPDATE_CURRENT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                flags = flags or PendingIntent.FLAG_MUTABLE
            }
            val pendingIntent = PendingIntent.getBroadcast(
                this,
                sessionId,
                resultIntent,
                flags,
            )
            session.commit(pendingIntent.intentSender)
        } catch (error: Exception) {
            session.abandon()
            throw error
        } finally {
            session.close()
        }
    }

    private fun openDownloadedFile(path: String) {
        val file = File(path)
        if (!file.exists()) {
            throw java.io.FileNotFoundException(path)
        }
        val uri = FileProvider.getUriForFile(
            this,
            "$packageName.fileprovider",
            file,
        )
        val mime = when (file.extension.lowercase()) {
            "apk" -> "application/vnd.android.package-archive"
            "zip" -> "application/zip"
            else -> "*/*"
        }
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mime)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            clipData = ClipData.newRawUri("", uri)
        }
        startActivity(intent)
    }

    private fun startSyncForegroundService() {
        startSyncForegroundService(null)
    }

    private fun startSyncForegroundService(direction: String?) {
        val intent = Intent(this, SyncForegroundService::class.java)
        if (!direction.isNullOrBlank()) {
            intent.putExtra(SyncForegroundService.EXTRA_DIRECTION, direction)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            pendingBatteryOptimizationPrompt = true
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4302)
        } else {
            // WebDAV 同步可能持续几分钟；切到后台时华为等系统会冻结未授权的进程。
            // 首次开始同步时引导用户忽略电池优化（已经授权则不会弹窗）。
            maybeRequestIgnoreBatteryOptimization()
        }
    }

    private fun updateSyncForegroundService(direction: String) {
        startSyncForegroundService(direction)
    }

    private fun startDownloadForegroundService(text: String, progress: Int = -1) {
        val intent = Intent(this, DownloadForegroundService::class.java).putExtra(
            DownloadForegroundService.EXTRA_TEXT,
            text,
        ).putExtra(DownloadForegroundService.EXTRA_PROGRESS, progress)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            startForegroundService(intent)
        } else {
            startService(intent)
        }

        // Android 13+ 的普通通知需要运行时权限；前台服务即使没授权也能跑，
        // 但用户看不到进度通知，所以在真正触发下载时顺手申请。
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            // 等这个权限结果回来再弹电池优化，避免两个系统弹窗互相打断。
            pendingBatteryOptimizationPrompt = true
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 4301)
        } else {
            maybeRequestIgnoreBatteryOptimization()
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if ((requestCode == 4301 || requestCode == 4302) &&
            pendingBatteryOptimizationPrompt
        ) {
            pendingBatteryOptimizationPrompt = false
            maybeRequestIgnoreBatteryOptimization()
        }
    }

    /** 第一次后台下载时，引导用户允许 App 忽略电池优化。 */
    private fun maybeRequestIgnoreBatteryOptimization() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) {
            return
        }
        val powerManager = getSystemService(PowerManager::class.java) ?: return
        if (powerManager.isIgnoringBatteryOptimizations(packageName)) {
            return
        }
        val prefs = getSharedPreferences("masiro_background", Context.MODE_PRIVATE)
        if (prefs.getBoolean("battery_optimization_asked_v2", false)) {
            return
        }
        prefs.edit().putBoolean("battery_optimization_asked_v2", true).apply()
        try {
            startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                    data = Uri.parse("package:$packageName")
                },
            )
        } catch (_: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            } catch (_: Exception) {
                // 厂商系统没有对应设置页时忽略；不影响前台服务本身。
            }
        }
    }

    /** 两侧安全区宽度（挖孔 + 系统手势区取较大者），单位 px。 */
    private fun sideInsetsPx(): Map<String, Int> {
        var left = 0
        var right = 0
        if (android.os.Build.VERSION.SDK_INT >= 29) {
            val insets = window?.decorView?.rootWindowInsets
            if (insets != null) {
                val cutout = insets.getInsets(android.view.WindowInsets.Type.displayCutout())
                val gesture = insets.getInsets(android.view.WindowInsets.Type.systemGestures())
                left = maxOf(cutout.left, gesture.left)
                right = maxOf(cutout.right, gesture.right)
            }
        }
        return mapOf("left" to left, "right" to right)
    }

    /** 底部系统安全区高度（导航栏 + 手势区取较大者），单位 px。 */
    private fun bottomInsetPx(): Int {
        var navBar = 0
        val id = resources.getIdentifier("navigation_bar_height", "dimen", "android")
        if (id > 0) {
            navBar = resources.getDimensionPixelSize(id)
        }
        var gesture = 0
        if (android.os.Build.VERSION.SDK_INT >= 29) {
            val insets = window?.decorView?.rootWindowInsets
            if (insets != null) {
                gesture = insets.getInsets(android.view.WindowInsets.Type.systemGestures()).bottom
                val tappable =
                    insets.getInsets(android.view.WindowInsets.Type.tappableElement()).bottom
                if (tappable > gesture) gesture = tappable
            }
        }
        return if (navBar > gesture) navBar else gesture
    }

    /**
     * 弹出系统文件选择器（SAF，ACTION_CREATE_DOCUMENT），由用户决定保存位置，
     * 选中后再把内容写进去。用户取消时返回 null。
     */
    private fun saveWithPicker(
        name: String,
        bytes: ByteArray,
        mimeType: String?,
        result: MethodChannel.Result,
    ) {
        if (pendingResult != null) {
            result.error("BUSY", "another save is in progress", null)
            return
        }
        pendingResult = result
        pendingBytes = bytes

        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            // 按调用方给的 MIME 决定类型；未提供时按文本处理（兼容日志导出）。
            type = mimeType ?: "text/plain"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, REQUEST_SAVE)
        } catch (e: Exception) {
            pendingResult = null
            pendingBytes = null
            result.error("NO_PICKER", e.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_SAVE) {
            return
        }
        val result = pendingResult ?: return
        val bytes = pendingBytes ?: ByteArray(0)
        pendingResult = null
        pendingBytes = null

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            // 用户取消了选择
            result.success(null)
            return
        }
        val uri = data.data!!
        try {
            contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("Cannot open output stream for $uri")
            result.success(uri.toString())
        } catch (e: Exception) {
            result.error("WRITE_FAILED", e.message, null)
        }
    }

    private companion object {
        const val REQUEST_SAVE = 4711
    }

    /**
     * 询问 Dart 层是否允许退出；Dart 返回 false 时保持在前台。
     * 用独立的 channel，避免与文件保存逻辑耦合。
     */
    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // 先让 Flutter（go_router）处理返回；它能返回上一页时由它处理。
        // 完全交给 Dart 决定：内部页面返回上一页，根页面则按设置决定是否退出。
        handleBack()
    }

    private fun handleBack() {
        val channel = backChannel
        if (channel == null) {
            finish()
            return
        }
        channel.invokeMethod("onBack", null, object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (result == true) {
                    // Dart 侧已经关闭数据库（释放文件锁），这里正常退出即可。
                    finishAndRemoveTask()
                }
            }

            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                finish()
            }

            override fun notImplemented() {
                finish()
            }
        })
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // FlutterView 有时会把音量键吞掉，导致 onKeyDown 收不到；
        // 这里在分发阶段就拦截，保证两种路径都能翻页。
        if (volumeListening &&
            (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
                event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)
        ) {
            if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                Log.i("MasiroVolume", "dispatch key=${event.keyCode}")
                volumeSink?.success(
                    if (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP) 1 else 2,
                )
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (volumeListening) {
            Log.i("MasiroVolume", "key=$keyCode")
            when (keyCode) {
                KeyEvent.KEYCODE_VOLUME_UP -> {
                    volumeSink?.success(1)
                    return true
                }
                KeyEvent.KEYCODE_VOLUME_DOWN -> {
                    volumeSink?.success(2)
                    return true
                }
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent?): Boolean {
        if (volumeListening &&
            (keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN)
        ) {
            return true
        }
        return super.onKeyUp(keyCode, event)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val link = extractDeepLink(intent) ?: return
        // 热启动：直接推给 Flutter 处理
        deepLinkChannel?.invokeMethod("onDeepLink", link)
    }

    private fun decodeShortcutIcon(path: String): android.graphics.Bitmap? {
        if (path.isBlank()) {
            return null
        }
        return try {
            val file = File(path)
            if (!file.isFile || file.length() <= 0 || file.length() > 100 * 1024) {
                return null
            }
            BitmapFactory.decodeFile(file.absolutePath)
        } catch (_: Exception) {
            null
        }
    }

    private fun extractDeepLink(intent: Intent?): String? {
        if (intent == null) {
            return null
        }
        intent.data?.toString()?.takeIf { it.isNotBlank() }?.let { return it }
        if (intent.action != Intent.ACTION_SEND) {
            return null
        }
        val text = intent.getStringExtra(Intent.EXTRA_TEXT) ?: return null
        val link = Regex(
            "(?:https?://|masiro://)[^\\s<>\"']+|" +
                "(?:www\\.)?(?:masiro\\.me|masiro\\.moe|masi\\.ro|masiro\\.ro)(?:/[^\\s<>\"']*)?",
            RegexOption.IGNORE_CASE,
        ).find(text)
            ?.value
            ?.replace(Regex("[),.;，。；）】]+$"), "")
            ?.takeIf { it.isNotBlank() }
            ?: return null
        return if (link.startsWith("http://") ||
            link.startsWith("https://") ||
            link.startsWith("masiro://")
        ) {
            link
        } else {
            "https://$link"
        }
    }
}
