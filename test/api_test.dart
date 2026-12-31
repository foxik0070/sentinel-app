// What the app sends and how it reads the answers, against a pretend server.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sentinel_client/services/api_ext_findings.dart';
import 'package:sentinel_client/services/api_ext_overview.dart';
import 'package:sentinel_client/services/api_http.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final key = keyB64('host1:disk');

  test('a refused password is sent once, also when a screen asks for ten things at once', () async {
    final f = FakeServer();
    f.answers['GET /api/agents/list'] = 401;
    final a = await api();
    await f.run(() => Future.wait([for (var i = 0; i < 10; i++) a.fetchAgents()]));
    await f.run(() => a.fetchAgents());
    expect(f.seen.length, 1);
    ApiGate.reset(server);
    await f.run(() => a.fetchAgents());
    expect(f.seen.length, 2);
  });

  test('without a password and a key nothing is sent', () async {
    final f = FakeServer();
    final a = await api(password: '');
    await f.run(() => a.fetchAgents());
    expect(f.seen, isEmpty);
  });

  test('a missing permission does not close the way for the rest', () async {
    final f = FakeServer();
    f.answers['GET /api/agents/list'] = 403;
    final a = await api();
    await f.run(() => a.fetchAgents());
    await f.run(() => a.fetchAgents());
    expect(f.seen.length, 2);
    expect(ApiGate.isRefused(Uri.parse(server), a.headers), isFalse);
  });

  test('the key does not follow a redirect to another host; within the host it does', () async {
    final f = FakeServer();
    f.answers['GET /api/agents/list'] =
        http.Response('', 302, headers: {'location': 'https://other.example.org/api/agents/list'});
    final a = await api(apiKey: 'k');
    await f.run(() => a.fetchAgents());
    expect(f.seen.map((r) => r.url.host).toSet(), {'sentinel.example.org'});
    f.answers['GET /api/agents/list'] = http.Response('', 301, headers: {'location': '/v2/list'});
    f.answers['GET /v2/list'] = {'agents': [{'hostname': 'a'}]};
    expect(await f.run(() => a.fetchAgents()), hasLength(1));
  });

  test('an older server that redirects to its sign-in page counts as a refusal', () async {
    final f = FakeServer();
    f.answers['GET /api/v1/issues'] = http.Response('', 302, headers: {'location': '/login'});
    f.answers['GET /login'] = http.Response('<html>', 200);
    final a = await api(apiKey: 'k');
    await expectLater(f.run(() => a.fetchActiveIssues()),
        throwsA(isA<ApiStatusException>().having((e) => e.status, 'status', 401)));
  });

  test('a failed read is known, a later good one clears it', () async {
    final f = FakeServer();
    f.answers['GET /api/v1/actions'] = 403;
    final a = await api(apiKey: 'k');
    expect((await f.run(() => a.read('/api/v1/actions'))).error, 'forbidden');
    expect(ApiReads.failed('$server/api/v1/actions'), 'HTTP 403');
    expect(ApiReads.last.value, 'HTTP 403');
    f.answers['GET /api/v1/actions'] = {'actions': []};
    await f.run(() => a.read('/api/v1/actions'));
    expect(ApiReads.failed('$server/api/v1/actions'), isNull);
    expect(ApiReads.last.value, isNull);
  });

  test('every change of a finding goes to its route; a refusal is a failure', () async {
    final f = FakeServer();
    final a = await api(apiKey: 'k');
    for (final (path, call) in <(String, Future<String?> Function())>[
      ('POST /api/issues/$key/resolve', () => a.resolveFinding('host1:disk', 'done')),
      ('POST /api/issues/$key/acknowledge', () => a.acknowledgeFinding('host1:disk')),
      ('POST /api/issues/$key/unacknowledge', () => a.unacknowledgeFinding('host1:disk')),
      ('POST /api/issues/$key/ignore', () => a.ignoreFinding('host1:disk')),
      ('DELETE /api/issues/$key/ignore', () => a.unignoreFinding('host1:disk')),
      ('POST /api/issues/$key/comments', () => a.commentFinding('host1:disk', 'x')),
      ('POST /api/issues/snooze', () => a.snoozeFinding('host1:disk', 4)),
      ('POST /api/issues/unsnooze', () => a.unsnoozeFinding('host1:disk')),
      ('POST /api/aegis/blocks', () => a.blockAddress('203.0.113.7', 'r', 7)),
      ('DELETE /api/aegis/blocks/203.0.113.7', () => a.unblockAddress('203.0.113.7')),
    ]) {
      f.answers[path] = {'status': 'ok'};
      expect(await f.run(call), isNull, reason: path);
      f.answers[path] = {'status': 'error'};
      expect(await f.run(call), 'refused', reason: path);
      f.answers[path] = 403;
      expect(await f.run(call), 'notallowed', reason: path);
    }
    expect(f.bodyOf('POST /api/issues/$key/resolve'), {'note': 'done'});
    expect(f.bodyOf('POST /api/issues/snooze'), {'key': key, 'hours': 4});
    expect(f.bodyOf('POST /api/aegis/blocks'), {'ip': '203.0.113.7', 'reason': 'r', 'days': 7});
  });

  test('a key with a slash does not split the path', () async {
    final f = FakeServer();
    final a = await api(apiKey: 'k');
    expect(base64Encode(utf8.encode('ab?')), contains('/'));
    await f.run(() => a.acknowledgeFinding('ab?'));
    expect(f.seen.single.url.pathSegments, ['api', 'issues', 'YWI_', 'acknowledge']);
  });

  test('maintenance sends what the server reads', () async {
    final f = FakeServer();
    final a = await api(apiKey: 'k');
    f.answers['POST /api/agents/web1/maintenance'] = {'status': 'ok'};
    f.answers['POST /api/agents/group/g/maintenance'] = {'status': 'ok'};
    await f.run(() => a.setAgentMaintenance('web1', null));
    expect(f.bodyOf('POST /api/agents/web1/maintenance'), {'clear': true});
    await f.run(() => a.setAgentMaintenance('web1', 60));
    expect(f.bodyOf('POST /api/agents/web1/maintenance'), {'minutes': 60});
    await f.run(() => a.setGroupMaintenance('g', null));
    expect(f.bodyOf('POST /api/agents/group/g/maintenance'), {'clear': true});
  });

  test('a new device key replaces the old ones of this device only', () async {
    final f = FakeServer();
    final a = await api();
    f.answers['GET /api/apikeys'] = {'keys': [{'id': 1, 'name': 'mobile-MOB_home'}, {'id': 2, 'name': 'other'}, {'id': 3, 'name': 'mobile-MOB_home'}]};
    f.answers['DELETE /api/apikeys/1'] = {'status': 'ok'};
    f.answers['DELETE /api/apikeys/3'] = {'status': 'ok'};
    f.answers['POST /api/apikeys'] = {'token': 'new'};
    expect(await f.run(() => a.provisionApiKey()), 'new');
    expect(f.bodyOf('POST /api/apikeys')['scope'], 'write');
    expect(f.seen.where((r) => r.method == 'DELETE').map((r) => r.url.path), ['/api/apikeys/1', '/api/apikeys/3']);
  });

  test('sign-out clears the password and the key and revokes the key', () async {
    final f = FakeServer();
    final a = await api(apiKey: 'k');
    f.answers['GET /api/apikeys'] = {'keys': [{'id': 7, 'name': 'mobile-MOB_home'}]};
    f.answers['DELETE /api/apikeys/7'] = {'status': 'ok'};
    await f.run(() => a.signOut());
    expect(a.storage.apiKey, '');
    expect(a.storage.password, '');
    expect(f.count('DELETE /api/apikeys/7'), 1);
    final again = await f.run(() => a.fetchAgents());
    expect(again, isEmpty);
    expect(f.count('GET /api/agents/list'), 0);
  });
}
