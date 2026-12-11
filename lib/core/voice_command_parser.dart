// voice_command_parser.dart
//
// 核心邏輯層（Core Logic Layer）－ 平台無關
// 對應規格書：跨平台規格｜抽象化架構設計 → 核心邏輯層
//            功能規格｜標點符號指令、語音修正指令
//
// 這個檔案不依賴任何 Android/iOS/Flutter 平台 API，
// 純粹是「文字進、指令或文字出」的邏輯，未來要換到別的框架
// （例如原生 iOS Swift）時，這段邏輯可以直接照搬翻譯，不用重新設計。

enum CommandType {
  punctuationComma, // 逗號 ，
  punctuationPeriod, // 句號 。
  punctuationQuestion, // 問號 ？
  punctuationExclamation, // 驚嘆號 ！
  newLine, // 換行
  newParagraph, // 新段落
  deleteLastSentence, // 刪掉上一句
  deleteLastParagraph, // 刪掉最後一段
  deleteAll, // 全部刪除
  redoLast, // 重說一次
  undo, // 復原
  none, // 不是指令，當作一般文字處理
}

class ParsedCommand {
  final CommandType type;
  final String rawText;
  ParsedCommand(this.type, this.rawText);
}

class VoiceCommandParser {
  // 指令詞對照表，對應規格書「標點語音輸入」「語音修正指令」表格
  static const Map<String, CommandType> _commandMap = {
    '逗號': CommandType.punctuationComma,
    '逗點': CommandType.punctuationComma,
    '句號': CommandType.punctuationPeriod,
    '句點': CommandType.punctuationPeriod,
    '問號': CommandType.punctuationQuestion,
    '驚嘆號': CommandType.punctuationExclamation,
    '感嘆號': CommandType.punctuationExclamation,
    '換行': CommandType.newLine,
    '新段落': CommandType.newParagraph,
    '刪掉上一句': CommandType.deleteLastSentence,
    '刪掉最後一段': CommandType.deleteLastParagraph,
    '全部刪除': CommandType.deleteAll,
    '重說一次': CommandType.redoLast,
    '復原': CommandType.undo,
  };

  // 「句中標點」對照表：一口氣說「今天很好逗號我們去吃飯句號」時，
  // 把句子裡的標點詞換成符號。不想要某個詞被轉換，直接刪掉那一行即可。
  static const Map<String, String> _inlinePunctuation = {
    '驚嘆號': '！',
    '感嘆號': '！',
    '問號': '？',
    '句號': '。',
    '句點': '。',
    '逗號': '，',
    '逗點': '，',
    '頓號': '、',
    '分號': '；',
    '冒號': '：',
    '刪節號': '……',
    '省略號': '……',
  };

  /// 是否啟用句中標點轉換。如果發現一般講話裡常常誤觸發
  /// （例如剛好要講到「分號」這個詞），可以改成 false 關掉，
  /// 就會退回「只有單獨一句話才算標點指令」的舊行為。
  static const bool enableInlinePunctuation = true;

  /// 把句子中的標點詞換成符號，並去掉符號前後多餘的空白。
  /// 這個函式可以重複套用，結果不會變（符號本身不含標點詞）。
  static String replaceInlinePunctuation(String text) {
    if (!enableInlinePunctuation) return text;
    var result = text;
    _inlinePunctuation.forEach((word, symbol) {
      result = result.replaceAll(RegExp('\\s*$word\\s*'), symbol);
    });
    return result;
  }

  static const Map<CommandType, String> punctuationSymbols = {
    CommandType.punctuationComma: '，',
    CommandType.punctuationPeriod: '。',
    CommandType.punctuationQuestion: '？',
    CommandType.punctuationExclamation: '！',
  };

  /// 判斷一段辨識完成的文字是否為指令。
  /// 規格書要求「指令詞需與一般口語內容明顯區隔」，
  /// 這裡採用「整句完全等於指令詞」才判定為指令，
  /// 避免使用者講的一般句子裡剛好包含「句號」兩個字被誤判。
  static ParsedCommand parse(String finalizedText) {
    final trimmed = finalizedText.trim();
    if (_commandMap.containsKey(trimmed)) {
      return ParsedCommand(_commandMap[trimmed]!, trimmed);
    }
    return ParsedCommand(CommandType.none, trimmed);
  }

  static bool isPunctuation(CommandType type) =>
      punctuationSymbols.containsKey(type);

  static bool isCorrectionCommand(CommandType type) => const {
        CommandType.deleteLastSentence,
        CommandType.deleteLastParagraph,
        CommandType.deleteAll,
        CommandType.redoLast,
        CommandType.undo,
      }.contains(type);
}
