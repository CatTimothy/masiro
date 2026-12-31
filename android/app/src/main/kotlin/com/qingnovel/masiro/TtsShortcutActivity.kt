package com.qingnovel.masiro

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/// 桌面长按快捷方式「继续播放」的无界面入口：只转发 TTS 命令，不打开首页/阅读页。
class TtsShortcutActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        sendBroadcast(
            Intent(this, TtsWidgetActionReceiver::class.java)
                .setAction(TtsWidgets.ACTION_CONTROL)
                .putExtra("command", "resume"),
        )
        finish()
        @Suppress("DEPRECATION")
        overridePendingTransition(0, 0)
    }
}
