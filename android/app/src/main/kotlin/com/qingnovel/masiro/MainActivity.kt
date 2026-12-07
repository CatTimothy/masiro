package com.qingnovel.masiro

import android.app.Activity
import android.content.Intent
import android.util.Log
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.qingnovel.masiro/files"
    private val backChannelName = "com.qingnovel.masiro/back"
    private var backChannel: MethodChannel? = null
    private val deepLinkChannelName = "com.qingnovel.masiro/deeplink"
    private var deepLinkChannel: MethodChannel? = null
    private val volumeChannelName = "com.qingnovel.masiro/volume"
    private var volumeChannel: MethodChannel? = null

    /** 阅读页开启后拦截音量键做翻页；其他页面保持系统音量行为。 */
    private var volumeKeysEnabled = false
    private var pendingDeepLink: String? = null

    private var pendingResult: MethodChannel.Result? = null
    private var pendingBytes: ByteArray? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // 返回键交给 Dart 决定：是否要「连按两次」才退出。
        backChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, backChannelName)
        deepLinkChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, deepLinkChannelName)
        // 冷启动进来的快捷方式
        pendingDeepLink = intent?.data?.toString()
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
        volumeChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, volumeChannelName)
        volumeChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "setEnabled" -> {
                    volumeKeysEnabled = call.argument<Boolean>("enabled") ?: false
                    Log.i("MasiroVolume", "setEnabled=$volumeKeysEnabled")
                    result.success(null)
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
                    else -> result.notImplemented()
                }
            }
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
        if (volumeKeysEnabled) {
            val isVolume = event.keyCode == KeyEvent.KEYCODE_VOLUME_UP ||
                event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN
            if (isVolume) {
                // 只在下按时触发一次，抬起也吞掉，避免系统调音量。
                Log.i("MasiroVolume", "key=${event.keyCode} action=${event.action}")
                if (event.action == KeyEvent.ACTION_DOWN && event.repeatCount == 0) {
                    val method =
                        if (event.keyCode == KeyEvent.KEYCODE_VOLUME_UP) "volumeUp"
                        else "volumeDown"
                    volumeChannel?.invokeMethod(method, null)
                }
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val link = intent.data?.toString() ?: return
        // 热启动：直接推给 Flutter 处理
        deepLinkChannel?.invokeMethod("onDeepLink", link)
    }
}
