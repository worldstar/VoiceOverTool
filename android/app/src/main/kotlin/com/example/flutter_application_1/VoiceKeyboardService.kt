package com.example.flutter_application_1

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.inputmethodservice.InputMethodService
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.text.InputType
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView

/**
 * 語音輸入法：在任何 App 的輸入框裡，按「說話」就能用語音輸入文字。
 *
 * 運作方式：
 *  - 說話時，辨識到的文字會以「組字中」的方式即時顯示在輸入框裡（setComposingText），
 *    不會一直疊加，也不會蓋掉輸入框裡原本的內容。
 *  - 一句話結束（或換成新的一句、或按停止）時，才把文字正式送進輸入框（commitText）。
 *  - 辨識引擎結束一輪後會自動重新開始，直到使用者按停止、收起鍵盤或離開輸入框。
 */
class VoiceKeyboardService : InputMethodService() {

    private val mainHandler = Handler(Looper.getMainLooper())

    // ---- 語音辨識狀態 ----
    private var recognizer: SpeechRecognizer? = null
    private var listening = false
    private var lastPartial = ""            // 這一輪最後一筆「有內容」的暫時結果
    private var sawEmptySincePartial = false // 上一筆有內容的結果之後，是否收到過空字串
    private var errorsInARow = 0            // 連續幾輪沒有辨識到任何內容

    // 每次正式送進輸入框的文字長度，給「刪上一句」用
    private val chunkLengths = ArrayList<Int>()

    // ---- 畫面元件 ----
    private var statusView: TextView? = null
    private var micButton: Button? = null
    private var passwordField = false

    // ---- 自動排版 ----
    // 設定值：0 = 自動（依輸入框種類判斷）、1 = 一般、2 = 關閉
    private var formatButton: Button? = null
    private var currentFormatMode = FormatMode.GENERAL
    private val prefs: SharedPreferences by lazy {
        getSharedPreferences("voice_keyboard_prefs", Context.MODE_PRIVATE)
    }
    private var formatSetting: Int
        get() = prefs.getInt(KEY_FORMAT_SETTING, 0)
        set(value) { prefs.edit().putInt(KEY_FORMAT_SETTING, value).apply() }

    // =====================================================================
    // 鍵盤畫面
    // =====================================================================

    override fun onEvaluateFullscreenMode(): Boolean = false // 橫向時也不要變成全螢幕

    override fun onCreateInputView(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setBackgroundColor(Color.parseColor("#ECEFF1"))
            setPadding(dp(6), dp(6), dp(6), dp(6))
        }

        // 狀態文字：變更時讓螢幕閱讀器主動唸出來
        val status = TextView(this).apply {
            text = STATUS_IDLE
            textSize = 16f
            gravity = Gravity.CENTER
            setTextColor(Color.parseColor("#37474F"))
            minHeight = dp(32)
            setAccessibilityLiveRegion(View.ACCESSIBILITY_LIVE_REGION_POLITE)
        }
        statusView = status
        root.addView(
            status,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            )
        )

        // 第一排：切換鍵盤 / 說話 / 刪除
        val rowMain = newRow()
        rowMain.addView(
            makeButton("🌐", "切換鍵盤") { showKeyboardPicker() },
            cell(1f, 72)
        )
        val mic = makeButton("🎤 說話", "開始聽寫", textSp = 22f, bg = "#1976D2", fg = "#FFFFFF") {
            toggleListening()
        }
        micButton = mic
        rowMain.addView(mic, cell(2.4f, 72))
        rowMain.addView(makeDeleteButton(), cell(1f, 72))
        root.addView(rowMain)

        // 第二排：常用標點、空白、換行、刪上一句
        val rowKeys = newRow()
        for ((label, desc) in listOf("，" to "逗號", "。" to "句號", "？" to "問號", "！" to "驚嘆號")) {
            rowKeys.addView(makeButton(label, desc) { typeSymbol(label) }, cell(1f, 56))
        }
        rowKeys.addView(makeButton("空白", "空白") { typeSymbol(" ") }, cell(1.6f, 56))
        rowKeys.addView(makeButton("↵", "換行或送出") { pressEnter() }, cell(1f, 56))
        rowKeys.addView(makeButton("刪上一句", "刪除上一句", textSp = 15f) { deleteLastSentence() }, cell(1.6f, 56))
        root.addView(rowKeys)

        // 第三排：自動排版開關（自動 → 一般 → 關閉 → 自動…）
        val rowFormat = newRow()
        val fmt = makeButton("", "自動排版", textSp = 16f) { cycleFormatSetting() }
        formatButton = fmt
        rowFormat.addView(fmt, cell(1f, 48))
        root.addView(rowFormat)

        updateFormatUi()
        updateMicUi()
        return root
    }

    private fun newRow(): LinearLayout = LinearLayout(this).apply {
        orientation = LinearLayout.HORIZONTAL
        gravity = Gravity.CENTER
    }

    private fun cell(weight: Float, heightDp: Int): LinearLayout.LayoutParams =
        LinearLayout.LayoutParams(0, dp(heightDp), weight).apply {
            setMargins(dp(3), dp(3), dp(3), dp(3))
        }

    private fun makeButton(
        label: String,
        description: String,
        textSp: Float = 20f,
        bg: String = "#FFFFFF",
        fg: String = "#212121",
        onClick: () -> Unit,
    ): Button = Button(this).apply {
        text = label
        contentDescription = description
        textSize = textSp
        setAllCaps(false)
        setTextColor(Color.parseColor(fg))
        background = roundedBackground(bg)
        setPadding(dp(2), 0, dp(2), 0)
        setOnClickListener { onClick() }
    }

    /** 刪除鍵：按住會連續刪除。同時保留 onClick，螢幕閱讀器（點兩下）才能操作。 */
    private fun makeDeleteButton(): Button {
        val repeater = object : Runnable {
            override fun run() {
                deleteOne()
                mainHandler.postDelayed(this, 60)
            }
        }
        return makeButton("⌫", "刪除") { deleteOne() }.apply {
            setOnTouchListener { v, event ->
                when (event.action) {
                    MotionEvent.ACTION_DOWN -> {
                        v.isPressed = true
                        deleteOne()
                        mainHandler.postDelayed(repeater, 400)
                        true
                    }
                    MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                        v.isPressed = false
                        mainHandler.removeCallbacks(repeater)
                        true
                    }
                    else -> false
                }
            }
        }
    }

    private fun roundedBackground(color: String) = GradientDrawable().apply {
        setShape(GradientDrawable.RECTANGLE)
        setCornerRadius(dp(12).toFloat())
        setColor(Color.parseColor(color))
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    private fun setStatus(message: String) {
        statusView?.text = message
    }

    private fun updateMicUi() {
        micButton?.apply {
            if (listening) {
                text = "■ 停止"
                contentDescription = "停止聽寫"
                background = roundedBackground("#D32F2F")
            } else {
                text = "🎤 說話"
                contentDescription = "開始聽寫"
                background = roundedBackground("#1976D2")
            }
            isEnabled = !passwordField
            alpha = if (passwordField) 0.4f else 1f
        }
    }

    // =====================================================================
    // 輸入框生命週期
    // =====================================================================

    override fun onStartInputView(info: EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        passwordField = isPasswordField(info)
        currentFormatMode = detectFormatMode(info)
        updateFormatUi()
        if (!restarting) chunkLengths.clear() // 換了新的輸入框，之前的紀錄就不適用了
        updateMicUi()
        setStatus(if (passwordField) STATUS_PASSWORD else STATUS_IDLE)
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        if (listening) stopListening()
        super.onFinishInputView(finishingInput)
    }

    /** 鍵盤被收起來時，一定要停止收音。 */
    override fun onWindowHidden() {
        if (listening) stopListening()
        super.onWindowHidden()
    }

    override fun onDestroy() {
        mainHandler.removeCallbacksAndMessages(null)
        destroyRecognizer()
        super.onDestroy()
    }

    /** 依設定與輸入框種類，決定這次要用哪一種排版。 */
    private fun detectFormatMode(info: EditorInfo?): FormatMode {
        when (formatSetting) {
            1 -> return FormatMode.GENERAL
            2 -> return FormatMode.OFF
        }
        val type = info?.inputType ?: return FormatMode.GENERAL
        if ((type and InputType.TYPE_MASK_CLASS) != InputType.TYPE_CLASS_TEXT) return FormatMode.OFF
        val variation = type and InputType.TYPE_MASK_VARIATION
        when (variation) {
            InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS,
            InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS,
            InputType.TYPE_TEXT_VARIATION_URI,
            InputType.TYPE_TEXT_VARIATION_PERSON_NAME,
            InputType.TYPE_TEXT_VARIATION_FILTER -> return FormatMode.OFF
            InputType.TYPE_TEXT_VARIATION_EMAIL_SUBJECT -> return FormatMode.EMAIL_SUBJECT
        }
        val multiLine = (type and InputType.TYPE_TEXT_FLAG_MULTI_LINE) != 0
        if (multiLine && info?.packageName in MAIL_PACKAGES) return FormatMode.EMAIL_BODY
        return FormatMode.GENERAL
    }

    private fun formatModeName(mode: FormatMode): String = when (mode) {
        FormatMode.OFF -> "關閉"
        FormatMode.GENERAL -> "一般"
        FormatMode.EMAIL_BODY -> "信件內文"
        FormatMode.EMAIL_SUBJECT -> "信件主旨"
    }

    private fun cycleFormatSetting() {
        formatSetting = (formatSetting + 1) % 3
        currentFormatMode = detectFormatMode(currentInputEditorInfo)
        updateFormatUi()
        setStatus("自動排版：" + formatButtonText())
    }

    private fun formatButtonText(): String = when (formatSetting) {
        0 -> "自動（目前：" + formatModeName(currentFormatMode) + "）"
        1 -> "一般"
        else -> "關閉"
    }

    private fun updateFormatUi() {
        formatButton?.apply {
            text = "自動排版：" + formatButtonText()
            contentDescription = "自動排版，目前" + formatButtonText() + "，點兩下切換"
        }
    }

    private fun isPasswordField(info: EditorInfo?): Boolean {
        val type = info?.inputType ?: return false
        val typeClass = type and InputType.TYPE_MASK_CLASS
        val variation = type and InputType.TYPE_MASK_VARIATION
        return when (typeClass) {
            InputType.TYPE_CLASS_TEXT ->
                variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
                    variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
                    variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD
            InputType.TYPE_CLASS_NUMBER -> variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD
            else -> false
        }
    }

    // =====================================================================
    // 開始／停止聽寫
    // =====================================================================

    private fun toggleListening() {
        if (listening) {
            stopListening()
            return
        }
        if (passwordField) {
            setStatus(STATUS_PASSWORD)
            return
        }
        if (!hasMicPermission()) {
            // 輸入法本身不能跳出權限視窗，只能請使用者到 App 裡允許
            setStatus("需要麥克風權限，正在開啟 App，請在「語音鍵盤設定」允許")
            openApp()
            return
        }
        if (!SpeechRecognizer.isRecognitionAvailable(this)) {
            setStatus("這支手機沒有可用的語音辨識服務")
            return
        }
        listening = true
        errorsInARow = 0
        lastPartial = ""
        sawEmptySincePartial = false
        updateMicUi()
        startRecognizer()
    }

    /**
     * 停止聽寫。先把說到一半的內容存進輸入框，再取消辨識。
     * 用 cancel() 而不是 stopListening()，是因為後者會讓引擎之後又補送一次
     * 最終結果，造成同一句話被輸入兩次。
     */
    private fun stopListening(message: String = STATUS_IDLE) {
        mainHandler.removeCallbacks(restartRunnable)
        if (lastPartial.isNotEmpty()) {
            commitChunk(lastPartial)
            lastPartial = ""
        }
        listening = false
        sawEmptySincePartial = false
        recognizer?.cancel()
        updateMicUi()
        setStatus(message)
    }

    private fun hasMicPermission(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
            checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    private fun openApp() {
        val intent = packageManager.getLaunchIntentForPackage(packageName) ?: return
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    private fun showKeyboardPicker() {
        val imm = getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
        imm.showInputMethodPicker()
    }

    // =====================================================================
    // 語音辨識
    // =====================================================================

    private val restartRunnable = Runnable { if (listening) startRecognizer() }

    private fun scheduleRestart(delayMs: Long = 250) {
        mainHandler.removeCallbacks(restartRunnable)
        mainHandler.postDelayed(restartRunnable, delayMs)
    }

    private fun startRecognizer() {
        if (!listening) return
        val r = recognizer ?: SpeechRecognizer.createSpeechRecognizer(this).also {
            it.setRecognitionListener(listener)
            recognizer = it
        }
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, "zh-TW")
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, packageName)
            // 中文講話常常中間停頓，拉長「判定講完」的靜音時間（引擎不一定完全遵守）
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 4000L)
            putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 4000L)
        }
        r.startListening(intent)
        setStatus("聆聽中…說完的文字會直接輸入")
    }

    private fun destroyRecognizer() {
        recognizer?.apply {
            cancel()
            destroy()
        }
        recognizer = null
    }

    private val listener = object : RecognitionListener {
        override fun onReadyForSpeech(params: Bundle?) {}
        override fun onBeginningOfSpeech() {}
        override fun onRmsChanged(rmsdB: Float) {}
        override fun onBufferReceived(buffer: ByteArray?) {}
        override fun onEndOfSpeech() {}
        override fun onEvent(eventType: Int, params: Bundle?) {}
        override fun onError(error: Int) = handleError(error)
        override fun onResults(results: Bundle?) = handleResults(results, isFinal = true)
        override fun onPartialResults(partialResults: Bundle?) = handleResults(partialResults, isFinal = false)
    }

    private fun handleResults(bundle: Bundle?, isFinal: Boolean) {
        if (!listening) return
        val text = bundle
            ?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
            ?.firstOrNull()
            ?: ""

        // 空字串的暫時結果：只記下「引擎可能重置了」，不拿它去蓋掉輸入框裡的文字
        if (!isFinal && text.isEmpty()) {
            if (lastPartial.isNotEmpty()) sawEmptySincePartial = true
            return
        }

        // 新的一句開始了 → 先把前一句正式送進輸入框，避免被蓋掉
        if (text.isNotEmpty() && lastPartial.isNotEmpty() &&
            VoiceText.isNewUtterance(lastPartial, text, sawEmptySincePartial)
        ) {
            commitChunk(lastPartial)
            lastPartial = ""
        }

        if (!isFinal) {
            errorsInARow = 0
            sawEmptySincePartial = false
            lastPartial = text
            currentInputConnection?.setComposingText(VoiceText.replacePunctuation(text), 1)
            return
        }

        // ---- 一輪辨識結束（final）----
        // 有些引擎的最終結果是空字串，這時改用最後一筆暫時結果，避免整句漏掉
        val sentence = if (text.isNotEmpty()) text else lastPartial
        lastPartial = ""
        sawEmptySincePartial = false
        if (sentence.isNotEmpty()) {
            errorsInARow = 0
            commitChunk(sentence)
        } else {
            errorsInARow++
        }
        continueOrGiveUp()
    }

    private fun handleError(error: Int) {
        if (!listening) return
        when (error) {
            SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> {
                // 引擎沒收到（完整的）內容就結束了：說到一半的先存起來，再重新聽
                if (lastPartial.isNotEmpty()) {
                    commitChunk(lastPartial)
                    lastPartial = ""
                    errorsInARow = 0
                } else {
                    errorsInARow++
                }
                sawEmptySincePartial = false
                continueOrGiveUp()
            }
            SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> {
                destroyRecognizer()
                scheduleRestart(500)
            }
            SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS ->
                stopListening("沒有麥克風權限，請開啟 App 允許")
            SpeechRecognizer.ERROR_NETWORK,
            SpeechRecognizer.ERROR_NETWORK_TIMEOUT,
            SpeechRecognizer.ERROR_SERVER ->
                stopListening("網路或辨識服務發生問題，請確認網路後再試")
            else -> {
                destroyRecognizer()
                errorsInARow++
                if (errorsInARow >= MAX_SILENT_ROUNDS) {
                    stopListening("辨識發生錯誤（代碼 $error），已停止")
                } else {
                    scheduleRestart(500)
                }
            }
        }
    }

    private fun continueOrGiveUp() {
        if (errorsInARow >= MAX_SILENT_ROUNDS) {
            stopListening("好一陣子沒有聽到聲音，已停止。點「說話」可再開始")
        } else {
            scheduleRestart()
        }
    }

    // =====================================================================
    // 把文字送進輸入框
    // =====================================================================

    /** 正式送出一段文字。單獨一句的「換行」「新段落」「刪掉上一句」會當成指令處理。 */
    private fun commitChunk(raw: String) {
        val ic = currentInputConnection ?: return
        when (raw.trim()) {
            "換行" -> {
                ic.commitText("\n", 1)
                rememberChunk(1)
            }
            "新段落" -> {
                ic.commitText("\n\n", 1)
                rememberChunk(2)
            }
            "刪掉上一句" -> {
                ic.commitText("", 1) // 先清掉輸入框裡「組字中」的指令文字
                undoLastChunk()
            }
            else -> {
                val punctuated = VoiceText.replacePunctuation(raw)
                var text = punctuated
                if (currentFormatMode != FormatMode.OFF) {
                    // 先清掉輸入框裡「組字中」的暫時文字，才能讀到真正在它前面的內容
                    ic.commitText("", 1)
                    val before = ic.getTextBeforeCursor(60, 0)?.toString() ?: ""
                    text = VoiceFormatter.format(punctuated, currentFormatMode, before)
                }
                ic.commitText(text, 1)
                if (text.isNotEmpty()) rememberChunk(text.length)
            }
        }
    }

    private fun rememberChunk(length: Int) {
        chunkLengths.add(length)
        if (chunkLengths.size > MAX_REMEMBERED_CHUNKS) chunkLengths.removeAt(0)
    }

    private fun undoLastChunk() {
        val ic = currentInputConnection ?: return
        if (chunkLengths.isEmpty()) {
            setStatus("沒有可以刪除的內容")
            return
        }
        val length = chunkLengths.removeAt(chunkLengths.size - 1)
        ic.deleteSurroundingText(length, 0)
    }

    /**
     * 按鍵（標點、空白、換行、刪除）操作前，先把說到一半的內容存起來並重新開始辨識。
     * 不這樣做的話，引擎接下來送來的結果還會包含已經存進去的那幾個字，造成重複。
     */
    private fun flushAndRestart() {
        if (lastPartial.isNotEmpty()) {
            commitChunk(lastPartial)
            lastPartial = ""
        }
        sawEmptySincePartial = false
        if (listening) {
            recognizer?.cancel()
            scheduleRestart(200)
        }
    }

    private fun typeSymbol(symbol: String) {
        flushAndRestart()
        currentInputConnection?.commitText(symbol, 1)
        rememberChunk(symbol.length)
    }

    private fun pressEnter() {
        flushAndRestart()
        val ic = currentInputConnection ?: return
        val options = currentInputEditorInfo?.imeOptions ?: 0
        val action = options and EditorInfo.IME_MASK_ACTION
        val noEnterAction = (options and EditorInfo.IME_FLAG_NO_ENTER_ACTION) != 0
        if (!noEnterAction &&
            action != EditorInfo.IME_ACTION_NONE &&
            action != EditorInfo.IME_ACTION_UNSPECIFIED
        ) {
            ic.performEditorAction(action) // 例如「搜尋」「傳送」「前往」
        } else {
            ic.commitText("\n", 1)
            rememberChunk(1)
        }
    }

    private fun deleteOne() {
        flushAndRestart()
        val ic = currentInputConnection ?: return
        val selected = ic.getSelectedText(0)
        if (!selected.isNullOrEmpty()) {
            ic.commitText("", 1)
        } else {
            ic.deleteSurroundingText(1, 0)
            // 手動刪掉一個字，「上一句」的長度也要跟著少一個字
            if (chunkLengths.isNotEmpty()) {
                val last = chunkLengths.size - 1
                if (chunkLengths[last] <= 1) chunkLengths.removeAt(last) else chunkLengths[last] = chunkLengths[last] - 1
            }
        }
    }

    private fun deleteLastSentence() {
        if (lastPartial.isNotEmpty()) {
            // 還在說話中：把目前這句丟掉，重新開始辨識
            lastPartial = ""
            sawEmptySincePartial = false
            currentInputConnection?.commitText("", 1)
            if (listening) {
                recognizer?.cancel()
                scheduleRestart(200)
            }
        } else {
            undoLastChunk()
        }
    }

    companion object {
        private const val STATUS_IDLE = "點「說話」開始語音輸入"
        private const val STATUS_PASSWORD = "密碼欄位不支援語音輸入"
        private const val MAX_SILENT_ROUNDS = 4        // 連續幾輪沒聽到內容就自動停止
        private const val MAX_REMEMBERED_CHUNKS = 50
        private const val KEY_FORMAT_SETTING = "format_setting"
        // 這些 App 的「多行輸入框」會當成信件內文
        private val MAIL_PACKAGES = setOf(
            "com.google.android.gm",
            "com.microsoft.office.outlook",
            "com.yahoo.mobile.client.android.mail",
            "ch.protonmail.android",
            "com.samsung.android.email.provider",
        )
    }
}
