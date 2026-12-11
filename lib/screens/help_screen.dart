import 'package:flutter/material.dart';

/// App 內的說明手冊。
///
/// 內容刻意用大字、單欄、由上往下一路捲動，不用摺疊選單，
/// 這樣螢幕閱讀器（TalkBack）或放大字體時都比較好讀。
/// 之後新增或修改語音指令時，記得同步更新這裡的內容。
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        title: const Text('說明手冊'),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            _Section(
              title: '開始使用',
              children: [
                _Bullet('找到「開始聽寫」按鈕（畫面下方中間的大圓形麥克風）並點擊，就可以開始說話；'
                    '說完後再點一次，按鈕會變成「停止聽寫」。'),
                _Bullet('使用 TalkBack 或 VoiceOver 時，在按鈕上點兩下即可啟動。'),
                _Bullet('說話時，畫面會即時顯示辨識到的文字。'),
                _Bullet('每說完一句，App 會把這句話朗讀出來，讓你確認內容。'),
                _Bullet('第一次使用時，請允許「麥克風」和「語音辨識」權限。'),
                _Bullet('語音辨識通常需要網路，請確認手機有連上網路。'),
              ],
            ),
            _Section(
              title: '輸入標點符號',
              children: [
                _Paragraph('標點可以一口氣說在句子裡，也可以單獨說一個。例如：'),
                _Example(
                  say: '今天天氣很好逗號我們去吃飯句號',
                  result: '今天天氣很好，我們去吃飯。',
                  spoken: '例如，你說「今天天氣很好逗號我們去吃飯句號」。'
                      '畫面會顯示「今天天氣很好」，接著一個逗號符號，'
                      '再接「我們去吃飯」，最後是一個句號符號。',
                ),
                _CommandRow(say: '逗號（或逗點）', result: '，', spoken: '說逗號或逗點，畫面會出現逗號符號'),
                _CommandRow(say: '句號（或句點）', result: '。', spoken: '說句號或句點，畫面會出現句號符號'),
                _CommandRow(say: '問號', result: '？', spoken: '說問號，畫面會出現問號符號'),
                _CommandRow(say: '驚嘆號（或感嘆號）', result: '！', spoken: '說驚嘆號或感嘆號，畫面會出現驚嘆號符號'),
                _CommandRow(say: '頓號', result: '、', spoken: '說頓號，畫面會出現頓號符號'),
                _CommandRow(say: '分號', result: '；', spoken: '說分號，畫面會出現分號符號'),
                _CommandRow(say: '冒號', result: '：', spoken: '說冒號，畫面會出現冒號符號'),
                _CommandRow(say: '刪節號（或省略號）', result: '……', spoken: '說刪節號或省略號，畫面會出現刪節號符號'),
                _Paragraph('注意：只要說出這些詞就會被換成符號。如果你本來要講的句子裡剛好有這些詞，'
                    '例如「分號店」，也會被換掉。'),
              ],
            ),
            _Section(
              title: '編輯指令',
              children: [
                _Paragraph('說指令前請先停頓一下，讓指令自己單獨成為一句話。'
                    '如果接在其他句子後面連著說，會被當成一般文字。'),
                _CommandRow(say: '換行', result: '換到下一行', isVoice: true),
                _CommandRow(say: '新段落', result: '空一行，開始新的段落', isVoice: true),
                _CommandRow(
                  say: '刪掉上一句',
                  result: '刪除最後一句（以。？！或換行為界；如果整段都沒有標點，會刪除全部內容）',
                  spoken: '說刪掉上一句，會刪除最後一句。一句的範圍以句號、問號、驚嘆號或換行為界；'
                      '如果整段都沒有標點，會刪除全部內容。',
                ),
                _CommandRow(say: '刪掉最後一段', result: '刪除最後一個換行之後的內容', isVoice: true),
                _CommandRow(say: '全部刪除', result: '清空所有文字，不會再詢問確認', isVoice: true),
                _CommandRow(say: '復原', result: '回到上一個步驟', isVoice: true),
                _CommandRow(
                  say: '重說一次',
                  result: '只會提示你重新說一次，不會自動刪除。需要的話請先說「刪掉上一句」。',
                  isVoice: true,
                ),
              ],
            ),
            _Section(
              title: '畫面上的按鈕',
              children: [
                _CommandRow(
                    say: '「清除全部內容」（左邊，垃圾桶圖示）',
                    result: '清空全部文字（會先詢問確認）',
                    spoken: '清除全部內容按鈕，在左邊，垃圾桶圖示。會清空全部文字，並先詢問確認。'),
                _CommandRow(
                    say: '「開始聽寫」或「停止聽寫」（中間，大圓形麥克風）',
                    result: '開始或停止語音輸入',
                    spoken: '開始聽寫按鈕，在中間，大圓形麥克風。點一下開始，開始後名稱會變成停止聽寫，再點一下停止。'),
                _CommandRow(
                    say: '「輸出分享」（右邊）',
                    result: '匯出或分享目前的文字（沒有文字時無法使用）',
                    spoken: '輸出分享按鈕，在右邊。匯出或分享目前的文字，沒有文字時無法使用。'),
                _CommandRow(
                    say: '「說明手冊」（畫面最上方，問號圖示）',
                    result: '開啟這份說明',
                    spoken: '說明手冊按鈕，在畫面最上方右側，問號圖示。開啟這份說明。'),
              ],
            ),
            _Section(
              title: '匯出與分享',
              children: [
                _CommandRow(say: '另存 TXT', result: '把文字存成 .txt 檔，可選擇存到手機、雲端硬碟或傳給其他 App'),
                _CommandRow(say: '上傳到 Google Drive', result: '登入 Google 帳號後，把文字存成檔案上傳到你的雲端硬碟'),
                _CommandRow(say: 'AirDrop 分享', result: '叫出系統的分享面板，可選擇 AirDrop 或其他方式'),
                _CommandRow(say: '訊息分享', result: '叫出系統的分享面板，可選擇「訊息」等 App 傳送文字'),
              ],
            ),
            _Section(
              title: '讓辨識更準確的小技巧',
              children: [
                _Bullet('在安靜的地方使用，麥克風離嘴巴近一點。'),
                _Bullet('語速放慢一些，每個字咬清楚。'),
                _Bullet('說錯了不用重來，直接說「復原」或「刪掉上一句」。'),
                _Bullet('連著說很長的句子容易出錯，可以分成幾句說。'),
              ],
            ),
            _Section(
              title: '自動排版',
              children: [
                _Paragraph('說完一句話之後，App 會自動幫你整理文字，不需要網路，也不會把內容傳到別處。'),
                _Bullet('去掉口頭禪：「嗯」「呃」會自動刪掉。'),
                _Bullet('句尾沒有標點時，自動補上句號；句尾是「嗎」會補問號。'),
                _Bullet('中文和英文、數字之間會自動加一個空白，例如「我用 Gmail 寄 3 封信」。'),
                _Bullet('條列：說「第一 牛奶 第二 雞蛋 第三 麵包」，會變成每項一行，前面加上 1. 2. 3.。'
                    '要從「第一」開始、依序說下去才會變成條列。'),
                _Bullet('信件內文模式：開頭說「王經理您好」，會自動加逗號並空一行；'
                    '說「此致」「敬上」「Best regards」會自動空一行當結尾；結尾下一行的簽名不加句號。'),
                _Bullet('信件主旨模式：不加句號，也不換行。'),
                _Paragraph('怎麼切換：點主畫面最上方的魔法棒按鈕，選「關閉」「一般」「信件內文」「信件主旨」，'
                    '選擇後會記住。魔法棒變灰色代表已關閉。'),
                _Paragraph('語音鍵盤：鍵盤最下面有「自動排版」按鈕，點一下會在「自動」「一般」「關閉」之間切換。'
                    '「自動」會在 Gmail、Outlook 等信件 App 的主旨欄用主旨模式、內文欄用信件內文模式，'
                    '網址、電子郵件地址、姓名欄位則不排版。'),
                _Paragraph('提醒：排版是固定規則，不是 AI，偶爾會判斷錯。覺得不需要時，隨時可以關掉。'),
              ],
            ),
            _Section(
              title: '語音鍵盤（在其他 App 裡輸入）',
              children: [
                _Paragraph('只有 Android 手機有這個功能。設定好之後，在 LINE、Gmail、備忘錄等'
                    '任何 App 的輸入框，都可以用語音輸入文字。'),
                _Bullet('第一次使用：點主畫面最上方的「語音鍵盤設定」按鈕（鍵盤圖示），'
                    '依序完成三個步驟：允許麥克風、啟用「語音輸入法」、切換到「語音輸入法」。'),
                _Bullet('使用方式：在其他 App 點輸入框叫出鍵盤，按「說話」就可以開始說。'
                    '說到一半時，文字會即時顯示在輸入框裡；再按一次「停止」結束。'),
                _Bullet('鍵盤上的按鈕：切換鍵盤、說話或停止、刪除；第二排是逗號、句號、問號、'
                    '驚嘆號、空白、換行或送出、刪上一句。'),
                _Bullet('說話時的標點詞（逗號、句號、問號等）和「輸入標點符號」那一節的規則相同。'),
                _Bullet('單獨說一句「換行」「新段落」「刪掉上一句」，也會有一樣的效果。'),
                _Bullet('想換回原本的鍵盤：按語音鍵盤左上角的「切換鍵盤」按鈕。'),
                _Paragraph('限制：密碼欄位不支援語音輸入。收起鍵盤或離開輸入框時，'
                    '會自動停止收音。語音辨識通常需要網路。'),
              ],
            ),
            _Section(
              title: '常見問題',
              children: [
                _Paragraph('按麥克風沒有反應：'),
                _Bullet('到手機「設定 → 應用程式 → 此 App → 權限」，確認「麥克風」已允許。'),
                _Paragraph('辨識結果一直是空白，或很快就中斷：'),
                _Bullet('確認網路連線正常，並關閉其他正在使用麥克風的 App。'),
              ],
            ),
            SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------
// 以下是這個頁面用到的小元件
// ---------------------------------------------------------------

const double _bodySize = 18;

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
          // header: true 讓螢幕閱讀器知道這是標題，方便用標題跳著讀
          Semantics(
            header: true,
            child: Text(
              title,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _Paragraph extends StatelessWidget {
  final String text;
  const _Paragraph(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(
        text,
        style: const TextStyle(fontSize: _bodySize, height: 1.5),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  final String text;
  const _Bullet(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 項目符號只是裝飾，螢幕閱讀器不需要每一行都念「圓點」
          const ExcludeSemantics(
            child: Text('•  ',
                style: TextStyle(fontSize: _bodySize, height: 1.5)),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: _bodySize, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// 「說 XXX → 效果」的一筆說明。上下兩行排列，字體放大時也不會擠在一起。
class _CommandRow extends StatelessWidget {
  final String say;
  final String result;

  /// 螢幕閱讀器要唸的文字。標點符號、括號、「→」這些符號螢幕閱讀器常常
  /// 直接略過或唸得很怪，所以有符號的列都另外提供一句完整的口語說明。
  /// 沒提供時，預設唸成「說○○，○○」。
  final String? spoken;

  /// 是不是「要用嘴巴說出來」的語音指令。按鈕、選單項目不是用說的，不加「說」。
  final bool isVoice;

  const _CommandRow({
    required this.say,
    required this.result,
    this.spoken,
    this.isVoice = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: spoken ?? (isVoice ? '說$say，$result' : '$say，$result'),
      excludeSemantics: true,
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            say,
            style: const TextStyle(
              fontSize: _bodySize,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '→ $result',
            style: TextStyle(
              fontSize: _bodySize - 1,
              height: 1.4,
              color: Colors.grey[800],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _Example extends StatelessWidget {
  final String say;
  final String result;
  final String spoken; // 螢幕閱讀器要唸的文字（符號會被略過，所以要用文字說明）

  const _Example(
      {required this.say, required this.result, required this.spoken});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue[50],
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('你說：$say',
              style: const TextStyle(fontSize: _bodySize, height: 1.5)),
          const SizedBox(height: 4),
          Text('畫面顯示：$result',
              style: const TextStyle(
                  fontSize: _bodySize,
                  height: 1.5,
                  fontWeight: FontWeight.w600)),
        ],
      ),
      ),
    );
  }
}
