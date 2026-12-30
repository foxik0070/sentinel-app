// Several Sentinels in one phone: the move from the version that knew one, and that nothing leaks between them.
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/services/api_http.dart';
import 'package:sentinel_client/services/background_service.dart';
import 'package:sentinel_client/services/cert_trust.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const keystore = FlutterSecureStorage();

  Future<StorageService> start() async {
    final s = StorageService();
    await s.loadSettings();
    return s;
  }

  group('move from one stored instance', () {
    const old = <String, Object>{
      'sentinel_url': server, 'sentinel_username': 'alice', 'sentinel_cert_fp': 'AA:BB', 'sentinel_device_id': 'MOB_7',
      'sentinel_notifications': true, 'sentinel_bg_mode': true, 'sentinel_theme_preset': 'sepia', 'cache_issues': '[]',
    };

    test('keeps the sign-in, certificate, device and switches; the old values are gone', () async {
      phone(prefs: old, secrets: {'sentinel_password': 'p~w', 'sentinel_api_key': 'k'});
      final s = await start();
      final i = s.instances.single;
      expect([i.url, i.username, i.password, i.apiKey, i.certFingerprint, i.deviceId], [server, 'alice', 'p~w', 'k', 'AA:BB', 'MOB_7']);
      expect([i.notificationsEnabled, i.isBackgroundModeEnabled, i.renewKey, AppTheme.normalize(s.themePreset)], [true, true, true, 'auto']);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys().intersection({'sentinel_url', 'sentinel_username', 'cache_issues', 'sentinel_bg_mode'}), isEmpty);
      expect((await keystore.readAll()).keys.toSet(), {'inst_first_password', 'inst_first_api_key'});
      expect((await start()).instances.single.password, 'p~w');
    });

    test('takes the password of the oldest versions from the plain settings', () async {
      phone(prefs: {...old, 'sentinel_password': 'plain~'});
      expect((await start()).instances.single.password, 'plain~');
      expect((await SharedPreferences.getInstance()).containsKey('sentinel_password'), isFalse);
      expect(await keystore.read(key: 'sentinel_password'), isNull);
    });

    test('interrupted after the list was written, it only finishes the cleaning', () async {
      phone(prefs: {...old, 'instances': jsonEncode([stored('first', server)])}, secrets: {'inst_first_password': 'p~w'});
      expect((await start()).instances.single.password, 'p~w');
      expect((await SharedPreferences.getInstance()).containsKey('sentinel_url'), isFalse);
    });

    test('a second isolate with the old data does not overwrite the moved password with nothing', () async {
      phone(prefs: old, secrets: {'inst_first_password': 'p~w'});
      expect((await start()).instances.single.password, 'p~w');
    });

    test('a phone that was never signed in starts empty', () async {
      phone();
      final s = await start();
      expect(s.instances, isEmpty);
      expect(s.current, isNull);
      expect(s.isAuthenticated, isFalse);
    });

    test('the superadmin key of the old version is replaced by a smaller one', () async {
      phone(prefs: old, secrets: {'sentinel_password': 'p~w', 'sentinel_api_key': 'old'});
      final s = await start();
      final f = FakeServer();
      f.answers['GET /api/v1/issues'] = {'issues': []};
      f.answers['GET /api/status_check'] = <String, Object>{};
      f.answers['GET /api/metrics'] = <String, Object>{};
      f.answers['GET /api/apikeys'] = {'keys': [{'id': 4, 'name': 'mobile-MOB_7'}]};
      f.answers['DELETE /api/apikeys/4'] = {'status': 'ok'};
      f.answers['POST /api/apikeys'] = {'token': 'new'};
      await f.run(() async {
        final hub = InstanceHub(s, makeApi: TestApi.new);
        await Future.delayed(const Duration(milliseconds: 100));
        expect(s.instances.single.apiKey, 'new');
        expect(s.instances.single.renewKey, isFalse);
        expect(f.bodyOf('POST /api/apikeys')['scope'], 'write');
        hub.dispose();
      });
    });
  });

  group('two instances', () {
    Future<StorageService> two() async {
      phone(prefs: {
        'instances': jsonEncode([stored('home', server, cert: 'AA'), stored('work', work, user: 'bob', cert: 'BB', background: true)]),
      }, secrets: {'inst_home_password': 'h~', 'inst_home_api_key': 'kh', 'inst_work_password': 'w~', 'inst_work_api_key': 'kw'});
      return start();
    }

    Map<String, Object> answers() => {
          'GET /api/status_check': <String, Object>{},
          'GET /api/metrics': <String, Object>{},
          'GET /api/hailo-ollama/status': <String, Object>{},
          'GET /api/v1/issues': {'issues': [{'key': 'a', 'host': 'web1'}]},
        };

    test('every request carries only the key and the account of its own instance', () async {
      final s = await two();
      s.unlockAll();
      final f = FakeServer()..answers.addAll(answers());
      await f.run(() async {
        final hub = InstanceHub(s, makeApi: TestApi.new);
        await Future.delayed(const Duration(milliseconds: 100));
        hub.dispose();
      });
      expect(f.seen.map((r) => r.url.host).toSet(), {'sentinel.example.org', 'work.example.org'});
      // The extension of a key carries that key and nothing else of the person.
      expect({for (final r in f.seen.where(renewsKey)) '${r.url.host} ${r.headers['X-API-Key']} ${r.headers['Authorization']}'},
          {'sentinel.example.org kh null', 'work.example.org kw null'});
      for (final r in f.seen.where((r) => !renewsKey(r))) {
        final home = r.url.host == 'sentinel.example.org';
        // Whose duty it is the server knows only from the person, so no key goes with that question.
        final person = r.url.path == '/api/duty';
        expect(r.headers['X-API-Key'], person ? null : home ? 'kh' : 'kw');
        expect(r.headers['X-Client-User'], home ? 'alice' : 'bob');
        expect(r.headers['X-Device-ID'], home ? 'MOB_home' : 'MOB_work');
        // With a key the password stays in the phone.
        final auth = r.headers['Authorization'];
        expect(auth == null ? null : utf8.decode(base64Decode(auth.split(' ')[1])), person ? (home ? 'alice:h~' : 'bob:w~') : null);
      }
    });

    test('a refused password of one does not stop the other', () async {
      final s = await two();
      await s.byId('home')!.setApiKey('');
      final f = FakeServer()..answers.addAll(answers());
      final home = TestApi(s.byId('home')!), other = TestApi(s.byId('work')!);
      f.answers['GET /api/agents/list'] = 401;
      await f.run(() async {
        await home.fetchAgents();
        await home.fetchAgents();
        expect(f.count('GET /api/agents/list'), 1);
        expect(ApiGate.isRefused(Uri.parse(work), other.headers), isFalse);
        f.answers['GET /api/agents/list'] = {'agents': [{'hostname': 'x'}]};
        expect(await other.fetchAgents(), hasLength(1));
      });
    });

    test('a certificate is accepted only from its own address', () async {
      await two();
      expect(CertTrust.matches('AA', 'sentinel.example.org', 443), isTrue);
      expect(CertTrust.matches('BB', 'sentinel.example.org', 443), isFalse);
      expect(CertTrust.matches('AA', 'sentinel.example.org', 8443), isFalse);
      expect(CertTrust.matches('AA', 'work.example.org', 443), isFalse);
      expect(CertTrust.matches('AA', 'other.example.org', 443), isFalse);
      expect(CertTrust.matches('', 'other.example.org', 443), isFalse);
    });

    test('a new address does not inherit the confirmed certificate', () async {
      final i = (await two()).byId('home')!;
      await i.saveSignIn('$server/', 'alice', 'n~');
      expect(i.certFingerprint, 'AA');
      await i.saveSignIn('https://new.example.org', 'alice', 'n~');
      expect(i.certFingerprint, '');
    });

    test('sign-out and removal touch nothing of the other one', () async {
      final s = await two();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('inst_home_cache_issues', '[]');
      await prefs.setString('inst_work_cache_issues', '[]');
      await s.removeInstance(s.byId('home')!);
      expect(s.instances.single.id, 'work');
      expect((await keystore.readAll()), {'inst_work_password': 'w~', 'inst_work_api_key': 'kw'});
      expect(prefs.getKeys().where((k) => k.startsWith('inst_')), {'inst_work_cache_issues'});
      expect(CertTrust.matches('AA', 'sentinel.example.org', 443), isFalse);
      expect(CertTrust.matches('BB', 'work.example.org', 443), isTrue);
    });

    test('a locked instance is not shown among the findings', () async {
      final s = await two();
      final f = FakeServer()..answers.addAll(answers());
      await f.run(() async {
        final hub = InstanceHub(s, makeApi: TestApi.new);
        expect(hub.visible, isEmpty);
        s.byId('work')!.setAuthenticated(true);
        expect(hub.visible.map((x) => x.apiService.storage.id), ['work']);
        expect(s.current!.id, 'work');
        s.unlockAll();
        expect(hub.visible, hasLength(2));
        await s.select('home', all: false);
        expect(hub.visible.map((x) => x.apiService.storage.id), ['home']);
        await Future.delayed(const Duration(milliseconds: 100));
        hub.dispose();
      });
    });

    test('the background keeps a connection only for the instance that wants it', () async {
      expect(backgroundInstances((await two()).instances).map((i) => i.id), ['work']);
    });

    test('new instances have different identifiers', () {
      expect({for (var i = 0; i < 50; i++) Instance.newId()}, hasLength(50));
    });
  });
}
