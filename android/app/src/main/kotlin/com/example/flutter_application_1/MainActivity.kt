package com.example.flutter_application_1

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.media.ToneGenerator
import android.provider.Settings
import android.view.inputmethod.InputMethodManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    // 播放開始／停止／成功／錯誤的短音（earcon），給看不到畫面的使用者知道目前狀態
    private var toneGenerator: ToneGenerator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 讓 Flutter 端的「語音鍵盤設定」頁面可以查詢狀態、開啟系統的輸入法設定
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isEnabled" -> result.success(isKeyboardEnabled())
                    "isSelected" -> result.success(isKeyboardSelected())
                    "openSettings" -> {
                        startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS))
                        result.success(null)
                    }
                    "showPicker" -> {
                        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
                        imm.showInputMethodPicker()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FEEDBACK_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "playEarcon" -> {
                        playEarcon(call.argument<String>("type"))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun playEarcon(type: String?) {
        val (tone, durationMs) = when (type) {
            "start" -> ToneGenerator.TONE_PROP_BEEP to 120
            "stop" -> ToneGenerator.TONE_PROP_BEEP2 to 250
            "success" -> ToneGenerator.TONE_PROP_ACK to 200
            "error" -> ToneGenerator.TONE_PROP_NACK to 300
            else -> return
        }
        try {
            val generator = toneGenerator
                ?: ToneGenerator(AudioManager.STREAM_MUSIC, EARCON_VOLUME).also { toneGenerator = it }
            generator.startTone(tone, durationMs)
        } catch (e: RuntimeException) {
            // 部分裝置在音訊資源被佔用時會建立失敗，略過短音即可
            toneGenerator = null
        }
    }

    override fun onDestroy() {
        toneGenerator?.release()
        toneGenerator = null
        super.onDestroy()
    }

    /** 使用者是否已在系統設定裡啟用「語音輸入法」 */
    private fun isKeyboardEnabled(): Boolean {
        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
        return imm.enabledInputMethodList.any { it.packageName == packageName }
    }

    /** 目前正在使用的輸入法，是不是「語音輸入法」 */
    private fun isKeyboardSelected(): Boolean {
        val current = Settings.Secure.getString(contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD)
        return current?.startsWith("$packageName/") == true
    }

    companion object {
        private const val CHANNEL = "voice_keyboard"
        private const val FEEDBACK_CHANNEL = "app_feedback"
        private const val EARCON_VOLUME = 80 // 0 ~ 100
    }
}
