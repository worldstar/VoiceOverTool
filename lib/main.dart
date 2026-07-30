import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '視障語音輸入',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.green,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        textTheme: const TextTheme(
          bodyLarge: TextStyle(fontSize: 20, color: Colors.black),
          bodyMedium: TextStyle(fontSize: 18, color: Colors.black),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

// ============================================================
// 元件 1｜主畫面（Home Screen）
// ============================================================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  // ---------- 狀態變數 ----------
  String _displayText = '';
  AppStatus _currentStatus = AppStatus.idle;
  bool _isListening = false;
  bool _isSpeaking = false; // 朗讀中

  // 動畫控制器（麥克風脈動）
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  // Toast 相關
  String _toastMessage = '';
  bool _showToast = false;

  // 標點閃爍控制（元件 4）
  String _lastPunctuation = '';
  bool _showPunctuationHighlight = false;

  // 歷史紀錄（復原用）
  List<String> _history = [];
  int _historyIndex = -1;

  // ---------- 初始化 ----------
  @override
  void initState() {
    super.initState();

    // 脈動動畫：1.5 秒週期 scale 1.0 → 1.15 → 1.0
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _pulseController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _pulseController.reverse();
      } else if (status == AnimationStatus.dismissed) {
        _pulseController.forward();
      }
    });
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  // ---------- 核心功能函式 ----------
  // 模擬語音輸入（實際用 speech_to_text 套件取代）
  void _startListening() {
    setState(() {
      _isListening = true;
      _currentStatus = AppStatus.listening;
      _pulseController.forward();
    });
    // 實際語音辨識會在這裡啟動
    // 模擬：2 秒後自動輸入一段文字
    Future.delayed(const Duration(seconds: 2), () {
      _appendText('這是一段模擬的語音輸入文字。');
      _stopListening();
    });
  }

  void _stopListening() {
    setState(() {
      _isListening = false;
      _currentStatus = AppStatus.idle;
      _pulseController.stop();
      _pulseController.reset();
    });
  }

  // 附加文字（實際由語音辨識回傳）
  void _appendText(String text) {
    setState(() {
      // 儲存歷史（復原用）
      _history.add(_displayText);
      _historyIndex = _history.length - 1;

      _displayText += text;
      _speakText(text); // 朗讀確認
    });
  }

  // 插入標點（元件 4）
  void _insertPunctuation(String punctuation) {
    setState(() {
      _history.add(_displayText);
      _historyIndex = _history.length - 1;

      _displayText += punctuation;
      _lastPunctuation = punctuation;
      _showPunctuationHighlight = true;

      // 閃爍 300ms 後消失
      Future.delayed(const Duration(milliseconds: 300), () {
        if (mounted) {
          setState(() {
            _showPunctuationHighlight = false;
          });
        }
      });

      // 朗讀標點名稱
      _speakText(punctuation);
    });
  }

  // ---------- 修正指令（元件 3） ----------
  void _deleteLastSentence() {
    if (_displayText.isEmpty) {
      _showToastMessage('沒有可刪除的內容', isSuccess: false);
      return;
    }

    // 找最後一個句號、問號、驚嘆號或換行作為句子邊界
    final punctuationRegex = RegExp(r'[。？！\n]');
    final matches = punctuationRegex.allMatches(_displayText);
    if (matches.isEmpty) {
      // 沒有標點，刪除整段
      setState(() {
        _history.add(_displayText);
        _historyIndex = _history.length - 1;
        _displayText = '';
      });
      _showToastMessage('已刪除全部內容', isSuccess: true);
      return;
    }

    // 取最後一個標點的位置
    final lastMatch = matches.last;
    final startIndex = lastMatch.start + 1;
    final deleted = _displayText.substring(startIndex);

    setState(() {
      _history.add(_displayText);
      _historyIndex = _history.length - 1;
      _displayText = _displayText.substring(0, startIndex);
    });
    _showToastMessage('已刪除上一句：$deleted', isSuccess: true);
  }

  void _deleteLastParagraph() {
    if (_displayText.isEmpty) {
      _showToastMessage('沒有可刪除的內容', isSuccess: false);
      return;
    }

    final lastNewline = _displayText.lastIndexOf('\n');
    if (lastNewline == -1) {
      // 沒有換行，刪除全部
      setState(() {
        _history.add(_displayText);
        _historyIndex = _history.length - 1;
        _displayText = '';
      });
      _showToastMessage('已刪除全部內容', isSuccess: true);
      return;
    }

    final deleted = _displayText.substring(lastNewline + 1);
    setState(() {
      _history.add(_displayText);
      _historyIndex = _history.length - 1;
      _displayText = _displayText.substring(0, lastNewline + 1);
    });
    _showToastMessage('已刪除最後一段：$deleted', isSuccess: true);
  }

  void _clearAll() {
    if (_displayText.isEmpty) {
      _showToastMessage('內容已為空', isSuccess: false);
      return;
    }
    // 彈出確認對話框（元件 6）
    _showClearDialog();
  }

  void _undo() {
    if (_historyIndex <= 0) {
      _showToastMessage('沒有可以復原的步驟', isSuccess: false);
      return;
    }
    setState(() {
      _historyIndex--;
      _displayText = _history[_historyIndex];
    });
    _showToastMessage('已復原', isSuccess: true);
  }

  // ---------- 語音朗讀（模擬，實際用 flutter_tts） ----------
  void _speakText(String text) {
    // 實際使用 flutter_tts 套件
    // 此處僅模擬
    setState(() {
      _currentStatus = AppStatus.speaking;
    });
    Future.delayed(Duration(milliseconds: text.length * 50), () {
      if (mounted) {
        setState(() {
          _currentStatus = AppStatus.idle;
        });
      }
    });
  }

  // ---------- Toast（元件 3） ----------
  void _showToastMessage(String message, {bool isSuccess = true}) {
    setState(() {
      _toastMessage = message;
      _showToast = true;
    });
    // 1.5 秒後自動消失
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (mounted) {
        setState(() {
          _showToast = false;
        });
      }
    });
    // 同步語音播報
    _speakText(message);
  }

  // ---------- 清空對話框（元件 6） ----------
  void _showClearDialog() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => AlertDialog(
        title: const Text('清空內容'),
        content: const Text('這個動作無法復原，確定要清空所有已輸入的文字嗎？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _history.add(_displayText);
                _historyIndex = _history.length - 1;
                _displayText = '';
              });
              Navigator.pop(context);
              _showToastMessage('已清空', isSuccess: true);
            },
            child: const Text(
              '確定清空',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- 輸出分享（元件 5） ----------
  void _showExportSheet() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.text_snippet),
              title: const Text('另存 TXT'),
              onTap: () {
                Navigator.pop(context);
                _exportTXT();
              },
            ),
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('AirDrop 分享'),
              onTap: () {
                Navigator.pop(context);
                _showToastMessage('AirDrop 分享功能（待實作）', isSuccess: true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.message),
              title: const Text('訊息分享'),
              onTap: () {
                Navigator.pop(context);
                _showToastMessage('訊息分享功能（待實作）', isSuccess: true);
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.close),
              title: const Text('取消'),
              onTap: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }

  void _exportTXT() {
    // 實際實作：寫入檔案並分享
    _showToastMessage('已儲存 TXT 檔案（待實作）', isSuccess: true);
  }

  // ---------- 語音指令處理（長按麥克風） ----------
  void _handleVoiceCommand() {
    // 實際：進入語音指令模式，聽取使用者說出的指令
    // 此處模擬：顯示指令選單
    _showToastMessage('語音指令模式（待實作）', isSuccess: true);
  }

  // ---------- Build UI ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: SafeArea(
        child: Column(
          children: [
            // -------- 元件 2｜狀態列 --------
            _buildStatusBar(),

            // -------- 文字顯示區（佔 70% 高度） --------
            Expanded(
              flex: 7,
              child: _buildTextDisplay(),
            ),

            // -------- 按鈕列 --------
            _buildButtonRow(),

            // -------- 元件 3｜Toast --------
            if (_showToast) _buildToast(),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 元件 2｜狀態列
  // ============================================================
  Widget _buildStatusBar() {
    IconData icon;
    Color color;
    String text;

    switch (_currentStatus) {
      case AppStatus.idle:
        icon = Icons.mic_none;
        color = Colors.grey;
        text = '待機';
        break;
      case AppStatus.listening:
        icon = Icons.mic;
        color = Colors.green;
        text = '聆聽中…';
        break;
      case AppStatus.speaking:
        icon = Icons.volume_up;
        color = Colors.blue;
        text = '朗讀中…';
        break;
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: Colors.white,
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 8),
          Text(
            text,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
          if (_currentStatus == AppStatus.listening)
            const Padding(
              padding: EdgeInsets.only(left: 12),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.green),
                ),
              ),
            ),
          const Spacer(),
          // 顯示字數（輔助資訊）
          Text(
            '${_displayText.length} 字',
            style: const TextStyle(fontSize: 16, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 文字顯示區
  // ============================================================
  Widget _buildTextDisplay() {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.1),
            spreadRadius: 2,
            blurRadius: 8,
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 主要文字
            SelectableText(
              _displayText.isEmpty ? '點擊麥克風開始語音輸入…' : _displayText,
              style: const TextStyle(
                fontSize: 24,
                height: 1.6,
                color: Colors.black,
              ),
            ),
            // 標點閃爍（元件 4）
            if (_showPunctuationHighlight && _lastPunctuation.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '插入標點：$_lastPunctuation',
                  style: const TextStyle(fontSize: 16, color: Colors.green),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 按鈕列
  // ============================================================
  Widget _buildButtonRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // 清除按鈕（左下角）
          Semantics(
            label: '清除全部內容',
            child: SizedBox(
              width: 56,
              height: 56,
              child: IconButton(
                icon: const Icon(Icons.delete_outline, size: 28),
                onPressed: _clearAll,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.red.withOpacity(0.1),
                  foregroundColor: Colors.red,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ),

          // ---------- 麥克風按鈕（元件 1） ----------
          Semantics(
            label: _isListening ? '停止聽寫' : '開始聽寫',
            child: GestureDetector(
              onTap: _isListening ? _stopListening : _startListening,
              onLongPress: _handleVoiceCommand,
              child: AnimatedBuilder(
                animation: _pulseAnimation,
                builder: (context, child) {
                  return Transform.scale(
                    scale: _isListening ? _pulseAnimation.value : 1.0,
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: BoxDecoration(
                        color: _isListening ? Colors.green : Colors.grey[300],
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _isListening ? Colors.green : Colors.grey,
                          width: 4,
                        ),
                        boxShadow: _isListening
                            ? [
                                BoxShadow(
                                  color: Colors.green.withOpacity(0.4),
                                  spreadRadius: 8,
                                  blurRadius: 16,
                                ),
                              ]
                            : null,
                      ),
                      child: Icon(
                        _isListening ? Icons.mic : Icons.mic_none,
                        color: _isListening ? Colors.white : Colors.grey[600],
                        size: 40,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // 輸出按鈕（右下角）
          Semantics(
            label: '輸出分享',
            child: SizedBox(
              width: 56,
              height: 56,
              child: IconButton(
                icon: const Icon(Icons.share_outlined, size: 28),
                onPressed: _displayText.isEmpty ? null : _showExportSheet,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.blue.withOpacity(0.1),
                  foregroundColor: Colors.blue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 元件 3｜語音指令回饋提示（Toast）
  // ============================================================
  Widget _buildToast() {
    return Positioned(
      bottom: 120,
      left: 24,
      right: 24,
      child: AnimatedSlide(
        offset: _showToast ? const Offset(0, 0) : const Offset(0, 0.5),
        duration: const Duration(milliseconds: 200),
        child: AnimatedOpacity(
          opacity: _showToast ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 200),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.75),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(
                  _toastMessage.contains('錯誤') || _toastMessage.contains('沒有')
                      ? Icons.error_outline
                      : Icons.check_circle_outline,
                  color: _toastMessage.contains('錯誤') || _toastMessage.contains('沒有')
                      ? Colors.orange
                      : Colors.green,
                  size: 24,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _toastMessage,
                    style: const TextStyle(
                      fontSize: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// 狀態列舉
// ============================================================
enum AppStatus {
  idle,
  listening,
  speaking,
}