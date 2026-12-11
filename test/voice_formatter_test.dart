import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/voice_formatter.dart';

// 和 Kotlin 版共用同一份 test/format_cases.tsv
void main() {
  const modes = {
    'off': FormatMode.off,
    'general': FormatMode.general,
    'emailBody': FormatMode.emailBody,
    'emailSubject': FormatMode.emailSubject,
  };
  String un(String s) => s.replaceAll(r'\n', '\n');

  final lines = File('test/format_cases.tsv').readAsLinesSync().skip(1);
  for (final line in lines) {
    if (line.isEmpty) continue;
    final p = line.split('\t');
    test('${p[0]}｜${p[2]}', () {
      expect(
        VoiceFormatter.format(un(p[2]), mode: modes[p[0]]!, before: un(p[1])),
        un(p[3]),
      );
    });
  }
}
