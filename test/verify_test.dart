// The buttons under a finding notification and "Verify": asked first, sent without "force", the verdict shown.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/services/biometric_service.dart';
import 'package:sentinel_client/services/notifier.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

final _path = '/api/issues/${keyB64('k')}';

void main() {
  test('three buttons under a finding, only the reminder without one to open', () {
    final all = findingActions('cs', open: true);
    expect([for (final a in all) a.title], ['Detail', 'Ověřit', 'Za hodinu']);
    expect([for (final a in all) a.showsUserInterface], [true, true, false]);
    expect([for (final a in findingActions('en', open: false)) a.id], [laterId]);
  });

  test('only "Verify" asks for a check', () {
    Notifier.secret = 's';
    final p = Notifier.payload('work', key: 'k');
    expect(Notifier.parse(p)!.recheck, isFalse);
    expect(Notifier.parse(p, recheck: true)!.recheck, isTrue);
  });

  testWidgets('menu: asked first, then sent without force and the verdict shown', (t) async {
    final sent = <String>[];
    final f = FakeServer()
      ..answers['GET $_path/detail'] = {'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'disk full', 'status': 'active'}, 'events': []}
      ..answers['GET /api/v1/issues'] = {'issues': issues(['k'])}
      ..answers['POST $_path/recheck'] = (http.Request r) async {
        sent.add(r.body);
        return http.Response('{"verdict": "still_active", "detail": "Seen 2 min ago."}', 200);
      };
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
      await t.runAsync(() => hub.current!.refreshIssues());
      await settle(t);
      Future<void> tap(Finder what) async {
        await t.tap(what);
        await settle(t);
      }

      await tap(find.text('More'));
      await tap(find.text('Verify'));
      expect(find.textContaining('it resolves it'), findsOneWidget);
      await tap(find.text('Cancel'));
      expect(sent, isEmpty);
      await tap(find.text('More'));
      await tap(find.text('Verify'));
      await tap(find.widgetWithText(FilledButton, 'Verify'));
      expect(sent, ['{}']);
      expect(find.text('The finding still holds'), findsOneWidget);
      expect(find.text('Seen 2 min ago.'), findsOneWidget);
    });
  });

  testWidgets('from a notification: asked at once, and without a screen lock of the phone nothing is sent', (t) async {
    var sent = 0;
    final f = FakeServer()
      ..answers['GET $_path/detail'] = {'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'disk full', 'status': 'active'}, 'events': []}
      ..answers['GET /api/v1/issues'] = {'issues': issues(['k'])}
      ..answers['POST $_path/recheck'] = (http.Request r) async {
        sent++;
        return http.Response('{}', 200);
      };
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k', readOnly: true, recheck: true)), (hub) async {
      await t.runAsync(() => hub.current!.refreshIssues());
      await settle(t);
      person = Person.noLock;
      expect(find.text('Verify the finding?'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Verify'));
      await settle(t);
      expect(sent, 0);
    });
  });
}
