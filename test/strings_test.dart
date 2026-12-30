// Every text the app shows exists in both languages, and every key a screen asks for is in the table.
// A missing key shows up on the phone as the raw key (this happened once with 39 keys).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/l10n/strings.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  final table = _read('lib/l10n/strings.dart');
  final keys = RegExp(r"^\s*'([a-zA-Z0-9_]+)':\s*\{", multiLine: true)
      .allMatches(table)
      .map((m) => m.group(1)!)
      .toSet();

  test('the table is not empty', () {
    expect(keys.length, greaterThan(300));
  });

  test('every key has a Czech and an English text', () {
    final bad = <String>[];
    for (final k in keys) {
      if (S.tr('cs', k) == k || S.tr('en', k) == k) bad.add(k);
      if (S.tr('cs', k).trim().isEmpty || S.tr('en', k).trim().isEmpty) bad.add('$k (empty)');
    }
    expect(bad, isEmpty, reason: 'keys missing a language: $bad');
  });

  test('every key used by a screen is in the table', () {
    final used = <String, String>{};
    final re = RegExp(r"""\.tr\(\s*['"]([a-zA-Z0-9_]+)['"]""");
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart') || f.path.endsWith('strings.dart')) continue;
      for (final m in re.allMatches(f.readAsStringSync())) {
        used.putIfAbsent(m.group(1)!, () => f.path);
      }
    }
    final missing = used.entries.where((e) => !keys.contains(e.key)).map((e) => '${e.key} (${e.value})').toList();
    expect(missing, isEmpty, reason: 'keys used but not in the table: $missing');
  });

  test('every kind of notifications of the server has a name', () {
    // CATEGORIES of user_notify.py
    for (final k in ['security', 'root', 'agent', 'infra', 'sentinel', 'autonomy', 'maintenance', 'prediction', 'seccenter', 'messages']) {
      expect(keys, contains('cat_$k'));
    }
  });

  test('a text with parameters keeps its placeholders in both languages', () {
    final bad = <String>[];
    for (final k in keys) {
      final cs = S.tr('cs', k), en = S.tr('en', k);
      final a = RegExp(r'\{\d\}').allMatches(cs).map((m) => m.group(0)).toSet();
      final b = RegExp(r'\{\d\}').allMatches(en).map((m) => m.group(0)).toSet();
      if (a.length != b.length || !a.containsAll(b)) bad.add(k);
    }
    expect(bad, isEmpty, reason: 'placeholders differ between languages: $bad');
  });
}
