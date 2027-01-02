// A change must go to the Sentinel the screen was opened for, whatever is chosen in the app meanwhile.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/agent_detail_screen.dart';
import 'package:sentinel_client/screens/agent_groups_screen.dart';
import 'package:sentinel_client/screens/alert_tab.dart';
import 'package:sentinel_client/screens/approvals_screen.dart';
import 'package:sentinel_client/screens/blacklist_screen.dart';
import 'package:sentinel_client/screens/chat_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/ignored_screen.dart';
import 'package:sentinel_client/screens/machines_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/security_tab.dart';
import 'package:sentinel_client/screens/ways_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart' show keyB64;
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

const _ways = {
  'ha_on': true, 'min_severity': 'low', 'routes': <String, Object>{},
  'options': {
    'categories': ['infra'],
    'way_list': [{'id': 'ha', 'name': 'Home Assistant', 'ready': true}, {'id': 'email', 'name': 'E-mail', 'ready': true}],
  },
};

/// Everything the changing screens read; the same at both, as two servers with the same numbers would answer.
FakeServer _both() => FakeServer()
  ..answers.addAll({
    'GET /api/issues/${keyB64('k')}/detail': {'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'disk full', 'status': 'active'}, 'events': []},
    'GET /api/aegis/blocks': {'configured': true, 'items': [{'ip': '203.0.113.7', 'source': 'ui', 'created_at': '2026-12-27T10:00:00+00:00'}]},
    'GET /api/aegis/address/203.0.113.7': {'info': <String, Object>{}},
    'GET /api/agent_proposals': {'proposals': [{'id': 'p1', 'host': 'web1', 'trigger': 'escalation', 'steps': [{'step': 'lock_shell', 'user': 'eve'}]}]},
    'GET /api/v1/actions': {'actions': [{'id': 5, 'node': 'web1', 'command': 'systemctl restart nginx', 'risk_score': 1}]},
    'GET /api/issues/ignored': {'ignored': [{'key': 'k', 'created_by': 'alice'}]},
    'GET /api/agents/web1/detail': {'agent': {'hostname': 'web1', 'status': 'online'}},
    'GET /api/security_center': {'agents': []},
    'GET /api/agents/detail': {'groups': ['db']},
    'GET /api/agents/list': {'agents': [{'hostname': 'web1', 'agent_group': 'db', 'status': 'online'}]},
    'GET /api/me/notify': _ways,
    'POST /api/chat': {'reply': 'ok'},
  });

typedef _Change = ({Widget Function(SentinelProvider s) screen, List<Finder Function()> taps, bool asks});

final _changes = <String, _Change>{
  'POST /api/issues/${keyB64('k')}/resolve': (screen: (s) => FindingScreen(s, 'k'), taps: [() => find.text('More'), () => find.text('Resolve with a note'), () => find.widgetWithText(FilledButton, 'Resolved')], asks: true),
  'POST /api/issues/snooze': (screen: (s) => FindingScreen(s, 'k'), taps: [() => find.text('More'), () => find.text('Snooze'), () => find.text('4 hours')], asks: true),
  'DELETE /api/aegis/blocks/203.0.113.7': (
    screen: (_) => const BlacklistScreen(),
    taps: [() => find.text('203.0.113.7'), () => find.widgetWithText(OutlinedButton, 'Unblock'), () => find.widgetWithText(FilledButton, 'Unblock')],
    asks: true
  ),
  'POST /api/aegis/blocks': (
    screen: (_) => const AddressScreen('203.0.113.7', blocked: false),
    taps: [() => find.widgetWithText(FilledButton, 'Block'), () => find.widgetWithText(FilledButton, 'Block').last],
    asks: true
  ),
  'POST /api/agent_proposals/web1/p1/approve': (screen: (_) => const ApprovalsScreen(), taps: [() => find.widgetWithText(FilledButton, 'Approve'), () => find.widgetWithText(FilledButton, 'Approve').last], asks: true),
  'POST /api/v1/actions/5/execute': (
    screen: (_) => const ApprovalsScreen(),
    taps: [() => find.byType(Tab).last, () => find.widgetWithText(FilledButton, 'Approve and run'), () => find.widgetWithText(FilledButton, 'Approve and run').last],
    asks: true
  ),
  'POST /api/v1/actions/5/delete': (
    screen: (_) => const ActionsList(),
    taps: [() => find.widgetWithText(OutlinedButton, 'Reject'), () => find.widgetWithText(FilledButton, 'Reject')],
    asks: true
  ),
  'DELETE /api/issues/${keyB64('k')}/ignore': (screen: (_) => const IgnoredScreen(), taps: [() => find.byType(TextButton)], asks: false),
  'POST /api/agents/web1/maintenance': (screen: (_) => const AgentDetailScreen(hostname: 'web1'), taps: [() => find.byType(OutlinedButton).last, () => find.text('1 hour')], asks: false),
  'POST /api/agents/group/db/maintenance': (screen: (_) => const AgentGroupsScreen(), taps: [() => find.text('db'), () => find.text('Turn maintenance on'), () => find.text('1 hour'), () => find.widgetWithText(FilledButton, 'Turn maintenance on')], asks: true),
  'POST /api/me/notify': (screen: WaysScreen.new, taps: [() => find.text('Infrastructure'), () => find.byType(FilledButton)], asks: true),
  'POST /api/chat': (screen: (_) => const ChatScreen(ask: 'why?'), taps: [() => find.byIcon(Icons.send_rounded)], asks: false),
};

Future<InstanceHub> _app(WidgetTester t, FakeServer f, Widget home) async {
  final hub = await open(t, f, const SizedBox(), two: true);
  await t.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<StorageService>.value(value: storage), ChangeNotifierProvider<InstanceHub>.value(value: hub)],
      child: MaterialApp(theme: ThemeData(splashFactory: InkRipple.splashFactory), home: Scaffold(body: home))));
  await settle(t);
  return hub;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final MapEntry(key: what, value: c) in _changes.entries) {
    for (final (mine, other, host, key) in const [('home', 'work', 'sentinel.example.org', 'kh'), ('work', 'home', 'work.example.org', 'kw')]) {
      testWidgets('$what of a screen of "$mine" stays there when "$other" is chosen meanwhile', (t) async {
        final f = _both()..answers[what] = {'status': 'ok', 'ok': true};
        await f.run(() async {
          final hub = await _app(t, f, Builder(builder: (ctx) => TextButton(child: const Text('open'), onPressed: () => openIn(ctx, ctx.read<InstanceHub>().session(mine)!, c.screen(ctx.read<InstanceHub>().session(mine)!)))));
          await t.runAsync(() => storage.select(mine, all: true));
          await settle(t);
          await t.tap(find.text('open'));
          await settle(t);
          var named = false;
          for (final tap in c.taps) {
            await t.runAsync(() => storage.select(other, all: true));
            t.view.padding = FakeViewPadding(bottom: t.view.padding.bottom == 0 ? 48 : 0); // everything is built again
            await settle(t);
            if (find.byType(AlertDialog).evaluate().isNotEmpty || find.byType(BottomSheet).evaluate().isNotEmpty) named = named || find.textContaining(host).evaluate().isNotEmpty;
            await t.tap(tap());
            await settle(t);
          }
          await settle(t);
          final sent = f.seen.where((r) => '${r.method} ${r.url.path}' == what).toList();
          expect(sent.map((r) => r.url.host), [host]);
          if (what != 'POST /api/me/notify') expect(sent.single.headers['X-API-Key'], key);
          expect(f.seen.where((r) => r.method != 'GET' && r.url.host != host && !renewsKey(r) && !saysWhatItIs(r)), isEmpty);
          if (c.asks) expect(named, isTrue, reason: 'the question does not say which Sentinel');
          t.view.resetPadding();
          await t.pumpWidget(const SizedBox());
          hub.dispose();
        });
      });
    }
  }

  testWidgets('a block from the common list of attackers goes to the Sentinel that is asked, by its name', (t) async {
    final f = _both()..answers['POST /api/aegis/blocks'] = {'status': 'ok'};
    await f.run(() async {
      final hub = await _app(t, f, Builder(builder: (ctx) => TextButton(child: const Text('open'), onPressed: () => showDialog<bool>(context: ctx, builder: (_) => BlockDialog(ctx.read<InstanceHub>().session('work')!, ip: '203.0.113.7')))));
      await t.tap(find.text('open'));
      await settle(t);
      expect(find.textContaining('work.example.org'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Block'));
      await settle(t);
      expect(f.seen.where((r) => r.method == 'POST' && !renewsKey(r) && !saysWhatItIs(r)).map((r) => r.url.host), ['work.example.org']);
      await t.pumpWidget(const SizedBox());
      hub.dispose();
    });
  });

  testWidgets('another Sentinel chosen in the chat opens its own chat', (t) async {
    final f = _both();
    await f.run(() async {
      final hub = await _app(t, f, Builder(builder: (ctx) => TextButton(child: const Text('open'), onPressed: () => openIn(ctx, ctx.read<InstanceHub>().session('home')!, const ChatScreen()))));
      await t.tap(find.text('open'));
      await settle(t);
      await t.tap(find.text('work.example.org'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'hello');
      await t.tap(find.byIcon(Icons.send_rounded));
      await settle(t);
      expect(f.seen.where((r) => r.method == 'POST' && !renewsKey(r) && !saysWhatItIs(r)).map((r) => r.url.host), ['work.example.org']);
      await t.pumpWidget(const SizedBox());
      hub.dispose();
    });
  });

  testWidgets('the main screens need no session of the whole app', (t) async {
    for (final tab in [const FindingsScreen(), const SecurityTab(), AlertTab(visible: true, onFull: (_) {}), const MachinesScreen(), const MoreScreen()]) {
      final f = _both();
      await f.run(() async {
        final hub = await _app(t, f, tab);
        expect(t.takeException(), isNull, reason: '${tab.runtimeType}');
        await t.pumpWidget(const SizedBox());
        hub.dispose();
      });
    }
  });

  group('the code', () {
    final files = {
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) if (f.path.endsWith('.dart')) f.path: f.readAsStringSync()
    };
    Iterable<String> having(Pattern p) => files.keys.where((k) => files[k]!.contains(p)).map((k) => k.split('/').last);

    test('a session is given to screens only in openIn', () {
      expect(having(RegExp(r'Provider<(SentinelProvider|ChatProvider)>(\.value)?\(')), ['instance_switch.dart']);
      // The chosen Sentinel: the frame of the main screens, the menu, the Alert tab (a new one for each choice).
      expect(having(RegExp(r'(InstanceHub>\(\)|\bhub)\.current\b')).toSet(), {'instance_switch.dart', 'more_screen.dart', 'alert_tab.dart'});
    });

    test('a screen that reads its Sentinel is opened only by openIn', () {
      // Screens that belong to the phone or were given their Sentinel by name.
      const plain = {'LoginGate', 'PairingScreen', 'NoticeScreen', 'RemindersScreen', 'ScheduleScreen', 'NoticesScreen', 'SoundsScreen', 'SetupScreen', 'DiagnosticsScreen', 'NoticeHistoryScreen', 'WatchInstallScreen', 'WatchPreviewScreen', 'BackupScreen'};
      final opened = <String>{};
      for (final MapEntry(key: path, value: s) in files.entries) {
        for (final m in RegExp(r'MaterialPageRoute(?:<\w+>)?\(builder: \(_\) => (?:const )?(\w+)').allMatches(s)) {
          if (!path.endsWith('instance_switch.dart') || m[1] != 'OfSession') opened.add(m[1]!);
        }
        expect('MaterialPageRoute'.allMatches(s).length, RegExp(r'MaterialPageRoute(?:<\w+>)?\(builder: \(_\) => (?:const )?\w+').allMatches(s).length, reason: 'a route the test cannot read in $path');
      }
      expect(opened.difference({...plain, 'screen'}), isEmpty);
      for (final name in plain) {
        final s = files.values.firstWhere((s) => s.contains('class $name '));
        expect(s.contains(RegExp(r'(read|watch)<SentinelProvider\??>')), isFalse, reason: name);
      }
    });
  });
}

