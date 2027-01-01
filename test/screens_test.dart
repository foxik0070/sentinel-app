// Screens where a wrong tap or a failed read did damage.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:sentinel_client/widgets/connection_header.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/agent_detail_screen.dart';
import 'package:sentinel_client/screens/approvals_screen.dart';
import 'package:sentinel_client/screens/blacklist_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/notices_screen.dart';
import 'package:sentinel_client/screens/read_lists.dart';
import 'package:sentinel_client/screens/security_screens.dart';
import 'package:sentinel_client/screens/system_errors_screen.dart';
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/services/biometric_service.dart';
import 'package:sentinel_client/services/notify_protocol.dart';
import 'package:sentinel_client/services/storage_service.dart';

import 'package:sentinel_client/widgets/finding_bits.dart';
import 'package:sentinel_client/widgets/look.dart';
import 'package:sentinel_client/widgets/mode_strip.dart';
import 'package:sentinel_client/widgets/pairing_section.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

void main() {
  /// A path both servers have, with a different answer of each.
  Future<http.Response> Function(http.Request) byHost(Object home, Object other) =>
      (r) async => http.Response(jsonEncode(r.url.host == 'work.example.org' ? other : home), 200);

  Map<String, Object> list(List<(String, String, String)> rows) =>
      {'issues': [for (final (k, sev, first) in rows) {'key': k, 'host': 'host-$k', 'channel_type': 'INFRA', 'last_line': 'text $k', 'db_severity': sev, 'first_seen': first}]};

  testWidgets('the findings of both instances are one list, the most severe and the newest first', (t) async {
    final f = FakeServer();
    f.answers['GET /api/v1/issues'] = byHost(list([('a', 'high', '2026-12-01'), ('b', 'low', '2026-12-01')]), list([('c', 'critical', '2026-12-05'), ('d', 'high', '2026-11-01')]));
    await scenario(t, f, const FindingsScreen(), two: true, (hub) async {
      await t.runAsync(() => hub.session('work')!.refreshIssues());
      await settle(t);
      double y(String k) => t.getTopLeft(find.text('text $k')).dy;
      expect(y('c') < y('a') && y('a') < y('d') && y('d') < y('b'), isTrue);
      expect(find.text('All 4'), findsOneWidget);
      expect(find.descendant(of: find.widgetWithText(ListRow, 'text c'), matching: find.widgetWithText(InstanceTag, storage.byId('work')!.name)), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('a finding of the other instance is resolved at the other instance', (t) async {
    final f = FakeServer();
    f.answers['GET /api/v1/issues'] = byHost(list([]), list([('c', 'critical', '2026-12-05')]));
    f.answers['POST /api/issues/${keyB64('c')}/resolve'] = {'status': 'ok'};
    await scenario(t, f, const FindingsScreen(), two: true, (hub) async {
      await t.runAsync(() => hub.session('work')!.refreshIssues());
      await settle(t);
      await t.tap(find.byTooltip('Resolve'));
      await t.pump(const Duration(seconds: 6));
      await settle(t);
      final sent = f.seen.where((r) => r.method == 'POST' && !renewsKey(r)).single;
      expect(sent.url.host, 'work.example.org');
      expect(sent.headers['X-API-Key'], 'kw');
    });
  });

  testWidgets('a common list says which instance is missing', (t) async {
    final f = FakeServer();
    f.answers['GET /api/v1/issues'] = (http.Request r) async =>
        r.url.host == 'work.example.org' ? http.Response('{}', 500) : http.Response(jsonEncode({'issues': issues(['old'])}), 200);
    await scenario(t, f, const FindingsScreen(), two: true, (hub) async {
      await t.runAsync(() => hub.session('work')!.refreshIssues());
      await settle(t);
      expect(find.widgetWithText(InstanceTag, storage.byId('home')!.name), findsOneWidget);
      expect(find.textContaining('${storage.byId('work')!.name}: no connection'), findsOneWidget, reason: 'as the last row');
      expect(find.descendant(of: find.byType(ConnectionStatus), matching: find.textContaining('no connection')), findsOneWidget, reason: 'and in the header');
      expect(find.byType(NeedsServer), findsNothing);
    });
  });

  testWidgets('the detail shows why it matters and what to do; a refusal is not shown as success', (t) async {
    final f = FakeServer();
    final path = '/api/issues/${keyB64('k|x/y')}';
    f.answers['GET $path/detail'] = {
      'issue': {'key': 'k|x/y', 'host': 'web1', 'channel': 'security', 'severity': 'high', 'text': 'port open', 'count': 3, 'first_seen': '2026-12-27T10:00:00+00:00', 'last_seen': '2026-12-27T11:00:00+00:00'},
      'advice': {'why': 'Anybody can connect.', 'steps': ['Close the port.']},
      'events': [{'ts': '2026-12-27T10:00:00+00:00', 'typ': 'opened'}, {'ts': '2026-12-27T10:30:00+00:00', 'typ': 'autonomy', 'text': 'x', 'ok': null}],
    };
    f.answers['POST $path/acknowledge'] = 403;
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k|x/y')), (hub) async {
      await settle(t);
      expect(find.text('Anybody can connect.'), findsOneWidget);
      expect(find.text('Close the port.'), findsOneWidget);
      await t.tap(find.text('More'));
      await settle(t);
      await t.tap(find.text('Take over'));
      await settle(t);
      expect(f.count('POST $path/acknowledge'), 1);
      expect(find.text('sentinel.example.org: Your role may not make this change.'), findsOneWidget);
      expect(find.byType(FindingScreen), findsOneWidget);
    });
  });

  testWidgets('a finding opened from a notification can only be read', (t) async {
    final f = FakeServer();
    f.answers['GET /api/issues/${keyB64('k')}/detail'] = {'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'x'}, 'events': []};
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k', readOnly: true)), (hub) async {
      await settle(t);
      expect(find.text('web1'), findsOneWidget);
      expect(find.text('Resolved'), findsNothing);
      expect(find.text('More'), findsNothing);
    });
  });

  testWidgets('an approval is sent only after the question', (t) async {
    final f = FakeServer();
    f.answers['GET /api/agent_proposals'] = {'proposals': [{'host': 'web1', 'id': 'ab12', 'trigger': 'auth_failures', 'created_at': '2026-12-27T10:00:00+00:00', 'steps': [{'step': 'ban_source_ips', 'ips': ['203.0.113.7']}]}]};
    f.answers['POST /api/agent_proposals/web1/ab12/approve'] = 409;
    await scenario(t, f, const ProposalsList(), (hub) async {
      await settle(t);
      expect(find.text('Block the addresses · 203.0.113.7'), findsOneWidget);
      await t.tap(find.text('Approve'));
      await settle(t);
      expect(f.count('POST /api/agent_proposals/web1/ab12/approve'), 0);
      person = Person.cancelled;
      await t.tap(find.widgetWithText(FilledButton, 'Approve').last);
      await settle(t);
      expect(f.count('POST /api/agent_proposals/web1/ab12/approve'), 0, reason: 'not confirmed with the fingerprint');
      person = Person.confirmed;
      await t.tap(find.text('Approve'));
      await settle(t);
      asked = 0;
      await t.tap(find.widgetWithText(FilledButton, 'Approve').last);
      await settle(t);
      expect(f.count('POST /api/agent_proposals/web1/ab12/approve'), 1);
      expect(asked, 1);
      expect(find.textContaining('Somebody has already decided'), findsOneWidget);
    });
  });

  testWidgets('what was decided cannot be sent again, not even before the list is read', (t) async {
    final f = FakeServer(), sent = Completer<http.Response>();
    f.answers['GET /api/agent_proposals'] = {'proposals': [for (final id in ['a', 'b']) {'host': 'web1', 'id': id, 'trigger': 'auth_failures', 'steps': []}]};
    f.answers['POST /api/agent_proposals/web1/a/approve'] = (http.Request _) => sent.future;
    await scenario(t, f, const ProposalsList(), (hub) async {
      await settle(t);
      await t.tap(find.text('Approve').first);
      await settle(t);
      await t.tap(find.widgetWithText(FilledButton, 'Approve').last);
      for (var n = 0; n < 5; n++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(find.text('Approve'), findsOneWidget, reason: 'only the other one');
      sent.complete(http.Response('{"status": "ok"}', 200, headers: {'content-type': 'application/json'}));
      await settle(t);
      expect(find.text('Approved, waiting for the agent'), findsOneWidget);
      expect(find.text('Approve'), findsOneWidget);
      expect(f.count('POST /api/agent_proposals/web1/a/approve'), 1);
    });
  });

  testWidgets('a critical finding does not look medium in its detail', (t) async {
    final f = FakeServer();
    f.answers['GET /api/issues/${keyB64('k')}/detail'] = {'issue': {'key': 'k', 'host': 'web1', 'severity': 'medium', 'text': 'x'}, 'events': []};
    f.answers['GET /api/v1/issues'] = {'issues': [{'key': 'k', 'host': 'web1', 'db_severity': 'critical', 'severity': 'WARNING', 'last_line': 'x'}]};
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
      await t.runAsync(() => hub.current!.refreshIssues());
      await settle(t);
      expect(find.textContaining('Critical'), findsOneWidget);
      expect(find.textContaining('Medium'), findsNothing);
    });
  });

  testWidgets('the phone is silent: said where the sound is looked for', (t) async {
    await scenario(t, FakeServer(), const NoticesScreen(), (hub) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('sentinel/lock_screen'), (c) async => c.method == 'ringer' ? 'vibrate' : null);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(t);
      expect(find.text('The phone only vibrates'), findsOneWidget);
    });
  });

  testWidgets('the blacklist shows the reason, and an address is only read', (t) async {
    final f = FakeServer();
    f.answers['GET /api/aegis/blocks'] = {'configured': true, 'router_configured': true, 'connected': true,
      'items': [{'ip': '203.0.113.7', 'on_router': true, 'comment': 'short-sentinel-honeypot', 'since': '2026-12-27 10:00:00', 'attacks': {'count': 12}, 'info': {'country': 'Exampleland', 'isp': null}}],
      'login_bans': [{'ip': '198.51.100.9', 'host': 'web1', 'attempts': 40, 'accounts': ['root'], 'since': '2026-12-27T10:00:00+00:00', 'until': null}]};
    f.answers['GET /api/aegis/address/203.0.113.7'] = {'ip': '203.0.113.7', 'public': true, 'info': {'country': 'Exampleland'}, 'alert': null, 'sensor': {'talkers': [], 'names': [], 'alerts': []}, 'findings': [], 'login_bans': []};
    await scenario(t, f, const BlacklistScreen(), (hub) async {
      await settle(t);
      expect(find.textContaining('Attack on the honeypot'), findsOneWidget);
      expect(find.textContaining('Repeated failed logins'), findsOneWidget);
      await t.tap(find.text('203.0.113.7'));
      await settle(t);
      expect(find.text('Exampleland'), findsOneWidget);
      expect(f.seen.where((r) => r.method != 'GET' && !renewsKey(r)), isEmpty);
    });
  });

  testWidgets('a finding with the structure of the server; the original is folded and complete', (t) async {
    final f = FakeServer();
    f.answers['GET /api/issues/${keyB64('k')}/detail'] = {
      'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': 'the whole original', 'view': {
        'title': 'Two files of the service have changed',
        'facts': [{'label': 'Who', 'value': 'root from 203.0.113.9', 'kind': 'login'}, {'label': 'Where', 'value': '/etc/systemd/system', 'kind': 'path'}],
        'items': [
          {'name': 'a.service', 'note': 'one line added', 'detail': {'added': ['NoNewPrivileges=yes'], 'removed': []}},
          {'name': 'b.timer', 'note': 'new file', 'detail': ''},
        ],
        'advice': 'Resolve it if it was you.', 'raw': 'raw | original',
      }},
      'events': [{'ts': '2026-12-27T10:00:00+00:00', 'typ': 'opened'}],
    };
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
      await settle(t);
      for (final text in ['Two files of the service have changed', 'root from 203.0.113.9', '/etc/systemd/system', 'a.service', 'new file', 'Resolve it if it was you.', 'Check 203.0.113.9']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('raw | original'), findsNothing);
      expect(find.text('+ NoNewPrivileges=yes'), findsNothing);
      await t.tap(find.text('a.service'));
      await t.tap(find.text('Original text and timeline'));
      await settle(t);
      expect(find.text('+ NoNewPrivileges=yes'), findsOneWidget);
      expect(find.text('raw | original'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('a long text of an older server is a short title and the folded original', (t) async {
    final f = FakeServer(), long = 'Watched files have changed: ${'/etc/systemd/system/example.service (login over SSH) | ' * 40}'.trim();
    f.answers['GET /api/issues/${keyB64('k')}/detail'] = {'issue': {'key': 'k', 'host': 'web1', 'severity': 'high', 'text': long}, 'events': []};
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k')), (hub) async {
      await settle(t);
      expect(find.text(long), findsNothing);
      expect(find.text('Watched files have changed: /etc/systemd/system/example.service (login over SSH)'), findsOneWidget);
      await t.tap(find.text('Original text and timeline'));
      await settle(t);
      expect(find.text(long), findsOneWidget);
    });
  });

  testWidgets('a machine on one page', (t) async {
    final f = FakeServer()
      ..answers['GET /api/v1/issues'] = {'issues': issues(['web1', 'web2'])}
      ..answers['GET /api/agents/web1/detail'] = {'agent': {'hostname': 'web1', 'status': 'online', 'os_name': 'Example Linux'}, 'resolved_7d': 4, 'labels': {}, 'load': {'disk': 93.2, 'disk_path': '/data', 'age': {'disk': 60}}}
      ..answers['GET /api/security_center'] = {'hosts': [{'host': 'web1', 'flags': ['kev', 'no_firewall'], 'vulns': {'kev': 1, 'critical': 4, 'fixable': 3}}]};
    await scenario(t, f, const AgentDetailScreen(hostname: 'web1'), (hub) async {
      await settle(t);
      expect(find.textContaining('Online · '), findsOneWidget);
      for (final text in ['Disk /data', '93 %', '1 exploited, 4 critical', '4 resolved in 7 days', 'Packages', 'Start maintenance', 'Ask the AI']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.byType(FindingRow), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('the security of a machine: weak spots, all vulnerabilities, packages with a search', (t) async {
    final f = FakeServer();
    f.answers['GET /api/security_center/host/web1'] = {'host': 'web1', 'level': 'high', 'score': 7, 'updated': '2026-12-27T10:00:00+00:00',
      'posture': {'os': {'name': 'Example Linux', 'eol_date': '2027-01-01'}, 'kernel': '6.1', 'firewall': 'none', 'ssh': {}, 'accounts': {'no_password': ['guest']}},
      'flags': ['no_firewall', 'brand_new'], 'accepted': {'reboot': {'note': 'later', 'by': 'alice', 'until': ''}}, 'fixes': {'no_firewall': ['ufw enable']},
      'vulns': [
        {'cve': 'CVE-2099-0001', 'package': 'openssl', 'fixed': '3.1', 'severity': 'critical', 'kev': true, 'summary': 's'},
        for (var i = 0; i < 150; i++) {'cve': 'CVE-2099-1$i', 'package': 'lib$i', 'severity': 'low', 'kev': false, 'summary': ''},
      ],
      'packages': [{'name': 'openssl', 'version': '3.0', 'arch': 'amd64', 'source': 'openssl'}, {'name': 'bash', 'version': '5.2', 'arch': 'amd64', 'source': 'bash'}],
      'inventory': {'updated': '2026-12-27T10:00:00+00:00'}, 'findings': [{'text': 'f', 'state': 'active', 'since': '2026-12-27T10:00:00+00:00'}]};
    await scenario(t, f, const MachineSecurityScreen('web1'), (hub) async {
      await settle(t);
      for (final text in ['no firewall', 'brand_new', 'ufw enable', 'Accepted risk', 'guest']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      await t.tap(find.textContaining('Vulnerabilities'));
      await settle(t);
      expect(find.text('openssl: CVE-2099-0001'), findsOneWidget);
      expect(find.text('All 151'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'lib149');
      await settle(t);
      expect(find.text('lib149: CVE-2099-1149'), findsOneWidget, reason: 'nothing is left out');
      await t.tap(find.textContaining('Packages'));
      await settle(t);
      expect(find.text('exploited'), findsOneWidget);
      await t.enterText(find.byType(TextField).last, 'bash');
      await settle(t);
      expect(find.text('bash'), findsWidgets);
      expect(find.text('openssl'), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('an empty list without a server is not called clean', (t) async {
    final f = FakeServer();
    f.answers['GET /api/v1/issues'] = 403;
    await scenario(t, f, const FindingsScreen(), (hub) async {
      await settle(t);
      expect(find.text('Nothing to deal with'), findsNothing);
    });
    f.answers['GET /api/system/errors'] = 403;
    await scenario(t, f, const SystemErrorsScreen(), (hub) async {
      await settle(t);
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(find.byType(EmptyState), findsOneWidget);
    });
  });

  testWidgets('patterns with flags stored as numbers are shown', (t) async {
    final f = FakeServer();
    f.answers['GET /api/patterns'] = {'patterns': [{'id': 1, 'name': 'disk full', 'pattern': 'x', 'enabled': 1}]};
    await scenario(t, f, const PatternsScreen(), (hub) async {
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.text('disk full'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
    });
  });

  testWidgets('a notification is readable without a connection to Sentinel', (t) async {
    final f = FakeServer();
    f.answers['GET /api/issues/${keyB64('k')}/detail'] = 500;
    await scenario(t, f, Builder(builder: (c) => FindingScreen(c.read<SentinelProvider>(), 'k', readOnly: true, notice: (title: 'Disk full', text: '3 % left'))), (hub) async {
      await settle(t);
      expect(find.text('3 % left'), findsOneWidget);
      expect(find.text('More'), findsNothing);
      expect(t.takeException(), isNull);
    });
  });

  testWidgets('the pairing section says what is going on', (t) async {
    final f = FakeServer();
    late Pairing p;
    await scenario(t, f, Builder(builder: (c) => SingleChildScrollView(child: PairingSection(storage.byId('home')!))), (hub) async {
      await settle(t);
      expect(find.text('Pair the phone'), findsOneWidget);
      p = Pairing(url: Uri.parse('https://notify.example.org'), device: 'd', deviceKey: 'k~', signPublic: Uint8List(32), boxPublic: Uint8List(32), boxPrivate: Uint8List(32));
      Future<void> store(NotifyState s) async {
        await t.runAsync(() async {
          await storage.byId('home')!.setPairing(p);
          await (await SharedPreferences.getInstance()).setString(NotifyState.keyOf('home'), s.encode());
        });
        await t.pumpWidget(const SizedBox());
        await t.pumpWidget(MaterialApp(home: ChangeNotifierProvider<StorageService>.value(value: storage, child: Scaffold(body: SingleChildScrollView(child: PairingSection(storage.byId('home')!))))));
        await settle(t);
      }

      await store(NotifyState('d', link: 'bg_listening'));
      expect(find.text('Waits for the confirmation on the web'), findsOneWidget);
      expect(find.textContaining(p.fingerprint), findsOneWidget);
      await store(NotifyState('d', link: 'nt_unauthorized', active: true, refused: 2, silentSince: 1800000000));
      expect(find.text('Pair this phone again'), findsOneWidget);
      expect(find.text('Refused messages: 2'), findsOneWidget);
      expect(find.text('Sentinel is silent'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  });

  test('hours of a snooze until the morning', () {
    expect(hoursUntilMorning(DateTime(2026, 12, 27, 22), DateTime(2026, 12, 28)), 9);
    expect(hoursUntilMorning(DateTime(2026, 12, 28, 6, 30), DateTime(2026, 12, 28)), 1);
  });
}
