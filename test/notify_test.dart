// The contract with sentinel-notify: the fixed vectors of the service, and the permanent connection against a
// pretend service on this machine. libsodium comes from the system.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide Person;
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/services/background_service.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/notify_link.dart';
import 'package:sentinel_client/services/notify_protocol.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/secret_store.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium.dart';

import 'helpers.dart';

/// Remembers what the link wanted from the phone, in order.
class Out implements NotifyOutput {
  @override
  Future<bool> canRing() async => allowed;
  @override
  Future<bool> settled(NotifyMessage m, DateTime came) async {
    if (fails > 0) {
      fails--;
      throw StateError('Android');
    }
    if (opened) done.add('settled ${m.event}');
    return opened;
  }

  /// So many questions end with an error.
  int fails = 0;

  /// Whether a critical one makes a sound, and whether the person has opened it.
  bool ring = true, opened = false;
  final List<String> done = [];
  final List<NotifyMessage> messages = [];
  bool allowed = true;
  String? saved;
  @override
  Future<Shown> show(NotifyMessage m) async {
    if (allowed) {
      messages.add(m);
      done.add('show');
    }
    return !allowed ? Shown.no : ring ? Shown.heard : Shown.unheard;
  }

  @override
  Future<void> silent(DateTime since) async => done.add('silent ${since.millisecondsSinceEpoch ~/ 1000}');
  @override
  Future<void> heardAgain() async => done.add('heard');
  @override
  Future<void> gone() async => done.add('gone');
  @override
  Future<void> notKnown() async => done.add('not known');

  /// Another pairing has taken the place of this one.
  bool replaced = false;
  @override
  Future<bool> isCurrent() async => !replaced;
  int known = 0;
  @override
  Future<void> knownAgain() async => known++;
  @override
  Future<void> awayLong(DateTime since) async => done.add('away ${since.millisecondsSinceEpoch ~/ 1000}');
  @override
  Future<void> save(NotifyState state) async {
    saved = state.encode();
    done.add('save');
  }
}

class _Paired extends Instance {
  final Pairing _p;
  _Paired(this._p) : super(id: 'x', url: server);
  @override
  Pairing get pairing => _p;
}

Future<void> _until(bool Function() ready) async {
  for (var n = 0; n < 300 && !ready(); n++) {
    await Future.delayed(const Duration(milliseconds: 10));
  }
  expect(ready(), isTrue);
}

void main() {
  final v = jsonDecode(File('test/data/notify_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final device = v['device'] as String;
  final cases = (v['cases'] as List).cast<Map<String, dynamic>>();
  final good = cases.first;
  late Sodium sodium;

  setUpAll(() async => sodium = await SodiumInit.init(() => DynamicLibrary.open('libsodium.so.23')));

  Pairing pairing({String url = 'https://notify.example.org'}) => Pairing(
      url: Uri.parse(url), device: device, deviceKey: 'k~1',
      signPublic: fromB64(v['sign_public']), boxPublic: fromB64(v['box_public']), boxPrivate: fromB64(v['box_private']));

  /// A message as the source makes it.
  (String, String) seal({String id = '0', String event = 'e', int iat = 1800000000, int life = 3600, String kind = 'finding', String severity = 'high', String title = 't', String text = 'x', String key = 'k1', Map<String, Object> more = const {}}) {
    final head = jsonEncode({'v': 1, 'id': id.padLeft(32, '0'), 'dev': device, 'iat': iat, 'exp': iat + life, 'urgent': false, 'event': event.padLeft(32, '0')});
    final body = sodium.pad(Uint8List.fromList(utf8.encode(jsonEncode({'v': 1, ...more, 'kind': kind, 'title': title, 'text': text, 'severity': severity, 'host': '', 'key': key, 'at': 0}))), 1024);
    final signed = Uint8List.fromList([...utf8.encode('sentinel-notify-msg-v1'), ...fromB64(v['box_public']), ...sha256.convert(utf8.encode(head)).bytes, ...body]);
    final sig = sodium.crypto.sign.detached(message: signed, secretKey: sodium.crypto.sign.seedKeyPair(SecureKey.fromList(sodium, fromB64(v['sign_seed']))).secretKey);
    return (head, toB64(sodium.crypto.box.seal(message: Uint8List.fromList([...sig, ...body]), publicKey: fromB64(v['box_public']))));
  }

  NotifyLink link(Out out, {NotifyState? memory, String url = 'https://notify.example.org', Duration Function(int)? delay}) =>
      NotifyLink(_Paired(pairing(url: url)), memory ?? NotifyState(device), sodium, out, () {}, now: () => 1800000010, delay: delay);

  group('vectors', () {
    test('there are cases', () => expect(cases, hasLength(greaterThan(10))));
    for (final c in cases) {
      test(c['name'] as String, () {
        String run() {
          try {
            openMessage(sodium, pairing(), c['head'], c['box'], c['now'] as int);
            return 'ok';
          } on Refused catch (e) {
            return e.reason;
          }
        }

        expect(run(), c['result']);
      });
    }

    test('the content of the good one', () {
      final m = openMessage(sodium, pairing(), good['head'], good['box'], good['now'] as int);
      expect((m.title, m.kind, m.severity), ('Disk je téměř plný', 'finding', 'critical'));
      expect(m.text, contains('\n'));
    });

    test('the fingerprint and the pairing code', () {
      expect(pairing().fingerprint, v['fingerprint']);
      final q = PairingCode.parse(v['qr']['text'] as String);
      expect(('${q.url}', q.code, q.name, toB64(q.signPublic)), (v['qr']['url'], v['qr']['code'], v['qr']['name'], v['sign_public']));
    });

    test('anything but a pairing code is refused', () {
      final t = v['qr']['text'] as String;
      for (final bad in [
        '', 'https://example.org', t.replaceFirst(':1?', ':2?'), t.replaceFirst('https', 'http'), t.replaceFirst('&k=', '&k=A'),
        t.replaceFirst('&c=', '&c=A'), t.replaceFirst('u=https%3A%2F%2F', 'u=https%3A%2F%2Fuser%40'), t.replaceFirst('&k=', '&x='),
        'sentinel-notify:1?u=%zz', '$t%zz',
      ]) {
        expect(() => PairingCode.parse(bad), throwsFormatException, reason: bad);
      }
    });

    test('a pairing survives being stored, damaged text is no pairing', () {
      final p = Pairing.decode(pairing().encode())!;
      expect((p.fingerprint, p.device, p.deviceKey, '${p.url}'), (v['fingerprint'], device, 'k~1', 'https://notify.example.org'));
      expect(Pairing.decode(''), isNull);
      expect(Pairing.decode('{"url": "x"}'), isNull);
    });
  });

  group('one delivery', () {
    final confirmation = {'t': 'ack', 'id': '0123456789abcdef0123456789abcdef'};

    test('is shown, then remembered, then confirmed', () async {
      final out = Out();
      expect(await link(out).receive(good['head'], good['box']), confirmation);
      expect(out.done, ['show', 'save']);
    });

    test('that comes again is confirmed again but not shown, also after a restart', () async {
      final out = Out();
      await link(out).receive(good['head'], good['box']);
      final again = link(out, memory: NotifyState.decode(out.saved, device));
      expect(await again.receive(good['head'], good['box']), confirmation);
      expect(out.messages, hasLength(1));
      expect(again.memory.refused, 0);
    });

    test('an accepted id is answered again, whatever comes under it', () async {
      final out = Out();
      final l = link(out);
      final a = seal(id: '1'), b = seal(id: '1', title: 'other');
      final first = await l.receive(a.$1, a.$2);
      expect(await l.receive(b.$1, b.$2), first);
      expect(out.messages.map((m) => m.title), ['t']);
      expect(l.memory.refused, 0);
    });

    test('the days of duty are stored and shown as nothing, a newer message replaces them', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      HttpOverrides.global = null; // the binding would refuse the real connections of the tests below
      phone();
      final prefs = await SharedPreferences.getInstance();
      final i = _Paired(pairing()), out = AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin());
      final l = NotifyLink(i, NotifyState(device), sodium, out, () {}, now: () => 1800000010);
      Map<String, Object> days(List<String> levels) => {'what': 'duty', 'until': '2027-01-31', 'days': [for (final x in levels) {'from': '2027-01-04T08:00:00+01:00', 'to': '2027-01-04T16:00:00+01:00', 'level': x}]};
      final a = seal(id: '1', more: days(['L1', 'L2'])), b = seal(id: '2', iat: 1800000005, more: days([])), old = seal(id: '3', iat: 1799999999, more: days(['L2']));
      expect(await l.receive(a.$1, a.$2), isNotNull);
      final duty = Planner.dutyOf(prefs, i);
      expect(duty.map((d) => d.level), ['L1', 'L2']);
      expect(Duty.rings(duty, DateTime.utc(2027, 1, 4, 10)), isTrue);
      await l.receive(b.$1, b.$2);
      expect(Planner.dutyOf(prefs, i), isEmpty);
      expect(await l.receive(old.$1, old.$2), isNotNull, reason: 'answered');
      expect(Planner.dutyOf(prefs, i), isEmpty, reason: 'but it does not replace the newer one');
      expect(shown, isEmpty);
    });

    test('the own closing takes the notification away and shows nothing', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      phone();
      final prefs = await SharedPreferences.getInstance();
      final l = NotifyLink(_Paired(pairing()), NotifyState(device), sodium, AndroidOutput(_Paired(pairing()), prefs, FlutterLocalNotificationsPlugin()), () {}, now: () => 1800000010);
      final found = seal(id: '6', event: 'a', title: 'Disk full');
      await l.receive(found.$1, found.$2);
      expect(own, hasLength(1));
      final closed = seal(id: '7', event: 'a', iat: 1800000005, kind: 'resolved', severity: 'info', title: '', text: '', key: '', more: {'what': 'own'});
      expect(await l.receive(closed.$1, closed.$2), isNotNull);
      expect(own, isEmpty);
      expect(shown, hasLength(1), reason: 'only the finding itself was ever shown');
    });

    test('a message of an unknown kind is shown when it says something, and only confirmed when it does not', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      phone();
      final prefs = await SharedPreferences.getInstance();
      final l = NotifyLink(_Paired(pairing()), NotifyState(device), sodium, AndroidOutput(_Paired(pairing()), prefs, FlutterLocalNotificationsPlugin()), () {}, now: () => 1800000010);
      final silent = seal(id: '4', event: 'f', title: '', text: '', more: {'what': 'something new'});
      expect(await l.receive(silent.$1, silent.$2), isNotNull);
      expect(shown, isEmpty);
      final speaks = seal(id: '5', event: 'd', title: 'Read this', more: {'what': 'something new'});
      expect(await l.receive(speaks.$1, speaks.$2), isNotNull);
      expect(shown, hasLength(1));
    });

    test('the start of a duty rings like a critical finding, or the summary of the quiet time does, never both', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final now = DateTime.now();
      // Quiet for the whole week but the hour that has just begun, or begins in ten minutes.
      Schedule from(DateTime t) => Schedule(week: [for (var d = 1; d <= 7; d++) d == t.weekday ? [Hours(t.hour * 60 + t.minute, 1440)] : const []]);
      for (final (minutes, rings) in [(10, true), (-2, false)]) {
        final start = now.add(Duration(minutes: minutes));
        if (start.day != now.day) continue; // around midnight there is nothing to test with these hours
        phone(prefs: {
          Planner.scheduleKey('x'): from(start).encode(),
          'inst_x_cache_notices': jsonEncode([Notice('e1', 'high', title: 'T', text: 'x', key: 'k1', at: now, came: now.subtract(const Duration(minutes: 5)))]),
        });
        final prefs = await SharedPreferences.getInstance(), i = _Paired(pairing());
        final l = NotifyLink(i, NotifyState(device), sodium, AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin()), () {}, now: () => 1800000010);
        List<Planned> plan() => planOf(i, 'en', Planner.scheduleOf(prefs, i), const [], StoredNotices.unseen(prefs, i), DateTime.now(),
            told: prefs.getInt(Planner.dutyToldKey('x')) == null ? null : DateTime.fromMillisecondsSinceEpoch(prefs.getInt(Planner.dutyToldKey('x'))!));
        expect(plan(), hasLength(rings ? 1 : 0), reason: 'the summary waits, or has just come');
        final m = seal(id: '5', kind: 'digest', severity: 'critical', title: 'Your duty begins', key: '', more: {'what': 'duty_start'});
        expect(await l.receive(m.$1, m.$2), isNotNull);
        expect(shown, hasLength(1));
        expect(lastShown, ('inst_x_critical', !rings));
        expect(plan(), isEmpty);
      }
    });

    test('refused ones are counted once for an id and never confirmed', () async {
      final out = Out();
      final l = link(out);
      final a = seal(id: '1'), b = seal(id: '2');
      final junk = <(Object?, Object?)>[(a.$1, 'AAAA'), (a.$1, 'BBBB'), (b.$1, a.$2), (null, null), (1, 1), ('', ''), ('x' * 30000, 'x' * 30000)];
      for (final (head, box) in [...junk, ...junk]) {
        expect(await l.receive(head, box), isNull);
      }
      expect(out.messages, isEmpty);
      expect(l.memory.refused, 6);
      expect(NotifyState.decode(out.saved, device).refused, 6);
      expect(await l.receive(b.$1, b.$2), isNotNull);      // a damaged copy does not block the good one
    });

    test('a life longer than the contract allows is refused', () async {
      final l = link(Out());
      final long = seal(id: '1', life: 7 * 24 * 3600 + 1), ok = seal(id: '2', life: 7 * 24 * 3600);
      expect(await l.receive(long.$1, long.$2), isNull);
      expect(await l.receive(ok.$1, ok.$2), isNotNull);
    });

    test('an older message of an event does not replace a newer one, but is confirmed', () async {
      final out = Out();
      final l = link(out);
      final newer = seal(id: '2', iat: 1800000005, title: 'new'), older = seal(id: '1', title: 'old');
      await l.receive(newer.$1, newer.$2);
      expect(await l.receive(older.$1, older.$2), isNotNull);
      expect(out.messages.map((m) => m.title), ['new']);
    });

    test('after the clock of Sentinel was corrected a later message counts, although it says an earlier time', () async {
      final out = Out();
      final l = link(out); // it is 1800000010
      final ahead = seal(id: '1', iat: 1800000210, title: 'ahead'), later = seal(id: '2', iat: 1800000012, title: 'later'), old = seal(id: '3', iat: 1800000011, title: 'old');
      await l.receive(ahead.$1, ahead.$2);
      expect(await l.receive(later.$1, later.$2), isNotNull);
      await l.receive(old.$1, old.$2);
      expect(out.messages.map((m) => m.title), ['ahead', 'later'], reason: 'the order after the correction holds');
      final again = NotifyState.decode(out.saved, device);
      expect(again.seen, hasLength(3));
    });

    test('a critical one from the wrong time does not wait for a sound after a later one', () async {
      final out = Out()..ring = false;
      final l = link(out), a = seal(id: '1', iat: 1800000210, severity: 'critical'), b = seal(id: '2', iat: 1800000012);
      await l.receive(a.$1, a.$2);
      out.ring = true;
      await l.receive(b.$1, b.$2);
      expect(l.memory.unheard, isEmpty);
    });

    test('without the permission to notify nothing is confirmed', () async {
      final out = Out()..allowed = false;
      final l = link(out);
      expect(await l.receive(good['head'], good['box']), isNull);
      expect(l.state, 'nt_not_allowed');
      expect(l.memory.seen, isEmpty);
      out.allowed = true;
      expect(await l.receive(good['head'], good['box']), isNotNull);
    });

    test('ids are forgotten when the message expires; another device starts empty', () {
      final s = NotifyState('d', seen: {'a': [100, 'x', 'e', 1], 'b': [200, 'x', 'e', 1]}, refused: 3);
      s.forget(100);
      expect(s.seen.keys, ['b']);
      expect(NotifyState.decode(s.encode(), 'd').refused, 3);
      expect(NotifyState.decode(s.encode(), 'other').refused, 0);
      expect(NotifyState.decode('junk', 'd').seen, isEmpty);
    });

    test('kinds of notifications', () {
      String kind(String k, String s) {
        final m = seal(kind: k, severity: s);
        return noticeKind(openMessage(sodium, pairing(), m.$1, m.$2, 1800000010));
      }

      expect([kind('finding', 'critical'), kind('finding', 'odd'), kind('resolved', 'critical'), kind('digest', 'high'), kind('test', 'low')],
          ['critical', 'medium', 'resolved', 'info', 'status']);
    });
  });

  test('the waits grow to five minutes', () {
    expect([for (var n = 0; n < 9; n++) notifyDelay(n, 0.5).inSeconds], [5, 10, 20, 40, 80, 160, 300, 300, 300]);
    expect(notifyDelay(0, 0) < notifyDelay(0, 1), isTrue);
    expect(notifyDelay(1000, 1).inSeconds, 375);
  });

  group('the connection', () {
    late HttpServer service;
    late StreamIterator<WebSocket> phones;
    late List<HttpRequest> requests;
    late int refuse;
    late NotifyLink l;
    String url() => 'http://127.0.0.1:${service.port}';

    setUp(() async {
      service = await HttpServer.bind('127.0.0.1', 0);
      final sockets = StreamController<WebSocket>();
      phones = StreamIterator(sockets.stream);
      requests = [];
      refuse = 0;
      service.listen((r) async {
        requests.add(r);
        if (refuse != 0) {
          r.response.statusCode = refuse;
          await r.response.close();
        } else {
          sockets.add(await WebSocketTransformer.upgrade(r));
        }
      });
    });
    tearDown(() async {
      l.close();
      await service.close(force: true);
    });
    Future<void> nothingMore(int count) async {
      await Future.delayed(const Duration(milliseconds: 150));
      expect(requests, hasLength(count));
    }

    test('reads what is waiting, confirms it, comes back after a loss', () async {
      final delays = <int>[];
      l = link(Out(), url: url(), delay: (n) {
        delays.add(n);
        return const Duration(milliseconds: 5);
      })..connect();
      await phones.moveNext();
      final ws = phones.current;
      expect(requests.single.uri.path, '/v1/ws');
      expect(requests.single.headers.value('authorization'), 'Bearer k~1');
      final heard = StreamIterator(ws);
      for (final junk in ['junk', '[]', '{"t": "news"}', '{"t": "msg"}']) {
        ws.add(junk);
      }
      ws.add(jsonEncode({'t': 'msg', 'head': good['head'], 'box': good['box']}));
      await heard.moveNext();
      expect(jsonDecode(heard.current as String), {'t': 'ack', 'id': '0123456789abcdef0123456789abcdef'});
      expect(l.state, 'bg_listening');
      await ws.close(1001);
      await phones.moveNext();
      expect(delays, [0]);
    });

    test('the silent source is announced once and taken back', () async {
      final out = Out();
      l = link(out, url: url())..connect();
      await phones.moveNext();
      for (final (source, since) in [('ok', null), ('silent', 1799990000), ('silent', 1799990000), ('ok', null), ('silent', 1799995000)]) {
        phones.current.add(jsonEncode({'t': 'state', 'device': 'active', 'source': source, 'since': since}));
      }
      await _until(() => out.done.contains('silent 1799995000'));
      expect(out.done.where((d) => d != 'save'), ['silent 1799990000', 'heard', 'silent 1799995000']);
      expect(l.memory.active, isTrue);
    });

    test('a deleted device ends the pairing and does not connect again', () async {
      final out = Out();
      l = link(out, url: url(), delay: (_) => Duration.zero)..connect();
      await phones.moveNext();
      phones.current.listen((_) {});
      await phones.current.close(4001);
      await _until(() => out.done.contains('gone'));
      l.wake();
      await nothingMore(1);
    });

    test('a replaced connection waits until the app is opened', () async {
      final out = Out();
      l = link(out, url: url(), delay: (_) => Duration.zero)..connect();
      await phones.moveNext();
      phones.current.listen((_) {});
      await phones.current.close(4000);
      await _until(() => l.state == 'nt_replaced');
      await nothingMore(1);
      expect(out.done, isNot(contains('gone')));
      l.wake();
      await _until(() => requests.length == 2);
    });

    test('a refused key stops the attempts, says so and keeps the pairing', () async {
      final out = Out();
      refuse = 401;
      l = link(out, url: url(), delay: (_) => Duration.zero)..connect();
      await _until(() => out.done.contains('not known'));
      expect(l.state, 'nt_unauthorized');
      expect(NotifyState.decode(out.saved, device).link, 'nt_unauthorized');
      l.wake();
      await nothingMore(1);
      expect(out.done, isNot(contains('gone')));
    });

    for (final deleted in [false, true]) {
      test('after ${deleted ? 'a deletion' : 'a refusal'} it tries once in a while, says it once and takes it back', () async {
        final out = Out();
        if (!deleted) refuse = 401;
        l = NotifyLink(_Paired(pairing(url: url())), NotifyState(device), sodium, out, () {}, now: () => 1800000010, delay: (_) => Duration.zero, refusedWait: const Duration(milliseconds: 60))..connect();
        if (deleted) {
          await phones.moveNext();
          phones.current.listen((_) {});
          refuse = 401;
          await phones.current.close(4001);
        }
        await _until(() => requests.length >= 4);
        expect(out.done.where((d) => d == 'gone' || d == 'not known'), [deleted ? 'gone' : 'not known']);
        expect(NotifyState.decode(out.saved, device).told, isTrue, reason: 'not again after a restart');
        final before = out.known;
        refuse = 0;
        await phones.moveNext();
        await _until(() => l.state == 'bg_listening' && out.known > before);
        expect(l.memory.told, isFalse);
      });
    }

    test('a word about an earlier pairing changes nothing', () async {
      final out = Out()..replaced = true;
      l = link(out, url: url(), delay: (_) => Duration.zero)..connect();
      await phones.moveNext();
      phones.current.listen((_) {});
      await _until(() => l.memory.lastUp > 0);
      out.saved = null;
      await phones.current.close(4001);
      await nothingMore(1);
      expect(out.done, isNot(contains('gone')));
      expect(out.saved, isNull, reason: 'the memory belongs to the new one now');
    });

    test('longer away than the service keeps messages: said once', () async {
      for (final (days, says) in [(6, false), (8, true)]) {
        final out = Out(), last = 1800000010 - days * 24 * 3600;
        final m = NotifyState.decode(NotifyState(device, lastUp: last).encode(), device);
        l = link(out, memory: m, url: url(), delay: (_) => Duration.zero)..connect();
        await phones.moveNext();
        await _until(() => m.lastUp == 1800000010);
        phones.current.listen((_) {});
        await phones.current.close(1001);
        await phones.moveNext();
        await Future.delayed(const Duration(milliseconds: 50));
        expect(out.done.where((d) => d.startsWith('away')), says ? ['away $last'] : isEmpty);
        l.close();
      }
    });

    test('closed while waiting: no other attempt', () async {
      refuse = 503;
      l = link(Out(), url: url(), delay: (_) => const Duration(milliseconds: 50))..connect();
      await _until(() => l.state == 'bg_offline');
      l.close();
      await nothingMore(requests.length);
    });
  });

  group('instances', () {
    test('a pairing belongs to one instance, lies in the keystore only and leaves with the sign-out', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      phone(prefs: {
        'instances': jsonEncode([stored('home', server), stored('work', work)]),
      }, secrets: {'inst_home_password': 'h~', 'inst_work_password': 'w~'});
      final s = StorageService();
      await s.loadSettings();
      await s.byId('home')!.setPairing(pairing());
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(NotifyState.keyOf('home'), NotifyState(device).encode());
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains(v['box_private'])), reason: k);
      }
      final again = StorageService();
      await again.loadSettings();
      expect(again.byId('home')!.pairing!.fingerprint, v['fingerprint']);
      expect(again.byId('work')!.pairing, isNull);
      expect(backgroundInstances(again.instances).map((i) => i.id), ['home']);
      await again.byId('home')!.clearSecrets();
      expect(await SecretStore.read(SecretStore.pairingOf('home')), '');
      expect(prefs.containsKey(NotifyState.keyOf('home')), isFalse);
      expect(backgroundInstances(again.instances), isEmpty);
      expect((await const FlutterSecureStorage().readAll()).keys, contains('inst_work_password'));
    });

    test('what a tap brings', () {
      final n = Notifier.parse(Notifier.payload('home', key: 'a|b/č', title: 't', text: 'x'))!;
      expect((n.instance, n.key, n.title, n.text), ('home', 'a|b/č', 't', 'x'));
      for (final bad in [null, 'junk', '{}']) {
        expect(Notifier.parse(bad), isNull);
      }
    });
  });
}
