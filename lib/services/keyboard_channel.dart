import 'package:flutter/services.dart';

/// 和 Android 原生端（MainActivity.kt）溝通，查詢「語音輸入法」的啟用狀態，
/// 並開啟系統的輸入法設定頁。只有 Android 有這個功能，其他平台一律回傳 false。
class KeyboardChannel {
  static const MethodChannel _channel = MethodChannel('voice_keyboard');

  /// 是否已在系統設定裡啟用「語音輸入法」
  static Future<bool> isEnabled() => _askBool('isEnabled');

  /// 目前使用的輸入法是不是「語音輸入法」
  static Future<bool> isSelected() => _askBool('isSelected');

  /// 開啟系統的「輸入法」設定頁，讓使用者打開「語音輸入法」的開關
  static Future<void> openInputMethodSettings() => _call('openSettings');

  /// 跳出系統的「選擇輸入法」視窗
  static Future<void> showInputMethodPicker() => _call('showPicker');

  static Future<bool> _askBool(String method) async {
    try {
      return (await _channel.invokeMethod<bool>(method)) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> _call(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } on MissingPluginException {
      // 非 Android 平台沒有這個功能，忽略
    } on PlatformException {
      // 忽略，呼叫端會再用 isEnabled / isSelected 重新確認狀態
    }
  }
}
