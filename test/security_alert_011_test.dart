// Security and Alert: the summary, blocking a group, the way back, the live list and the numbers under the globe.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/screens/alert_tab.dart';
import 'package:sentinel_client/screens/blacklist_screen.dart';
import 'package:sentinel_client/screens/investigate_screens.dart';
import 'package:sentinel_client/screens/security_tab.dart';

import 'alert_test.dart' show FakePage, alertAnswers, now, view;
import 'helpers.dart';
import 'widget_helpers.dart';

FakeServer security() => FakeServer()
  ..answers['GET /api/aegis/alerts'] = {'total': 4, 'items': [
    {'src_ip': '203.0.113.7', 'dest_ip': '10.0.0.5', 'severity': 2, 'signature': 'SSH scan', 'country': 'NL', 'ts': '2026-12-20T08:00:00+00:00'},
    {'src_ip': '203.0.113.8', 'dest_ip': '10.0.0.5', 'severity': 2, 'signature': 'SSH scan', 'ts': '2026-12-20T08:00:00+00:00'},
    {'src_ip': '198.51.100.4', 'dest_ip': '10.0.0.5', 'severity': 1, 'signature': 'Exploit attempt', 'ts': '2026-12-20T08:00:00+00:00'},
  ]}
  ..answers['GET /api/aegis/blocks'] = {'items': [], 'login_bans': []}
  ..answers['POST /api/aegis/blocks'] = {'ok': true}
  ..answers['DELETE /api/aegis/blocks/203.0.113.7'] = {'ok': true}
  ..answers['DELETE /api/aegis/blocks/203.0.113.8'] = {'ok': true};

Future<void> tap(WidgetTester t, Finder f) async {
  await t.tap(f);
  await settle(t);
}

Finder inDialog(String button) => find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, button));

void main() {
  test('a flag stands beside the two letters of a country', () {
    expect(flagged('NL'), '\u{1F1F3}\u{1F1F1} NL');
    expect(flagged('Exampleland'), 'Exampleland');
  });

  testWidgets('Security says what waits and what is worst, and a row says where from and when', (t) async {
    await scenario(t, security(), const SecurityTab(), (hub) async {
      await settle(t);
      expect(find.text('Waiting for a decision: 3 addresses. The worst: Exploit attempt, 198.51.100.4, 1 attempt.'), findsOneWidget);
      await tap(t, find.text('SSH scan'));
      expect(find.textContaining('${flagged('NL')} · last '), findsOneWidget);
    });
  });

  testWidgets('a whole group is blocked after its addresses are shown, and can be taken back', (t) async {
    final f = security();
    await scenario(t, f, const SecurityTab(), (hub) async {
      await settle(t);
      await tap(t, find.text('SSH scan'));
      await tap(t, find.text('Block all: 2 addresses'));
      expect(find.textContaining('203.0.113.7\n203.0.113.8'), findsOneWidget);
      expect((asked, f.count('POST /api/aegis/blocks')), (0, 0));
      await tap(t, find.text('Cancel'));
      expect((asked, f.count('POST /api/aegis/blocks')), (0, 0));

      await tap(t, find.text('Block all: 2 addresses'));
      await tap(t, inDialog('Block'));
      expect((asked, f.count('POST /api/aegis/blocks')), (1, 2), reason: 'one fingerprint for the group');
      expect(find.textContaining('Addresses blocked: 2 of 2'), findsOneWidget);

      await tap(t, find.text('Undo'));
      expect(find.textContaining('will be able to connect again'), findsOneWidget);
      expect(f.count('DELETE /api/aegis/blocks/203.0.113.7'), 0, reason: 'asked first, as any unblock');
      await tap(t, inDialog('Unblock'));
      expect((asked, f.count('DELETE /api/aegis/blocks/203.0.113.7'), f.count('DELETE /api/aegis/blocks/203.0.113.8')), (2, 1, 1));
    });
  });

  testWidgets('one block offers the way back, not for an address that was blocked already', (t) async {
    final f = security();
    await scenario(t, f, const BlacklistScreen(), (hub) async {
      await settle(t);
      await tap(t, find.byType(FloatingActionButton));
      await t.enterText(find.widgetWithText(TextField, 'Public IP address'), '203.0.113.7');
      await tap(t, inDialog('Block'));
      expect(find.text('Undo'), findsOneWidget);
      f.answers['GET /api/aegis/blocks'] = {'items': [{'ip': '203.0.113.7', 'source': 'ui'}], 'login_bans': []};
      await t.pump(const Duration(seconds: 11));
      await settle(t);
      expect(find.text('Undo'), findsNothing, reason: 'it goes away by itself');
      await tap(t, find.byTooltip('Refresh'));
      await tap(t, find.byType(FloatingActionButton));
      await t.enterText(find.widgetWithText(TextField, 'Public IP address'), '203.0.113.7');
      await tap(t, inDialog('Block'));
      expect(find.text('Undo'), findsNothing);
    });
  });

  testWidgets('the exploited vulnerabilities that can be fixed stand first', (t) async {
    final f = FakeServer()..answers['GET /api/vulns/cves'] = {'cves': [
      for (final (id, kev, fix) in [('CVE-2026-1', true, false), ('CVE-2026-2', true, true), ('CVE-2026-3', false, true)]) {'cve': id, 'kev': kev, 'fixable': fix, 'severity': 'high', 'hosts': 1},
    ]};
    await scenario(t, f, const CveListScreen(), (hub) async {
      await settle(t);
      double at(String id) => t.getTopLeft(find.text(id)).dy;
      expect(at('CVE-2026-2'), lessThan(at('CVE-2026-1')));
      expect(at('CVE-2026-1'), lessThan(at('CVE-2026-3')));
      expect(find.textContaining('no fix yet'), findsOneWidget);
    });
  });

  group('Alert', () {
    late FakeServer f;
    setUp(() {
      AlertTab.makePage = FakePage.new;
      f = FakeServer()
        ..answers.addAll({'GET /api/v1/issues': {'issues': []}, ...alertAnswers()})
        ..answers['POST /api/aegis/blocks'] = {'ok': true};
    });

    Future<void> openAlert(WidgetTester t) async {
      await settle(t);
      await tap(t, find.text('Alert'));
    }

    testWidgets('an address that is not blocked has a button, with the usual question', (t) async {
      await scenario(t, f, const AppShell(), (hub) async {
        await openAlert(t);
        expect(find.widgetWithText(TextButton, 'Block'), findsOneWidget, reason: 'the other one is blocked');
        await tap(t, find.widgetWithText(TextButton, 'Block'));
        expect(f.count('POST /api/aegis/blocks'), 0);
        await tap(t, inDialog('Block'));
        expect((asked, f.bodyOf('POST /api/aegis/blocks')['ip']), (1, '203.0.113.8'));
        expect(find.text('blocked'), findsNWidgets(2));
        expect(find.text('Undo'), findsOneWidget);
      });
    });

    testWidgets('one service only; the list stands still after a touch and counts what is new', (t) async {
      await scenario(t, f, const AppShell(), (hub) async {
        f.answers['GET /api/alert/view/stream'] = {...alertAnswers()['GET /api/alert/view/stream']! as Map<String, Object>, 'max_age': 1};
        await openAlert(t);
        await tap(t, find.widgetWithText(FilterChip, 'HTTP'));
        expect((find.text('203.0.113.7').evaluate().length, find.text('203.0.113.8').evaluate().length), (0, 1));
        await tap(t, find.widgetWithText(FilterChip, 'All'));

        await tap(t, find.text('Pause'));
        f.answers['GET /api/alert/view/stream'] = view('stream', {'blocked_known': true, 'rows': [
          {'ip': '203.0.113.9', 'last': now + 60, 'n': 1, 'protocol': 'rdp', 'port': 3389, 'blocked': false},
        ]});
        // The next question waits by the real clock.
        await t.runAsync(() => Future.delayed(const Duration(seconds: 4)));
        await t.pump(const Duration(seconds: 4));
        await settle(t);
        expect(find.text('Paused, new: 1'), findsOneWidget);
        expect(find.text('203.0.113.9'), findsNothing);
        await tap(t, find.text('Resume'));
        expect(find.text('203.0.113.9'), findsOneWidget);

        final g = await t.startGesture(t.getCenter(find.text('203.0.113.9')));
        await t.pump();
        expect(find.text('Paused, new: 0'), findsOneWidget);
        await g.cancel();
      });
    });

    testWidgets('a number under the globe opens the statistics over the whole height; dragging does the same', (t) async {
      await scenario(t, f, const AppShell(), (hub) async {
        t.view.physicalSize = const Size(360, 780);
        t.view.devicePixelRatio = 1;
        await openAlert(t);
        double top() => t.getTopLeft(find.byType(DraggableScrollableSheet)).dy;
        double panel() => t.getTopLeft(find.byType(CustomScrollView).last).dy;
        await t.drag(find.text('Live'), const Offset(0, -700));
        await settle(t);
        expect(panel(), moreOrLessEquals(top(), epsilon: 1), reason: 'the globe is gone under the list');
        await t.drag(find.text('Live'), const Offset(0, 300));
        await settle(t);
        expect(panel(), greaterThan(top() + 100));

        await tap(t, find.text('today'));
        expect(find.text('390 until this time, 700 in the whole day'), findsOneWidget);
        expect(panel(), moreOrLessEquals(top(), epsilon: 1));
      });
    });

    testWidgets('at 360 dp with large letters nothing overflows', (t) async {
      await t.runAsync(fonts);
      await scenario(t, f, const AppShell(), (hub) async {
        t.view.physicalSize = const Size(360, 780);
        t.view.devicePixelRatio = 1;
        t.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
        await openAlert(t);
        await t.drag(find.text('Live'), const Offset(0, -700));
        await settle(t);
        expect(t.takeException(), isNull);
      });
    });
  });
}
