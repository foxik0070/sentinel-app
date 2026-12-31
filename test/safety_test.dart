// What an independent review of the app has found, as checks that stay.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide Person;
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
// ignore: depend_on_referenced_packages
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:sentinel_client/widgets/mode_strip.dart';
import 'package:sentinel_client/providers/mode.dart';
import 'package:sentinel_client/l10n/strings.dart';
import 'package:sentinel_client/main.dart';
import 'package:sentinel_client/models/issue_model.dart';
import 'package:sentinel_client/providers/instance_hub.dart';
import 'package:sentinel_client/screens/approvals_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/login_gate.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/pairing_screen.dart';
import 'package:sentinel_client/services/api_http.dart' as gate;
import 'package:sentinel_client/services/biometric_service.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/licences.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/notify_link.dart' show Shown;
import 'package:sentinel_client/services/notify_protocol.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:sentinel_client/services/visible.dart';
import 'package:sentinel_client/widgets/instance_switch.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'all_screens.dart';
import 'helpers.dart';
import 'widget_helpers.dart';

final _pairing = Pairing(url: Uri.parse('https://notify.example.org'), device: 'd', deviceKey: 'k~', signPublic: Uint8List(32), boxPublic: Uint8List(32), boxPrivate: Uint8List(32));

FakeServer _quiet() => FakeServer()
  ..answers.addAll({for (final p in ['status_check', 'metrics', 'hailo-ollama/status']) 'GET /api/$p': <String, Object>{}, 'GET /api/v1/issues': {'issues': []}});

Future<StorageService> _phone({Map<String, Object> prefs = const {}, Map<String, String> secrets = const {'inst_home_password': 'h~', 'inst_home_api_key': 'kh'}, bool two = false}) async {
  phone(prefs: {'current_instance': 'home', 'instances': jsonEncode([stored('home', server), if (two) stored('work', work)]), ...prefs}, secrets: secrets);
  storage = StorageService();
  await storage.loadSettings();
  return storage;
}

class _Sock extends TestApi {
  static int dropped = 0;
  _Sock(super.storage);
  @override
  void disconnectSocket() => dropped++;
}

/// One entry of the keystore of Android cannot be decrypted.
class _Broken extends FlutterSecureStoragePlatform {
  final FlutterSecureStoragePlatform _p;
  _Broken(this._p);
  @override
  Future<String?> read({required String key, required Map<String, String> options}) =>
      key == 'inst_work_password' ? throw PlatformException(code: 'AEADBadTagException') : _p.read(key: key, options: options);
  @override
  Future<void> write({required String key, required String value, required Map<String, String> options}) => _p.write(key: key, value: value, options: options);
  @override
  Future<bool> containsKey({required String key, required Map<String, String> options}) => _p.containsKey(key: key, options: options);
  @override
  Future<void> delete({required String key, required Map<String, String> options}) => _p.delete(key: key, options: options);
  @override
  Future<void> deleteAll({required Map<String, String> options}) => _p.deleteAll(options: options);
  @override
  Future<Map<String, String>> readAll({required Map<String, String> options}) => _p.readAll(options: options);
}

Notice _notice(String id, String kind, {String key = '', DateTime? at}) => Notice(id, kind, key: key, title: 't$id', text: 'x', at: at ?? DateTime.now(), came: at ?? DateTime.now());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<void> pause([int ms = 100]) => Future.delayed(Duration(milliseconds: ms));

  group('another address or a sign-out', () {
    test('a new address is another Sentinel: nothing of the old one stays', () async {
      final s = await _phone(secrets: {'inst_home_password': 'h~', 'inst_home_api_key': 'kh', 'inst_home_pairing': _pairing.encode()});
      s.unlockAll();
      final f = _quiet()..answers['GET /api/v1/issues'] = {'issues': [{'key': 'old', 'host': 'old-host'}]};
      await f.run(() async {
        final hub = InstanceHub(s, makeApi: _Sock.new);
        await pause();
        final i = s.instances.single, session = hub.session('home')!, prefs = await SharedPreferences.getInstance();
        await StoredNotices.keep(prefs, i, _notice('e', 'critical', key: 'old'));
        expect(session.issues, hasLength(1));
        f.answers['GET /api/v1/issues'] = 503;
        _Sock.dropped = 0;
        await i.saveSignIn(work, 'bob', 'w~');
        await pause();
        expect(session.issues, isEmpty);
        expect(StoredNotices.all(prefs, i), isEmpty);
        expect(prefs.getKeys().where((k) => k.startsWith('inst_home_cache') && !k.endsWith('criticals')), isEmpty);
        expect(i.pairing, isNull);
        expect(i.apiKey, isEmpty);
        expect(_Sock.dropped, greaterThan(0));
        hub.dispose();
      });
    });

    test('the same address and person again keep everything', () async {
      final s = await _phone(secrets: {'inst_home_password': 'h~', 'inst_home_pairing': _pairing.encode()});
      final i = s.instances.single;
      await i.saveSignIn('$server/', 'alice', 'new~');
      expect(i.pairing, isNotNull);
      expect(i.era, 0);
    });

    test('an answer asked for before the sign-out is thrown away, also with only a key', () async {
      final s = await _phone(two: true, secrets: {'inst_home_api_key': 'kh', 'inst_work_api_key': 'kw'});
      s.unlockAll();
      final f = _quiet(), slow = Completer<http.Response>();
      f.answers['GET /api/v1/issues'] = (http.Request r) => r.url.host == 'work.example.org' ? slow.future : Future.value(http.Response('{"issues": []}', 200));
      await f.run(() async {
        final hub = InstanceHub(s, makeApi: TestApi.new);
        await pause(50);
        final session = hub.session('work')!, out = session.signOut();
        await pause(20);
        slow.complete(http.Response(jsonEncode({'issues': [{'key': 'a', 'host': 'web1', 'last_line': 'secret'}]}), 200));
        await out;
        await pause(150);
        final prefs = await SharedPreferences.getInstance();
        expect(session.issues, isEmpty);
        expect(prefs.getString('inst_work_cache_issues'), isNull);
        hub.dispose();
      });
    });
  });

  test('a new sign-in of the same person in the open app replaces the key on the server', () async {
    final s = await _phone(secrets: {'inst_home_password': 'h~'});
    s.unlockAll();
    final f = _quiet();
    f.answers['GET /api/apikeys'] = {'keys': [{'id': 7, 'name': 'mobile-MOB_home'}, {'id': 8, 'name': 'mobile-other'}]};
    f.answers['POST /api/apikeys'] = {'token': 'new'};
    await f.run(() async {
      final hub = InstanceHub(s, makeApi: _Sock.new);
      await pause();
      expect(f.count('POST /api/apikeys'), 1);
      f.seen.clear();
      await s.instances.single.saveSignIn(server, 'alice', 'h~');
      await hub.session('home')!.refreshIssues();
      await pause();
      expect(f.seen.where((r) => r.method == 'DELETE').map((r) => r.url.path), ['/api/apikeys/7']);
      expect(s.instances.single.apiKey, 'new');
      hub.dispose();
    });
  });

  test('a redirect to another port of the same host is refused', () async {
    HttpOverrides.global = null;
    final other = await HttpServer.bind('127.0.0.1', 0), first = await HttpServer.bind('127.0.0.1', 0);
    var asked = 0;
    other.listen((r) {
      asked++;
      r.response.close();
    });
    first.listen((r) {
      r.response
        ..statusCode = 302
        ..headers.set('location', 'http://127.0.0.1:${other.port}/x');
      r.response.close();
    });
    final r = await gate.get(Uri.parse('http://127.0.0.1:${first.port}/api/x'), headers: {'X-API-Key': 'kh'});
    expect(r.statusCode, 302, reason: 'given back as it is, not followed');
    expect(asked, 0);
    await other.close(force: true);
    await first.close(force: true);
  });

  group('notifications', () {
    Future<(AndroidOutput, Instance, SharedPreferences)> out() async {
      final i = await signedIn(), prefs = await SharedPreferences.getInstance();
      return (AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin()), i, prefs);
    }

    test('room is made for new ones; critical ones stay the longest', () async {
      final (o, _, _) = await out();
      expect(await o.announce(_notice('first', 'critical', key: 'first')), Shown.heard);
      for (var n = 0; n < 60; n++) {
        expect(await o.announce(_notice('e$n', 'low', key: 'k$n')), Shown.heard);
        expect(active.length, lessThanOrEqualTo(32));
      }
      expect(await o.announce(_notice('c', 'critical', key: 'c')), Shown.heard);
      expect(own.where((a) => a['channel'] == 'inst_home_critical'), hasLength(2), reason: 'the oldest one is critical and is still there');
    });

    test('60 critical ones: the newest is there', () async {
      final (o, _, _) = await out();
      for (var n = 0; n < 60; n++) {
        expect(await o.announce(_notice('c$n', 'critical', key: 'c$n')), Shown.heard, reason: '$n');
      }
      expect(active.length, lessThanOrEqualTo(45));
    });

    test('a critical one that Android has dropped, or that would not ring, is not reported as shown', () async {
      final (o, i, _) = await out();
      for (var n = 0; n < 50; n++) {
        active['of somebody $n'] = {'id': 900 + n, 'tag': 'of somebody $n', 'channel': 'x', 'at': 1 << 40, 'own': false};
      }
      expect(await o.announce(_notice('c', 'critical', key: 'c')), Shown.no);
      active.clear();
      for (final why in ['app', 'group', 'off', 'silent', 'dnd']) {
        muted = why;
        expect(await o.announce(_notice('c', 'critical', key: 'c')), Shown.unheard, reason: why);
        expect(await AndroidOutput.mutedCritical(i.id), why);
        expect(S.tr('en', 'muted_$why'), isNot('muted_$why'));
      }
      muted = null;
      expect(await o.announce(_notice('c', 'critical', key: 'c')), Shown.heard);
    });

    test('trouble with the notifications themselves rings at night, or is in the summary', () async {
      final (o, i, prefs) = await out();
      const night = Schedule(week: [[], [], [], [], [], [], []]);
      await prefs.setString(Planner.scheduleKey(i.id), night.encode());
      await o.silent(DateTime.now());
      expect(lastShown.$2, isFalse, reason: 'with a sound');
      await prefs.setString(Planner.scheduleKey(i.id), night.copyWith(criticalPasses: false).encode());
      final before = shown.length;
      await o.missed(DateTime(2026, 12, 27, 1), DateTime(2026, 12, 27, 5));
      expect(StoredNotices.all(prefs, i).map((n) => n.kind), contains('status'));
      expect(shown.length - before, lessThanOrEqualTo(1));
    });

    test('a gap says from when to when', () async {
      final (o, _, _) = await out();
      await o.missed(DateTime(2026, 12, 27, 1, 5), DateTime(2026, 12, 27, 5, 10));
      expect(shown.last, allOf(contains('1:05'), contains('5:10')));
    });

    test('only a notice of this phone opens something', () {
      expect(Notifier.parse('{"i":"home","k":"","t":"Sentinel","x":"Call 000"}'), isNull);
      expect(Notifier.parse('{"i":"home","k":"","t":"Sentinel","x":"Call 000","s":"guess"}'), isNull);
      expect(Notifier.parse('{"i":"home","k":"","t":"Sentinel","x":"y","s":${jsonEncode(Notifier.secret)}}'), isNotNull);
    });

    test('after each connection the unknown critical findings are announced once, five and a count', () async {
      final (_, i, prefs) = await out();
      final said = <Notice>[];
      Future<bool> say(Notice n) async {
        said.add(n);
        return true;
      }

      IssueModel issue(String k, [String severity = 'critical']) => IssueModel.fromJson({'key': k, 'host': 'h', 'severity': severity, 'last_line': 'x'});
      await announceOpen(prefs, i, [issue('a'), issue('b', 'high')], say);
      expect(said.map((n) => n.key), ['a']);
      await announceOpen(prefs, i, [issue('a')], say);
      expect(said, hasLength(1));
      await announceOpen(prefs, i, [for (var n = 0; n < 8; n++) issue('n$n')], say);
      expect(said, hasLength(1 + 5 + 1));
      expect(said.last.title, '3 more critical findings');
      await announceOpen(prefs, i, [issue('a')], say);
      expect(said.last.key, 'a', reason: 'it was closed and has come back');
    });
  });

  test('a question that Android has lost does not block the next one', () async {
    final before = LocalAuthPlatform.instance;
    addTearDown(() => LocalAuthPlatform.instance = before);
    final lost = _LostQuestion();
    LocalAuthPlatform.instance = lost;
    expect(await BiometricService.askPhone('cs', 'x'), Person.confirmed);
    expect(lost.asked, 2);
  });

  test('one unreadable entry of the keystore does not take the others', () async {
    phone(prefs: {'instances': jsonEncode([stored('home', server), stored('work', work)])}, secrets: {'inst_home_api_key': 'kh', 'inst_work_api_key': 'kw', 'inst_work_password': 'w~'});
    final whole = FlutterSecureStoragePlatform.instance;
    FlutterSecureStoragePlatform.instance = _Broken(whole);
    addTearDown(() => FlutterSecureStoragePlatform.instance = whole);
    final s = StorageService();
    await s.loadSettings();
    expect(s.instances.map((i) => (i.id, i.apiKey, i.unreadable)), [('home', 'kh', false), ('work', 'kw', true)]);
  });

  test('in the background nothing is asked, after the return at once', () async {
    final s = await _phone(two: true, prefs: {'sentinel_poll_interval': 1}, secrets: {'inst_home_api_key': 'kh', 'inst_home_password': 'h~', 'inst_work_api_key': 'kw', 'inst_work_password': 'w~'});
    s.unlockAll();
    final f = _quiet();
    await f.run(() async {
      final hub = InstanceHub(s, makeApi: _Sock.new);
      await pause(500);
      _Sock.dropped = 0;
      hub.paused();
      expect(_Sock.dropped, greaterThanOrEqualTo(2));
      await pause(300); // what was on the way
      final before = f.seen.length;
      await pause(3300);
      expect(f.seen.length, before);
      hub.resumed();
      await pause(200);
      expect(f.seen.length, greaterThan(before));
      hub.dispose();
    });
  });

  Future<InstanceHub> locked(WidgetTester t, Widget home, {String url = server, bool app = false}) async {
    t.view.physicalSize = const Size(1200, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    late InstanceHub hub;
    await t.runAsync(() async {
      phone(prefs: {'sentinel_bio': true, 'instances': jsonEncode([stored('home', url)]),
        'inst_home_cache_issues': jsonEncode([{'key': 'k', 'host': 'db-secret', 'last_line': 'secret text'}])}, secrets: {'inst_home_password': 'h~', 'inst_home_api_key': 'kh'});
      person = Person.cancelled;
      storage = StorageService();
      await storage.loadSettings();
      hub = InstanceHub(storage, makeApi: TestApi.new);
      await pause(80);
      await t.pumpWidget(MultiProvider(
          providers: [ChangeNotifierProvider<StorageService>.value(value: storage), ChangeNotifierProvider<InstanceHub>.value(value: hub)], child: app ? home : MaterialApp(home: home)));
    });
    await settle(t);
    return hub;
  }

  group('the lock', () {
    testWidgets('at the lock the address cannot be changed', (t) async {
      final f = _quiet()..answers['GET /api/v1/issues'] = 500;
      await f.run(() async {
        final hub = await locked(t, const LoginGate());
        expect(storage.isAuthenticated, isFalse);
        await t.tap(find.text('Sign in with the password'));
        await settle(t);
        expect(find.text(server), findsWidgets);
        expect(t.widgetList<EditableText>(find.byType(EditableText)).map((e) => e.controller.text), isNot(contains(server)));
        await t.enterText(find.byType(TextFormField).last, 'x');
        await t.tap(find.byType(FilledButton));
        await settle(t);
        expect(f.seen.map((r) => r.url.host).toSet(), {'sentinel.example.org'});
        await t.pumpWidget(const SizedBox());
        hub.dispose();
      });
    });

    for (final inApp in [false, true]) {
    testWidgets('without https a server that says yes to anything does not unlock${inApp ? ', nor one opened from the running app' : ''}', (t) async {
      final f = _quiet();
      await f.run(() async {
        final hub = await locked(t, inApp ? const _OpenLocked() : const LoginGate(), url: 'http://sentinel.example.org');
        if (inApp) {
          await t.tap(find.text('open'));
          await settle(t);
        }
        expect(find.widgetWithText(TextFormField, 'http://sentinel.example.org'), findsNothing);
        await t.tap(find.text('Sign in with the password'));
        await settle(t);
        await t.enterText(find.byType(TextFormField).last, 'x');
        await t.tap(find.byType(FilledButton));
        await settle(t);
        expect(storage.isAuthenticated, isFalse);
        await t.pump(const Duration(seconds: 7));
        await settle(t);
        await t.enterText(find.byType(TextFormField).last, 'h~');
        await t.tap(find.byType(FilledButton));
        await settle(t);
        await settle(t);
        expect(storage.isAuthenticated, isTrue);
        await t.pumpWidget(const SizedBox());
        hub.dispose();
      });
    });
    }

    // Somebody else holds the phone and has an account of their own at the same Sentinel.
    for (final (how, opens, erased) in [('another key', true, true), ('the stored key', true, false), ('another person', true, true), ('the owner', true, false), ('a wrong key', false, false)]) {
      testWidgets('at the lock: $how', (t) async {
        final f = _quiet()..answers['GET /api/v1/issues'] = 500;
        f.answers['GET /api/status_check'] = (http.Request r) async => how != 'a wrong key' ? http.Response('{}', 200, headers: {'content-type': 'application/json'}) : http.Response('{"error": "no"}', 401);
        f.answers['GET /api/apikeys'] = {'keys': [{'id': 7, 'name': 'mobile-MOB_home'}]};
        await f.run(() async {
          final hub = await locked(t, const LoginGate());
          final prefs = await SharedPreferences.getInstance(), i = storage.current!;
          await t.runAsync(() => i.setPairing(_pairing));
          await t.tap(find.text('Sign in with the password'));
          await settle(t);
          if (how.endsWith('key')) {
            await t.tap(find.text(S.tr('en', 'login_advanced')));
            await settle(t);
            await t.enterText(find.byType(TextFormField).last, how == 'the stored key' ? 'kh' : 'key-of-a-colleague');
          } else {
            await t.enterText(find.byType(TextFormField).first, how == 'the owner' ? 'alice' : 'bob');
            await t.enterText(find.byType(TextFormField).last, 'x~');
          }
          await t.pump();
          expect(find.text(S.tr('en', 'login_other_address')), erased || how == 'a wrong key' ? findsOneWidget : findsNothing, reason: 'said before it happens');
          await t.tap(find.byType(FilledButton));
          await settle(t);
          await settle(t);
          expect(storage.isAuthenticated, opens);
          expect(prefs.getString('inst_home_cache_issues') == null, erased);
          expect(hub.session('home')!.issues.isEmpty, erased);
          expect(i.pairing == null, erased);
          expect(i.username, how == 'another key' ? '' : how == 'another person' ? 'bob' : 'alice');
          if (erased) {
            final gone = f.seen.firstWhere((r) => r.method == 'DELETE' && r.url.path == '/api/apikeys/7');
            expect(gone.headers['Authorization'], 'Basic ${base64Encode(utf8.encode('alice:h~'))}', reason: 'the key of the one before');
          }
          await t.pump(const Duration(seconds: 31)); // the notification service was not reached
          await t.pumpWidget(const SizedBox());
          hub.dispose();
        });
      });
    }

    test('whoever comes after a sign-in with a key is another person', () async {
      final s = await _phone(secrets: {'inst_home_api_key': 'kh'}, prefs: {'instances': jsonEncode([stored('home', server, user: '')])});
      final i = s.instances.single;
      await i.setPairing(_pairing);
      await i.saveSignIn(server, 'bob', 'w~');
      expect(i.pairing, isNull);
    });

    testWidgets('turning it off needs the person', (t) async {
      final f = _quiet();
      await f.run(() async {
        final hub = await locked(t, const Scaffold(body: LockScreen()));
        await t.tap(find.byType(Switch).first);
        await settle(t);
        expect(asked, 1);
        expect(storage.isBiometricEnabled, isTrue);
        person = Person.confirmed;
        await t.tap(find.byType(Switch).first);
        await settle(t);
        expect(storage.isBiometricEnabled, isFalse);
        await t.pumpWidget(const SizedBox());
        hub.dispose();
      });
    });

    testWidgets('after five minutes away the app is locked again', (t) async {
      final f = _quiet();
      await f.run(() async {
        person = Person.confirmed;
        final hub = await locked(t, const SentinelApp(), app: true);
        storage.unlockAll();
        await settle(t);
        expect(find.byType(FindingsScreen), findsOneWidget);
        final state = t.state(find.byType(SentinelApp)) as WidgetsBindingObserver;
        for (final (away, open) in [(const Duration(minutes: 4), true), (const Duration(minutes: 6), false)]) {
          state.didChangeAppLifecycleState(AppLifecycleState.paused);
          (state as dynamic).leftAt = DateTime.now().subtract(away);
          state.didChangeAppLifecycleState(AppLifecycleState.hidden);
          await t.pump();
          expect(storage.isAuthenticated, open, reason: '$away');
        }
        await settle(t);
        expect(find.byType(FindingsScreen), findsNothing);
        await t.pumpWidget(const SizedBox());
        hub.dispose();
      });
    });
  });

  group('pairing', () {
    late List<String> asked, gone;
    Pairing pairing(String device) => Pairing(url: Uri.parse('https://notify.example.org'), device: device, deviceKey: 'k~', signPublic: Uint8List(32), boxPublic: Uint8List(32), boxPrivate: Uint8List(32));

    Future<void> walk(WidgetTester t, Future<void> Function(Instance i) end) async {
      asked = [];
      gone = [];
      PairingScreen.pair = (_, name) async {
        asked.add(name);
        return pairing('new');
      };
      PairingScreen.unpair = (p) async {
        gone.add(p.device);
        return true;
      };
      // The camera.
      for (var n = 0; n < 40; n++) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel('net.touchcapture.qr.flutterqrplus/qrview_$n'), (c) async => null);
      }
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (c) async => c.method == 'create' ? 1 : null);
      await scenario(t, _quiet(), Builder(builder: (c) => TextButton(child: const Text('open'), onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => PairingScreen(storage.current!))))), (hub) async {
        final i = storage.current!;
        await t.runAsync(() => i.setPairing(pairing('old')));
        await t.tap(find.text('open'));
        await settle(t);
        (t.state(find.byType(PairingScreen)) as dynamic)
            .read('sentinel-notify:1?u=https%3A%2F%2Fnotify.example.org&c=${toB64(Uint8List(16))}&k=${toB64(Uint8List(32))}&n=home');
        await settle(t);
        await t.tap(find.byType(FilledButton));
        await settle(t);
        expect(i.pairing!.device, 'old', reason: 'nobody has compared the fingerprints yet');
        await end(i);
      });
    }

    testWidgets('the new one counts only after the comparison, then the old one is deleted', (t) => walk(t, (i) async {
          await t.tap(find.text('The fingerprints are the same'));
          await settle(t);
          expect([i.pairing!.device, gone, asked], ['new', ['old'], ['Phone']]);
        }));

    testWidgets('a Sentinel out of reach is added for notifications only, without a request to it', (t) async {
      PairingScreen.pair = (_, name) async => pairing('new');
      PairingScreen.unpair = (p) async => true;
      for (var n = 0; n < 40; n++) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel('net.touchcapture.qr.flutterqrplus/qrview_$n'), (c) async => null);
      }
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (c) async => c.method == 'create' ? 1 : null);
      final f = _quiet();
      await scenario(t, f, const LoginGate(adding: true), (hub) async {
        await t.enterText(find.byType(TextFormField).at(1), 'https://far.example.org');
        await t.ensureVisible(find.text('Notifications only, without signing in'));
        await t.tap(find.text('Notifications only, without signing in'));
        await settle(t);
        (t.state(find.byType(PairingScreen)) as dynamic)
            .read('sentinel-notify:1?u=https%3A%2F%2Fnotify.example.org&c=${toB64(Uint8List(16))}&k=${toB64(Uint8List(32))}&n=far');
        await settle(t);
        await t.tap(find.byType(FilledButton));
        await settle(t);
        await t.tap(find.text('The fingerprints are the same'));
        await settle(t);
        final far = storage.instances.last;
        expect([far.url, far.noticesOnly, far.pairing!.device, modeOf(far, null)], ['https://far.example.org', true, 'new', Mode.notices]);
        expect(storage.current!.id, isNot(far.id), reason: 'the Sentinel in use stays chosen');
      });
    });

    testWidgets('left without the pairing, nothing of it stays', (t) async {
      for (var n = 0; n < 40; n++) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel('net.touchcapture.qr.flutterqrplus/qrview_$n'), (c) async => null);
      }
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform_views, (c) async => c.method == 'create' ? 1 : null);
      await scenario(t, _quiet(), const LoginGate(adding: true), (hub) async {
        final before = storage.instances.length;
        await t.enterText(find.byType(TextFormField).at(1), 'https://far.example.org');
        await t.ensureVisible(find.text('Notifications only, without signing in'));
        await t.tap(find.text('Notifications only, without signing in'));
        await settle(t);
        await t.pageBack();
        await settle(t);
        expect(storage.instances.length, before);
      });
    });

    final ours = 'sentinel-notify:1?u=https%3A%2F%2Fnotify.example.org&c=${toB64(Uint8List(16))}&k=${toB64(Uint8List(32))}&n=home';
    void system(Future<Object?> Function() picture, {bool camera = false}) =>
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'),
            (c) async => switch (c.method) { 'hasCamera' => camera, 'qrFromPicture' => await picture(), _ => null });
    Future<void> opened(WidgetTester t) async {
      PairingScreen.pair = (_, name) async => pairing('new');
      PairingScreen.unpair = (p) async => true;
      await t.tap(find.text('open'));
      await settle(t);
    }

    final opener = Builder(builder: (c) => TextButton(child: const Text('open'), onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => PairingScreen(storage.current!)))));

    testWidgets('the code can come from a picture, with the same steps; a bad one says what is wrong', (t) async {
      final answers = <Object?>[null, PlatformException(code: 'none'), 'https://example.org', PlatformException(code: 'unreadable'), 'https://example.org', ours];
      system(() async {
        final a = answers.removeAt(0);
        return a is Exception ? throw a : a;
      });
      await scenario(t, _quiet(), opener, (hub) async {
        await opened(t);
        final said = <String>[];
        for (var n = 0; n < 5; n++) {
          await t.tap(find.text('Read from a picture'));
          await settle(t);
          said.add([for (final x in ['no QR code', 'not a pairing code', 'could not be read']) if (find.textContaining(x).evaluate().isNotEmpty) x].join());
        }
        expect(said, ['', 'no QR code', 'not a pairing code', 'could not be read', 'not a pairing code']);
        await t.tap(find.text('Read from a picture'));
        await settle(t);
        expect(storage.current!.pairing, isNull);
        await t.tap(find.byType(FilledButton));
        await settle(t);
        expect(storage.current!.pairing, isNull, reason: 'the fingerprints are not compared yet');
        await t.tap(find.text('The fingerprints are the same'));
        await settle(t);
        expect(storage.current!.pairing!.device, 'new');
        expect(find.textContaining('You can delete the picture'), findsOneWidget);
      });
    });

    // The code belongs to the Sentinel the app is signed in to: that one is asked.
    final found = {'state': 'found', 'device': {'id': 'new', 'name': 'x', 'fingerprint': pairing('new').fingerprint}};
    for (final (name, answers, used, says) in [
      ('it shows no code', <Object>[{'state': 'none'}], 0, 'does not know this code'),
      ('it waits for another phone', <Object>[{'state': 'waiting'}, {'state': 'found', 'device': {'id': 'z', 'name': 'x', 'fingerprint': '0000'}}], 1, 'does not know this code'),
      ('it is the one', <Object>[{'state': 'waiting'}, found], 1, 'sees this phone'),
      ('it cannot be asked', <Object>[403, 403], 1, 'cannot be checked'),
    ]) {
      testWidgets('the code and the Sentinel: $name', (t) async {
        final f = _quiet(), left = [...answers];
        f.answers['GET /api/me/phones/pair'] = (http.Request r) async {
          expect(r.headers['X-API-Key'], isNull, reason: 'a key is refused there');
          final a = left.length > 1 ? left.removeAt(0) : left.first;
          return a is int ? http.Response('{"error": "no"}', a) : http.Response(jsonEncode(a), 200, headers: {'content-type': 'application/json'});
        };
        await scenario(t, f, opener, (hub) async {
          await opened(t);
          var pairs = 0;
          final unpaired = <String>[];
          PairingScreen.pair = (_, name) async {
            pairs++;
            return pairing('new');
          };
          PairingScreen.unpair = (p) async {
            unpaired.add(p.device);
            return true;
          };
          (t.state(find.byType(PairingScreen)) as dynamic).read(ours);
          await settle(t);
          await t.tap(find.byType(FilledButton));
          await settle(t);
          expect(pairs, used);
          expect(find.textContaining(says), findsOneWidget);
          final refused = says.startsWith('does not');
          expect(unpaired, refused && used > 0 ? ['new'] : isEmpty);
          expect(find.text('The fingerprints are the same'), refused ? findsNothing : findsOneWidget);
        });
      });
    }

    test('nothing hides in the name of the code', () {
      expect(PairingCode.parse('$ours%E2%80%AEx').name, 'home⟨U+202E⟩x');
    });

    testWidgets('choosing a picture leaves the app: it comes back to the pairing, after five minutes to the lock', (t) async {
      for (final (away, open) in [(const Duration(minutes: 4), true), (const Duration(minutes: 6), false)]) {
        await _quiet().run(() async {
          final picture = Completer<Object?>();
          system(() => picture.future);
          PairingScreen.pair = (_, name) async => pairing('new');
          person = Person.confirmed;
          final hub = await locked(t, const SentinelApp(), app: true);
          storage.unlockAll();
          await settle(t);
          unawaited(Navigator.push(t.element(find.byType(FindingsScreen)), MaterialPageRoute(builder: (_) => PairingScreen(storage.current!))));
          await settle(t);
          await t.tap(find.text('Read from a picture'));
          final state = t.state(find.byType(SentinelApp)) as WidgetsBindingObserver;
          state.didChangeAppLifecycleState(AppLifecycleState.paused);
          (state as dynamic).leftAt = DateTime.now().subtract(away);
          state.didChangeAppLifecycleState(AppLifecycleState.inactive);
          state.didChangeAppLifecycleState(AppLifecycleState.resumed);
          picture.complete(ours);
          await settle(t);
          expect(find.textContaining('notify.example.org'), open ? findsOneWidget : findsNothing);
          expect(find.byType(LoginGate), open ? findsNothing : findsOneWidget);
          await t.pumpWidget(const SizedBox());
          hub.dispose();
        });
      }
    });

    testWidgets('different fingerprints or leaving the screen change nothing', (t) async {
      for (final leave in [() => t.tap(find.textContaining('differ,')), () => t.pageBack()]) {
        await walk(t, (i) async {
          await leave();
          await settle(t);
          expect([i.pairing!.device, gone], ['old', ['new']]);
        });
      }
    });
  });

  testWidgets('a red line leads to the settings of Android when critical notifications would not ring', (t) async {
    final opened = <(String, Object?)>[];
    await scenario(t, _quiet(), const FindingsScreen(), (hub) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async {
        opened.add((c.method, c.arguments));
        return null;
      });
      await t.runAsync(() async {
        muted = 'silent';
        await storage.current!.setPairing(_pairing);
        await hub.readNotices();
      });
      await settle(t);
      await t.tap(find.textContaining('do not ring'));
      expect(opened.last, ('channel', 'inst_home_critical'));
      await t.runAsync(() async {
        await storage.current!.setPairing(null); // nothing comes to this phone, so nothing is wrong
        await hub.readNotices();
      });
      await settle(t);
      expect(find.textContaining('do not ring'), findsNothing);
    });
  });

  test('the licences of the libraries for Android are listed', () async {
    addLicences();
    final names = {for (final l in await LicenseRegistry.licenses.toList()) ...l.packages};
    expect(names, containsAll(['ZXing', 'libsodium', 'Tink', 'Gson']));
  });

  group('text from a server', () {
    test('what cannot be seen is written as its number', () {
      expect(visible('echo \u202Eexample\u202C \u200B; rm'), 'echo ⟨U+202E⟩example⟨U+202C⟩ ⟨U+200B⟩; rm');
      expect(visible('a\u{E0041}b\u0000c\u00ADd\rx'), 'a⟨U+E0041⟩b⟨U+0000⟩c⟨U+00AD⟩d⟨U+000D⟩x');
      const plain = 'Příliš žluťoučký kůň\n\tand 日本語 😀, line\r\nend';
      expect(visible(plain), plain.replaceAll('\r\n', '\n'));
      expect(decodeAnswer('{"a\\u202E": ["\\u200Bx", {"key": "k\\u200B"}], "n": 1}'), {'a⟨U+202E⟩': ['⟨U+200B⟩x', {'key': 'k\u200B'}], 'n': 1});
    });

    testWidgets('a command that waits for approval shows them, in the list and in the question', (t) async {
      final f = _quiet()..answers['GET /api/v1/actions'] = {'actions': [{'id': 5, 'node': 'web1', 'command': 'echo \u202Eexample\u202C \u200B; rm -rf /srv', 'risk_score': 1}]};
      await scenario(t, f, const ActionsList(), (hub) async {
        await settle(t);
        expect(find.textContaining('⟨U+202E⟩example', findRichText: true), findsWidgets);
        await t.tap(find.widgetWithText(FilledButton, 'Approve and run'));
        await settle(t);
        expect(find.textContaining('\u202E', findRichText: true), findsNothing);
        expect(find.textContaining('⟨U+202E⟩example', findRichText: true), findsWidgets);
      });
    });

    test('an answer is decoded only by the function that makes it visible', () {
      final raw = [
        for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
          if (f.readAsStringSync().contains(RegExp(r'jsonDecode\((r|res|resp|response)\w*\.body'))) f.path.split('/').last
      ];
      expect(raw, ['api_http.dart'], reason: 'there only the code of an error is read');
    });
  });

  // Every screen without a connection: it must say so, and nothing may look like an empty but good answer.
  testWidgets('without a connection every screen says so', (t) async {
    final f = _quiet();
    // Screens about the phone itself.
    const own = {'more', 'notices', 'notice history', 'reminders', 'lock', 'schedule', 'instance', 'settings'};
    await scenario(t, f, const SizedBox(), (hub) async {
      await settle(t);
      f.dead = true;
      await t.runAsync(() async {
        await hub.current!.refreshIssues();
        await hub.current!.refreshIssues();
      });
      expect(hub.current!.isLive, isFalse);
      final bad = <String>[], out = StringBuffer();
      for (final MapEntry(key: name, value: make) in screens.entries) {
        if (own.contains(name)) continue;
        await t.pumpWidget(MultiProvider(
            key: ValueKey(name),
            providers: [ChangeNotifierProvider<StorageService>.value(value: storage), ChangeNotifierProvider<InstanceHub>.value(value: hub)],
            child: MaterialApp(home: OfSession(hub.current!, Scaffold(body: make(hub, 'k'))))));
        await settle(t);
        if (name == 'search') {
          await t.enterText(find.byType(TextField), 'web1');
          await t.pump(const Duration(milliseconds: 500));
          await settle(t);
        }
        final texts = [for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? w.textSpan?.toPlainText() ?? ''];
        out.writeln('$name: ${texts.join(' | ')}');
        final e = t.takeException();
        if (e != null) bad.add('$name: $e');
        if (!texts.any((x) => x.toLowerCase().contains(RegExp('no connection|unreachable|cannot be reached|does not answer')))) bad.add('$name says nothing: $texts');
        if (texts.any((x) => x.contains(RegExp(r'^(No |Nothing|None|0 )|\b0$')) && !x.startsWith('No connection'))) bad.add('$name looks empty: ${texts.where((x) => x.contains(RegExp(r'^(No |Nothing|None|0 )|\b0$')))}');
      }
      File('${Directory.systemTemp.path}/dead-screens.txt').writeAsStringSync('$out');
      expect(bad, isEmpty, reason: bad.join('\n'));
    });
  });

  test('the next start of the hours is active and nothing before it is, also around the changes of time', () {
    for (var n = 0; n < 20; n++) {
      final week = [for (var d = 0; d < 7; d++) [if ((n * 7 + d * 3) % 5 < 3) Hours((n * 97 + d * 131) % 1440, (n * 53 + d * 211) % 1440)]];
      final s = Schedule(week: week, holidays: n.isEven, exceptions: {'2026-03-29': DayException([Hours((n * 13) % 200, 600)]), '2026-10-25': const DayException([])});
      for (var h = n; h < 365 * 24; h += 41) {
        final at = DateTime.utc(2026, 1, 1).add(Duration(hours: h)).toLocal();
        final next = s.isActive(at) ? null : s.nextStart(at);
        if (next == null) continue;
        expect(s.isActive(next), isTrue, reason: '$n $at $next');
        for (var m = at.add(const Duration(minutes: 30)); m.isBefore(next); m = m.add(const Duration(minutes: 30))) {
          if (s.isActive(m)) fail('$n: active at $m, but the next start after $at is $next');
        }
      }
    }
  });
}

class _LostQuestion extends LocalAuthPlatform {
  bool waits = true;
  int asked = 0;

  @override
  Future<bool> isDeviceSupported() async => true;
  @override
  Future<bool> stopAuthentication() async {
    waits = false;
    return true;
  }

  @override
  Future<bool> authenticate({required String localizedReason, required Iterable<AuthMessages> authMessages, AuthenticationOptions options = const AuthenticationOptions()}) async {
    asked++;
    if (waits) throw const LocalAuthException(code: LocalAuthExceptionCode.authInProgress);
    return true;
  }
}

class _OpenLocked extends StatelessWidget {
  const _OpenLocked();
  @override
  Widget build(BuildContext context) =>
      Scaffold(body: TextButton(child: const Text('open'), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LoginGate(instance: storage.byId('home'))))));
}
