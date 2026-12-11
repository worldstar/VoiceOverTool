import 'package:flutter/material.dart';

import '../services/keyboard_channel.dart';
import '../services/permission_service.dart';

/// 「語音鍵盤設定」頁面：帶使用者完成三個必要步驟，
/// 之後就能在 LINE、Gmail、備忘錄等任何 App 的輸入框裡用語音輸入。
class KeyboardSetupScreen extends StatefulWidget {
  const KeyboardSetupScreen({super.key});

  @override
  State<KeyboardSetupScreen> createState() => _KeyboardSetupScreenState();
}

class _KeyboardSetupScreenState extends State<KeyboardSetupScreen>
    with WidgetsBindingObserver {
  final PermissionService _permissionService = PermissionService();

  bool _micGranted = false;
  bool _keyboardEnabled = false;
  bool _keyboardSelected = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 使用者從系統設定頁或權限視窗回來時，重新檢查三個步驟的狀態
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final mic = await _permissionService.isMicGranted();
    final enabled = await KeyboardChannel.isEnabled();
    final selected = await KeyboardChannel.isSelected();
    if (!mounted) return;
    setState(() {
      _micGranted = mic;
      _keyboardEnabled = enabled;
      _keyboardSelected = selected;
    });
  }

  Future<void> _requestMic() async {
    final result = await _permissionService.requestMicPermission();
    if (result == MicPermissionResult.permanentlyDenied) {
      // 已經無法再跳出系統視窗，只能請使用者自己到設定裡打開
      await _permissionService.openSystemSettings();
    }
    await _refresh();
  }

  Future<void> _openInputSettings() async {
    await KeyboardChannel.openInputMethodSettings();
  }

  Future<void> _showPicker() async {
    await KeyboardChannel.showInputMethodPicker();
    // 選擇視窗關閉後，延遲一下再確認有沒有切換成功
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final allDone = _micGranted && _keyboardEnabled && _keyboardSelected;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('語音鍵盤設定'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              '設定完成後，在 LINE、Gmail、備忘錄等任何 App 點輸入框，'
              '就能用「語音輸入法」的麥克風按鈕，用說的輸入文字。',
              style: TextStyle(fontSize: 18, height: 1.5),
            ),
            const SizedBox(height: 16),
            _StepCard(
              number: 1,
              title: '允許麥克風',
              done: _micGranted,
              description: '語音輸入法需要使用麥克風。',
              buttonLabel: '允許麥克風',
              onPressed: _micGranted ? null : _requestMic,
            ),
            _StepCard(
              number: 2,
              title: '啟用「語音輸入法」',
              done: _keyboardEnabled,
              description: '到系統的輸入法設定，把「語音輸入法」的開關打開。'
                  '系統可能會跳出提醒，請選擇確定。',
              buttonLabel: '開啟輸入法設定',
              onPressed: _keyboardEnabled ? null : _openInputSettings,
            ),
            _StepCard(
              number: 3,
              title: '切換到「語音輸入法」',
              done: _keyboardSelected,
              description: '跳出選擇視窗後，選「語音輸入法」。'
                  '之後想換回原本的鍵盤，點語音鍵盤左上角的「切換鍵盤」按鈕即可。',
              buttonLabel: '選擇輸入法',
              onPressed: _keyboardEnabled ? _showPicker : null,
            ),
            const SizedBox(height: 8),
            if (allDone)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  '三個步驟都完成了。點下面的輸入框試試看，再按鍵盤上的「說話」。',
                  style: TextStyle(fontSize: 18, height: 1.5),
                ),
              ),
            const SizedBox(height: 12),
            const TextField(
              minLines: 3,
              maxLines: 6,
              style: TextStyle(fontSize: 18),
              decoration: InputDecoration(
                labelText: '在這裡試試看',
                border: OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '提醒：語音會交給手機內建的語音辨識服務處理（通常需要網路），'
              '密碼欄位不支援語音輸入；收起鍵盤或離開輸入框時會自動停止收音。',
              style: TextStyle(fontSize: 16, height: 1.5, color: Colors.black54),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final int number;
  final String title;
  final bool done;
  final String description;
  final String buttonLabel;
  final VoidCallback? onPressed;

  const _StepCard({
    required this.number,
    required this.title,
    required this.done,
    required this.description,
    required this.buttonLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final status = done ? '已完成' : '尚未完成';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 標題和狀態合成一句話讓螢幕閱讀器唸：「步驟 1，允許麥克風，已完成」
          Semantics(
            header: true,
            label: '步驟 $number，$title，$status',
            excludeSemantics: true,
            child: Row(
              children: [
                Icon(
                  done ? Icons.check_circle : Icons.radio_button_unchecked,
                  color: done ? Colors.green : Colors.grey,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '$number. $title',
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(description, style: const TextStyle(fontSize: 17, height: 1.5)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: onPressed,
              child: Text(done ? '已完成' : buttonLabel,
                  style: const TextStyle(fontSize: 18)),
            ),
          ),
        ],
      ),
    );
  }
}
