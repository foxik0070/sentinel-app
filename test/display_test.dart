import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/screens/display_screen.dart';
import 'package:sentinel_client/services/display_link.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

final _fp = 'ab' * 32;
final _qr = 'https://192.0.2.5:5059/p#v=1&s=${'x' * 32}&c=ABCDEFGH&fp=$_fp';

void main() {
  // No camera in a test: its view is a part of Android.
  setUp(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async => c.method == 'hasCamera' ? false : null));
  tearDown(() => DisplayScreen.hand = handOver);

  test('the QR code of a display', () {
    final code = DisplayCode.parse(_qr);
    expect([code.url.toString(), code.shown, code.fingerprint], ['https://192.0.2.5:5059', 'ABCD-EFGH', _fp]);
    for (final bad in ['http://192.0.2.5/p#v=1', 'https://192.0.2.5/x#v=1&s=${'x' * 32}&c=ABCDEFGH', 'https://u@192.0.2.5/p#v=1&s=${'x' * 32}&c=ABCDEFGH', 'sentinel-dashboard:pair?v=1&code=ABCDEFGH', _qr.replaceAll(_fp, 'zz')]) {
      expect(() => DisplayCode.parse(bad), throwsFormatException, reason: bad);
    }
  });

  Future<void> scanAndConnect(WidgetTester t) async {
    await settle(t);
    (t.state(find.byType(DisplayScreen)) as dynamic).read(_qr);
    await settle(t);
    await t.tap(find.text('Connect the display'));
    await settle(t);
  }

  testWidgets('scan, confirm, the display gets the key of this Sentinel', (t) async {
    final f = FakeServer()..answers['POST /api/dashboard/display-key'] = {'id': 7, 'key': 'k~' * 10, 'secret': 's~' * 20};
    Map<String, String>? sent;
    DisplayScreen.hand = (to, body) async {
      sent = body;
      return null;
    };
    await scenario(t, f, const DisplayScreen(), (hub) async {
      await scanAndConnect(t);
      expect(f.bodyOf('POST /api/dashboard/display-key'), {'url': 'https://192.0.2.5:5059'});
      expect([sent!['url'], sent!['key'], sent!['approval']], [server, 'k~' * 10, 's~' * 20]);
      expect(asked, 1);
      expect(find.textContaining('Done'), findsOneWidget);
    });
  });

  testWidgets('a key the display did not take is removed', (t) async {
    final f = FakeServer()
      ..answers['POST /api/dashboard/display-key'] = {'id': 7, 'key': 'k~' * 10, 'secret': 's~' * 20}
      ..answers['DELETE /api/apikeys/7'] = {'status': 'ok'};
    DisplayScreen.hand = (to, body) async => 'unreachable';
    await scenario(t, f, const DisplayScreen(), (hub) async {
      await scanAndConnect(t);
      expect(f.count('DELETE /api/apikeys/7'), 1);
      expect(find.textContaining('cannot reach'), findsOneWidget);
    });
  });
}
