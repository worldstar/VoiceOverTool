import 'dart:convert';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';

/// 負責把文字內容上傳到使用者自己的 Google Drive。
///
/// 使用 `drive.file` 這個「受限範圍」(scope)：
/// App 只能存取「自己建立的檔案」，看不到使用者 Drive 裡其他既有的檔案，
/// 這樣 Google 對這類 App 的審核要求最低，很適合個人／小型專案使用。
class GoogleDriveService {
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveFileScope],
  );

  GoogleSignInAccount? _currentUser;

  bool get isSignedIn => _currentUser != null;
  String? get userEmail => _currentUser?.email;

  /// 嘗試登入 Google 帳號（會跳出 Google 的登入畫面）
  Future<bool> signIn() async {
    try {
      _currentUser = await _googleSignIn.signIn();
      return _currentUser != null;
    } catch (e) {
      return false;
    }
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
    _currentUser = null;
  }

  /// 把文字內容上傳成一個 .txt 檔到 Google Drive。
  /// 回傳 true 代表上傳成功。
  Future<bool> uploadText(String content, {String? fileName}) async {
    if (_currentUser == null) {
      final signedIn = await signIn();
      if (!signedIn) return false;
    }

    try {
      final authClient = await _googleSignIn.authenticatedClient();
      if (authClient == null) return false;

      final driveApi = drive.DriveApi(authClient);

      final name = fileName ??
          '語音紀錄_${DateTime.now().toIso8601String().replaceAll(":", "-").substring(0, 19)}.txt';

      final driveFile = drive.File()..name = name;

      // 使用 UTF-8 編碼，確保中文字不會壞掉
      final bytes = utf8.encode(content);
      final media = drive.Media(Stream.value(bytes), bytes.length);

      await driveApi.files.create(driveFile, uploadMedia: media);
      return true;
    } catch (e) {
      return false;
    }
  }
}
