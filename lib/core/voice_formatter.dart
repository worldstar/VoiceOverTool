/// 自動排版：把語音辨識出來的一句話，整理成比較像「打出來」的文字。
///
/// 規則（全部是固定規則，不需要網路，也不會上傳任何內容）：
///  1. 去掉口頭禪：嗯、呃。
///  2. 去掉中文字之間多餘的空白（辨識引擎有時會亂加）。
///  3. 中文和英文、數字之間補一個空白：「我用Gmail寄3封」→「我用 Gmail 寄 3 封」。
///  4. 句尾沒有標點時補上：中文補「。」，結尾是「嗎」補「？」，純英文補「.」。
///  5. 條列：說「第一 … 第二 … 第三 …」會變成「1. … 2. … 3. …」每項一行。
///  6. 信件內文：開頭的問候（「王經理您好」「Hi Tom」）後面加逗號並空一行；
///     「此致」「敬上」「Best regards」等結尾語前面空一行；結尾語下一行的簽名不加句號。
///  7. 信件主旨：不加句尾標點、不換行、不做條列。
///
/// Kotlin 版（android/.../VoiceFormatter.kt）規則完全相同，
/// 兩邊用同一份測試資料 test/format_cases.tsv 驗證。
enum FormatMode {
  off, // 不排版，原樣輸出
  general, // 一般文字
  emailBody, // 信件內文
  emailSubject, // 信件主旨
}

class VoiceFormatter {
  static const String _enders = '。！？，、；：…….!?,;:)）」』"”\'';
  static const String _numbers = '一二三四五六七八九';

  static final RegExp _filler = RegExp(r'[嗯呃]+[，,、]?\s*');
  static final RegExp _cjkGap = RegExp(
      r'([一-鿿，。！？、；：]) +(?=[一-鿿，。！？、；：])');
  static final RegExp _multiSpace = RegExp(r'[ \t]{2,}');
  static final RegExp _cjkThenLatin = RegExp(r'([一-鿿])([A-Za-z0-9])');
  static final RegExp _latinThenCjk = RegExp(r'([A-Za-z0-9])([一-鿿])');
  static final RegExp _hasCjk = RegExp(r'[一-鿿]');
  static final RegExp _listMark = RegExp(
      r'第([一二三四五六七八九])(?![次個名章節天期條年季週周位屆組版代級層])[點項步]?[，、：:\s]*');
  static final RegExp _greeting = RegExp(
      r'^(?:親愛的.{1,8}|.{0,8}(?:您好|你好|大家好)|(?:Hi|Dear|Hello) [A-Za-z .]{1,20})$');
  static final RegExp _trailPunct = RegExp(r'[。，、；：.,;！!]+$');
  static final RegExp _subjectTrail = RegExp(r'[。，、；：.,;]+$');
  static final RegExp _itemTrail = RegExp(r'[，。、；,.;]+$');
  static final RegExp _commaTrail = RegExp(r'[,，]+$');

  static const Set<String> _closings = {
    '此致', '敬上', '順頌時祺', '順頌商祺', '祝商祺', '祝好',
    'best regards', 'regards', 'sincerely', 'best',
  };

  /// [input] 是剛辨識出來的一句話（標點詞已換成符號）。
  /// [before] 是輸入框裡這句話前面已經有的文字，用來判斷要不要換行、補空白。
  /// 回傳「要接在 [before] 後面的文字」。
  static String format(
    String input, {
    FormatMode mode = FormatMode.general,
    String before = '',
  }) {
    if (mode == FormatMode.off) return input;

    var t = input.trim().replaceAll(_filler, '').trim();
    if (t.isEmpty) return '';

    t = t.replaceAllMapped(_cjkGap, (m) => m.group(1)!);
    t = t.replaceAll(_multiSpace, ' ');
    t = t.replaceAllMapped(_cjkThenLatin, (m) => '${m.group(1)} ${m.group(2)}');
    t = t.replaceAllMapped(_latinThenCjk, (m) => '${m.group(1)} ${m.group(2)}');

    if (mode == FormatMode.emailSubject) {
      t = t.replaceAll(_subjectTrail, '');
      return _boundary(before, t);
    }

    final list = _formatList(t, before);
    if (list != null) return list;

    if (mode == FormatMode.emailBody) {
      final bare = t.replaceAll(_trailPunct, '');
      if (before.trim().isEmpty && _greeting.hasMatch(bare)) {
        return bare + (_hasCjk.hasMatch(bare) ? '，' : ',') + '\n\n';
      }
      if (_closings.contains(bare.toLowerCase())) {
        return _blank(before) +
            bare +
            (_hasCjk.hasMatch(bare) ? '' : ',') +
            '\n';
      }
      if (bare.length <= 10 && _previousLineIsClosing(before)) {
        return bare; // 簽名
      }
    }

    if (!_enders.contains(t[t.length - 1])) {
      if (t.endsWith('嗎')) {
        t += '？';
      } else {
        t += _hasCjk.hasMatch(t) ? '。' : '.';
      }
    }
    return _boundary(before, t);
  }

  static String? _formatList(String t, String before) {
    final marks = _listMark.allMatches(t).toList();
    if (marks.length < 2) return null;
    for (var i = 0; i < marks.length; i++) {
      if (_numbers.indexOf(marks[i].group(1)!) + 1 != i + 1) return null;
    }
    var lead = t.substring(0, marks.first.start).trim();
    final lines = <String>[];
    for (var i = 0; i < marks.length; i++) {
      final end = i + 1 < marks.length ? marks[i + 1].start : t.length;
      final item = t.substring(marks[i].end, end).trim().replaceAll(_itemTrail, '');
      if (item.isEmpty) return null;
      lines.add('${i + 1}. $item');
    }
    final body = lines.join('\n');
    if (lead.isNotEmpty) {
      lead = lead.replaceAll(_commaTrail, '');
      if (lead.isEmpty) return null;
      if (!'：:。！？'.contains(lead[lead.length - 1])) lead += '：';
      return '$lead\n$body';
    }
    final prefix = (before.isEmpty || before.endsWith('\n')) ? '' : '\n';
    return prefix + body;
  }

  static bool _previousLineIsClosing(String before) {
    final trimmed = before.trimRight();
    if (trimmed.isEmpty) return false;
    final lastLine = trimmed.split('\n').last.replaceAll(_commaTrail, '');
    return _closings.contains(lastLine.trim().toLowerCase());
  }

  static String _blank(String before) {
    if (before.isEmpty || before.endsWith('\n\n')) return '';
    if (before.endsWith('\n')) return '\n';
    return '\n\n';
  }

  static bool _isCjk(String c) =>
      c.codeUnitAt(0) >= 0x4e00 && c.codeUnitAt(0) <= 0x9fff;
  static bool _isLatin(String c) => RegExp(r'[A-Za-z0-9]').hasMatch(c);

  static String _boundary(String before, String t) {
    if (before.isEmpty || t.isEmpty) return t;
    final a = before[before.length - 1];
    final b = t[0];
    if ((_isCjk(a) && _isLatin(b)) || (_isLatin(a) && _isCjk(b))) return ' $t';
    return t;
  }
}
