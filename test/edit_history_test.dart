import 'package:flutter_application_1/core/edit_history.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('第一次改動就可以復原', () {
    final h = EditHistory();
    var text = '';
    h.record(text);
    text = '你好';
    expect(h.canUndo, isTrue);
    text = h.undo()!;
    expect(text, '');
    expect(h.canUndo, isFalse);
  });

  test('每次復原只退一步', () {
    final h = EditHistory();
    var text = '';
    for (final piece in ['一', '二', '三']) {
      h.record(text);
      text += piece;
    }
    expect(text, '一二三');
    text = h.undo()!;
    expect(text, '一二');
    text = h.undo()!;
    expect(text, '一');
    text = h.undo()!;
    expect(text, '');
    expect(h.undo(), isNull);
  });

  test('清空之後可以復原', () {
    final h = EditHistory();
    var text = '重要的內容';
    h.record(text);
    text = '';
    expect(h.undo(), '重要的內容');
  });

  test('超過上限時丟掉最舊的紀錄', () {
    final h = EditHistory(maxEntries: 2);
    h.record('a');
    h.record('b');
    h.record('c');
    expect(h.length, 2);
    expect(h.undo(), 'c');
    expect(h.undo(), 'b');
    expect(h.undo(), isNull);
  });
}
