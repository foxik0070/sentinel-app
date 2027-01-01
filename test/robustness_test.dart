// Late answers, a lost connection, a damaged list and what the phone keeps.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/heatmap_screen.dart';
import 'package:sentinel_client/screens/issue_history_screen.dart';
import 'package:sentinel_client/screens/live_tail_screen.dart';
import 'package:sentinel_client/screens/log_viewer_screen.dart';
import 'package:sentinel_client/screens/login_gate.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/services/api_ext_wiki.dart';
import 'package:sentinel_client/services/cert_trust.dart';
import 'package:sentinel_client/services/clipboard.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/sealed_cache.dart';
import 'package:sentinel_client/services/secret_store.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

http.Response _json(Object v) => http.Response(jsonEncode(v), 200, headers: {'content-type': 'application/json'});

class _Cert implements X509Certificate {
  @override
  Uint8List get der => Uint8List.fromList([1, 2, 3]);
  @override
  String get pem => '';
  @override
  Uint8List get sha1 => Uint8List(20);
  @override
  String get subject => '/CN=sentinel.example.org';
  @override
  String get issuer => '/CN=Example CA';
  @override
  DateTime get startValidity => DateTime.utc(2026, 1, 1, 12);
  @override
  DateTime get endValidity => DateTime.utc(2027, 1, 1, 12);
}

void main() {
  testWidgets('history: the answer of a filter left behind does not replace the newer one', (t) async {
    final f = FakeServer(), first = Completer<http.Response>();
    var n = 0;
    f.answers['GET /api/issues/history'] = (http.Request r) async {
      if (n++ == 0) return first.future;
      return _json({'items': [], 'count': 7});
    };
    await scenario(t, f, const IssueHistoryScreen(), (hub) async {
      await t.tap(find.text('7 days'));
      await settle(t);
      first.complete(_json({'items': [], 'count': 90}));
      await settle(t);
      expect(find.text('Results: 90'), findsNothing);
      expect(find.text('Results: 7'), findsOneWidget);
    });
  });

  testWidgets('heatmap: the answer of a range left behind does not replace the newer one', (t) async {
    final f = FakeServer(), first = Completer<http.Response>();
    var n = 0;
    Object of(String host) => {'data': [{'host': host, 'day': '2026-12-30', 'count': 1}]};
    f.answers['GET /api/alerts/host_heatmap'] = (http.Request r) async {
      if (n++ == 0) return first.future;
      return _json(of('newer'));
    };
    await scenario(t, f, const HeatmapScreen(), (hub) async {
      await t.tap(find.text('30 days'));
      await settle(t);
      first.complete(_json(of('older')));
      await settle(t);
      expect(find.textContaining('newer'), findsOneWidget);
      expect(find.textContaining('older'), findsNothing);
    });
  });

  testWidgets('live log: a closed connection can be made again; lines are drawn together', (t) async {
    final f = FakeServer();
    f.answers['GET /api/logs/tail/a.log'] = http.Response('data: {"line": "first"}\n\ndata: {"line": "second"}\n\n', 200);
    await scenario(t, f, const LiveTailScreen(filename: 'a.log'), (hub) async {
      await t.runAsync(() => Future.delayed(const Duration(milliseconds: 400))); // drawn together after a moment
      await settle(t);
      expect(find.text('first'), findsOneWidget);
      expect(find.text('second'), findsOneWidget);
      expect(f.count('GET /api/logs/tail/a.log'), 1);
      await t.tap(find.byTooltip('Connect again'));
      await settle(t);
      expect(f.count('GET /api/logs/tail/a.log'), 2);
      // And the return to the app connects again too.
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await settle(t);
      expect(f.count('GET /api/logs/tail/a.log'), 3);
    });
  });

  testWidgets('log viewer: the search waits for the last letter and the filtered lines are copied as private', (t) async {
    final f = FakeServer();
    f.answers['GET /api/logs/list'] = {'files': [{'name': 'a.log', 'size': '1', 'mtime': ''}]};
    f.answers['POST /api/logs/view'] = {'content': 'alpha\nbeta'};
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async {
      if (c.method == 'copyPrivate') copied = c.arguments as String;
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null));
    await scenario(t, f, const LogViewerScreen(), (hub) async {
      await settle(t);
      await t.tap(find.text('a.log'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'bet');
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('2/2'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('1/2'), findsOneWidget);
      await t.tap(find.byTooltip('Copy'));
      await settle(t);
      expect(copied, 'beta');
    });
  });

  testWidgets('log viewer: a late answer does not replace the log opened after it', (t) async {
    final f = FakeServer(), first = Completer<http.Response>();
    f.answers['GET /api/logs/list'] = {'files': [{'name': 'a.log', 'size': '1', 'mtime': ''}, {'name': 'b.log', 'size': '1', 'mtime': ''}]};
    f.answers['POST /api/logs/view'] = (http.Request r) async {
      if (r.body.contains('a.log')) return first.future;
      return _json({'content': 'of b'});
    };
    await scenario(t, f, const LogViewerScreen(), (hub) async {
      await settle(t);
      await t.tap(find.text('a.log'));
      await t.pump();
      await t.tap(find.byIcon(Icons.arrow_back));
      await t.pump();
      await t.tap(find.text('b.log'));
      await settle(t);
      first.complete(_json({'content': 'of a'}));
      await settle(t);
      expect(find.text('of b'), findsOneWidget);
      expect(find.text('of a'), findsNothing);
    });
  });

  test('without the channel of the app a text is still copied', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copied = (c.arguments as Map)['text'] as String;
      return null;
    });
    await copyPrivate('line');
    expect(copied, 'line');
  });

  testWidgets('the search in More asks for the machines again the next time', (t) async {
    final f = FakeServer()..answers['GET /api/agents/list'] = {'agents': [{'hostname': 'web1'}]};
    await scenario(t, f, const MoreScreen(), (hub) async {
      final field = find.byType(TextField);
      await t.enterText(field, 'web');
      await settle(t);
      await t.enterText(field, 'web1');
      await settle(t);
      expect(f.count('GET /api/agents/list'), 1);
      f.answers['GET /api/agents/list'] = {'agents': [{'hostname': 'web1'}, {'hostname': 'web2'}]};
      await t.enterText(field, '');
      await settle(t);
      await t.enterText(field, 'web2');
      await settle(t);
      expect(f.count('GET /api/agents/list'), 2);
      expect(find.widgetWithText(ListTile, 'web2').evaluate().length + find.text('web2').evaluate().length, greaterThan(1));
    });
  });

  testWidgets('the duty appears when its Sentinel becomes reachable', (t) async {
    final f = FakeServer()..dead = true;
    await scenario(t, f, const MoreScreen(), (hub) async {
      expect(find.byIcon(Icons.badge_outlined), findsNothing);
      f.dead = false;
      f.answers['GET /api/duty'] = {'current': null, 'note': ''};
      await t.runAsync(() => hub.current!.refreshIssues());
      await settle(t);
      expect(find.byIcon(Icons.badge_outlined), findsOneWidget);
    });
  });

  test('a slug of the wiki stays one part of the address', () async {
    final f = FakeServer(), a = await api(apiKey: 'k');
    await f.run(() => a.fetchWikiPage('a?b#c'));
    expect(f.seen.single.url.path, '/api/wiki/a%3Fb%23c');
  });

  test('a damaged list of Sentinels does not stop the start and is kept', () async {
    phone(prefs: {'instances': '[{"id": "home", "url'});
    final storage = StorageService();
    await storage.loadSettings();
    expect(storage.instances, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(InstanceStore.damagedKey), '[{"id": "home", "url');
    expect(prefs.getString(InstanceStore.key), '[{"id": "home", "url');
  });

  testWidgets('the sign-in says the stored list could not be read', (t) async {
    late StorageService storage;
    await t.runAsync(() async {
      phone(prefs: {'instances': 'nonsense'});
      storage = StorageService();
      await storage.loadSettings();
    });
    await t.pumpWidget(ChangeNotifierProvider<StorageService>.value(value: storage, child: const MaterialApp(home: LoginGate())));
    await settle(t);
    expect(find.textContaining('cannot be read'), findsOneWidget);
  });

  test('what was stored in the open is encrypted, and the sign-out takes the key', () async {
    final st = await signedIn(apiKey: 'k');
    final prefs = await SharedPreferences.getInstance(), name = st.cacheKey('issues');
    await prefs.setString(name, '[{"host":"db-secret"}]');
    expect(await SealedCache.read(st, 'issues'), contains('db-secret'));
    expect(prefs.getString(name), isNot(contains('db-secret')));
    expect(await SealedCache.read(st, 'issues'), contains('db-secret'));
    await st.clearSecrets();
    expect(prefs.getString(name), isNull);
    expect(await SecretStore.read(SealedCache.keyOf(st.id)), '');
  });

  test('findings and details are readable after a new start, not in the preferences', () async {
    final f = FakeServer()
      ..answers['GET /api/v1/issues'] = {'issues': issues(['web1'])}
      ..answers['GET /api/status_check'] = <String, Object>{};
    final st = await signedIn(apiKey: 'k');
    await f.run(() async {
      final p = SentinelProvider(TestApi(st), pollingInterval: 60);
      await Future.delayed(const Duration(milliseconds: 300));
      await p.keepDetail(p.era, 'web1', {'issue': {'text': 'db-secret'}});
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains('db-secret')), reason: k);
      }
      expect(prefs.getString(st.cacheKey('issues')), isNot(contains('web1')));
      p.dispose();
      f.dead = true;
      final again = SentinelProvider(TestApi(st), pollingInterval: 60);
      await Future.delayed(const Duration(milliseconds: 300));
      expect(again.issues.single.key, 'web1');
      expect((await again.storedDetail('web1'))!['issue']['text'], 'db-secret');
      again.dispose();
    });
  });

  test('the time of the lock is kept, five minutes without a choice', () async {
    await signedIn();
    expect(storage.lockMinutes, 5);
    await storage.setLockMinutes(1);
    final again = StorageService();
    await again.loadSettings();
    expect(again.lockMinutes, 1);
  });

  testWidgets('a changed certificate is shown next to the old fingerprint', (t) async {
    final fp = CertTrust.fingerprintOf(_Cert()), storage = StorageService();
    Widget dialog(String? old) =>
        ChangeNotifierProvider<StorageService>.value(value: storage, child: MaterialApp(home: CertDialog('sentinel.example.org:443', _Cert(), old: old)));
    await t.pumpWidget(dialog('AA:BB'));
    expect(find.text('AA:BB'), findsOneWidget);
    expect(find.text(fp), findsOneWidget);
    expect(find.textContaining('Example CA'), findsOneWidget);
    expect(find.textContaining('2027'), findsOneWidget);
    await t.pumpWidget(dialog(null));
    expect(find.text('AA:BB'), findsNothing);
  });
}
