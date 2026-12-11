// speech_recognition_service.dart（除錯強化版）
//
// 跟原本版本的差別：
// 1. 加入 debugPrint，方便在 `flutter run` 的終端機／logcat 看到
//    每個環節實際發生了什麼
// 2. initialize() 時會列出裝置支援的語言清單，並自動找出最接近的
//    中文語言代碼，不再寫死 'zh_TW'（這常常是「有聆聽中但沒文字」的元兇）
//
// 用法不變，介面（initialize / startListening / stopListening）都一樣，
// 可以直接覆蓋掉原本的檔案。

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

class RecognitionResult {
  final String text;
  final bool isFinal;
  final double confidence;
  final String localeId;

  RecognitionResult({
    required this.text,
    required this.isFinal,
    required this.confidence,
    required this.localeId,
  });
}

enum RecognitionStatus { idle, listening, notAvailable, error }

class SpeechRecognitionService {
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isInitialized = false;
  String? _resolvedLocaleId;

  Future<bool> initialize({
    void Function(RecognitionStatus status)? onStatusChange,
    void Function(String errorMsg)? onError,
  }) async {
    _isInitialized = await _speech.initialize(
      onStatus: (status) {
        debugPrint('[SpeechService] onStatus: $status');
        switch (status) {
          case 'listening':
            onStatusChange?.call(RecognitionStatus.listening);
            break;
          case 'notListening':
          case 'done':
            onStatusChange?.call(RecognitionStatus.idle);
            break;
          default:
            break;
        }
      },
      onError: (error) {
        // 這裡印出完整錯誤內容，包含 permanent（是否為永久性錯誤）
        debugPrint(
          '[SpeechService] onError: ${error.errorMsg}, permanent=${error.permanent}',
        );
        onError?.call(error.errorMsg);
        onStatusChange?.call(RecognitionStatus.error);
      },
    );

    debugPrint('[SpeechService] initialize() 結果: $_isInitialized');

    if (!_isInitialized) {
      onStatusChange?.call(RecognitionStatus.notAvailable);
      return false;
    }

    // 列出裝置支援的語言清單，並找出最接近中文（台灣）的代碼
    final locales = await _speech.locales();
    debugPrint(
      '[SpeechService] 裝置支援的語言清單：${locales.map((l) => l.localeId).join(", ")}',
    );

    _resolvedLocaleId = _findBestChineseLocale(locales);
    debugPrint('[SpeechService] 選用的語言代碼：$_resolvedLocaleId');

    return true;
  }

  /// 從裝置支援的語言清單裡找出最合適的中文代碼。
  /// 優先順序：zh_TW / zh-TW → 任何 zh 開頭 → 裝置預設語言 → null（讓套件自己決定）
  String? _findBestChineseLocale(List<stt.LocaleName> locales) {
    for (final l in locales) {
      final id = l.localeId.toLowerCase();
      if (id == 'zh_tw' || id == 'zh-tw') return l.localeId;
    }
    for (final l in locales) {
      if (l.localeId.toLowerCase().startsWith('zh')) return l.localeId;
    }
    // 找不到中文，回傳 null，交給套件用系統預設語言
    return null;
  }

  bool get isListening => _speech.isListening;
  bool get isAvailable => _isInitialized;
  String? get resolvedLocaleId => _resolvedLocaleId;

  Future<void> startListening({
    required void Function(RecognitionResult result) onResult,
    String? localeId, // 不傳的話，用 initialize() 時自動偵測到的語言
    // 以下兩個是準確度調校的關鍵：
    // pauseFor：講話中間停頓多久才視為「講完了」。中文講話常常中間會
    //          停頓思考，設太短（預設約 3 秒甚至更短）很容易把句子攔腰切斷。
    // listenFor：整段聆聽最長可以持續多久，避免長句子講到一半被系統中斷。
    Duration pauseFor = const Duration(seconds: 6),
    Duration listenFor = const Duration(seconds: 120),
    // onDevice: false 會優先使用雲端辨識引擎（Google／Apple 的伺服器端模型），
    // 在有網路的情況下，準確度通常明顯優於手機本機的離線引擎。
    // 如果需要在完全沒有網路的環境使用，可以把這個改成 true。
    bool onDevice = false,
  }) async {
    if (!_isInitialized) {
      throw StateError('SpeechRecognitionService 尚未初始化，請先呼叫 initialize()');
    }
    final effectiveLocale = localeId ?? _resolvedLocaleId;
    debugPrint(
      '[SpeechService] startListening，使用語言代碼：$effectiveLocale，'
      'pauseFor=$pauseFor，listenFor=$listenFor，onDevice=$onDevice',
    );

    await _speech.listen(
      onResult: (result) {
        debugPrint(
          '[SpeechService] onResult: "${result.recognizedWords}" '
          'final=${result.finalResult} confidence=${result.confidence}',
        );
        onResult(RecognitionResult(
          text: result.recognizedWords,
          isFinal: result.finalResult,
          confidence: result.confidence,
          localeId: effectiveLocale ?? 'unknown',
        ));
      },
      localeId: effectiveLocale,
      listenMode: stt.ListenMode.dictation,
      partialResults: true,
      cancelOnError: false,
      pauseFor: pauseFor,
      listenFor: listenFor,
      onDevice: onDevice,
    );
  }

  Future<void> stopListening() async {
    debugPrint('[SpeechService] stopListening()');
    await _speech.stop();
  }

  Future<void> cancel() async {
    await _speech.cancel();
  }
}
