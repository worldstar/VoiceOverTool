// tts_service.dart
//
// 語音合成「平台轉接層」（Platform Adapter）
// 對應規格書：功能規格｜即時朗讀模組
//
// 統一參數：文字、語速、音量、語言（對應規格書「跨平台移植備註」）
// 並實作「句子完成即中斷插播」邏輯：新句子進來時，若上一句還在朗讀，
// 直接中斷改播新句，避免朗讀佇列越排越長、跟不上使用者說話速度。
//
// 需要的套件（加進 pubspec.yaml）：
//   flutter_tts: ^4.0.2

import 'package:flutter_tts/flutter_tts.dart';

class TtsService {
  final FlutterTts _tts = FlutterTts();
  bool _isSpeaking = false;

  TtsService() {
    _tts.setLanguage('zh-TW');
    _tts.setSpeechRate(0.5); // 0.0 ~ 1.0，語速可依規格書「音量控制」延伸做語速控制
    _tts.setVolume(1.0);
    _tts.setPitch(1.0);
    // 讓 speak() 的 Future 在「唸完」時才完成。
    // 聽寫時要等朗讀結束才重新打開麥克風，避免把 App 自己的聲音辨識成文字。
    _tts.awaitSpeakCompletion(true);

    _tts.setStartHandler(() {
      _isSpeaking = true;
    });
    _tts.setCompletionHandler(() {
      _isSpeaking = false;
    });
    _tts.setCancelHandler(() {
      _isSpeaking = false;
    });
  }

  bool get isSpeaking => _isSpeaking;

  /// 朗讀剛完成的句子。對應規格書「每完成一句立即朗讀」＋
  /// 「避免與螢幕報讀軟體衝突」：呼叫前務必先確認 TalkBack 未同時佔用語音通道
  /// （建議在畫面層偵測到 TalkBack 開啟時，改以較低音量或停用本模組朗讀）
  Future<void> speakSentence(String text) async {
    if (text.trim().isEmpty) return;
    if (_isSpeaking) {
      await _tts.stop(); // 中斷上一句，改播新句
    }
    await _tts.speak(text);
  }

  Future<void> setVolume(double volume) async {
    await _tts.setVolume(volume.clamp(0.0, 1.0));
  }

  Future<void> setLanguage(String languageCode) async {
    await _tts.setLanguage(languageCode);
  }

  Future<void> stop() async {
    await _tts.stop();
    _isSpeaking = false;
  }
}
