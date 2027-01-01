// The look, the words and the moves of the main screens.
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sentinel_client/widgets/connection_header.dart';
import 'package:sentinel_client/l10n/strings.dart';
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/screens/advanced_reports_screen.dart';
import 'package:sentinel_client/screens/settings_screen.dart';
import 'package:sentinel_client/screens/machines_screen.dart';
import 'package:sentinel_client/models/issue_model.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/blacklist_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/security_tab.dart';
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/services/api_ext_overview.dart';
import 'package:sentinel_client/services/biometric_service.dart';
import 'package:sentinel_client/services/net_util.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/theme/app_theme.dart';
import 'package:sentinel_client/widgets/look.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every text the app asks for exists', () {
    final asked = {
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')))
        for (final m in RegExp(r"\btr\((?:[\w.]+, )?'(\w+)'").allMatches(f.readAsStringSync())) m[1]!,
      for (final kind in noticeKinds) 'nch_$kind',
    };
    expect(asked.length, greaterThan(300));
    expect([for (final k in asked) if (S.tr('cs', k) == k || S.tr('en', k) == k) k], isEmpty);
  });

  test('every text is readable on everything it is written on', () {
    for (final p in [AppTheme.light, AppTheme.dark]) {
      final colors = {'accent': p.accent, 'red': p.red, 'orange': p.orange, 'yellow': p.yellow, 'low': p.low, 'green': p.green, 'blue': p.blue, 'purple': p.purple};
      final pairs = <String, (Color, Color)>{
        for (final (name, back) in [('bg', p.bg), ('card', p.card), ('input', p.input)]) ...{
          for (final MapEntry(key: c, :value) in {...colors, 'text': p.text, 'muted': p.muted}.entries) '$c on $name': (value, back),
          'soft text on $name': (Color.alphaBlend(p.text.withValues(alpha: 0.85), back), back),
        },
        for (final MapEntry(key: c, :value) in colors.entries) ...{'$c on its label': (value, p.soft(value)), 'button $c': (p.onFill, value)},
        for (final c in ['red', 'orange', 'yellow', 'low', 'muted'])
          for (final (on, value) in [('text', p.text), ('muted', p.muted), (c, {...colors, 'muted': p.muted}[c]!)])
            '$on on a row in $c': (value, p.tint({...colors, 'muted': p.muted}[c]!)),
        'text on a chosen row': (p.text, p.soft(p.accent)),
        'message': (p.onFill, p.text),
      };
      for (final c in [p.red, p.orange, p.yellow, p.low, p.muted, p.green]) {
        expect(contrast(p.green, p.tint(c)), greaterThanOrEqualTo(3), reason: 'the sign of a button needs less than a text');
        expect(contrast(p.text, p.tint(c)), greaterThanOrEqualTo(4.5));
      }
      for (final MapEntry(key: name, value: (a, b)) in pairs.entries) {
        expect(contrast(a, b), greaterThanOrEqualTo(4.5), reason: '${p.light ? 'light' : 'dark'}: $name ${contrast(a, b).toStringAsFixed(2)}');
      }
    }
  });

  test('the look: the choice wins, otherwise the phone; a look of an older version follows the phone', () {
    for (final (look, phone, light) in [
      ('light', Brightness.dark, true), ('dark', Brightness.light, false), ('auto', Brightness.light, true), ('auto', Brightness.dark, false),
      ('sepia', Brightness.light, true), (null, Brightness.dark, false),
    ]) {
      AppTheme.use(look, phone);
      expect(AppTheme.isLight, light, reason: '$look $phone');
    }
  });

  testWidgets('the switch of the look is stored', (t) async {
    await scenario(t, FakeServer(), const SettingsScreen(), (hub) async {
      await settle(t);
      expect(storage.themePreset, 'auto');
      await t.tap(find.text('Dark'));
      await settle(t);
      expect(storage.themePreset, 'dark');
      final again = StorageService();
      await t.runAsync(again.loadSettings);
      expect(again.themePreset, 'dark');
      expect(t.takeException(), isNull);
    });
  });

  test('Czech numbers', () {
    String cs(String k, int n) => S.count('cs', k, n);
    expect([cs('wait', 1), cs('wait', 2), cs('wait', 5), cs('wait', 0)],
        ['1 návrh čeká na schválení', '2 návrhy čekají na schválení', '5 návrhů čeká na schválení', '0 návrhů čeká na schválení']);
    expect([cs('n_findings', 1), cs('n_findings', 4), cs('n_findings', 22)], ['1 nález', '4 nálezy', '22 nálezů']);
    expect([cs('ago_d', 1), cs('ago_d', 3), cs('for_d', 3), cs('for_d', 7)], ['před 1 dnem', 'před 3 dny', 'trvá 3 dny', 'trvá 7 dní']);
    expect([S.count('en', 'n_findings', 1), S.count('en', 'n_findings', 2)], ['1 finding', '2 findings']);
  });

  test('a locked phone shows the severity and the instance', () {
    expect(lockedTitle('cs', 'critical', 'Domov'), 'Kritický nález, Domov');
  });

  test('only an address of the internet can be blocked', () {
    for (final ip in ['203.0.113.7', '8.8.8.8', '2001:db8::1']) {
      expect(isPublicAddress(ip), isTrue, reason: ip);
    }
    for (final ip in ['10.0.0.1', '192.168.1.1', '172.20.0.1', '100.64.0.1', '127.0.0.1', '169.254.1.1', '224.0.0.1', 'fe80::1', 'fd00::1', '::1', '', 'x']) {
      expect(isPublicAddress(ip), isFalse, reason: ip);
    }
  });

  testWidgets('one Sentinel has no choice of Sentinels, two have', (t) async {
    final f = FakeServer();
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.byIcon(Icons.arrow_drop_down_rounded), findsNothing);
    });
    await scenario(t, f, const FindingsScreen(), two: true, (hub) async {
      await settle(t);
      Future<void> pick(String name) async {
        await t.tap(find.descendant(of: find.byType(ConnectionStatus), matching: find.text(name)).hitTestable());
        await settle(t);
      }

      Future<void> all() async {
        await t.tap(find.byType(AllToggle));
        await settle(t);
      }

      for (final i in storage.instances) {
        expect(find.descendant(of: find.byType(ConnectionStatus), matching: find.text(i.name)), findsOneWidget);
      }
      expect(find.descendant(of: find.byType(ConnectionStatus), matching: find.textContaining('connected')), findsNWidgets(2), reason: 'the state of every Sentinel in words');
      expect(hub.visible.length, 2);
      await pick(storage.byId('work')!.name);
      expect([for (final s in hub.visible) s.apiService.storage.id], ['work']);
      expect(hub.current!.apiService.storage.id, 'work');
      await all();
      expect(hub.visible.length, 2);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('the choices above the list count and narrow it', (t) async {
    final f = FakeServer()..answers['GET /api/v1/issues'] = {'issues': [
      {'key': 'a', 'host': 'h1', 'channel_type': 'SECURITY', 'last_line': 'one', 'db_severity': 'critical'},
      {'key': 'b', 'host': 'h2', 'channel_type': 'INFRA', 'last_line': 'two', 'db_severity': 'high'},
      {'key': 'c', 'host': 'h3', 'channel_type': 'SECURITY', 'last_line': 'three', 'db_severity': 'high'},
    ]};
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      List<bool> shown() => [for (final x in ['one', 'two', 'three']) find.text(x).evaluate().isNotEmpty];
      expect(find.text('Medium 0'), findsNothing);
      for (final (tap, want) in [('High 2', [false, true, true]), ('Security 2', [false, false, true]), ('High 2', [true, false, true]), ('All 3', [true, true, true])]) {
        await t.tap(find.text(tap));
        await settle(t);
        expect(shown(), want, reason: tap);
      }
      await t.tap(find.byTooltip('Search…'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'H2');
      await settle(t);
      expect(shown(), [false, true, false]);
      await t.tap(find.byTooltip('Close the search'));
      await settle(t);
      expect(shown(), [true, true, true]);
    });
  });

  testWidgets('channels of the server are areas for a person, joined; a check has its readable name', (t) async {
    final f = FakeServer()
      ..answers['GET /api/reports/monthly_trend'] = {'months': ['2026-12'], 'data': {'2026-12': {'INFRA': 3, 'sentinel': 4, 'unknown': 5, 'SECURITY': 6}}}
      ..answers['GET /api/reports/plugin_efficiency'] = {'plugins': [{'plugin': 'agent_x_monitor', 'plugin_label': 'Out of memory'}, {'plugin': 'agent_y'}]};
    await scenario(t, f, const AdvancedReportsScreen(), (hub) async {
      Future<void> tab(String name) async {
        await t.tap(find.text(name));
        await settle(t);
        await settle(t);
      }

      await tab('Monthly Trend');
      for (final s in ['Operations', '12', 'Security', '6', '18']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      await tab('Effectiveness of checks');
      for (final s in ['Out of memory', 'agent_y']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.textContaining('agent_x_monitor'), findsOneWidget);
    });
  });

  testWidgets('the last chip can be reached and the chosen one is brought into view', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var on = 0;
    late StateSetter set;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(builder: (_, s) {
      set = s;
      return ChipRow([for (var i = 0; i < 9; i++) ChipRow.chip('Choice $i', i == on, () => s(() => on = i))]);
    }))));
    bool seen(int i) => t.getRect(find.text('Choice $i')).right <= 390 && t.getRect(find.text('Choice $i')).left >= 0;
    expect((seen(0), seen(8)), (true, false));
    await t.drag(find.byType(ChipRow), const Offset(-2000, 0));
    await t.pumpAndSettle();
    expect(seen(8), isTrue);
    await t.tap(find.text('Choice 8'));
    await t.pumpAndSettle();
    expect((on, seen(8)), (8, true));
    set(() => on = 0);
    await t.pumpAndSettle();
    expect(seen(0), isTrue);
  });

  group('on the screen of a phone', () {
    /// How many of the rows are whole between the header and the bar of the app, on 390 x 844.
    Future<int> whole(WidgetTester t, FakeServer f, String tab, Finder rows) async {
      late int n;
      await scenario(t, f, const AppShell(), two: true, (hub) async {
        t.view.physicalSize = const Size(390, 844);
        t.view.padding = const FakeViewPadding(top: 28, bottom: 24);
        t.view.viewPadding = const FakeViewPadding(top: 28, bottom: 24);
        await t.runAsync(() => Future.wait([for (final s in hub.visible) s.refreshIssues()]));
        await settle(t);
        await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
        await settle(t);
        final end = t.getTopLeft(find.byType(NavigationBar)).dy;
        n = [for (final e in rows.evaluate()) t.getRect(find.byWidget(e.widget))].where((r) => r.bottom <= end).length;
        expect(t.takeException(), isNull);
      });
      return n;
    }

    testWidgets('at least 8 findings with two lines of text and 9 machines are visible', (t) async {
      await t.runAsync(fonts);
      final f = FakeServer()
        ..answers['GET /api/v1/issues'] = {'issues': [
          for (var i = 0; i < 12; i++) {'key': 'k$i', 'host': 'web-$i', 'channel_type': 'INFRA', 'last_line': '${String.fromCharCode(65 + i)} filesystem /var/lib/example on this machine is almost full, 93 % used', 'severity': 'WARNING', 'first_seen': '2026-12-27T10:00:00+00:00'}
        ]}
        ..answers['GET /api/agents/list'] = {'agents': [for (var i = 0; i < 12; i++) {'hostname': 'web-$i', 'status': 'online', 'os_name': 'Example Linux'}]};
      expect(await whole(t, f, 'Findings', find.byType(FindingRow)), greaterThanOrEqualTo(8));
      expect(await whole(t, f, 'Machines', find.byType(ListRow)), greaterThanOrEqualTo(9));
    });
  });

  group('settling from the list', () {
    final resolve = 'POST /api/issues/${keyB64('a')}/resolve', ignore = 'POST /api/issues/${keyB64('a')}/ignore';
    FakeServer server([List<String> keys = const ['a'], bool critical = false]) => FakeServer()
      ..answers['GET /api/v1/issues'] = {'issues': [for (final i in issues(keys)) {...i, if (critical) 'db_severity': 'critical'}]}
      ..answers[resolve] = {'status': 'ok'}
      ..answers[ignore] = {'status': 'ok'};
    final yes = find.byTooltip('Resolve'), no = find.byTooltip('Ignore');

    testWidgets('Resolve goes out only when it is not taken back; the message names the finding', (t) async {
      final f = server();
      await scenario(t, f, const FindingsScreen(), (hub) async {
        await settle(t);
        for (final b in [yes, no]) {
          final size = t.getSize(b);
          expect(size.width >= 44 && size.height >= 44, isTrue, reason: '$size');
        }
        await t.tap(yes);
        await settle(t);
        expect(find.text('line'), findsNothing);
        expect(find.text('sentinel.example.org: Resolved: line'), findsOneWidget);
        expect(f.count(resolve), 0, reason: 'sent only when the time for taking it back is over');
        await t.tap(find.text('Undo'));
        await settle(t);
        expect(find.text('line'), findsOneWidget);
        await t.pump(const Duration(seconds: 8));
        expect(f.count(resolve), 0);

        await t.tap(yes);
        f.answers['GET /api/v1/issues'] = {'issues': []};
        await t.pump(const Duration(seconds: 6));
        await settle(t);
        expect(f.count(resolve), 1);
        expect(find.text('line'), findsNothing);
      });
    });

    testWidgets('Ignore; a refusal brings the finding back and says so', (t) async {
      final f = server()..answers[ignore] = 403;
      await scenario(t, f, const FindingsScreen(), (hub) async {
        await settle(t);
        await t.tap(no);
        await t.pump(const Duration(seconds: 6));
        await settle(t);
        expect([f.count(ignore), f.count(resolve)], [1, 0]);
        expect(find.text('line'), findsOneWidget);
        expect(find.text('sentinel.example.org: Your role may not make this change.'), findsOneWidget);
      });
    });

    testWidgets('leaving the app sends what waits', (t) async {
      final f = server();
      await scenario(t, f, const FindingsScreen(), (hub) async {
        await settle(t);
        await t.tap(yes);
        hub.paused();
        await settle(t);
        expect(f.count(resolve), 1);
        await t.pump(const Duration(seconds: 6));
        expect(f.count(resolve), 1);
      });
    });

    testWidgets('several at once after a long press, a tap elsewhere opens the detail', (t) async {
      final f = server(['a', 'b', 'c'], true);
      for (final k in ['b', 'c']) {
        f.answers['POST /api/issues/${keyB64(k)}/resolve'] = {'status': 'ok'};
      }
      await scenario(t, f, const FindingsScreen(), (hub) async {
        await settle(t);
        await t.longPress(find.text('line').first);
        await settle(t);
        await t.tap(find.text('All 3'));
        await settle(t);
        expect(find.text('1 finding'), findsNothing, reason: 'with another selection of the list nothing unseen stays chosen');
        await t.longPress(find.text('line').first);
        await settle(t);
        await t.tap(find.text('line').at(1));
        await settle(t);
        expect(find.text('2 findings'), findsOneWidget);
        await t.tap(yes);
        await settle(t);
        expect(find.text('line'), findsOneWidget);
        expect(find.text('sentinel.example.org: Resolved: 2 findings'), findsOneWidget);
        await t.pump(const Duration(seconds: 6));
        await settle(t);
        expect(f.seen.where((r) => r.url.path.endsWith('/resolve')).length, 2);
        await t.tap(find.text('line').first);
        await settle(t);
        expect(find.byType(FindingScreen), findsOneWidget);
      });
    });
  });

  testWidgets('a block goes out only with the fingerprint', (t) async {
    final f = FakeServer()
      ..answers['GET /api/aegis/alerts'] = {'total': 3, 'items': [
        for (var i = 0; i < 2; i++) {'src_ip': '203.0.113.7', 'dest_ip': '10.0.0.5', 'severity': 2, 'signature': 'SSH scan'},
        {'src_ip': '10.0.0.5', 'dest_ip': '10.0.0.6', 'severity': 1, 'signature': 'inside'},
      ]}
      ..answers['GET /api/aegis/blocks'] = {'items': [], 'login_bans': []}
      ..answers['POST /api/aegis/blocks'] = {'ok': true};
    await scenario(t, f, const SecurityTab(), (hub) async {
      await settle(t);
      expect(find.text('203.0.113.7'), findsOneWidget);
      expect(find.textContaining('SSH scan · 2 attempts'), findsOneWidget);
      for (final (who, sent) in [(Person.cancelled, 0), (Person.noLock, 0), (Person.confirmed, 1)]) {
        person = who;
        if (find.byType(BlockDialog).evaluate().isEmpty) await t.tap(find.widgetWithText(TextButton, 'Block'));
        await settle(t);
        await t.tap(find.descendant(of: find.byType(BlockDialog), matching: find.widgetWithText(FilledButton, 'Block')));
        await settle(t);
        expect(f.count('POST /api/aegis/blocks'), sent, reason: '$who');
      }
      expect(asked, 3);
    });
  });

  testWidgets('Security: only what nobody has blocked waits for a decision; the machines are counted by what needs action', (t) async {
    final now = DateTime.now().toUtc();
    final f = FakeServer()
      ..answers['GET /api/aegis/alerts'] = {'total': 40, 'items': [
        for (var i = 0; i < 6; i++) {'src_ip': '203.0.113.$i', 'dest_ip': '10.0.0.5', 'severity': 2, 'signature': 'Unexpected Request body'},
        {'src_ip': '198.51.100.9', 'dest_ip': '10.0.0.5', 'severity': 2, 'signature': 'SSH scan'},
        {'src_ip': '198.51.100.20', 'dest_ip': '10.0.0.5', 'severity': 2, 'signature': 'SURICATA STREAM excessive retransmissions'},
        {'src_ip': '10.0.0.5', 'dest_ip': '198.51.100.21', 'severity': 1, 'signature': 'ET POLICY update'},
        {'src_ip': '198.51.100.22', 'dest_ip': '10.0.0.5', 'severity': 3, 'signature': 'SSH scan'},
      ]}
      ..answers['GET /api/aegis/blocks'] = {'items': [
        {'ip': '198.51.100.9', 'source': 'auto', 'created_at': now.subtract(const Duration(hours: 2)).toIso8601String()},
        {'ip': '198.51.100.8', 'source': 'ui', 'created_at': now.subtract(const Duration(hours: 2)).toIso8601String()},
        {'ip': '198.51.100.7', 'source': 'auto', 'created_at': now.subtract(const Duration(days: 2)).toIso8601String()},
      ], 'login_bans': []}
      ..answers['GET /api/security_center'] = {'hosts': [
        {'host': 'a', 'level': 'high', 'flags': ['eol'], 'vulns': {'kev': 0, 'fixable': 0}},
        {'host': 'b', 'level': 'high', 'flags': ['kev'], 'vulns': {'kev': 1, 'fixable': 0}},
        {'host': 'c', 'level': 'high', 'flags': ['kev'], 'vulns': {'kev': 1, 'fixable': 3}},
        {'host': 'd', 'level': 'high', 'flags': ['no_pw'], 'vulns': {}},
      ]};
    await scenario(t, f, const SecurityTab(), (hub) async {
      await settle(t);
      expect(find.textContaining('198.51.100.'), findsNothing);
      expect(find.text('34'), findsOneWidget, reason: 'all other events are one number');
      expect(find.text('1 address'), findsOneWidget, reason: 'by itself in the last day');
      expect(find.text('2 need action'), findsOneWidget);
      expect(find.text('6 addresses · 6 attempts'), findsOneWidget);
      expect(find.text('203.0.113.3'), findsNothing);
      await t.tap(find.text('Unexpected Request body'));
      await settle(t);
      expect(find.text('203.0.113.3'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  test('the title of a long text', () {
    expect(IssueModel.headline('Short.'), 'Short.');
    expect(IssueModel.headline('First sentence. Second one.'), 'First sentence.');
    expect(IssueModel.headline('Changed files: /etc/a (login 192.0.2.10) | /etc/b'), 'Changed files: /etc/a (login 192.0.2.10)');
    final long = IssueModel.headline('word ' * 400);
    expect(long.length, lessThanOrEqualTo(91));
    expect(long, endsWith('word…'));
    expect(IssueModel.headline('x' * 2000).length, 90);
  });

  group('the same finding on several machines', () {
    Map<String, Object> issue(String host, String text, {String sev = 'high', String d = 'Files', String? title, String group = ''}) =>
        {'key': '$host $text', 'host': host, 'channel_type': 'INFRA', 'last_line': text, 'db_severity': sev, 'detector': d, 'first_seen': '2026-12-27T10:00:00+00:00', if (title != null || group.isNotEmpty) 'view': {'title': title ?? text, 'group': group, 'group_title': 'About $group'}};

    testWidgets('is one row without buttons; opened, every machine has its own', (t) async {
      final f = FakeServer()..answers['GET /api/v1/issues'] = {'issues': [
        for (final h in ['web1', 'web2', 'web3']) issue(h, 'fail2ban does not run on $h.', group: 'f2b', sev: h == 'web2' ? 'low' : 'high'),
        issue('web1', 'Changed files: /etc/a'), issue('web2', 'Changed files: /etc/b'), // an older server: nothing is guessed
        issue('web1', 'Disk is full', sev: 'critical', group: 'disk'), issue('web2', 'Disk is full', sev: 'critical', group: 'disk'),
        issue('web1', 'Backup is old', group: 'backup'),
      ]};
      await scenario(t, f, const FindingsScreen(), (hub) async {
        await settle(t);
        expect(find.byType(RowGroup), findsOneWidget);
        expect(find.byType(FindingRow), findsNWidgets(5), reason: 'two critical, two without a group, one alone in its group');
        expect(find.textContaining('3 machines'), findsOneWidget);
        // The machines are seen before the group is opened.
        expect(find.descendant(of: find.byType(MachineLabels), matching: find.textContaining('web')), findsNWidgets(3));
        await t.tap(find.text('About f2b'));
        await settle(t);
        expect(find.byType(FindingRow), findsNWidgets(8));
        expect(find.descendant(of: find.widgetWithText(FindingRow, 'fail2ban does not run on web3.'), matching: find.byTooltip('Resolve')), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('the title of the server is used', (t) async {
      final f = FakeServer()..answers['GET /api/v1/issues'] = {'issues': [issue('web1', 'long | text', title: 'Two files have changed')]};
      await scenario(t, f, const FindingsScreen(), (hub) async {
        await settle(t);
        expect(find.text('Two files have changed'), findsOneWidget);
      });
    });
  });

  testWidgets('a Sentinel nobody has opened yet is locked, not refused; the fingerprint opens it', (t) async {
    await scenario(t, FakeServer(), const MoreScreen(), two: true, (hub) async {
      storage.byId('work')!.setAuthenticated(false);
      await t.runAsync(() => storage.setBiometricEnabled(true));
      await settle(t);
      expect(find.text('sign-in refused'), findsNothing);
      expect(find.text('locked'), findsNWidgets(2), reason: 'on its tab and on its row');
      await t.scrollUntilVisible(find.text('unlock with the fingerprint or the password'), 100, scrollable: find.byType(Scrollable).last);
      await t.tap(find.text('unlock with the fingerprint or the password'));
      await settle(t);
      await settle(t);
      expect(storage.byId('work')!.isAuthenticated, isTrue);
      expect(asked, 1);
      expect(find.text('locked'), findsNothing);
      expect(find.text('All screens'), findsOneWidget, reason: 'back where it was opened');
    });
  });

  testWidgets('every request says the language of the app', (t) async {
    final f = FakeServer();
    await scenario(t, f, const SizedBox(), (hub) async {
      for (final lang in ['en']) {
        S.shown = lang;
        f.seen.clear();
        await t.runAsync(() async {
          final api = hub.current!.apiService;
          await api.read('/api/rag/status');
          await api.read('/api/queue/details?limit=5&q=a%26b');
          await hub.current!.refreshIssues();
        });
        expect(f.seen.length, greaterThan(2));
        expect({for (final r in f.seen) r.url.queryParameters['lang']}, {lang}, reason: '${[for (final r in f.seen) r.url]}');
        expect(f.seen.firstWhere((r) => r.url.path == '/api/queue/details').url.queryParameters, {'limit': '5', 'q': 'a&b', 'lang': lang});
      }
      S.shown = 'en';
    });
  });

  testWidgets('More finds a screen and a machine', (t) async {
    final f = FakeServer()..answers['GET /api/agents/list'] = {'agents': [{'hostname': 'web1', 'status': 'online'}, {'hostname': 'db1', 'status': 'online'}]};
    await scenario(t, f, const MoreScreen(), (hub) async {
      await settle(t);
      expect(find.text('Chat'), findsOneWidget);
      expect(f.count('GET /api/agents/list'), 0, reason: 'asked only by a search');
      await t.enterText(find.byType(TextField), 'WEB');
      await settle(t);
      expect(find.text('web1'), findsOneWidget);
      expect(find.text('db1'), findsNothing);
      await t.enterText(find.byType(TextField), 'security c');
      await settle(t);
      expect(find.text('Security Center'), findsOneWidget);
      expect(f.count('GET /api/agents/list'), 1);
      await t.tap(find.byTooltip('Close the search'));
      await settle(t);
      expect(find.text('All screens'), findsOneWidget);
    });
  });

  testWidgets('a machine that may be off is not called silent', (t) async {
    final f = FakeServer()..answers['GET /api/agents/list'] = {'agents': [
      {'hostname': 'up1', 'status': 'online'}, {'hostname': 'down1', 'status': 'offline', 'last_seen': '2026-12-01T10:00:00+00:00'},
      {'hostname': 'notebook', 'status': 'offline', 'ignore_offline': 1, 'last_seen': '2026-12-01T10:00:00+00:00'},
    ]};
    await scenario(t, f, const MachinesScreen(), (hub) async {
      await settle(t);
      expect(find.text('Silent 1'), findsOneWidget);
      expect(find.text('notebook'), findsNothing);
      expect(t.getTopLeft(find.text('down1')).dy, lessThan(t.getTopLeft(find.text('up1')).dy));
      await t.tap(find.text('Not watched 1'));
      await settle(t);
      expect(find.text('notebook'), findsOneWidget);
    });
  });

  test('every list ends above the bar of the system', () {
    // A list with a padding of its own does not get the one of the system: it has to take pagePadding.
    final wrong = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart') && !f.path.endsWith('look.dart'))) {
      for (final m in RegExp(r'(ListView(?:\.builder)?|GridView[.\w]*)\(([^;]{0,120}?)padding: ([^\n]{0,40})').allMatches(f.readAsStringSync())) {
        if (!m[2]!.contains('children:') && !m[2]!.contains('shrinkWrap') && !m[3]!.startsWith('pagePadding')) wrong.add('${f.path}: ${m[3]}');
      }
    }
    expect(wrong, isEmpty);
  });

  testWidgets('the detail says why the finding matters and what to do', (t) async {
    final f = FakeServer()..answers['GET /api/issues/${keyB64('k')}/detail'] = {
      'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'x', 'view': {'title': 'An account without a password', 'advice': 'Verify who made it.'}},
      'events': [],
      'advice': {'why': 'Anybody can sign in with it.', 'steps': ['Lock the account.']},
    };
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
      await settle(t);
      var last = 0.0;
      for (final text in ['An account without a password', 'Why it matters', 'Anybody can sign in with it.', 'What to do', 'Verify who made it.', 'Lock the account.', 'Similar earlier findings']) {
        final y = t.getTopLeft(find.text(text)).dy;
        expect(y, greaterThan(last), reason: text);
        last = y;
      }
    });
  });

  testWidgets('the end of the detail is above the bar of the system', (t) async {
    final f = FakeServer()..answers['GET /api/issues/${keyB64('k')}/detail'] = {'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'x'}, 'events': []};
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
      t.view.padding = const FakeViewPadding(bottom: 60);
      t.view.viewPadding = const FakeViewPadding(bottom: 60);
      addTearDown(t.view.reset);
      await settle(t);
      expect(t.getBottomLeft(find.text('Resolve')).dy, lessThan(t.view.physicalSize.height - 60));
    });
  });
}
