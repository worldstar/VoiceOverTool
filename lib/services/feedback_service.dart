// feedback_service.dart
//
// 非語音的回饋：短音（earcon）＋ 震動。
//
// 視障使用者看不到「聆聽中」的綠色動畫，只能靠聲音或觸覺知道 App 的狀態。
// 每次都用語音說「開始聽寫」「已停止」太慢，也會被麥克風收進去，
// 所以開始／停止／成功／錯誤各用一個短音加震動表示，一聽就懂。
//
// 短音由 Android 原生的 ToneGenerator 播放（見 MainActivity.kt 的
// "app_feedback" channel），不需要額外的音效檔或套件。
// 其他平台沒有實作時只會震動，不會出錯。

import 'package:flutter/services.dart';

enum Earcon {
  /// 開始聽寫：短的高音
  start,

  /// 停止聽寫：兩聲短音
  stop,

  /// 指令成功（例如復原、刪除）：確認音
  success,

  /// 錯誤或做不到：低沉的提示音
  error,
}

class FeedbackService {
  static const MethodChannel _channel = MethodChannel('app_feedback');

  /// 播放短音並震動。不會丟出例外，回饋失敗不應影響主要功能。
  Future<void> play(Earcon earcon) async {
    await _vibrate(earcon);
    try {
      await _channel.invokeMethod<void>('playEarcon', {'type': earcon.name});
    } on MissingPluginException {
      // 非 Android 平台尚未實作短音，只有震動
    } on PlatformException {
      // 忽略
    }
  }

  Future<void> _vibrate(Earcon earcon) async {
    try {
      switch (earcon) {
        case Earcon.start:
          await HapticFeedback.mediumImpact();
          break;
        case Earcon.stop:
          await HapticFeedback.heavyImpact();
          break;
        case Earcon.success:
          await HapticFeedback.lightImpact();
          break;
        case Earcon.error:
          await HapticFeedback.vibrate();
          break;
      }
    } catch (_) {
      // 忽略
    }
  }
}
