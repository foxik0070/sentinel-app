// The background service: what must be true while the phone sleeps, when Android refuses something, and when critical
// notifications make no sound.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:background/background.dart';
import 'package:crypto/crypto.dart' show sha1;
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide Person;
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/models/issue_model.dart';
import 'package:sentinel_client/services/background_service.dart';
import 'package:sentinel_client/services/direct_link.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/notify_link.dart';
import 'package:sentinel_client/services/notify_protocol.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium.dart';

import 'helpers.dart';
import 'notify_test.dart' show Out;

class _Paired extends Instance {
  final Pairing _p;
  _Paired(this._p) : super(id: 'x', url: server);
  @override
  Pairing get pairing => _p;
}

Notice _crit(String event, {String key = 'k', DateTime? came}) =>
    Notice(event, 'critical', key: key, title: 'web1', text: 'x', at: DateTime.now(), came: came ?? DateTime.now());

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final v = jsonDecode(File('test/data/notify_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  late Sodium sodium;
  final log = <String>[], told = <String>{};
  List<String>? overdue;
  void message(String name) => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
      'sentinel/background', const StandardMethodCodec().encodeMethodCall(MethodCall('message', {'name': name, 'data': null})), (_) {});

  setUpAll(() async => sodium = await SodiumInit.init(() => DynamicLibrary.open('libsodium.so.23')));
  setUp(() {
    HttpOverrides.global = null;
    log.clear();
    told.clear();
    overdue = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/background'), (c) async {
      log.add(c.method == 'say' ? 'say ${c.arguments}' : c.method);
      return switch (c.method) { 'first' => told.add('${c.arguments}'), 'overdue' => overdue, _ => null };
    });
  });

  NotifyLink link(Out out, int port, Duration delay) => NotifyLink(
      _Paired(Pairing(url: Uri.parse('http://127.0.0.1:$port'), device: v['device'] as String, deviceKey: 'k~1',
          signPublic: fromB64(v['sign_public']), boxPublic: fromB64(v['box_public']), boxPrivate: fromB64(v['box_private']))),
      NotifyState(v['device'] as String), sodium, out, () {}, now: () => v['cases'][0]['now'] as int, delay: (_) => delay);
  Future<void> later(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  group('the quarter-hour check', () {
    test('keeps the phone awake until the new connection is made', () async {
      var refuse = true;
      final s = await HttpServer.bind('127.0.0.1', 0);
      s.listen((r) async {
        if (refuse) {
          r.response.statusCode = 503;
          await r.response.close();
        } else {
          await later(500); // a slow mobile network
          (await WebSocketTransformer.upgrade(r)).listen((_) {});
          log.add('connected');
        }
      });
      final l = link(Out(), s.port, const Duration(hours: 1))..connect();
      await later(300);
      expect(l.state, 'bg_offline');
      refuse = false;
      log.clear();
      await Background.awake(l.check);
      expect(l.state, 'bg_listening');
      expect(log.indexOf('connected'), lessThan(log.lastIndexOf('release')));
      expect(log.indexOf('release'), log.lastIndexOf('release'), reason: 'not even for a moment');
      l.close();
      await s.close(force: true);
    });

    test('a line that died is made again at once, not by a timer that sleeps with the phone; a taken place is left alone', () async {
      var lines = 0, answer = false;
      final s = await ServerSocket.bind('127.0.0.1', 0);
      s.listen((c) {
        lines++;
        c.listen((d) {
          final k = RegExp('sec-websocket-key: (.*)\r\n', caseSensitive: false).firstMatch(latin1.decode(d));
          if (k == null) return; // the pings of a line that died
          final a = base64.encode(sha1.convert(utf8.encode('${k[1]!.trim()}258EAFA5-E914-47DA-95CA-C5AB0DC85B11')).bytes);
          c.write('HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: $a\r\n\r\n');
          if (answer) c.add([0x88, 2, 0x0f, 0xa0]); // closed with 4000: another phone took the place
        }, onError: (_) {});
      });
      final l = link(Out(), s.port, const Duration(hours: 1))..connect();
      await later(300);
      expect(l.state, 'bg_listening');
      answer = true;
      await Background.awake(l.check);
      expect(lines, 2);
      await later(100);
      expect(l.state, 'nt_replaced');
      await l.check();
      expect(lines, 2, reason: 'five minutes of peace');
      l.close();
      await s.close();
    }, timeout: const Timeout(Duration(seconds: 40)));

    test('the direct connection: the open findings are read after every connection, and before the phone may sleep', () async {
      WebSocket? line;
      final s = await HttpServer.bind('127.0.0.1', 0);
      s.listen((r) async {
        final ws = line = await WebSocketTransformer.upgrade(r);
        ws.add('0{"sid":"a","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":100000}');
        ws.listen((d) {
          if ('$d'.startsWith('40')) ws.add('40{"sid":"b"}');
        });
      });
      final i = await signedIn(apiKey: 'k~');
      await i.saveSignIn('http://127.0.0.1:${s.port}', 'alice', 'pw~', apiKey: 'k~');
      var read = 0;
      final l = DirectLink(i, FlutterLocalNotificationsPlugin(), () => 1, () {}, (_) async {}, () async {
        await later(300);
        read++;
        log.add('read');
      })..connect();
      Future<void> until(bool Function() done) async {
        for (var n = 0; n < 400 && !done(); n++) {
          await later(20);
        }
        expect(done(), isTrue);
      }

      await until(() => read == 1);
      expect(l.state, 'bg_listening');
      await line!.close(); // the library connects again by itself
      await until(() => read == 2);
      await line!.close();
      await until(() => l.state == 'bg_offline');
      log.clear();
      await Background.awake(l.check);
      expect(read, 3);
      expect(log.indexOf('read'), lessThan(log.indexOf('release')));
      l.close();
      await s.close(force: true);
    });
  });

  group('a critical one without a sound', () {
    test('is shown once and confirmed when the person has opened it', () async {
      final got = <Object?>[];
      var lines = 0;
      final s = await HttpServer.bind('127.0.0.1', 0);
      s.listen((r) async {
        final ws = await WebSocketTransformer.upgrade(r);
        lines++;
        ws.listen((d) => got.add(jsonDecode('$d')));
        final c = v['cases'][0];
        ws.add(jsonEncode({'t': 'msg', 'head': c['head'], 'box': c['box']})); // waits until it is confirmed
      });
      final out = Out()..ring = false;
      final l = link(out, s.port, const Duration(milliseconds: 5))..connect();
      await later(300);
      for (var n = 0; n < 3; n++) {
        l.wake(); // the app was opened
        await later(50);
      }
      expect((lines, out.messages.length, got.length), (1, 1, 0));
      final kept = NotifyState.decode(l.memory.encode(), l.memory.device);
      expect(kept.unheard, l.memory.unheard, reason: 'known after a restart too');
      out.opened = true;
      l.ping();
      await later(100);
      expect(got, [{'t': 'ack', 'id': l.memory.seen.keys.single}]);
      l.ping();
      await later(50);
      expect((out.messages.length, got.length), (1, 1));
      l.close();
      await s.close(force: true);
    });

    // The state is kept by the link, so all of these go through it and the notifications of Android.
    const quiet = Schedule(week: Schedule.never, criticalPasses: false);
    NotifyMessage msg(String id, {String? event, String key = 'k', String what = '', int iat = 1800000000}) => NotifyMessage.fromJson({
          'id': id, 'event': event ?? id, 'iat': iat, 'exp': iat + 3600,
          'content': {'kind': what.isEmpty ? 'finding' : 'digest', 'what': what, 'severity': 'critical', 'title': 'web1', 'text': 'x', 'key': key},
        });
    late SharedPreferences prefs;
    late Instance i;
    late AndroidOutput o;
    Future<void> phoneWith(Schedule s) async {
      i = await signedIn();
      prefs = await SharedPreferences.getInstance();
      await prefs.setString(Planner.scheduleKey(i.id), s.encode());
      o = AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin(), () {});
      muted = 'dnd';
    }

    for (final (what, m) in [('a finding', msg('1')), ('one without a key', msg('2', key: '')), ('the start of the duty', msg('3', key: '', what: 'duty_start'))]) {
      test('rings once when the sound is back: $what', () async {
        await phoneWith(const Schedule());
        final came = DateTime.now();
        expect(await o.show(m), Shown.unheard);
        for (var n = 0; n < 60; n++) {
          await o.announce(Notice('l$n', 'low', key: 'l$n', title: 't', text: 'x', at: came, came: came));
        }
        final before = shown.length;
        expect(await o.settled(m, came), isFalse);
        expect(shown, hasLength(before));
        muted = null;
        await prefs.setString(Planner.scheduleKey(i.id), quiet.encode());
        expect(await o.settled(m, came), isFalse, reason: 'it waits for the end of the quiet hours');
        await prefs.setString(Planner.scheduleKey(i.id), const Schedule().encode());
        expect(await o.settled(m, came), isTrue);
        expect((shown.length, lastShown), (before + 1, ('inst_home_critical', false)));
      });

      test('one that was opened is not told again: $what', () async {
        await phoneWith(const Schedule());
        final came = DateTime.now();
        expect(await o.show(m), Shown.unheard);
        await (m.key.isEmpty ? StoredNotices.open(prefs, i, m.event) : Planner.seen(i, m.key));
        expect(await o.settled(m, came), isTrue);
        expect(shown, hasLength(1));
      });
    }

    test('critical ones stay in the memory the longest', () async {
      await phoneWith(const Schedule());
      await o.announce(_crit('e'));
      for (var n = 0; n < 60; n++) {
        await o.announce(Notice('l$n', 'low', key: 'l$n', title: 't', text: 'x', at: DateTime.now(), came: DateTime.now()));
      }
      expect((StoredNotices.all(prefs, i).length, StoredNotices.all(prefs, i).first.event), (50, 'e'));
    });

    test('an older message does not make the newer one heard; an error does not stop the others; it outlives the service', () async {
      final out = Out(), l = link(out, 1, const Duration(hours: 1)), now = v['cases'][0]['now'] as int, came = DateTime.fromMillisecondsSinceEpoch(now * 1000);
      l.memory.remember(msg('2', event: 'e', iat: now), came: came);
      l.memory.remember(msg('1', event: 'e', iat: now - 5));
      expect(l.memory.unheard.keys, ['2']);
      l.memory.remember(msg('3', iat: now), came: came);
      l.memory.forget(now + 24 * 3600);
      expect(l.memory.unheard, hasLength(2));
      out
        ..opened = true
        ..fails = 1;
      l.ping();
      await later(50);
      expect(l.memory.unheard.keys, ['2']);
      l.ping();
      await later(50);
      expect(l.memory.unheard, isEmpty);
      l.memory.remember(msg('4', event: 'f', iat: now), came: came);
      l.memory.remember(msg('5', event: 'f', iat: now + 1));
      expect(l.memory.unheard, isEmpty, reason: 'the newer one speaks for it');
    });
  });

  group('a change of the network', () {
    test('one look at a time; a failed one waits for the alarm', () async {
      var looks = 0, together = 0, most = 0, soon = 0, good = true;
      final asked = <bool>[];
      final c = Checks(({required moved}) async {
        looks++;
        asked.add(moved);
        most = max(most, ++together);
        await later(50);
        together--;
        return good;
      }, () async => soon++);
      await Future.wait([for (var n = 0; n < 10; n++) c.run(moved: true)]);
      expect((looks, most, soon), (2, 1, 0), reason: 'once more for what changed meanwhile');
      good = false;
      await Future.wait([for (var n = 0; n < 10; n++) c.run(moved: true)]);
      expect((looks, soon), (3, 1));
      await c.run();
      expect((looks, soon, asked.last), (4, 1, false), reason: 'the quarter-hour check has its own time');
    });

    test('the direct connection is asked even when it spoke a moment ago; without an answer it is made again', () async {
      var lines = 0, answers = true;
      final s = await HttpServer.bind('127.0.0.1', 0);
      s.listen((r) async {
        final ws = await WebSocketTransformer.upgrade(r);
        lines++;
        ws.add('0{"sid":"a","upgrades":[],"pingInterval":25000,"pingTimeout":20000,"maxPayload":100000}');
        ws.listen((d) {
          if ('$d'.startsWith('40')) ws.add('40{"sid":"b"}');
          final id = RegExp(r'^42(\d+)').firstMatch('$d')?[1];
          if (id != null && answers) ws.add('43$id[]');
        });
      });
      final i = await signedIn(apiKey: 'k~');
      await i.saveSignIn('http://127.0.0.1:${s.port}', 'alice', 'pw~', apiKey: 'k~');
      final l = DirectLink(i, FlutterLocalNotificationsPlugin(), () => 1, () {}, (_) async {}, () async {})..connect();
      await later(600);
      expect((l.state, lines), ('bg_listening', 1));
      await l.check(moved: true);
      expect(lines, 1);
      answers = false;
      await l.check();
      expect(lines, 1);
      await l.check(moved: true);
      expect((l.state, lines), ('bg_listening', 2));
      l.close();
      await s.close(force: true);
    });
  });

  group('after a start of the phone', () {
    test('one line says how many reminders were too late', () async {
      final now = DateTime.now(), came = now.subtract(const Duration(hours: 3));
      phone(prefs: {
        'sentinel_locale': 'cs',
        'instances': jsonEncode([stored('home', server, background: true)]),
        'inst_home_cache_notices': jsonEncode([for (var n = 0; n < 7; n++) _crit('e$n', key: 'k$n', came: came)]),
        'inst_home_cache_seen': jsonEncode({'e6': came.millisecondsSinceEpoch}),
      }, secrets: {'inst_home_password': 'h~'});
      overdue = [for (var n = 0; n < 7; n++) 'home e$n'];
      onStart();
      await later(1500);
      expect(shown.where((x) => x.contains('Čeká 6 kritických nálezů')), hasLength(1));
      expect(shown, hasLength(1));
      expect(planned, isEmpty);
    });

    test('one Sentinel that cannot start does not take the others with it, and it is said', () async {
      var asked = 0;
      final s = await HttpServer.bind('127.0.0.1', 0);
      s.listen((r) {
        asked++;
        r.response.statusCode = 503;
        r.response.close();
      });
      final pairing = Pairing(url: Uri.parse('http://127.0.0.1:1'), device: v['device'] as String, deviceKey: 'k~1',
          signPublic: fromB64(v['sign_public']), boxPublic: fromB64(v['box_public']), boxPrivate: fromB64(v['box_private']));
      phone(prefs: {'instances': jsonEncode([stored('home', server), stored('work', 'http://127.0.0.1:${s.port}', background: true)])},
          secrets: {'inst_home_pairing': pairing.encode(), 'inst_work_api_key': 'kw~', 'inst_work_password': 'w~'});
      onStart(); // libsodium of the app does not exist here
      await later(1500);
      expect(shown.where((x) => x.contains('do not come')), hasLength(1));
      expect(log.where((x) => x.startsWith('say ') && x.contains('notifications do not come')), isNotEmpty);
      expect(asked, greaterThan(0), reason: 'the other one connects');
      await s.close(force: true);
    });

    test('an unreadable keystore of a Sentinel that never had notifications on is no alarm', () async {
      phone(prefs: {'instances': jsonEncode([stored('home', server)])});
      final whole = FlutterSecureStoragePlatform.instance;
      FlutterSecureStoragePlatform.instance = _Unreadable();
      addTearDown(() => FlutterSecureStoragePlatform.instance = whole);
      onStart();
      await later(1000);
      expect(shown, isEmpty);
      expect(log, contains('stop'));
    });
  });

  test('reminders of the person and trouble with the notifications are not taken away as quiet ones', () async {
    final i = await signedIn(), prefs = await SharedPreferences.getInstance();
    final o = AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin(), () {});
    active['own 1'] = {'id': 7, 'tag': 'own 1', 'channel': 'sentinel_reminders', 'at': -1, 'own': true};
    await o.silent(DateTime.now());
    for (var n = 0; n < 40; n++) {
      await o.announce(Notice('e$n', 'low', key: 'k$n', title: 't', text: 'x', at: DateTime.now(), came: DateTime.now()));
    }
    expect(active.keys, containsAll(['own 1', 'home status silent']));
  });

  test('the app and the service find the same critical one at once: it is told once', () async {
    final i = await signedIn(), prefs = await SharedPreferences.getInstance();
    final o = AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin(), () {});
    final open = [IssueModel.fromJson({'key': 'a', 'host': 'h', 'severity': 'critical', 'last_line': 'x'})];
    await Future.wait([announceOpen(prefs, i, open, o.announce), announceOpen(prefs, i, open, o.announce)]);
    expect(shown, hasLength(1));
  });

  test('a keystore Android cannot read does not switch the service off; it says so and tries again', () async {
    phone(prefs: {'instances': jsonEncode([stored('home', server)]), NotifyState.keyOf('home'): '{}'}, secrets: {'inst_home_pairing': 'x'});
    final whole = FlutterSecureStoragePlatform.instance;
    FlutterSecureStoragePlatform.instance = _Unreadable();
    addTearDown(() => FlutterSecureStoragePlatform.instance = whole);
    onStart(); // what Android starts after a restart of the phone
    await later(1500);
    expect(log, isNot(contains('stop')));
    expect(log.last, isNot('stop'));
    expect(shown, hasLength(1));
    expect(shown.single, contains('do not come'));
    expect(log.where((x) => x.startsWith('say ') && x.contains('notifications do not come')), isNotEmpty);
    await syncBackgroundService(); // the app was opened meanwhile
    expect(log, isNot(contains('stop')));
    message('check');
    await later(500);
    expect(shown, hasLength(1), reason: 'told once');
    // Android reads again: nothing was paired in truth, so now it may end.
    FlutterSecureStoragePlatform.instance = whole;
    message('check');
    await later(500);
    expect(log, contains('stop'));
  });
}

class _Unreadable extends FlutterSecureStoragePlatform {
  @override
  Future<String?> read({required String key, required Map<String, String> options}) => throw PlatformException(code: 'AEADBadTagException');
  @override
  Future<void> write({required String key, required String value, required Map<String, String> options}) async {}
  @override
  Future<bool> containsKey({required String key, required Map<String, String> options}) async => true;
  @override
  Future<void> delete({required String key, required Map<String, String> options}) async {}
  @override
  Future<void> deleteAll({required Map<String, String> options}) async {}
  @override
  Future<Map<String, String>> readAll({required Map<String, String> options}) async => {};
}
