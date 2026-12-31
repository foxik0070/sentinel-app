// Lists of several Sentinels when one is silent, approvals, search, maintenance of a group, the page of an address.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/screens/agent_detail_screen.dart';
import 'package:sentinel_client/screens/agent_groups_screen.dart';
import 'package:sentinel_client/screens/approvals_screen.dart';
import 'package:sentinel_client/screens/blacklist_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/global_search_screen.dart';
import 'package:sentinel_client/screens/ignored_screen.dart';
import 'package:sentinel_client/screens/machines_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/reminders_screen.dart';
import 'package:sentinel_client/screens/security_screens.dart';
import 'package:sentinel_client/screens/security_tab.dart';
import 'package:sentinel_client/screens/wiki_screen.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/widgets/look.dart';
import 'package:sentinel_client/widgets/mode_strip.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

const _json = {'content-type': 'application/json'};

/// A different answer of each server; null = it does not answer.
Future<http.Response> Function(http.Request) _by(Object? home, Object? other) => (r) async {
      final a = r.url.host == 'work.example.org' ? other : home;
      if (a == null) throw http.ClientException('Connection refused');
      return http.Response(jsonEncode(a), 200, headers: _json);
    };

Future<void> _ask(WidgetTester t, InstanceHub hub) async {
  await settle(t);
  await t.runAsync(() async {
    for (var i = 0; i < 2; i++) {
      for (final s in hub.sessions) {
        await s.refreshIssues();
      }
    }
  });
  await settle(t);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const home = 'sentinel.example.org', work = 'work.example.org';

  group('one of two Sentinels is silent', () {
    FakeServer server() => FakeServer()
      ..answers['GET /api/v1/issues'] = _by({'issues': issues(['a'])}, null)
      ..answers['GET /api/agents/list'] = _by({'agents': [{'hostname': 'web1', 'status': 'online'}]}, null)
      ..answers['GET /api/security_center'] = _by({'hosts': []}, null)
      ..answers['GET /api/aegis/alerts'] = _by({'total': 0, 'items': []}, null)
      ..answers['GET /api/aegis/blocks'] = _by({'items': [], 'login_bans': []}, null)
      ..answers['GET /api/aegis/overview'] = _by({'sensors': []}, null);

    for (final (screen, first) in [(const FindingsScreen(), 'line'), (const MachinesScreen(), 'web1'), (const SecurityTab(), 'To decide')]) {
      testWidgets('${screen.runtimeType}: one row at the end of the list', (t) async {
        await scenario(t, server(), screen, two: true, (hub) async {
          await _ask(t, hub);
          expect(find.byType(NeedsServer), findsNothing);
          final row = find.byType(SilentRow);
          expect(find.descendant(of: row, matching: find.text('$work: no connection')), findsOneWidget);
          expect(find.descendant(of: row, matching: find.text('Retry')), findsOneWidget);
          expect(t.getTopLeft(row).dy, greaterThan(t.getTopLeft(find.text(first)).dy));
          expect(t.takeException(), isNull);
        });
      });
    }

    testWidgets('a search without a result says so first', (t) async {
      await scenario(t, server(), const FindingsScreen(), two: true, (hub) async {
        await _ask(t, hub);
        await t.tap(find.byIcon(Icons.search_rounded));
        await settle(t);
        await t.enterText(find.byType(TextField), 'zzz');
        await settle(t);
        expect(t.getTopLeft(find.byType(SilentRow)).dy, greaterThan(t.getTopLeft(find.text('No match')).dy));
        expect(find.byType(NeedsServer), findsNothing);
      });
    });

    testWidgets('all in order is said only about the one that answers', (t) async {
      final f = server()..answers['GET /api/v1/issues'] = _by({'issues': []}, null);
      await scenario(t, f, const FindingsScreen(), two: true, (hub) async {
        await _ask(t, hub);
        expect(find.text('$home: nothing to deal with'), findsOneWidget);
        expect(find.textContaining('$home: all in order'), findsOneWidget);
        expect(find.byType(SilentRow), findsOneWidget);
      });
    });

    testWidgets('the large panel when none answers', (t) async {
      final f = server();
      for (final k in f.answers.keys.toList()) {
        f.answers[k] = _by(null, null);
      }
      await scenario(t, f, const MachinesScreen(), two: true, (hub) async {
        await _ask(t, hub);
        expect(find.byType(NeedsServer), findsNWidgets(2));
        expect(find.byType(SilentRow), findsNothing);
      });
    });
  });

  testWidgets('a failed reading is said in words', (t) async {
    final f = FakeServer()..answers['GET /api/v1/issues'] = http.Response('x', 403);
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await _ask(t, hub);
      expect(find.textContaining('This role or scope may not see this page.'), findsOneWidget);
      expect(find.textContaining('Exception'), findsNothing);
    });
  });

  testWidgets('machines: silent first, then the worst finding, then the name; critical in words; the chip', (t) async {
    final f = FakeServer()
      ..answers['GET /api/v1/issues'] = {'issues': [
        {'key': '1', 'host': 'm-critical', 'channel_type': 'INFRA', 'last_line': 'x', 'db_severity': 'critical'},
        {'key': '2', 'host': 'm-critical', 'channel_type': 'INFRA', 'last_line': 'x', 'db_severity': 'low'},
        {'key': '3', 'host': 'c-low', 'channel_type': 'INFRA', 'last_line': 'x', 'db_severity': 'low'},
      ]}
      ..answers['GET /api/agents/list'] = {'agents': [
        for (final h in ['b-fine', 'a-fine', 'c-low', 'm-critical']) {'hostname': h, 'status': 'online'},
        {'hostname': 'z-silent', 'status': 'offline', 'last_seen': '2026-12-01T10:00:00+00:00'},
      ]};
    await scenario(t, f, const MachinesScreen(), (hub) async {
      await _ask(t, hub);
      final order = ['z-silent', 'm-critical', 'c-low', 'a-fine', 'b-fine'];
      final y = [for (final h in order) t.getTopLeft(find.text(h)).dy];
      expect(y, [...y]..sort());
      expect(find.text('1 critical'), findsOneWidget);
      expect(find.text('1 finding'), findsOneWidget);
      await t.tap(find.text('With findings 2'));
      await settle(t);
      expect(find.text('a-fine'), findsNothing);
      expect(find.text('z-silent'), findsNothing);
      expect(find.text('m-critical'), findsOneWidget);
    });
  });

  group('approvals', () {
    final action = {'id': 5, 'node': 'web1', 'command': 'systemctl restart nginx', 'risk_score': 1};

    testWidgets('the list that is not empty opens, the tabs and the Sentinels have numbers, a decision lowers them', (t) async {
      final f = FakeServer()
        ..answers['GET /api/agent_proposals'] = {'proposals': []}
        ..answers['GET /api/v1/actions'] = _by({'actions': [action, {...action, 'id': 6}]}, {'actions': [action]})
        ..answers['POST /api/v1/actions/5/delete'] = {'status': 'ok'};
      await scenario(t, f, const ApprovalsScreen(), two: true, (hub) async {
        await _ask(t, hub);
        expect(find.text('Reactions of agents 0'), findsOneWidget);
        expect(find.text('AI proposals 2'), findsOneWidget);
        expect(find.text('Approve and run'), findsNWidgets(2));
        expect(find.text('$home 2'), findsOneWidget);
        expect(find.text('$work 1'), findsOneWidget);
        await t.tap(find.widgetWithText(OutlinedButton, 'Reject').first);
        await settle(t);
        await t.tap(find.widgetWithText(FilledButton, 'Reject'));
        await settle(t);
        expect(f.count('POST /api/v1/actions/5/delete'), 1);
        expect(find.text('AI proposals 1'), findsOneWidget);
        expect(t.takeException(), isNull);
        // A tab opened again is read again: what was decided must not come back from the first reading.
        f.answers['GET /api/v1/actions'] = {'actions': [{...action, 'id': 6}]};
        await t.tap(find.text('Reactions of agents 0'));
        await settle(t);
        await t.tap(find.text('AI proposals 1'));
        await settle(t);
        expect(find.text('Approve and run'), findsOneWidget);
      });
    });

    testWidgets('without a connection the buttons are off and say why', (t) async {
      final f = FakeServer()
        ..answers['GET /api/agent_proposals'] = {'proposals': []}
        ..answers['GET /api/v1/actions'] = {'actions': [action]};
      await scenario(t, f, const ApprovalsScreen(), (hub) async {
        await _ask(t, hub);
        FilledButton run() => t.widget(find.widgetWithText(FilledButton, 'Approve and run'));
        expect(run().onPressed, isNotNull);
        f.dead = true;
        await _ask(t, hub);
        expect(run().onPressed, isNull);
        expect(find.textContaining('No connection. Changes work only'), findsOneWidget);
      });
    });

    testWidgets('More has one row for each Sentinel, and says for which one the others open', (t) async {
      final f = FakeServer()
        ..answers['GET /api/agent_proposals'] = {'proposals': []}
        ..answers['GET /api/v1/actions'] = _by({'actions': [action, action]}, {'actions': [action]});
      await scenario(t, f, const MoreScreen(), two: true, (hub) async {
        await _ask(t, hub);
        expect(find.text('2 proposals wait for approval'), findsOneWidget);
        expect(find.descendant(of: find.widgetWithText(ListRow, '1 proposal waits for approval'), matching: find.widgetWithText(InstanceTag, work)), findsOneWidget);
        expect(find.text('for $home'), findsOneWidget);
        f.seen.clear();
        await t.tap(find.text('1 proposal waits for approval'));
        await settle(t);
        expect(find.byType(ApprovalsScreen), findsOneWidget);
        expect({for (final r in f.seen) if (r.url.path == '/api/v1/actions') r.url.host}, {work});
      });
    });
  });

  group('a number of several Sentinels', () {
    Map<String, Object> center(int n) => {'hosts': [for (var i = 0; i < n; i++) {'host': 'h$i', 'flags': ['kev'], 'vulns': {'kev': 1, 'fixable': 1}}]};
    FakeServer server(int a, int b) => FakeServer()
      ..answers['GET /api/security_center'] = _by(center(a), center(b))
      ..answers['GET /api/aegis/blocks'] = {'items': [], 'login_bans': []};

    testWidgets('the choice says the number of each', (t) async {
      await scenario(t, server(2, 1), const SecurityTab(), two: true, (hub) async {
        await _ask(t, hub);
        expect(find.text('3 need action'), findsOneWidget);
        await t.tap(find.text('Security Center'));
        await settle(t);
        expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('2 need action')), findsOneWidget);
        expect(find.descendant(of: find.byType(BottomSheet), matching: find.text('1 needs action')), findsOneWidget);
      });
    });

    testWidgets('only one has any: it opens at once', (t) async {
      final f = server(0, 1);
      await scenario(t, f, const SecurityTab(), two: true, (hub) async {
        await _ask(t, hub);
        f.seen.clear();
        await t.tap(find.text('Security Center'));
        await settle(t);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(SecurityCenterScreen), findsOneWidget);
        expect({for (final r in f.seen) if (r.url.path == '/api/security_center') r.url.host}, {work});
      });
    });
  });

  testWidgets('the search opens a finding, a machine and a note', (t) async {
    final f = FakeServer()
      ..answers['GET /api/search'] = {'results': [
        {'type': 'issue', 'title': 'web1: disk full', 'subtitle': 'INFRA', 'key': 'k|1'},
        {'type': 'agent', 'title': 'web1', 'subtitle': 'online', 'key': 'web1'},
        {'type': 'wiki', 'title': 'About disks', 'subtitle': 'Wiki', 'key': 'disks'},
      ]};
    await scenario(t, f, const GlobalSearchScreen(), (hub) async {
      await settle(t);
      await t.enterText(find.byType(TextField), 'w');
      await settle(t);
      expect(find.text('Write at least two letters.'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'web');
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('No results.'), findsNothing, reason: 'nobody has asked yet');
      await t.pump(const Duration(milliseconds: 500));
      await settle(t);
      for (final (text, screen) in [('web1: disk full', FindingScreen), ('web1', AgentDetailScreen), ('About disks', WikiDetailScreen)]) {
        await t.tap(find.text(text));
        await settle(t);
        expect(find.byType(screen), findsOneWidget, reason: text);
        Navigator.of(t.element(find.byType(screen))).pop();
        await settle(t);
      }
    });
  });

  testWidgets('the maintenance of a group: each button does what it says, after a question', (t) async {
    const post = 'POST /api/agents/group/db/maintenance';
    final f = FakeServer()
      ..answers['GET /api/agents/detail'] = {'groups': ['db']}
      ..answers['GET /api/agents/list'] = {'agents': [{'hostname': 'db1', 'agent_group': 'db', 'status': 'online'}]}
      ..answers[post] = {'status': 'ok'};
    await scenario(t, f, const AgentGroupsScreen(), (hub) async {
      await settle(t);
      await t.tap(find.text('db'));
      await settle(t);
      for (final (button, choice, body) in [('Turn maintenance on', '30 minutes', {'minutes': 30}), ('Turn maintenance on', '4 hours', {'minutes': 240}), ('End maintenance', null, {'clear': true})]) {
        final before = f.count(post);
        await t.tap(find.widgetWithText(OutlinedButton, button));
        await settle(t);
        if (choice != null) {
          await t.tap(find.text(choice));
          await settle(t);
        }
        expect(f.count(post), before);
        await t.tap(find.widgetWithText(FilledButton, button));
        await settle(t);
        expect(f.bodyOf(post), body);
      }
    });
  });

  test('the name of an ignored finding', () {
    expect(ignoredTitle('AGENT|web1|disk_usage'), 'web1: Disk usage');
    expect(ignoredTitle('SERVICE_FAILED|web1|nginx'), 'web1: Service failed nginx');
    expect(ignoredTitle('UPDATES|web1'), 'web1: Updates');
    expect(ignoredTitle('plain'), 'plain');
  });

  testWidgets('an address: the block, the owner and the attempts first; a device stands once', (t) async {
    final f = FakeServer()
      ..answers['GET /api/aegis/blocks'] = {'items': [{'ip': '203.0.113.7', 'source': 'honeypot', 'created_at': '2026-12-20T10:00:00+00:00', 'until': null, 'attacks': {'count': 12, 'last': '2026-12-27T10:00:00+00:00'}}]}
      ..answers['GET /api/aegis/address/203.0.113.7'] = {'info': {'country': 'Exampleland', 'isp': 'Example Net'}, 'alert': null, 'findings': [], 'login_bans': [],
        'sensor': {'names': [], 'alerts': [for (var i = 0; i < 3; i++) {'src_ip': '203.0.113.7', 'dest_ip': '192.0.2.5', 'signature': 'scan $i', 'ts': '2026-12-26T10:00:00+00:00'}],
          'talkers': [for (final p in [22, 443]) {'ip': '192.0.2.5', 'port': p, 'app': 'tcp', 'last': '2026-12-26T10:00:00+00:00'}]}};
    await scenario(t, f, const AddressScreen('203.0.113.7', blocked: null), (hub) async {
      await settle(t);
      var last = 0.0;
      for (final text in ['Blocked permanently', 'Example Net · Exampleland', '12 attempts, last ', 'scan 0', 'Devices that talked to it']) {
        final y = t.getTopLeft(find.textContaining(text)).dy;
        expect(y, greaterThan(last), reason: text);
        last = y;
      }
      expect(find.text('honeypot: 12 · network sensors: 3'), findsOneWidget);
      expect(find.text('192.0.2.5'), findsNothing);
      await t.tap(find.text('Devices that talked to it'));
      await settle(t);
      expect(find.text('192.0.2.5'), findsOneWidget);
      expect(find.textContaining('tcp 22, tcp 443'), findsOneWidget);
      expect(t.getTopLeft(find.widgetWithText(OutlinedButton, 'Unblock')).dy, greaterThan(t.view.physicalSize.height - 100));
    });
  });

  testWidgets('a deleted reminder can be taken back', (t) async {
    await scenario(t, FakeServer(), const RemindersScreen(), (hub) async {
      await t.runAsync(() => storage.setReminders([Reminder('r', 'check the backups', DateTime.now().add(const Duration(hours: 3)))]));
      await settle(t);
      await t.tap(find.byTooltip('Delete the reminder'));
      await settle(t);
      expect(storage.reminders, isEmpty);
      await t.tap(find.byType(SnackBarAction));
      await settle(t);
      expect(storage.reminders.single.text, 'check the backups');
    });
  });
}
