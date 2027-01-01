// A slow or half broken server, and what the app sends and writes while nothing changes.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sentinel_client/services/sealed_cache.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/screens/info_screen.dart';
import 'package:sentinel_client/screens/log_viewer_screen.dart';
import 'package:sentinel_client/screens/login_gate.dart';
import 'package:sentinel_client/services/api_ext_overview.dart';
import 'package:sentinel_client/services/api_http.dart' as app;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

Map<String, Object> answers() => {'GET /api/v1/issues': {'issues': [{'key': 'a', 'host': 'web1', 'severity': 'WARNING'}]}};

Future<void> wait() => Future.delayed(const Duration(milliseconds: 50));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a failing side question does not throw away the findings', () async {
    final f = FakeServer()..answers.addAll({...answers(), 'GET /api/status_check': 500, 'GET /api/metrics': 500});
    final st = await signedIn(apiKey: 'k');
    await f.run(() async {
      final p = SentinelProvider(TestApi(st))..watchMetrics();
      await wait();
      expect(p.issues.map((i) => i.key), ['a']);
      expect(p.readError, isNull);
      expect(p.isOnline, isTrue);
      p.dispose();
    });
  });

  test('a cycle asks only for what somebody looks at', () async {
    final f = FakeServer()..answers.addAll({...answers(), 'GET /api/metrics': <String, Object>{}});
    final st = await signedIn(apiKey: 'k');
    await f.run(() async {
      final p = SentinelProvider(TestApi(st));
      await wait();
      await p.refreshIssues();
      expect(f.count('GET /api/v1/issues'), greaterThan(0));
      expect([for (final x in ['status_check', 'hailo-ollama/status', 'metrics']) f.count('GET /api/$x')], [0, 0, 0]);
      p.watchMetrics();
      await wait();
      expect(f.count('GET /api/metrics'), 1);
      await p.refreshIssues();
      expect(f.count('GET /api/metrics'), 2);
      p.unwatchMetrics();
      await p.refreshIssues();
      expect(f.count('GET /api/metrics'), 2);
      p.dispose();
    });
  });

  test('a cycle that brings nothing new neither writes nor redraws', () async {
    final f = FakeServer()..answers.addAll(answers());
    final st = await signedIn(apiKey: 'k');
    await f.run(() async {
      final p = SentinelProvider(TestApi(st), pollingInterval: 1);
      await wait();
      final prefs = await SharedPreferences.getInstance();
      final issues = st.cacheKey('issues'), at = st.cacheKey('last_refresh');
      expect(prefs.getString(issues), isNot(contains('web1')));
      expect(await SealedCache.read(st, 'issues'), contains('web1'));
      await prefs.setString(issues, 'untouched');
      await prefs.setString(at, 'untouched');
      var told = 0;
      p.addListener(() => told++);
      final asked = f.count('GET /api/v1/issues');
      await Future.delayed(const Duration(milliseconds: 1200)); // one cycle of the poller
      expect(f.count('GET /api/v1/issues'), greaterThan(asked));
      expect([told, prefs.getString(issues), prefs.getString(at)], [0, 'untouched', 'untouched']);
      p.pause(); // the time of the last reading is kept for a start without a connection
      await wait();
      expect(prefs.getString(at), p.lastRefresh!.toIso8601String());
      p.resume();
      await wait();
      told = 0;
      f.answers['GET /api/v1/issues'] = {'issues': []};
      await Future.delayed(const Duration(milliseconds: 1200));
      expect(told, 1);
      expect(await SealedCache.read(st, 'issues'), '[]');
      p.dispose();
    });
  });

  test('a server that never answers does not stop the queue of a password', () async {
    final usual = app.requestLimit;
    app.requestLimit = const Duration(milliseconds: 100);
    addTearDown(() => app.requestLimit = usual);
    final f = FakeServer();
    f.answers['GET /api/agents/list'] = (http.Request r) => Completer<http.Response>().future;
    f.answers['GET /api/v1/actions'] = {'actions': []};
    final a = await api();
    await f.run(() async {
      final stuck = a.read('/api/agents/list'), next = a.read('/api/v1/actions');
      expect((await next.timeout(const Duration(seconds: 5))).ok, isTrue);
      expect((await stuck).error, 'timeout');
    });
  });

  test('with a key the password stays in the phone, except for what belongs to the person', () async {
    var a = await api(apiKey: 'k');
    expect(a.headers['Authorization'], isNull);
    expect(a.headers['X-API-Key'], 'k');
    expect(a.personHeaders['Authorization'], startsWith('Basic '));
    expect(a.personHeaders['X-API-Key'], isNull);
    a = await api();
    expect(a.headers['Authorization'], startsWith('Basic '));
  });

  testWidgets('a log that answers late does not replace the one opened after it', (t) async {
    final slow = Completer<http.Response>();
    final f = FakeServer();
    f.answers['GET /api/logs/list'] = {'files': [{'name': 'a.log'}, {'name': 'b.log'}]};
    f.answers['POST /api/logs/view'] = (http.Request r) async =>
        r.body.contains('a.log') ? await slow.future : http.Response('{"content": "line of b"}', 200);
    await scenario(t, f, const LogViewerScreen(), (hub) async {
      await settle(t);
      await t.tap(find.text('a.log'));
      await t.pump();
      await t.tap(find.byIcon(Icons.arrow_back));
      await t.pump();
      await t.tap(find.text('b.log'));
      await settle(t);
      expect(find.text('line of b'), findsOneWidget);
      slow.complete(http.Response('{"content": "line of a"}', 200));
      await settle(t);
      expect(find.text('line of b'), findsOneWidget);
      expect(find.text('line of a'), findsNothing);
    });
  });

  testWidgets('the screen of the server reads its measurements itself', (t) async {
    final f = FakeServer()..answers['GET /api/metrics'] = {'uptime': '5 days'};
    f.answers['GET /api/connection/status'] = <String, Object>{};
    await scenario(t, f, const InfoScreen(), (hub) async {
      await settle(t);
      expect(f.count('GET /api/metrics'), 1);
    });
  });

  test('a failed sign-in says what to try; only an unknown certificate is offered', () {
    expect(loginProblem(status: 401), 'login_failed');
    expect(loginProblem(status: 403), 'login_forbidden');
    expect(loginProblem(status: 429), 'login_limited');
    expect(loginProblem(status: 502), 'login_server');
    expect(loginProblem(status: 200), 'login_not_sentinel');
    expect(loginProblem(status: 404), 'login_not_sentinel');
    expect(loginProblem(error: TimeoutException('x')), 'login_timeout');
    expect(loginProblem(error: const SocketException("Failed host lookup: 'sentinel.example.org'")), 'login_no_host');
    expect(loginProblem(error: const SocketException('Connection refused')), 'login_no_connection');
    expect(loginProblem(error: const HandshakeException('WRONG_VERSION_NUMBER')), 'login_tls');
    expect(loginProblem(error: ArgumentError('No host specified in URI')), 'login_bad_address');
    expect(loginProblem(error: StateError('x')), isNull);
    expect(isUnknownCertificate(const HandshakeException('CERTIFICATE_VERIFY_FAILED: self signed')), isTrue);
    expect(isUnknownCertificate(const HandshakeException('WRONG_VERSION_NUMBER')), isFalse);
  });
}
