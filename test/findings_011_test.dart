import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/services/redact.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

Map<String, Object> finding(String key, {String host = 'web1', String severity = 'high', DateTime? seen}) =>
    {'key': key, 'host': host, 'channel_type': 'INFRA', 'last_line': 'line $key', 'db_severity': severity, 'first_seen': (seen ?? DateTime(2020)).toUtc().toIso8601String()};

FakeServer serving(List<Map<String, Object>> all) => FakeServer()
  ..answers['GET /api/v1/issues'] = {'issues': all}
  ..answers['POST /api/issues/${keyB64('a')}/resolve'] = {'status': 'ok'}
  ..answers['POST /api/issues/snooze'] = {'status': 'ok'}
  ..answers['POST /api/issues/unsnooze'] = {'status': 'ok'};

double top(WidgetTester t, String text) => t.getTopLeft(find.text(text)).dy;

void main() {
  testWidgets('new since the last visit, today and older are told apart; critical stays on top', (t) async {
    final now = DateTime.now(), today = DateTime(now.year, now.month, now.day);
    final f = serving([
      finding('old'),
      finding('crit', severity: 'critical'),
      finding('new', seen: now),
      finding('today', seen: today),
    ]);
    final visit = ValueNotifier(0);
    await scenario(t, f, ValueListenableBuilder(valueListenable: visit, builder: (_, n, __) => FindingsScreen(key: ValueKey(n))), (hub) async {
      await settle(t);
      // Nobody has left the app yet: nothing is new.
      expect(find.text('New'), findsNothing);
      expect(find.text('Today'), findsOneWidget);
      await t.runAsync(() => storage.setFindingsLeft(now.subtract(const Duration(milliseconds: 1))));
      visit.value = 1;
      await settle(t);
      final order = [top(t, 'line crit'), top(t, 'New'), top(t, 'line new'), top(t, 'Today'), top(t, 'line today'), top(t, 'Older'), top(t, 'line old')];
      expect(order, [...order]..sort());
      expect(find.text('High'), findsWidgets, reason: 'the severity in words');
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('a swipe to the right resolves and can be taken back, to the left snoozes and is undone on the server', (t) async {
    final f = serving([finding('a')]);
    final resolve = 'POST /api/issues/${keyB64('a')}/resolve';
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      await t.drag(find.byType(FindingRow), const Offset(900, 0));
      await settle(t);
      expect(find.text('line a'), findsNothing);
      expect(f.count(resolve), 0, reason: 'it waits for the time to take it back');
      await t.tap(find.text('Undo'));
      await settle(t);
      expect(find.text('line a'), findsOneWidget);
      expect(f.count(resolve), 0);

      await t.drag(find.byType(FindingRow), const Offset(-900, 0));
      await settle(t);
      await t.tap(find.text('1 hour'));
      await settle(t);
      expect(f.bodyOf('POST /api/issues/snooze')['hours'], 1);
      await t.tap(find.text('Undo'));
      await settle(t);
      expect(f.count('POST /api/issues/unsnooze'), 1);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('one chosen finding: ask the AI, or only its machine', (t) async {
    final f = serving([finding('a'), finding('b', host: 'db1')]);
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      await t.longPress(find.text('line b'));
      await settle(t);
      expect(find.text('Ask the AI'), findsOneWidget);
      await t.tap(find.text('Only db1'));
      await settle(t);
      expect(find.byType(FindingRow), findsOneWidget);
      expect(find.text('line b'), findsOneWidget);
      await t.tap(find.widgetWithText(FilterChip, 'db1'));
      await settle(t);
      expect(find.byType(FindingRow), findsNWidgets(2));
    });
  });

  testWidgets('an empty list says when something was last resolved and how much in a week', (t) async {
    String back(int days) => DateTime.now().toUtc().subtract(Duration(days: days)).toIso8601String();
    final f = serving([])
      ..answers['GET /api/issues/history'] = {'items': [{'resolved_at': back(2)}, {'resolved_at': back(5)}, {'resolved_at': back(20)}]};
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      expect(find.text('Last resolved 2 days ago. Resolved in 7 days: 2.'), findsOneWidget);
    });
  });

  test('what is shared does not tell whose it is', () {
    final text = redact(
        'web1 and web1-old: login of alice from 192.0.2.7 and 2001:db8::5 at 10:00:00, mail bob@example.org, '
        'see https://sentinel.example.org/x, host db.lab.example, key in /home/carol/.ssh, sshd.service, 00:11:22:33:44:55',
        ['web1', 'web1-old', 'alice']);
    for (final secret in ['web1', 'alice', '192.0.2.7', '2001:db8', 'bob', 'example', 'carol', '00:11:22']) {
      expect(text, isNot(contains(secret)));
    }
    expect(text, allOf(contains('10:00:00'), contains('sshd.service'), contains('/home/[user]/.ssh')));
  });

  testWidgets('Share shows the text first and sends what the person left in it', (t) async {
    final sent = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async {
      if (c.method == 'share') sent.add(c.arguments as String);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null));
    final f = serving([finding('a')])
      ..answers['GET /api/issues/${keyB64('a')}/detail'] = {
        'issue': {'key': 'a', 'host': 'web1', 'severity': 'HIGH', 'text': 'web1 lost 192.0.2.9'},
        'events': [],
      };
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'a')), (hub) async {
      await settle(t);
      await t.tap(find.text('More'));
      await settle(t);
      await t.tap(find.text('Share as text'));
      await settle(t);
      expect(sent, isEmpty);
      final shown = t.widget<TextField>(find.byType(TextField)).controller!.text;
      expect(shown, allOf(contains('High'), isNot(contains('web1')), isNot(contains('192.0.2.9'))));
      await t.tap(find.text('Share'));
      await settle(t);
      expect(sent, [shown]);
    });
  });
}
