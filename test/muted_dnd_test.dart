import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/l10n/strings.dart';
import 'package:sentinel_client/widgets/mode_strip.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Do not disturb is named in the line and the tap leads to its settings', () async {
    final asked = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('sentinel/system'), (call) async => asked.add(call.method));
    expect(mutedPlace('dnd'), 'dnd');
    expect(mutedPlace('app'), 'notifications');
    expect(mutedPlace('group'), 'notifications');
    expect(mutedPlace('silent'), 'channel');
    expect(mutedPlace('off'), 'channel');
    for (final lang in ['cs', 'en']) {
      expect(S.tr(lang, 'muted_line_dnd'), isNot('muted_line_dnd'));
      expect(S.tr(lang, 'muted_line_dnd'), contains(lang == 'cs' ? 'Nerušit' : 'Do not disturb'));
    }
  });
}
