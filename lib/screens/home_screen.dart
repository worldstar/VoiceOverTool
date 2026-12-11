// home_screen.dart
//
// 主畫面 Demo，對應規格書「SDD 元件規格｜元件 1 主畫面」
// 這是一個可直接執行的最小範例，示範三個 Service／Core 檔案怎麼串起來：
//   speech_recognition_service.dart（語音輸入）
//   tts_service.dart（即時朗讀）
//   voice_command_parser.dart（標點／修正指令解析）
//
// 尚未實作：清空確認對話框動畫、輸出分享選單（規格書元件 5、6），
// 這兩塊是標準 Flutter showDialog／showModalBottomSheet，
// 可以之後再補，不影響語音核心邏輯。

import 'package:flutter/material.dart';
import '../services/speech_recognition_service.dart';
import '../services/tts_service.dart';
import '../core/voice_command_parser.dart';

enum AppStatus { idle, listening, speaking }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final SpeechRecognitionService _speechService = SpeechRecognitionService();
  final TtsService _ttsService = TtsService();

  String _fullText = '';
  String _partialText = '';
  AppStatus _status = AppStatus.idle;
  String? _lastToastMessage;

  // MVP 僅支援單一層復原，對應規格書「復原：MVP 僅支援單一層復原」
  String? _undoSnapshot;

  @override
  void initState() {
    super.initState();
    _initSpeech();
  }

  Future<void> _initSpeech() async {
    final available = await _speechService.initialize(
      onStatusChange: (status) {
        if (status == RecognitionStatus.idle && mounted) {
          setState(() => _status = AppStatus.idle);
        }
      },
      onError: (msg) {
        _showToast('語音辨識發生錯誤，請再試一次');
      },
    );
    if (!available && mounted) {
      _showToast('此裝置不支援語音辨識，或尚未授權麥克風權限');
    }
  }

  void _toggleListening() async {
    if (_status == AppStatus.listening) {
      await _speechService.stopListening();
      setState(() => _status = AppStatus.idle);
      return;
    }

    setState(() => _status = AppStatus.listening);
    await _speechService.startListening(
      onResult: (result) {
        if (!result.isFinal) {
          setState(() => _partialText = result.text);
          return;
        }
        _handleFinalizedSentence(result.text);
      },
    );
  }

  /// 每完成一句就進這裡：先判斷是不是指令，
  /// 是指令就執行指令；不是就當一般文字加進內容，並立即朗讀。
  void _handleFinalizedSentence(String text) {
    final command = VoiceCommandParser.parse(text);

    if (VoiceCommandParser.isPunctuation(command.type)) {
      _saveUndoSnapshot();
      final symbol = VoiceCommandParser.punctuationSymbols[command.type]!;
      setState(() {
        _fullText += symbol;
        _partialText = '';
      });
      return;
    }

    switch (command.type) {
      case CommandType.newLine:
        _saveUndoSnapshot();
        setState(() {
          _fullText += '\n';
          _partialText = '';
        });
        return;
      case CommandType.newParagraph:
        _saveUndoSnapshot();
        setState(() {
          _fullText += '\n\n';
          _partialText = '';
        });
        return;
      case CommandType.deleteLastSentence:
        _saveUndoSnapshot();
        _deleteLastSentence();
        _showToast('已刪除上一句');
        return;
      case CommandType.deleteLastParagraph:
        _saveUndoSnapshot();
        _deleteLastParagraph();
        _showToast('已刪除最後一段');
        return;
      case CommandType.deleteAll:
        _saveUndoSnapshot();
        setState(() => _fullText = '');
        _showToast('已清空內容');
        return;
      case CommandType.redoLast:
        _showToast('請重新說一次上一句內容');
        return;
      case CommandType.undo:
        _undo();
        return;
      case CommandType.none:
        // 一般文字：加入內容並立即朗讀該句（規格書「即時朗讀模組」）
        _saveUndoSnapshot();
        setState(() {
          _fullText += text;
          _partialText = '';
          _status = AppStatus.speaking;
        });
        _ttsService.speakSentence(text).then((_) {
          if (mounted) setState(() => _status = AppStatus.idle);
        });
        return;
      default:
        return;
    }
  }

  void _saveUndoSnapshot() {
    _undoSnapshot = _fullText;
  }

  void _undo() {
    if (_undoSnapshot != null) {
      setState(() => _fullText = _undoSnapshot!);
      _showToast('已復原');
    } else {
      _showToast('沒有可復原的內容');
    }
  }

  void _deleteLastSentence() {
    final sentences = _fullText.split(RegExp(r'(?<=[。！？\n])'));
    sentences.removeWhere((s) => s.isEmpty);
    if (sentences.isNotEmpty) sentences.removeLast();
    setState(() => _fullText = sentences.join());
  }

  void _deleteLastParagraph() {
    final paragraphs = _fullText.split('\n\n');
    if (paragraphs.isNotEmpty) paragraphs.removeLast();
    setState(() => _fullText = paragraphs.join('\n\n'));
  }

  void _confirmClearAll() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空內容'),
        content: const Text('這個動作無法復原，確定要清空所有已輸入的文字嗎？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              _saveUndoSnapshot();
              setState(() => _fullText = '');
              Navigator.pop(ctx);
              _showToast('已清空');
            },
            child: const Text('確定清空'),
          ),
        ],
      ),
    );
  }

  void _showToast(String message) {
    setState(() => _lastToastMessage = message);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(milliseconds: 1500)),
    );
  }

  String _statusLabel() {
    switch (_status) {
      case AppStatus.listening:
        return '聆聽中…';
      case AppStatus.speaking:
        return '朗讀中…';
      case AppStatus.idle:
        return '待機';
    }
  }

  @override
  void dispose() {
    _speechService.stopListening();
    _ttsService.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // 狀態列
            Container(
              height: 44,
              alignment: Alignment.center,
              child: Text(
                _statusLabel(),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                semanticsLabel: '目前狀態：${_statusLabel()}',
              ),
            ),
            // 文字顯示區，佔螢幕 70%
            Container(
              height: screenHeight * 0.7,
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF4F7FE),
                borderRadius: BorderRadius.circular(12),
              ),
              child: SingleChildScrollView(
                child: Text(
                  _fullText + _partialText,
                  style: const TextStyle(fontSize: 24, height: 1.5, color: Color(0xFF1B1F3B)),
                ),
              ),
            ),
            const Spacer(),
            // 操作列：清除 / 麥克風 / 輸出
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _actionButton(
                    icon: Icons.delete_outline,
                    label: '清除',
                    size: 56,
                    onTap: _confirmClearAll,
                  ),
                  GestureDetector(
                    onTap: _toggleListening,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 400),
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _status == AppStatus.listening
                            ? Colors.green
                            : const Color(0xFF1E2761),
                      ),
                      child: Icon(
                        _status == AppStatus.listening ? Icons.mic : Icons.mic_none,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                  ),
                  _actionButton(
                    icon: Icons.ios_share,
                    label: '輸出',
                    size: 56,
                    onTap: () {
                      // TODO: 接規格書元件 5「輸出／分享選單」
                      // 可用 Share 套件（share_plus）呼叫系統分享
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required double size,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Semantics(
        label: label,
        button: true,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFFCADCFC),
          ),
          child: Icon(icon, color: const Color(0xFF1E2761)),
        ),
      ),
    );
  }
}
