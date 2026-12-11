// permission_service.dart
//
// 麥克風權限管理
// 對應規格書「未包含但必要」的權限規格：
//   - 麥克風權限、語音辨識權限的申請時機與拒絕後處理
//
// 需要的套件（加進 pubspec.yaml）：
//   permission_handler: ^11.3.1
//
// 為什麼不直接依賴 speech_to_text 內建的權限請求？
// speech_to_text 的 initialize() 雖然也會跳出系統權限視窗，
// 但拒絕後只會回傳 false，沒辦法區分「使用者這次拒絕」跟
// 「使用者已經永久拒絕（不再詢問）」，也無法主動導去系統設定頁。
// 用 permission_handler 可以明確處理這兩種狀況，符合規格書
// 「拒絕後處理」的要求。

import 'package:permission_handler/permission_handler.dart';

enum MicPermissionResult {
  granted, // 已授權，可以直接使用
  denied, // 使用者拒絕，但還可以再次請求
  permanentlyDenied, // 使用者永久拒絕（勾選「不要再詢問」），要導去設定頁
}

class PermissionService {
  /// 檢查目前的麥克風權限狀態，不會跳出系統請求視窗
  Future<bool> isMicGranted() async {
    final status = await Permission.microphone.status;
    return status.isGranted;
  }

  /// 請求麥克風權限。建議在使用者「第一次按下麥克風按鈕」的當下呼叫，
  /// 而不是 App 一開啟就跳出來（符合規格書「權限申請時機」的一般設計原則：
  /// 在使用者即將用到該功能時才詢問，使用者比較能理解為什麼要授權）
  Future<MicPermissionResult> requestMicPermission() async {
    final status = await Permission.microphone.status;

    if (status.isGranted) {
      return MicPermissionResult.granted;
    }

    if (status.isPermanentlyDenied) {
      return MicPermissionResult.permanentlyDenied;
    }

    // 尚未詢問過，或曾經拒絕但還能再問一次
    final result = await Permission.microphone.request();

    if (result.isGranted) {
      return MicPermissionResult.granted;
    } else if (result.isPermanentlyDenied) {
      return MicPermissionResult.permanentlyDenied;
    } else {
      return MicPermissionResult.denied;
    }
  }

  /// 導使用者到系統設定頁，手動開啟權限
  /// （拒絕後處理的最後一步：permanentlyDenied 狀態下，
  /// App 已經無法再跳出系統請求視窗，只能引導使用者自己去開）
  Future<void> openSystemSettings() async {
    await openAppSettings();
  }
}
