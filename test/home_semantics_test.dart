import 'package:flutter/services.dart';
import 'package:flutter_application_1/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // 測試環境沒有原生語音引擎，讓 flutter_tts 的呼叫都直接成功
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_tts'),
          (call) async => 1,
        );
  });

  testWidgets('麥克風按鈕對讀屏是「開始聽寫」按鈕', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(
      tester.getSemantics(find.bySemanticsLabel('開始聽寫')),
      matchesSemantics(label: '開始聽寫', isButton: true, hasTapAction: true),
    );
    handle.dispose();
  });

  testWidgets('狀態列合成一句話給讀屏', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    expect(find.bySemanticsLabel('目前狀態：待機，共 0 字'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('目前沒有內容')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('清除與分享按鈕有名稱', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    // IconButton 的 tooltip 就是讀屏唸的按鈕名稱
    expect(
      tester.getSemantics(find.byTooltip('清除全部內容')),
      matchesSemantics(
        tooltip: '清除全部內容',
        isButton: true,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
    expect(find.byTooltip('輸出分享'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('提示訊息可以正常顯示，不會出現版面錯誤', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();

    // 內容是空的時候按清除，會出現「內容已為空」的提示
    await tester.tap(find.byTooltip('清除全部內容'));
    await tester.pump();
    expect(find.text('內容已為空'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('內容已為空'), findsNothing);
  });

  testWidgets('App 標題是中文', (tester) async {
    await tester.pumpWidget(const MyApp());
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.title, '視障語音輸入');
  });
}
