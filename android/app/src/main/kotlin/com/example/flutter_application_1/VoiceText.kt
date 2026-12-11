package com.example.flutter_application_1

/**
 * 語音鍵盤用的文字處理，邏輯和 Flutter 端的 voice_command_parser.dart 一致。
 *
 * 這個檔案刻意不依賴任何 Android 類別，方便單獨測試。
 */
object VoiceText {

    // 句中標點對照表。不想要某個詞被轉換，刪掉對應那一行即可。
    private val inlinePunctuation = linkedMapOf(
        "驚嘆號" to "！",
        "感嘆號" to "！",
        "問號" to "？",
        "句號" to "。",
        "句點" to "。",
        "逗號" to "，",
        "逗點" to "，",
        "頓號" to "、",
        "分號" to "；",
        "冒號" to "：",
        "刪節號" to "……",
        "省略號" to "……",
    )

    private val punctuationRules: List<Pair<Regex, String>> =
        inlinePunctuation.map { (word, symbol) ->
            Regex("\\s*" + Regex.escape(word) + "\\s*") to Regex.escapeReplacement(symbol)
        }

    /** 把句子裡的標點詞換成符號，並去掉符號前後多餘的空白。重複套用結果不變。 */
    fun replacePunctuation(text: String): String {
        var result = text
        for ((rule, symbol) in punctuationRules) {
            result = rule.replace(result, symbol)
        }
        return result
    }

    /**
     * 判斷新收到的文字，是不是「引擎中途重新開始的新一句」，而不是前一筆的延續。
     *
     * 部分手機的辨識引擎在停頓後再開口時，不會先送出最終結果，而是先送幾筆空字串，
     * 再從頭給新的文字（例如「陪我」→ 空 → 空 →「去吃」）。
     * 如果不先把前一句存起來，新的文字就會把它蓋掉。
     *
     * @param sawEmptySincePartial 前一筆有內容的結果之後，是否又收到過空字串
     */
    fun isNewUtterance(previous: String, next: String, sawEmptySincePartial: Boolean): Boolean {
        if (next.startsWith(previous)) return false // 越講越長，是同一句的延續
        if (sawEmptySincePartial) return true // 中間出現過重置訊號，而且內容對不上
        // 沒有空字串訊號時的備用判斷：文字突然縮短很多
        return previous.length >= 3 && next.length < previous.length * 0.6
    }
}
