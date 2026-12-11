// edit_history.dart
//
// 核心邏輯層（平台無關）：文字內容的「復原」紀錄。
//
// 用法：每次要改動內容「之前」，先呼叫 record(目前內容)；
// 使用者說「復原」時呼叫 undo()，會拿回上一次改動前的內容。
//
// v1.0.0 的舊寫法用 list + index，索引差了一格：
// 第一次改動永遠無法復原，之後每次復原會一次退兩步。
// 改成單純的堆疊（stack）就不會有這個問題。

class EditHistory {
  EditHistory({this.maxEntries = 100});

  /// 最多保留幾步，避免長時間聽寫時記憶體一直長大
  final int maxEntries;

  final List<String> _stack = [];

  bool get canUndo => _stack.isNotEmpty;

  int get length => _stack.length;

  /// 在改動內容「之前」呼叫，記下改動前的內容
  void record(String before) {
    _stack.add(before);
    if (_stack.length > maxEntries) _stack.removeAt(0);
  }

  /// 回到上一次改動前的內容；沒有可復原的步驟時回傳 null
  String? undo() => _stack.isEmpty ? null : _stack.removeLast();

  void clear() => _stack.clear();
}
