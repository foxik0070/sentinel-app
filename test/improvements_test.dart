// The kept view and the order of the findings, choosing several, maintenance, coming back to a page, the address of a
// server and the pages of Markdown.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/blacklist_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/login_gate.dart';
import 'package:sentinel_client/screens/machines_screen.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/widgets/finding_bits.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';
import 'package:sentinel_client/widgets/markdown.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

Map<String, Object> _finding(String key, String host, String severity, String seen, {String status = ''}) =>
    {'key': key, 'host': host, 'channel_type': 'INFRA', 'last_line': 'line $key', 'severity': severity, 'first_seen': seen, 'status': status};

FakeServer _server() => FakeServer()
  ..answers['GET /api/v1/issues'] = {
    'issues': [
      _finding('a', 'web2', 'CRITICAL', '2026-12-01T10:00:00'),
      _finding('b', 'web1', 'WARNING', '2026-12-03T10:00:00'),
      _finding('c', 'web3', 'WARNING', '2026-12-02T10:00:00', status: 'acknowledged'),
    ]
  };

List<String> _hosts(WidgetTester t) => [for (final r in t.widgetList<FindingRow>(find.byType(FindingRow))) r.found.issue.host];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the order and the hiding of findings are kept for the next start', (t) async {
    await scenario(t, _server(), const FindingsScreen(), (hub) async {
      await settle(t);
      expect(_hosts(t), ['web2', 'web1', 'web3']);
      await t.tap(find.byTooltip('Order and hiding'));
      await settle(t);
      await t.tap(find.text('By machine'));
      await settle(t);
      expect(_hosts(t), ['web1', 'web2', 'web3']);
      await t.tap(find.byTooltip('Order and hiding'));
      await settle(t);
      await t.tap(find.text('Hide taken over and snoozed'));
      await settle(t);
      expect(_hosts(t), ['web1', 'web2']);
      expect(find.text('Hidden 1'), findsOneWidget);
      await t.tap(find.byIcon(Icons.search_rounded));
      await settle(t);
      await t.enterText(find.byType(TextField), 'web1');
      await settle(t);
      final again = StorageService();
      await t.runAsync(again.loadSettings);
      expect(again.findingsView, {'order': 'host', 'taken': 'hide', 'q': 'web1'});
    });
  });

  testWidgets('a kept search is there with its field, and closing it shows everything', (t) async {
    final f = _server();
    await f.run(() async {
      final hub = await open(t, f, const SizedBox());
      await t.runAsync(() => storage.setFindingsView({'q': 'web1', 'order': 'new'}));
      await t.pumpWidget(MultiProvider(
          providers: [ChangeNotifierProvider<StorageService>.value(value: storage), ChangeNotifierProvider.value(value: hub)],
          child: MaterialApp(theme: ThemeData(splashFactory: InkRipple.splashFactory), home: OfSession(hub.current!, const Scaffold(body: FindingsScreen())))));
      await settle(t);
      expect(find.widgetWithText(TextField, 'web1'), findsOneWidget);
      expect(_hosts(t), ['web1']);
      await t.tap(find.byTooltip('Close the search'));
      await settle(t);
      expect(_hosts(t), ['web1', 'web3', 'web2']);
      await t.pumpWidget(const SizedBox());
      hub.dispose();
    });
  });

  testWidgets('select all, then take over or snooze them together', (t) async {
    final f = _server()..answers['POST /api/issues/snooze'] = {'status': 'ok'};
    for (final k in ['a', 'b', 'c']) {
      f.answers['POST /api/issues/${Uri.encodeComponent(base64Url.encode(utf8.encode(k)).replaceAll('=', ''))}/acknowledge'] = {'status': 'ok'};
    }
    int taken() => f.seen.where((r) => r.url.path.endsWith('/acknowledge')).length;
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      await t.tap(find.byTooltip('Select'));
      await settle(t);
      await t.tap(find.byTooltip('Select all'));
      await settle(t);
      expect(find.text('3 findings'), findsOneWidget);
      await t.tap(find.byTooltip('More actions'));
      await settle(t);
      await t.tap(find.text('Take over'));
      await settle(t);
      expect(taken(), 3);
      expect(find.byTooltip('Select all'), findsNothing);
      await t.tap(find.byTooltip('Select'));
      await settle(t);
      await t.tap(find.byTooltip('Select all'));
      await settle(t);
      await t.tap(find.byTooltip('More actions'));
      await settle(t);
      await t.tap(find.text('Snooze'));
      await settle(t);
      await t.tap(find.text('4 hours'));
      await settle(t);
      expect(f.count('POST /api/issues/snooze'), 3);
      expect(f.bodyOf('POST /api/issues/snooze')['hours'], 4);
      expect(find.textContaining('Snoozed until'), findsOneWidget);
      await t.pump(const Duration(seconds: 30));
    });
  });

  testWidgets('a page of machines says its time and reads again on a return only when old', (t) async {
    final f = _server()..answers['GET /api/agents/list'] = {'agents': [{'hostname': 'web1', 'status': 'online'}]};
    final shown = ValueNotifier(true);
    final before = EachSession.stale;
    addTearDown(() => EachSession.stale = before);
    Future<void> leaveAndReturn() async {
      shown.value = false;
      await settle(t);
      shown.value = true;
      await settle(t);
    }

    await scenario(t, f, ValueListenableBuilder(valueListenable: shown, builder: (_, v, __) => MachinesScreen(visible: v)), (hub) async {
      await settle(t);
      expect(find.textContaining('State from today'), findsOneWidget);
      expect(f.count('GET /api/agents/list'), 1);
      await leaveAndReturn();
      expect(f.count('GET /api/agents/list'), 1);
      EachSession.stale = Duration.zero;
      await leaveAndReturn();
      expect(f.count('GET /api/agents/list'), 2);
    });
  });

  testWidgets('only an address of the internet goes to be blocked, before the fingerprint', (t) async {
    final f = FakeServer();
    await scenario(t, f, Builder(builder: (c) => BlockDialog(c.read<SentinelProvider>(), ip: '192.168.1.5')), (hub) async {
      await settle(t);
      await t.tap(find.widgetWithText(FilledButton, 'Block'));
      await settle(t);
      expect(find.textContaining('not a public IP address'), findsOneWidget);
      expect(asked, 0);
      expect(f.count('POST /api/aegis/blocks'), 0);
    });
  });

  test('minutes until the morning', () {
    expect(minutesUntilMorning(DateTime(2026, 12, 30, 6, 0)), 60);
    expect(minutesUntilMorning(DateTime(2026, 12, 30, 7, 0)), 24 * 60);
    expect(minutesUntilMorning(DateTime(2026, 12, 30, 22, 30)), 8 * 60 + 30);
  });

  test('the address of a server', () {
    expect(serverAddress(' sentinel.example.org '), 'https://sentinel.example.org');
    expect(serverAddress('https://https://sentinel.example.org'), 'https://sentinel.example.org');
    expect(serverAddress('https://http://192.0.2.1:5000'), 'http://192.0.2.1:5000');
    expect(serverAddress('http://192.0.2.1'), 'http://192.0.2.1');
    expect(serverAddress('https://'), 'https://');
  });

  test('the blocks of a page of Markdown', () {
    final blocks = markdownBlocks('# A\n\ntext\n- one\n```\n# not a heading\n```\n| a | b |\n|---|:-:|\n| 1 | 2 |\n#### deep');
    expect([for (final b in blocks) b.kind], ['h1', 'gap', 'text', 'item', 'code', 'table', 'h3']);
    expect(blocks[4].text, '# not a heading');
    expect(blocks[5].rows, [['a', 'b'], ['1', '2']]);
    expect(markdownBlocks('```\nnever closed').single.text, 'never closed');
    expect(markdownBlocks('|').single.kind, 'table');
  });

  testWidgets('a long page of Markdown builds only what is seen; bold and code are words, not signs', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: MarkdownList('**bold** and `code`\n|\n${List.generate(2000, (i) => 'line $i').join('\n')}'))));
    expect(find.text('bold and code', findRichText: true), findsOneWidget);
    expect(find.text('line 1999'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
