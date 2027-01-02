import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/screens/agent_detail_screen.dart';
import 'package:sentinel_client/screens/machines_screen.dart';
import 'package:sentinel_client/screens/notices_screen.dart';
import 'package:sentinel_client/screens/sounds_screen.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:sentinel_client/widgets/look.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

FakeServer machines() => FakeServer()
  ..answers['GET /api/agents/list'] = {'agents': [
    {'hostname': 'alpha', 'status': 'online', 'agent_group': 'servers', 'load': {'disk': 20}},
    {'hostname': 'beta', 'status': 'online', 'agent_group': 'servers', 'load': {'disk': 93}},
    {'hostname': 'gamma', 'status': 'offline', 'last_seen': '2026-12-01T10:00:00+00:00', 'maintenance_until': '2099-01-01T00:00:00+00:00', 'os_name': 'Windows Server'},
  ]};

void main() {
  double y(WidgetTester t, String s) => t.getTopLeft(find.text(s)).dy;
  Notice notice(String key, String kind, DateTime at) => Notice(key, kind, key: key, host: 'web1', title: 'Finding $key', text: 'x', at: at, came: at);

  testWidgets('order, disk bar, offline since and maintenance, groups that close', (t) async {
    await scenario(t, machines(), const MachinesScreen(), (hub) async {
      await settle(t);
      expect(find.byType(DiskBar), findsNWidgets(2));
      expect(find.textContaining('Offline since'), findsOneWidget);
      expect(find.text('Maintenance'), findsOneWidget);
      expect(find.byIcon(Icons.window_rounded), findsOneWidget);
      expect(y(t, 'alpha'), lessThan(y(t, 'beta')));
      await t.tap(find.text('By trouble'));
      await settle(t);
      await t.tap(find.text('By disk'));
      await settle(t);
      expect(y(t, 'beta'), lessThan(y(t, 'alpha')));
      expect(storage.machinesView['sort'], 'disk');
      await t.tap(find.text('servers'));
      await settle(t);
      expect(find.text('alpha'), findsNothing);
      expect(find.text('gamma'), findsOneWidget);
      expect(storage.machinesView['closed'], 'servers');
    });
  });

  testWidgets('groups and sounds do not overflow a narrow screen with large letters', (t) async {
    await t.runAsync(fonts);
    for (final screen in [const MachinesScreen(), Builder(builder: (c) => SoundsScreen(storage.instances.single))]) {
      await scenario(t, machines(), MediaQuery(data: const MediaQueryData(size: Size(360, 800), textScaler: TextScaler.linear(1.6)), child: screen), (hub) async {
        t.view.physicalSize = const Size(360, 800);
        await settle(t);
        expect(t.takeException(), isNull, reason: '${screen.runtimeType}');
      });
    }
  });

  testWidgets('the detail shows the last day of the disk on top', (t) async {
    final f = FakeServer()..answers['GET /api/agents/compare'] = {'data': {'web1': {
      'disk_used_pct:/': [{'ts': '2026-12-30T01:00:00+00:00', 'v': 40}, {'ts': '2026-12-30T02:00:00+00:00', 'v': 46}],
    }}};
    await scenario(t, f, const AgentDetailScreen(hostname: 'web1'), (hub) async {
      await settle(t);
      expect(find.text('Last 24 hours'), findsOneWidget);
      expect(find.text('40–46 %'), findsOneWidget);
      expect(find.text('46 %'), findsOneWidget);
    });
  });

  test('the morning summary counts the findings of the night, and there is none without them', () async {
    final i = await signedIn(), now = DateTime(2026, 12, 30, 2);
    final plan = morningPlan(i, 'en', 7 * 60, [notice('a', 'high', DateTime(2026, 12, 30, 1)), notice('b', 'critical', DateTime(2026, 12, 29, 23)), notice('old', 'high', DateTime(2026, 12, 29, 12))], now)!;
    expect(plan.at, DateTime(2026, 12, 30, 7));
    expect(plan.title, contains('2 findings'));
    expect(plan.body, 'Critical 1, High 1\nFinding b\nFinding a');
    expect(morningPlan(i, 'en', 7 * 60, [notice('old', 'high', DateTime(2026, 12, 29, 12))], now), isNull);
    final all = planOf(i, 'en', const Schedule(), const [], const [], now, morning: plan);
    expect(all.map((p) => p.tag), contains('morning home'));
  });

  test('"In an hour" keeps a reminder of the finding without opening the app', () async {
    final i = await signedIn(), prefs = await SharedPreferences.getInstance();
    await prefs.setString('notice_secret', Notifier.secret); // as the app has stored it at its start
    final before = DateTime.now();
    await remindInAnHour(Notifier.payload(i.id, event: 'e', key: 'k', title: 'web1', text: 'disk full'));
    await prefs.reload();
    final r = Reminder.decodeAll(prefs.getString(Planner.remindersKey)).single;
    expect((r.text, r.instance, r.key), ('disk full', 'home', 'k'));
    expect(r.at.difference(before).inMinutes, inInclusiveRange(59, 60));
    await storage.plan();
    expect(storage.reminders.single.key, 'k', reason: 'the open app reads it too');
  });

  test('a finding has "Detail", "Verify" and "In an hour"; findings of one severity lie under one head with their number', () async {
    final i = await signedIn(), prefs = await SharedPreferences.getInstance();
    final out = AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin());
    final now = DateTime.now();
    await out.announce(notice('a', 'high', now));
    expect([for (final a in (lastDetails['actions'] as List)) (a as Map)['title']], ['Detail', 'Verify', 'In an hour']);
    await out.announce(notice('b', 'high', now));
    await out.announce(notice('c', 'medium', now));
    expect(active.keys, contains('home group high'));
    expect(active.keys, isNot(contains('home group medium')));
    expect(jsonEncode(active['home group high']!['channel']), contains('info'));
  });

  testWidgets('every severity can be tried out, and the morning summary switched on', (t) async {
    await scenario(t, FakeServer(), Builder(builder: (c) => SoundsScreen(storage.instances.single)), (hub) async {
      await settle(t);
      expect(find.text('Try'), findsNWidgets(4));
      await t.tap(find.text('Try').first);
      await settle(t);
      expect(lastShown, ('inst_home_critical', false));
    });
  });

  testWidgets('the morning summary is switched on at 7:00', (t) async {
    await scenario(t, FakeServer(), const NoticesScreen(), (hub) async {
      await settle(t);
      await t.tap(find.descendant(of: find.widgetWithText(ListTile, 'Morning summary'), matching: find.byType(Switch)));
      await settle(t);
      expect(storage.morning, 7 * 60);
    });
  });
}
