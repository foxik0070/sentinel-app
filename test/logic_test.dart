// Severity, flags, forms, the background service and the poller.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sentinel_client/services/notifier.dart' show newCriticals;
import 'package:sentinel_client/models/issue_model.dart';
import 'package:sentinel_client/providers/sentinel_provider.dart';
import 'package:sentinel_client/services/api_http.dart';
import 'package:sentinel_client/services/background_service.dart';
import 'package:sentinel_client/services/direct_link.dart';
import 'package:sentinel_client/services/json_util.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

IssueModel issue(Map<String, dynamic> j) => IssueModel.fromJson({'key': 'k', ...j});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('severity comes from the finding, not from the guess by channel', () {
    expect(issue({'channel_type': 'INFRA', 'severity': 'WARNING', 'db_severity': 'critical'}).severity, 'critical');
    expect(issue({'channel_type': 'SECURITY', 'severity': 'CRITICAL', 'db_severity': 'low'}).severity, 'low');
    expect(issue({'channel_type': 'SECURITY', 'severity': 'CRITICAL', 'db_severity': ''}).severity, 'high');
    expect(issue({'channel_type': 'INFRA', 'severity': 'WARNING', 'status': 'CRITICAL'}).severity, 'critical');
    final i = issue({'severity': 'WARNING', 'db_severity': 'critical'});
    expect(IssueModel.fromJson(i.toJson()).severity, 'critical');
  });

  test('every new critical finding is announced, a known one is not', () {
    final all = [for (final k in ['a', 'b', 'c']) IssueModel.fromJson({'key': k, 'db_severity': 'critical'}), issue({'db_severity': 'high'})];
    expect(newCriticals(all, {'b'}).map((i) => i.key), ['a', 'c']);
  });

  test('flags of the server are numbers or booleans', () {
    expect([asBool(1), asBool(true), asBool('1'), asBool(0), asBool(null), asBool(null, orElse: true)],
        [true, true, true, false, false, true]);
  });

  test('agent state: exact name, status text, window that has not ended', () {
    expect(sameHost('web1', 'WEB1'), isTrue);
    expect(sameHost('web10', 'web1'), isFalse);
    expect(agentOnline({'status': 'ONLINE'}), isTrue);
    final now = DateTime.utc(2026, 12, 27, 12);
    expect(inMaintenance({'maintenance_until': '2026-12-27T20:00:00+00:00'}, now: now), isTrue);
    expect(inMaintenance({'maintenance_until': '2026-12-27T10:00:00+00:00'}, now: now), isFalse);
    expect(inMaintenance({}, now: now), isFalse);
  });

  test('the background service is wanted only with the switch on and a sign-in', () async {
    final on = await signedIn(background: true);
    expect(backgroundInstances([on]), [on]);
    await on.clearSecrets();
    expect(backgroundInstances([on]), isEmpty);
    expect(backgroundInstances([await signedIn()]), isEmpty);
  });

  test('attempts after a refusal slow down and a password never adds up to a ban', () {
    expect([for (var i = 0; i < 7; i++) reconnectDelay(i, byPassword: false).inSeconds], [30, 60, 120, 240, 480, 900, 900]);
    expect(reconnectDelay(0, byPassword: true).inSeconds, greaterThan(300));
  });

  test('the manifest lets the service start after a phone restart and does not export it', () {
    final m = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final boot = m.substring(m.indexOf('.StartReceiver'), m.indexOf('</receiver>'));
    expect(boot, contains('android:exported="false"'));
    // Our own service and the receiver of its alarm: nobody else may start or stop them.
    final own = File('packages/background/android/src/main/AndroidManifest.xml').readAsStringSync();
    final parts = RegExp(r'<(service|receiver|activity|provider)\b[^>]*>').allMatches(own).map((x) => x[0]!).toList();
    expect(parts.length, greaterThanOrEqualTo(2));
    for (final x in parts) {
      expect(x, contains('android:exported="false"'));
    }
    expect(m, isNot(contains('FOREGROUND_SERVICE_DATA_SYNC')));
  });

  Map<String, Object> good() => {
        'GET /api/v1/issues': {'issues': [{'key': 'a', 'host': 'web1', 'severity': 'WARNING'}]},
        'GET /api/status_check': <String, Object>{},
        'GET /api/metrics': <String, Object>{},
        'GET /api/hailo-ollama/status': <String, Object>{},
      };

  test('the poller stops on a refused password and a retry tries once', () async {
    final f = FakeServer();
    f.answers['GET /api/v1/issues'] = 401;
    final st = await signedIn();
    await f.run(() async {
      final p = SentinelProvider(TestApi(st));
      for (var i = 0; i < 6; i++) { await p.refreshIssues(); }
      await Future.delayed(const Duration(milliseconds: 50));
      expect(f.count('GET /api/v1/issues'), 1);
      expect(p.readError, 'HTTP 401');
      await p.retry();
      expect(f.count('GET /api/v1/issues'), 2);
      p.dispose();
    });
  });

  test('the key is dropped on a real 401 only', () async {
    final f = FakeServer();
    f.answers['GET /api/v1/issues'] = (http.Request r) async => throw const SocketException('refused, port = 40152');
    final st = await signedIn(apiKey: 'k');
    await f.run(() async {
      final p = SentinelProvider(TestApi(st));
      await p.refreshIssues();
      await Future.delayed(const Duration(milliseconds: 50));
      expect(st.apiKey, 'k');
      f.answers['GET /api/v1/issues'] = http.Response('<html>', 200);
      await p.refreshIssues();
      expect(st.apiKey, 'k');
      f.answers['GET /api/v1/issues'] = 401;
      await p.refreshIssues();
      expect(st.apiKey, '');
      p.dispose();
    });
  });

  test('a critical finding of any channel is announced once', () async {
    final f = FakeServer()..answers.addAll(good());
    f.answers['GET /api/v1/issues'] = {'issues': [{'key': 'a', 'host': 'web1', 'channel_type': 'INFRA', 'last_line': 'disk full', 'severity': 'WARNING', 'db_severity': 'critical'}]};
    final st = await signedIn(apiKey: 'k', notifications: true);
    await f.run(() async {
      final p = SentinelProvider(TestApi(st));
      await Future.delayed(const Duration(milliseconds: 50));
      await p.refreshIssues();
      await p.refreshIssues();
      for (var n = 0; n < 100 && shown.isEmpty; n++) {
        await Future.delayed(const Duration(milliseconds: 30));
      }
      await p.refreshIssues();
      await Future.delayed(const Duration(milliseconds: 100));
      expect(shown, hasLength(1));
      expect(shown.single, contains('web1 disk full'));
      p.dispose();
    });
  });

  test('sign-out empties the findings, on the phone too', () async {
    final f = FakeServer()..answers.addAll(good());
    final st = await signedIn(apiKey: 'k');
    await f.run(() async {
      final p = SentinelProvider(TestApi(st));
      await Future.delayed(const Duration(milliseconds: 50));
      await p.refreshIssues();
      final prefs = await SharedPreferences.getInstance();
      expect(p.issues, hasLength(1));
      expect(prefs.getString('inst_home_cache_issues'), isNotNull);
      await p.signOut();
      expect(p.issues, isEmpty);
      expect(prefs.getString('inst_home_cache_issues'), isNull);
      final n = f.count('GET /api/v1/issues');
      await p.refreshIssues();
      expect(f.count('GET /api/v1/issues'), n);
      expect(ApiGate.isRefused(Uri.parse(server), p.apiService.headers), isFalse);
      p.dispose();
    });
  });
}
