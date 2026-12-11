import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/semantics.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'services/speech_recognition_service.dart';
import 'services/tts_service.dart';
import 'services/permission_service.dart';
import 'services/google_drive_service.dart';
import 'services/feedback_service.dart';
import 'core/edit_history.dart';
import 'core/voice_command_parser.dart';
import 'core/voice_formatter.dart';
import 'screens/help_screen.dart';
import 'screens/keyboard_setup_screen.dart';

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
  // ---------- 語音服務（真實實作） ----------
  final SpeechRecognitionService _speechService = SpeechRecognitionService();
  final TtsService _ttsService = TtsService();
  final PermissionService _permissionService = PermissionService();
  final GoogleDriveService _driveService = GoogleDriveService();
  final FeedbackService _feedback = FeedbackService();
  bool _speechReady = false;
  bool _isUploading = false;

  // ---------- 狀態變數 ----------
  String _displayText = '';
  AppStatus _currentStatus = AppStatus.idle;
  bool _isListening = false;

  // 系統的螢幕閱讀器（TalkBack／VoiceOver）是否開啟。
  // 開啟時，非聽寫中的提示改交給螢幕閱讀器唸，避免兩個聲音同時講話。
  bool _screenReaderOn = false;
  bool _supportsAnnounce = false;

  // 給螢幕閱讀器自動播報的文字（Android 用 live region 播報）
  String _announcement = '';
  Timer? _announcementTimer;

  // 朗讀狀態：每次朗讀拿一個序號，只有最新的那次朗讀結束才更新狀態
  int _speechToken = 0;
  Future<void> _currentSpeech = Future.value();

  // 聽寫中，為了避免麥克風收到 App 自己的朗讀聲，朗讀時會暫停收音，
  // 唸完再繼續聽。這段期間引擎回報的「停止」不算使用者停止。
  bool _pausedForSpeech = false;
  int _pauseId = 0;

  // 還沒唸出來的內容（引擎在同一段收音中切換到新的一句時，先存起來，
  // 等這段收音結束、麥克風暫停後再一起唸，避免邊收音邊朗讀）
  String _pendingReadback = '';

  // 動畫控制器（麥克風脈動）
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  // Toast 相關
  String _toastMessage = '';
  bool _toastIsSuccess = true;
  bool _showToast = false;
  Timer? _toastTimer;

  // 標點閃爍控制（元件 4）
  String _lastPunctuation = '';
  bool _showPunctuationHighlight = false;

  // 歷史紀錄（復原用）
  final EditHistory _history = EditHistory();

  // ---------- 初始化 ----------
  @override
  void initState() {
    super.initState();
    _loadFormatMode();

    // 注意：這裡不主動呼叫麥克風權限請求，
    // 改成在使用者第一次按下麥克風按鈕時才詢問（見 _startListening）
    // 符合規格書「權限申請時機」：在使用者即將用到該功能時才詢問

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _screenReaderOn = MediaQuery.accessibleNavigationOf(context);
    _supportsAnnounce = MediaQuery.maybeSupportsAnnounceOf(context) ?? false;
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    _announcementTimer?.cancel();
    _pulseController.dispose();
    _speechService.stopListening();
    _ttsService.stop();
    super.dispose();
  }

  // ---------- 核心功能函式 ----------
  // 已提交（確定不會再變動）的文字，用來跟目前這句「還在聽」的暫時文字分開顯示
  String _committedText = '';

  // 自動排版模式（關 / 一般 / 信件內文 / 信件主旨），選擇後會記住
  FormatMode _formatMode = FormatMode.general;

  Future<void> _loadFormatMode() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final index = prefs.getInt('format_mode');
      if (index != null && index >= 0 && index < FormatMode.values.length) {
        if (mounted) setState(() => _formatMode = FormatMode.values[index]);
      }
    } catch (_) {
      // 讀不到就維持預設
    }
  }

  Future<void> _setFormatMode(FormatMode mode) async {
    setState(() => _formatMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt('format_mode', mode.index);
    } catch (_) {}
  }

  static String _formatModeName(FormatMode mode) {
    switch (mode) {
      case FormatMode.off:
        return '關閉';
      case FormatMode.general:
        return '一般';
      case FormatMode.emailBody:
        return '信件內文';
      case FormatMode.emailSubject:
        return '信件主旨';
    }
  }

  static String _formatModeHint(FormatMode mode) {
    switch (mode) {
      case FormatMode.off:
        return '不做任何整理，辨識到什麼就是什麼';
      case FormatMode.general:
        return '去掉嗯、呃，補句尾標點，中英文之間加空白，支援條列';
      case FormatMode.emailBody:
        return '一般的整理，再加上問候語和結尾語自動換行空行';
      case FormatMode.emailSubject:
        return '不加句號，不換行，適合信件標題';
    }
  }

  void _showFormatSheet() {
    showModalBottomSheet(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('自動排版', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
            ),
            for (final mode in FormatMode.values)
              ListTile(
                leading: Icon(
                  mode == _formatMode ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                ),
                title: Text(_formatModeName(mode), style: const TextStyle(fontSize: 18)),
                subtitle: Text(_formatModeHint(mode)),
                selected: mode == _formatMode,
                onTap: () {
                  Navigator.pop(context);
                  _setFormatMode(mode);
                  _showToastMessage('自動排版：${_formatModeName(mode)}', isSuccess: true);
                },
              ),
          ],
        ),
      ),
    );
  }

  // 真實語音輸入（呼叫 speech_recognition_service.dart）
  //
  // 重要實作細節：speech_to_text 套件的 onResult 在同一次 listen() session 裡，
  // recognizedWords 是「這次 session 累積的完整內容」，不是新增的片段；
  // 而 finalResult=true 通常代表這次 session 結束（使用者停頓一段時間）。
  // 為了做到規格書要的「每完成一句立即朗讀」，這裡採用「每收到一句 final
  // 就處理，然後立刻重啟下一個 session」的方式，模擬連續聽寫的效果。
  void _startListening() async {
    if (_isListening) return;
    // 1. 先確認／請求麥克風權限
    final permissionResult = await _permissionService.requestMicPermission();

    if (permissionResult == MicPermissionResult.denied) {
      _showToastMessage('需要麥克風權限才能使用語音輸入', isSuccess: false);
      return;
    }

    if (permissionResult == MicPermissionResult.permanentlyDenied) {
      _showPermissionDeniedDialog();
      return;
    }

    // 2. 權限已授權，確認語音辨識引擎已初始化（只需初始化一次）
    if (!_speechReady) {
      final available = await _speechService.initialize(
        onStatusChange: (status) {
          if (status == RecognitionStatus.idle) _checkEngineStopped();
        },
        onError: (msg) {
          // 「沒聽到聲音」「沒辨識出內容」很常見，不當成錯誤播報；
          // 如果引擎因此停止，_checkEngineStopped 會告訴使用者聽寫已停止
          if (msg == 'error_no_match' || msg == 'error_speech_timeout') return;
          if (mounted) _showToastMessage('語音辨識發生錯誤，請再試一次', isSuccess: false);
        },
      );
      if (!mounted) return;
      setState(() => _speechReady = available);
      if (!available) {
        _showToastMessage('裝置不支援語音辨識，請確認系統語音服務是否可用', isSuccess: false);
        return;
      }
    }

    // 3. 開始聽寫：先停掉正在進行的朗讀，播放「開始」短音後才開麥克風，
    //    避免短音或朗讀聲被收進去
    await _ttsService.stop();
    await _feedback.play(Earcon.start);
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted || _isListening) return;
    _pendingReadback = '';
    setState(() {
      _isListening = true;
      _currentStatus = AppStatus.listening;
      _committedText = _displayText;
      _pulseController.forward();
    });
    _listenOneSentence();
  }

  /// 引擎回報「沒在收音」時呼叫。
  ///
  /// 每句話結束後引擎都會回報一次「done」，而 App 會馬上（或唸完後）
  /// 重新開始收音，所以不能一收到就當成停止。這裡稍等一下再確認：
  /// 不是因為朗讀而暫停、引擎也真的沒在收音，才當作「聽寫被自動停止」，
  /// 並用短音＋語音告訴使用者，不會讓看不到畫面的人以為還在聽。
  void _checkEngineStopped() {
    Future.delayed(const Duration(milliseconds: 600), () {
      if (!mounted || !_isListening || _pausedForSpeech) return;
      if (_speechService.isListening) return;
      _stopListening(stoppedByEngine: true);
    });
  }

  /// 使用者已「永久拒絕」麥克風權限時顯示，因為 App 已無法再跳出系統
  /// 權限請求視窗，只能引導使用者自己去系統設定頁手動開啟
  void _showPermissionDeniedDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('需要麥克風權限'),
        content: const Text(
          '這個 App 需要使用麥克風才能進行語音輸入。\n'
          '請到系統設定頁開啟麥克風權限後再試一次。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _permissionService.openSystemSettings();
            },
            child: const Text('前往設定'),
          ),
        ],
      ),
    );
  }

  // 這一次 session 裡「最後一筆有內容的暫時辨識結果」（空字串不算）
  String _lastPartial = '';
  // 上一筆有內容的結果之後，是否又收到過空字串（部分手機引擎用空字串當作「重置」訊號）
  bool _sawEmptySincePartial = false;

  /// 判斷新收到的文字，是不是「引擎中途重新開始的新一句」，而不是前一筆的延續。
  ///
  /// 部分 Android 手機（例如 OPPO）停頓後再開口時，引擎不會先送 finalResult，
  /// 而是先送幾筆空字串，再從頭給新的文字（例如「陪我」→ 空 → 空 →「去吃」）。
  /// 如果不先把前一句存起來，新的文字就會把它蓋掉。
  bool _isNewUtterance(String previous, String next) {
    if (next.startsWith(previous)) return false; // 越講越長，是同一句的延續
    if (_sawEmptySincePartial) return true; // 中間出現過重置訊號，而且內容對不上
    // 沒有空字串訊號時的備用判斷：文字突然縮短很多
    return previous.length >= 3 && next.length < previous.length * 0.6;
  }

  void _listenOneSentence() {
    _lastPartial = '';
    _sawEmptySincePartial = false;
    _speechService.startListening(
      onResult: (result) {
        if (!mounted || !_isListening) return;

        final text = result.text;

        // 空字串的暫時結果：只記下「可能被重置了」，不要拿它去蓋掉畫面上的文字
        if (!result.isFinal && text.isEmpty) {
          if (_lastPartial.isNotEmpty) _sawEmptySincePartial = true;
          return;
        }

        // 新的一句開始了 → 先把前一句「提交」起來，避免被蓋掉
        if (text.isNotEmpty &&
            _lastPartial.isNotEmpty &&
            _isNewUtterance(_lastPartial, text)) {
          debugPrint(
            '[Listen] 偵測到新的一句話，先提交上一句："$_lastPartial"，新的開頭："$text"',
          );
          final previous = _lastPartial;
          setState(() => _displayText = _committedText);
          // 麥克風還開著，先不要朗讀，等這段收音結束再一起唸
          _handleFinalizedSentence(previous, deferReadback: true);
          _committedText = _displayText;
          _lastPartial = '';
        }

        if (!result.isFinal) {
          // 這次 session 目前辨識到的內容，疊在已提交內容後面即時顯示
          _sawEmptySincePartial = false;
          _lastPartial = text;
          // 即時預覽也先把標點詞換成符號，這樣邊說邊看到的就是最後的樣子
          setState(() => _displayText =
              _committedText + VoiceCommandParser.replaceInlinePunctuation(text));
          return;
        }

        // ---- 一句話結束（final）----
        // 有些引擎的 final 結果是空字串，這時改用最後一筆暫時結果，避免整句漏掉
        final sentence = text.isNotEmpty ? text : _lastPartial;
        _lastPartial = '';
        _sawEmptySincePartial = false;
        setState(() => _displayText = _committedText);
        _handleFinalizedSentence(sentence);
        _committedText = _displayText;

        // 繼續聽下一句（只要使用者還沒按停止）。
        // 如果正在朗讀確認，先等唸完再開麥克風，避免把 App 自己的聲音辨識成文字
        if (_isListening) {
          _resumeListeningAfterSpeech();
        }
      },
    );
  }

  Future<void> _resumeListeningAfterSpeech() async {
    final pauseId = ++_pauseId;
    _pausedForSpeech = true;
    try {
      await _currentSpeech;
      // 留一點時間給喇叭的餘音和提示音結束
      await Future.delayed(const Duration(milliseconds: 150));
    } finally {
      if (mounted && _isListening) {
        _listenOneSentence();
      }
      // 給引擎一點時間進入收音狀態，才開始把「沒在收音」當成停止
      // （如果這段時間內又開始了新的暫停，交給新的那次處理）
      Future.delayed(const Duration(milliseconds: 800), () {
        if (pauseId == _pauseId) _pausedForSpeech = false;
      });
    }
  }

  void _stopListening({bool stoppedByEngine = false}) {
    // 停止時，畫面上可能還有「說到一半、尚未提交」的內容。
    // 引擎在停止之後才補送的最終結果會被下面的 _isListening 檢查擋掉，
    // 所以這裡先自己把它提交，否則這句不會被朗讀，也無法用「復原」撤銷。
    final pending = _lastPartial;
    final wasListening = _isListening;
    _lastPartial = '';
    _sawEmptySincePartial = false;

    _speechService.stopListening();
    setState(() {
      _isListening = false;
      _currentStatus = AppStatus.idle;
      _pulseController.stop();
      _pulseController.reset();
    });

    if (!wasListening) return;
    _pausedForSpeech = false;
    _feedback.play(Earcon.stop);

    if (pending.isNotEmpty) {
      setState(() => _displayText = _committedText);
      _handleFinalizedSentence(pending, deferReadback: true);
      _committedText = _displayText;
    }

    // 把還沒唸的內容唸出來（聽寫已停，不會再收到自己的聲音）
    final readback = _pendingReadback;
    _pendingReadback = '';
    if (stoppedByEngine) {
      _showToastMessage(
        readback.isEmpty
            ? '聽寫已自動停止，點兩下麥克風按鈕可再開始'
            : '$readback。聽寫已自動停止',
        isSuccess: false,
      );
    } else if (readback.isNotEmpty) {
      _speakText(readback);
    }
  }

  // 每完成一句由這裡分派：是指令就執行指令，不是就當一般文字加入內容
  void _handleFinalizedSentence(String text, {bool deferReadback = false}) {
    if (text.trim().isEmpty) return;
    final command = VoiceCommandParser.parse(text);

    if (VoiceCommandParser.isPunctuation(command.type)) {
      _insertPunctuation(VoiceCommandParser.punctuationSymbols[command.type]!);
      return;
    }

    switch (command.type) {
      case CommandType.newLine:
        setState(() {
          _history.record(_displayText);
          _displayText += '\n';
        });
        _feedback.play(Earcon.success);
        return;
      case CommandType.newParagraph:
        setState(() {
          _history.record(_displayText);
          _displayText += '\n\n';
        });
        _feedback.play(Earcon.success);
        return;
      case CommandType.deleteLastSentence:
        _deleteLastSentence();
        return;
      case CommandType.deleteLastParagraph:
        _deleteLastParagraph();
        return;
      case CommandType.deleteAll:
        // 語音直接下指令刪除，不彈確認對話框（對話框只用於按鈕點擊）
        setState(() {
          _history.record(_displayText);
          _displayText = '';
          _committedText = _displayText;
        });
        _showToastMessage('已清空內容', isSuccess: true);
        return;
      case CommandType.redoLast:
        _showToastMessage('請重新說一次上一句內容', isSuccess: true);
        return;
      case CommandType.undo:
        _undo();
        return;
      case CommandType.none:
        _appendText(text, deferReadback: deferReadback);
        return;
      // 標點符號類型已經在上面 isPunctuation() 那段提早 return 處理掉了，
      // 不會真的走到這裡；寫出來只是為了讓 switch 涵蓋所有 enum 值，
      // 避免 Dart 編譯器報「not exhaustively matched」的錯誤
      case CommandType.punctuationComma:
      case CommandType.punctuationPeriod:
      case CommandType.punctuationQuestion:
      case CommandType.punctuationExclamation:
        return;
    }
  }

  // 附加文字（由語音辨識回傳）
  void _appendText(String text, {bool deferReadback = false}) {
    // 句中的「逗號」「句號」「問號」等標點詞，換成真正的符號
    final punctuated = VoiceCommandParser.replaceInlinePunctuation(text);
    // 自動排版：去口頭禪、補句尾標點、中英文間加空白、條列、信件問候與結尾
    final processed = VoiceFormatter.format(
      punctuated,
      mode: _formatMode,
      before: _displayText,
    );
    if (processed.isEmpty) return; // 整句只有「嗯」之類的口頭禪
    setState(() {
      // 儲存歷史（復原用）
      _history.record(_displayText);

      _displayText += processed;
    });
    // 朗讀確認（麥克風還開著時先存起來，之後再一起唸）
    if (deferReadback) {
      _pendingReadback += processed;
    } else {
      final readback = _pendingReadback + processed;
      _pendingReadback = '';
      _speakText(readback);
    }
  }

  // 插入標點（元件 4）
  void _insertPunctuation(String punctuation) {
    setState(() {
      _history.record(_displayText);

      _displayText += punctuation;
      _lastPunctuation = punctuation;
      _showPunctuationHighlight = true;
    });

    // 閃爍 300ms 後消失
    Future.delayed(const Duration(milliseconds: 300), () {
      if (mounted) {
        setState(() {
          _showPunctuationHighlight = false;
        });
      }
    });

    // 朗讀標點名稱（直接唸符號，很多語音引擎會不出聲）
    _speakText(_punctuationNames[punctuation] ?? punctuation);
  }

  static const Map<String, String> _punctuationNames = {
    '，': '逗號',
    '。': '句號',
    '？': '問號',
    '！': '驚嘆號',
  };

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
        _history.record(_displayText);
        _displayText = '';
        _committedText = _displayText;
      });
      _showToastMessage('已刪除全部內容', isSuccess: true);
      return;
    }

    // 取最後一個標點的位置
    final lastMatch = matches.last;
    final startIndex = lastMatch.start + 1;
    final deleted = _displayText.substring(startIndex);

    setState(() {
      _history.record(_displayText);
      _displayText = _displayText.substring(0, startIndex);
      _committedText = _displayText;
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
        _history.record(_displayText);
        _displayText = '';
        _committedText = _displayText;
      });
      _showToastMessage('已刪除全部內容', isSuccess: true);
      return;
    }

    final deleted = _displayText.substring(lastNewline + 1);
    setState(() {
      _history.record(_displayText);
      _displayText = _displayText.substring(0, lastNewline + 1);
      _committedText = _displayText;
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
    final previous = _history.undo();
    if (previous == null) {
      _showToastMessage('沒有可以復原的步驟', isSuccess: false);
      return;
    }
    setState(() {
      _displayText = previous;
      _committedText = _displayText;
    });
    _showToastMessage('已復原', isSuccess: true);
  }

  // ---------- 語音朗讀（真實實作，呼叫 tts_service.dart） ----------
  /// 用 App 自己的語音（flutter_tts）朗讀。回傳的 Future 在唸完時才完成，
  /// 聽寫流程會等它唸完才重新打開麥克風。
  Future<void> _speakText(String text) {
    if (text.trim().isEmpty) return Future.value();
    final token = ++_speechToken;
    setState(() => _currentStatus = AppStatus.speaking);
    final speech = _ttsService.speakSentence(text).catchError((_) {}).then((_) {
      // 被新的朗讀打斷時，狀態交給新的那次處理
      if (!mounted || token != _speechToken) return;
      setState(() {
        // 朗讀完後如果還在聽寫，狀態要回到「聆聽中」而不是「待機」
        _currentStatus = _isListening ? AppStatus.listening : AppStatus.idle;
      });
    });
    _currentSpeech = speech;
    return speech;
  }

  /// 交給螢幕閱讀器（TalkBack／VoiceOver）播報。
  /// iOS 用 announcement；Android 已不建議 announcement，改用 live region：
  /// 畫面上有一個看不見的 live region 節點，文字一變，TalkBack 就會唸出來。
  void _announce(String message) {
    if (_supportsAnnounce) {
      SemanticsService.sendAnnouncement(View.of(context), message, TextDirection.ltr);
      return;
    }
    _announcementTimer?.cancel();
    setState(() => _announcement = message);
    // 唸完後清空，下次同樣的訊息才會被當成「有變化」而再唸一次
    _announcementTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _announcement = '');
    });
  }

  // ---------- Toast（元件 3） ----------
  void _showToastMessage(String message, {bool isSuccess = true}) {
    setState(() {
      _toastMessage = message;
      _toastIsSuccess = isSuccess;
      _showToast = true;
    });
    // 1.5 秒後自動消失（新的提示會重新計時，不會被上一個提示的計時器提早收掉）
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _showToast = false);
    });
    if (!isSuccess) _feedback.play(Earcon.error);

    // 語音播報：
    // - 開著螢幕閱讀器、而且沒在聽寫 → 交給螢幕閱讀器唸，只有一個聲音
    // - 聽寫中 → 用 App 自己的語音唸，因為只有這樣才知道什麼時候唸完、
    //   可以在唸的時候暫停麥克風（螢幕閱讀器的聲音會被收進去）
    // - 沒開螢幕閱讀器 → 用 App 自己的語音唸
    if (_screenReaderOn && !_isListening) {
      _announce(message);
    } else {
      _speakText(message);
    }
  }

  // ---------- 清空對話框（元件 6） ----------
  void _showClearDialog() {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) => AlertDialog(
        title: const Text('清空內容'),
        content: const Text('確定要清空所有已輸入的文字嗎？\n如果清錯了，開始聽寫後說「復原」可以找回來。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _history.record(_displayText);
                _displayText = '';
                _committedText = _displayText;
              });
              Navigator.pop(context);
              _showToastMessage('已清空，說「復原」可以找回', isSuccess: true);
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
              leading: const Icon(Icons.cloud_upload_outlined),
              title: const Text('上傳到 Google Drive'),
              onTap: () {
                Navigator.pop(context);
                _uploadToGoogleDrive();
              },
            ),
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('AirDrop 分享'),
              onTap: () {
                Navigator.pop(context);
                _shareText();
              },
            ),
            ListTile(
              leading: const Icon(Icons.message),
              title: const Text('訊息分享'),
              onTap: () {
                Navigator.pop(context);
                _shareText();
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

  void _exportTXT() async {
    if (_displayText.trim().isEmpty) {
      _showToastMessage('沒有內容可以儲存', isSuccess: false);
      return;
    }
    try {
      final directory = await getTemporaryDirectory();
      final fileName =
          '語音紀錄_${DateTime.now().toIso8601String().replaceAll(":", "-").substring(0, 19)}.txt';
      final file = File('${directory.path}/$fileName');
      await file.writeAsString(_displayText);

      // 叫出系統的「儲存／分享」面板：
      // 使用者可以選擇存到「檔案」App、iCloud、Google Drive，
      // 或是直接分享給其他 App（AirDrop、訊息等）
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          text: '語音輸入紀錄',
        ),
      );
    } catch (e) {
      if (!mounted) return;
      _showToastMessage('儲存失敗，請再試一次', isSuccess: false);
    }
  }

  // ---------- AirDrop／訊息分享：都是叫出系統原生的分享面板， ----------
  // 使用者自己在面板裡選 AirDrop 或「訊息」App 即可
  void _shareText() async {
    if (_displayText.trim().isEmpty) {
      _showToastMessage('沒有內容可以分享', isSuccess: false);
      return;
    }
    try {
      await SharePlus.instance.share(
        ShareParams(text: _displayText),
      );
    } catch (e) {
      if (!mounted) return;
      _showToastMessage('分享失敗，請再試一次', isSuccess: false);
    }
  }

  // ---------- 上傳到 Google Drive ----------
  void _uploadToGoogleDrive() async {
    if (_displayText.trim().isEmpty) {
      _showToastMessage('沒有內容可以上傳', isSuccess: false);
      return;
    }
    if (_isUploading) return;

    setState(() => _isUploading = true);
    _showToastMessage('正在上傳到 Google Drive…', isSuccess: true);

    final success = await _driveService.uploadText(_displayText);

    if (!mounted) return;
    setState(() => _isUploading = false);

    if (success) {
      _showToastMessage('已成功上傳到 Google Drive', isSuccess: true);
    } else {
      _showToastMessage('上傳失敗，請確認已登入 Google 帳號並再試一次', isSuccess: false);
    }
  }

  // ---------- 長按麥克風：取消本次聽寫 ----------
  // 註：標點／修正指令現在會在一般聽寫過程中自動判斷（見 _handleFinalizedSentence），
  // 不需要額外的「語音指令模式」，長按改為取消功能，方便使用者放棄本次輸入
  void _handleVoiceCommand() {
    if (!_isListening) return;
    _speechService.cancel();
    _ttsService.stop();
    _lastPartial = '';
    _sawEmptySincePartial = false;
    _pendingReadback = '';
    _pausedForSpeech = false;
    _feedback.play(Earcon.stop);
    setState(() {
      _displayText = _committedText; // 丟掉說到一半、還沒確定的文字
      _isListening = false;
      _currentStatus = AppStatus.idle;
      _pulseController.stop();
      _pulseController.reset();
    });
    _showToastMessage('已取消本次聽寫', isSuccess: true);
  }

  // ---------- 語音鍵盤設定 ----------
  void _openKeyboardSetup() {
    // 進入設定頁前先停止聆聽，避免麥克風在背景繼續收音
    if (_isListening) _stopListening();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const KeyboardSetupScreen()),
    );
  }

  // ---------- 說明手冊 ----------
  void _openHelp() {
    // 進入說明頁前先停止聆聽，避免麥克風在背景繼續收音
    if (_isListening) _stopListening();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const HelpScreen()),
    );
  }

  // ---------- Build UI ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      body: SafeArea(
        // Toast 用 Positioned 疊在畫面上，所以外層要用 Stack
        // （v1.0.0 放在 Column 裡，Flutter 會出現版面錯誤，提示可能顯示不出來）
        child: Stack(
          children: [
            Column(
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
              ],
            ),

            // -------- 元件 3｜Toast（只給眼睛看，語音另外處理） --------
            if (_showToast) _buildToast(),

            // -------- 螢幕閱讀器播報用的 live region（看不見） --------
            Semantics(
              container: true,
              liveRegion: true,
              label: _announcement,
              child: const SizedBox.shrink(),
            ),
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
          // 讀屏時把圖示、狀態文字、轉圈圈合成一句「目前狀態：聆聽中，共 12 字」
          Semantics(
            container: true,
            label: '目前狀態：${text.replaceAll('…', '')}，共 ${_displayText.length} 字',
            excludeSemantics: true,
            child: Row(
              mainAxisSize: MainAxisSize.min,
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
              ],
            ),
          ),
          const Spacer(),
          // 顯示字數（輔助資訊；讀屏已在上面的狀態裡唸過）
          ExcludeSemantics(
            child: Text(
              '${_displayText.length} 字',
              style: const TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ),
          const SizedBox(width: 4),
          // 自動排版模式
          IconButton(
            icon: Icon(
              Icons.auto_fix_high,
              size: 28,
              color: _formatMode == FormatMode.off ? Colors.grey : Colors.deepPurple,
            ),
            tooltip: '自動排版：${_formatModeName(_formatMode)}',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: _showFormatSheet,
          ),
          // 語音鍵盤設定（在其他 App 裡用語音輸入，只有 Android 有這個功能）
          if (defaultTargetPlatform == TargetPlatform.android)
            IconButton(
              icon: const Icon(Icons.keyboard_alt_outlined, size: 28),
              tooltip: '語音鍵盤設定',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              onPressed: _openKeyboardSetup,
            ),
          // 說明手冊按鈕
          IconButton(
            icon: const Icon(Icons.help_outline, size: 28),
            tooltip: '說明手冊',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            onPressed: _openHelp,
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
              semanticsLabel: _displayText.isEmpty
                  ? '目前沒有內容。點兩下下方的「開始聽寫」按鈕開始說話'
                  : null,
              style: const TextStyle(
                fontSize: 24,
                height: 1.6,
                color: Colors.black,
              ),
            ),
            // 標點閃爍（元件 4）
            // 已經用語音唸出標點名稱，讀屏不用再唸一次
            if (_showPunctuationHighlight && _lastPunctuation.isNotEmpty)
              ExcludeSemantics(child: Container(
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
              )),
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
          SizedBox(
              width: 56,
              height: 56,
              child: IconButton(
                icon: const Icon(Icons.delete_outline, size: 28),
                // tooltip 會成為讀屏唸的按鈕名稱
                tooltip: '清除全部內容',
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

          // ---------- 麥克風按鈕（元件 1） ----------
          // 讀屏會唸「開始聽寫，按鈕」；聽寫中改唸「停止聽寫，按鈕，
          // 點兩下並按住可取消這次聽寫」。開始／停止另外有短音和震動。
          Semantics(
            container: true,
            button: true,
            label: _isListening ? '停止聽寫' : '開始聽寫',
            onTap: _isListening ? _stopListening : _startListening,
            onLongPress: _isListening ? _handleVoiceCommand : null,
            onLongPressHint: _isListening ? '取消這次聽寫，不保留還沒說完的內容' : null,
            excludeSemantics: true,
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
          SizedBox(
              width: 56,
              height: 56,
              child: IconButton(
                icon: const Icon(Icons.share_outlined, size: 28),
                tooltip: '輸出分享',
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
      // 提示的語音由 _showToastMessage 處理（App 語音或讀屏播報），這裡只給眼睛看
      child: ExcludeSemantics(child: AnimatedSlide(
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
                  _toastIsSuccess ? Icons.check_circle_outline : Icons.error_outline,
                  color: _toastIsSuccess ? Colors.green : Colors.orange,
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
      )),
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