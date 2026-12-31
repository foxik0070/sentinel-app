// The key of the phone ends after 90 days unless the phone keeps extending it; it goes when the Sentinel goes.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/providers/mode.dart';
import 'package:sentinel_client/services/key_life.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

const _renew = 'POST /api/apikeys/self/renew', _drop = 'DELETE /api/apikeys/self';
const _end = '2027-03-28T10:00:00+00:00';

FakeServer _server() => FakeServer()
  ..answers.addAll({
    for (final p in ['status_check', 'metrics', 'hailo-ollama/status']) 'GET /api/$p': <String, Object>{},
    'GET /api/v1/issues': {'issues': []},
    _renew: {'status': 'ok', 'expires_at': _end, 'days': 90},
    _drop: {'status': 'ok'},
  });

Future<void> _pause() => Future.delayed(const Duration(milliseconds: 150));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('asked once a day, with the key alone; the end is remembered', () async {
    final i = await signedIn(password: '', apiKey: 'k');
    final f = _server();
    await f.run(() async {
      await extendKey(i);
      await extendKey(i);
      expect(f.count(_renew), 1);
      expect(f.seen.single.headers['X-API-Key'], 'k');
      expect(f.seen.single.headers.containsKey('Authorization'), isFalse);
      expect(await keyEnd(i), DateTime.parse(_end));
      // A day later again; another key is asked about at once.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(i.cacheKey('key'), jsonEncode({'at': DateTime.now().subtract(const Duration(hours: 25)).millisecondsSinceEpoch, 'until': _end}));
      await extendKey(i);
      expect(f.count(_renew), 2);
      await i.setApiKey('other');
      expect(await keyEnd(i), isNull);
      await extendKey(i);
      expect(f.count(_renew), 3);
    });
  });

  for (final status in [403, 404]) {
    test('an answer $status is not repeated and changes nothing', () async {
      final i = await signedIn(password: '', apiKey: 'k');
      final f = _server()..answers[_renew] = status;
      await f.run(() async {
        await extendKey(i);
        await extendKey(i);
        expect(f.count(_renew), 1);
        expect([i.apiKey, await keyEnd(i)], ['k', null]);
      });
    });
  }

  test('without a connection it is tried again the next time', () async {
    final i = await signedIn(password: '', apiKey: 'k');
    final f = _server()..dead = true;
    await f.run(() async {
      await extendKey(i);
      f.dead = false;
      await extendKey(i);
      expect(await keyEnd(i), DateTime.parse(_end));
    });
  });

  test('the open app extends the key without asking anybody', () async {
    await signedIn(password: '', apiKey: 'k');
    storage.unlockAll();
    final f = _server();
    await f.run(() async {
      final hub = InstanceHub(storage, makeApi: TestApi.new);
      await _pause();
      await hub.sessions.single.refreshIssues();
      await _pause();
      expect(f.count(_renew), 1);
      expect(hub.sessions.single.mode, Mode.live);
      hub.dispose();
    });
  });

  test('a locked app does not extend the key itself', () async {
    await signedIn(password: '', apiKey: 'k');
    final f = _server();
    await f.run(() async {
      final hub = InstanceHub(storage, makeApi: TestApi.new);
      await _pause();
      expect(f.count('GET /api/v1/issues'), 1);
      expect(f.count(_renew), 0);
      hub.dispose();
    });
  });

  Future<http.Response> expired(http.Request r) async =>
      r.headers['X-API-Key'] == 'k' ? http.Response('', 302, headers: {'location': '/login'}) : http.Response('{"issues": []}', 200);

  test('an expired key with a stored password is replaced quietly', () async {
    final i = await signedIn(password: 'pw', apiKey: 'k');
    final f = _server()
      ..answers['GET /api/v1/issues'] = expired
      ..answers['GET /api/apikeys'] = {'keys': []}
      ..answers['POST /api/apikeys'] = {'token': 'new'};
    await f.run(() async {
      final hub = InstanceHub(storage, makeApi: TestApi.new);
      await _pause();
      await _pause();
      expect(i.apiKey, 'new');
      expect(hub.sessions.single.mode, Mode.live);
      hub.dispose();
    });
  });

  test('an expired key without a password asks for a sign-in', () async {
    final i = await signedIn(password: '', apiKey: 'k');
    final f = _server()..answers['GET /api/v1/issues'] = expired;
    await f.run(() async {
      final hub = InstanceHub(storage, makeApi: TestApi.new);
      await _pause();
      expect(hub.sessions.single.mode, Mode.refused);
      expect(i.apiKey, 'k');
      expect(f.count(_renew), 0);
      hub.dispose();
    });
  });

  test('signing out takes the key the app made off the server, also where the list of keys is not allowed', () async {
    final a = await api(apiKey: 'k');
    final f = _server()..answers['GET /api/apikeys'] = 403;
    await f.run(() => a.signOut());
    expect(f.count(_drop), 1);
    expect(f.seen.firstWhere((r) => r.method == 'DELETE').headers['X-API-Key'], 'k');
    expect(a.storage.apiKey, '');
  });

  test('a key the person typed in stays on the server: it may serve something else too', () async {
    final a = await api(password: '', apiKey: 'typed');
    final f = _server();
    await f.run(() => a.signOut());
    expect(f.count(_drop), 0);
  });
}
