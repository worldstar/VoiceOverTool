package com.example.flutter_application_1

/**
 * 自動排版，規則和 Flutter 端 lib/core/voice_formatter.dart 完全相同，
 * 兩邊用同一份測試資料 test/format_cases.tsv 驗證。
 * 刻意不依賴任何 Android 類別，方便單獨測試。
 */
enum class FormatMode { OFF, GENERAL, EMAIL_BODY, EMAIL_SUBJECT }

object VoiceFormatter {
    private const val ENDERS = "。！？，、；：…….!?,;:)）」』\"”'"
    private const val NUMBERS = "一二三四五六七八九"

    private val filler = Regex("[嗯呃]+[，,、]?\\s*")
    private val cjkGap = Regex("([\\u4e00-\\u9fff，。！？、；：]) +(?=[\\u4e00-\\u9fff，。！？、；：])")
    private val multiSpace = Regex("[ \\t]{2,}")
    private val cjkThenLatin = Regex("([\\u4e00-\\u9fff])([A-Za-z0-9])")
    private val latinThenCjk = Regex("([A-Za-z0-9])([\\u4e00-\\u9fff])")
    private val hasCjk = Regex("[\\u4e00-\\u9fff]")
    private val listMark = Regex(
        "第([一二三四五六七八九])(?![次個名章節天期條年季週周位屆組版代級層])[點項步]?[，、：:\\s]*"
    )
    private val greeting = Regex(
        "^(?:親愛的.{1,8}|.{0,8}(?:您好|你好|大家好)|(?:Hi|Dear|Hello) [A-Za-z .]{1,20})$"
    )
    private val trailPunct = Regex("[。，、；：.,;！!]+$")
    private val subjectTrail = Regex("[。，、；：.,;]+$")
    private val itemTrail = Regex("[，。、；,.;]+$")
    private val commaTrail = Regex("[,，]+$")

    private val closings = setOf(
        "此致", "敬上", "順頌時祺", "順頌商祺", "祝商祺", "祝好",
        "best regards", "regards", "sincerely", "best"
    )

    fun format(input: String, mode: FormatMode = FormatMode.GENERAL, before: String = ""): String {
        if (mode == FormatMode.OFF) return input

        var t = filler.replace(input.trim(), "").trim()
        if (t.isEmpty()) return ""

        t = cjkGap.replace(t) { it.groupValues[1] }
        t = multiSpace.replace(t, " ")
        t = cjkThenLatin.replace(t) { "${it.groupValues[1]} ${it.groupValues[2]}" }
        t = latinThenCjk.replace(t) { "${it.groupValues[1]} ${it.groupValues[2]}" }

        if (mode == FormatMode.EMAIL_SUBJECT) {
            t = subjectTrail.replace(t, "")
            return boundary(before, t)
        }

        formatList(t, before)?.let { return it }

        if (mode == FormatMode.EMAIL_BODY) {
            val bare = trailPunct.replace(t, "")
            if (before.trim().isEmpty() && greeting.matches(bare)) {
                return bare + (if (hasCjk.containsMatchIn(bare)) "，" else ",") + "\n\n"
            }
            if (closings.contains(bare.lowercase())) {
                return blank(before) + bare + (if (hasCjk.containsMatchIn(bare)) "" else ",") + "\n"
            }
            if (bare.length <= 10 && previousLineIsClosing(before)) {
                return bare // 簽名
            }
        }

        if (!ENDERS.contains(t[t.length - 1])) {
            t += if (t.endsWith("嗎")) "？" else if (hasCjk.containsMatchIn(t)) "。" else "."
        }
        return boundary(before, t)
    }

    private fun formatList(t: String, before: String): String? {
        val marks = listMark.findAll(t).toList()
        if (marks.size < 2) return null
        for (i in marks.indices) {
            if (NUMBERS.indexOf(marks[i].groupValues[1]) + 1 != i + 1) return null
        }
        var lead = t.substring(0, marks.first().range.first).trim()
        val lines = ArrayList<String>()
        for (i in marks.indices) {
            val start = marks[i].range.last + 1
            val end = if (i + 1 < marks.size) marks[i + 1].range.first else t.length
            val item = itemTrail.replace(t.substring(start, end).trim(), "")
            if (item.isEmpty()) return null
            lines.add("${i + 1}. $item")
        }
        val body = lines.joinToString("\n")
        if (lead.isNotEmpty()) {
            lead = commaTrail.replace(lead, "")
            if (lead.isEmpty()) return null
            if (!"：:。！？".contains(lead[lead.length - 1])) lead += "："
            return "$lead\n$body"
        }
        val prefix = if (before.isEmpty() || before.endsWith("\n")) "" else "\n"
        return prefix + body
    }

    private fun previousLineIsClosing(before: String): Boolean {
        val trimmed = before.trimEnd()
        if (trimmed.isEmpty()) return false
        val lastLine = commaTrail.replace(trimmed.split("\n").last(), "")
        return closings.contains(lastLine.trim().lowercase())
    }

    private fun blank(before: String): String = when {
        before.isEmpty() || before.endsWith("\n\n") -> ""
        before.endsWith("\n") -> "\n"
        else -> "\n\n"
    }

    private fun isCjk(c: Char) = c.code in 0x4e00..0x9fff
    private fun isLatin(c: Char) = c in 'A'..'Z' || c in 'a'..'z' || c in '0'..'9'

    private fun boundary(before: String, t: String): String {
        if (before.isEmpty() || t.isEmpty()) return t
        val a = before.last()
        val b = t[0]
        return if ((isCjk(a) && isLatin(b)) || (isLatin(a) && isCjk(b))) " $t" else t
    }
}
