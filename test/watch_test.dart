// What goes to a Wear OS watch, the screen of its settings and the words beside "My account and devices".
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/models/issue_model.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/watch_screen.dart';
import 'package:sentinel_client/services/api_http.dart' show ApiReads;
import 'package:sentinel_client/services/api_service.dart';
import 'package:sentinel_client/services/counts.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/notify_protocol.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:sentinel_client/services/updater.dart';
import 'package:sentinel_client/services/watch.dart';
import 'package:sentinel_client/services/watch_update.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

final now = DateTime(2026, 12, 31, 12);
int ms(int hour) => DateTime(2026, 12, 31, hour).millisecondsSinceEpoch;

class _RealHttp extends HttpOverrides {}

Instance one(String id, {String name = ''}) => Instance(id: id, name: name, url: 'https://$id.example.org', username: 'alice');

Future<SharedPreferences> store(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

String cache(String host) => jsonEncode({
      'findings': [
        [host, 'Disk is full', ms(11)]
      ],
      'offline': ['node-9'],
      'duty': {'l1': 'Novak', 'l2': '', 'to': ms(20)},
      'alert': {'attacks': 5, 'bans': 2, 'places': [['CN', 35, 105, 4]]},
    });

void counted(List<MethodCall> calls, {bool watch = true}) {
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), (c) async {
    calls.add(c);
    return c.method == 'watch' ? watch : true;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), null));
}

void main() {
  test('settings: unreadable ones are the default, a new section and a new Sentinel are shown', () {
    final s = WatchSettings.decode('nonsense');
    expect(s.shown, WatchSettings.sections);
    expect(s.vibrate, isFalse);
    expect(s.namesShown(false), isTrue);
    expect(s.namesShown(true), isFalse, reason: 'the app lock hides them until the person says otherwise');
    final old = WatchSettings.decode(jsonEncode({'off': ['b'], 'order': ['findings', 'gone'], 'hidden': ['duty'], 'from': 1, 'to': 2}));
    expect(old.order, ['findings', 'offline', 'duty', 'alert', 'numbers']);
    expect(old.shown, ['findings', 'offline', 'alert', 'numbers']);
    expect(WatchSettings.decode(old.encode()).off, {'b'});
  });

  test('two Sentinels: numbers of each, together on top, no address and no account', () async {
    final a = one('a', name: 'Home'), b = one('b');
    final prefs = await store({
      a.cacheKey('watch'): cache('node-1'),
      b.cacheKey('watch'): cache('node-2'),
    });
    final p = Watch.payload(prefs, [a, b], (i) => i == a ? (2, 1, ms(11)) : (1, 0, ms(10)), 'cs', now);
    expect(p['critical'], 3);
    expect(p['offline'], 1);
    expect(p['at'], ms(10), reason: 'the older one');
    expect([for (final s in p['sentinels'] as List) (s as Map)['n']], ['Home', 'Sentinel 2']);
    expect((p['alert'] as Map)['attacks'], 10);
    expect(((p['alert'] as Map)['places'] as List).single, ['CN', 35, 105, 8]);
    expect((p['findings'] as List).length, 2);
    expect(p['newest'], ms(11));
    expect((p['today'] as List).length, 2);
    final text = jsonEncode(p);
    for (final never in ['example.org', 'https', 'alice']) {
      expect(text, isNot(contains(never)));
    }
    expect(p.containsKey('sent'), isFalse);
    expect(Watch.payload(prefs, [a], (_) => null, 'en', now, resend: true)['sent'], now.millisecondsSinceEpoch);
  });

  test('a Sentinel without numbers is said as such, also one that only notifies', () async {
    final a = one('a', name: 'Home'), b = one('b', name: 'Work');
    final prefs = await store({});
    final p = Watch.payload(prefs, [a, b], (i) => i == a ? (0, 0, ms(11)) : null, 'en', now);
    expect(p['missing'], 1);
    expect([for (final s in p['sentinels'] as List) (s as Map)['at']], [ms(11), 0]);
  });

  test('a Sentinel that is off is not there; with names off no machine, person or text', () async {
    final a = one('a'), b = one('b');
    final prefs = await store({
      a.cacheKey('watch'): cache('node-1'),
      b.cacheKey('watch'): cache('node-2'),
      WatchSettings.key: WatchSettings(off: {'b'}).encode(),
      'sentinel_bio': true,
    });
    final p = Watch.payload(prefs, [a, b], (_) => (1, 1, ms(11)), 'en', now);
    expect(p['critical'], 1);
    final text = jsonEncode(p);
    for (final never in ['node-1', 'node-2', 'node-9', 'Disk is full', 'Novak']) {
      expect(text, isNot(contains(never)));
    }
    expect((p['findings'] as List).single[2], ms(11), reason: 'the time stays');
  });

  test('a muted Sentinel does not make the watch vibrate, the own duty says the next one', () async {
    final a = one('a');
    final prefs = await store({
      a.cacheKey('watch'): cache('node-1'),
      Planner.pauseKey('a'): jsonEncode({'until': null, 'critical': false}),
      Planner.dutyKey('a'): jsonEncode([
        {'from': DateTime(2027, 1, 2).toUtc().toIso8601String(), 'to': DateTime(2027, 1, 3).toUtc().toIso8601String(), 'level': 'L2'}
      ]),
    });
    final p = Watch.payload(prefs, [a], (_) => (1, 0, ms(11)), 'en', now);
    expect((p['next'] as Map)['level'], 'L2');
    expect(p['dutyUntil'], 0);
    if (Planner.muted(prefs, 'a', 'critical', now)) expect(p['newest'], 0);
  });

  test('what is read for the watch: two views of Alert and the duty; a sign-out takes it all', () async {
    final f = FakeServer()
      ..answers['GET /api/duty'] = {'current': {'l1': {'name': 'jan'}, 'l2': null, 'to': '2026-12-31T20:00:00'}}
      ..answers['GET /api/alert/view/summary'] = {'data': {'attacks_today': 412}}
      ..answers['GET /api/alert/view/trends'] = {'data': {'per_day': [{'bans': 1}, {'bans': 7}]}}
      ..answers['GET /api/alert/view/places'] = {'data': {'rows': [{'code': 'CN', 'lat': 35, 'lon': 105, 'n': 4}]}};
    final i = await signedIn();
    final prefs = await SharedPreferences.getInstance();
    final found = [IssueModel.fromJson({'key': 'k', 'host': 'node-1', 'db_severity': 'critical', 'last_line': 'Disk is full', 'first_seen': '2026-12-31T11:00:00'})];
    await f.run(() => Watch.collect(i, ApiService(i), prefs, found, [
          {'hostname': 'node-9', 'status': 'offline'},
          {'hostname': 'laptop', 'status': 'offline', 'ignore_offline': true},
        ]));
    final kept = jsonDecode(prefs.getString(i.cacheKey('watch'))!) as Map;
    expect(kept['offline'], ['node-9']);
    expect(kept['alert'], {'attacks': 412, 'bans': 7, 'places': [['CN', 35, 105, 4]]});
    expect(kept['duty']['l1'], 'jan');
    expect(f.seen.where((r) => r.url.path.startsWith('/api/alert')).length, 3);
    // AP-070: one of the two views that does not answer keeps what was known.
    f.answers['GET /api/alert/view/trends'] = 500;
    f.answers['GET /api/alert/view/places'] = 500;
    ApiReads.clear(server);
    await f.run(() => Watch.collect(i, ApiService(i), prefs, found, []));
    expect((jsonDecode(prefs.getString(i.cacheKey('watch'))!) as Map)['alert'], {'attacks': 412, 'bans': 7, 'places': [['CN', 35, 105, 4]]});
    await i.clearSecrets();
    expect(prefs.getString(i.cacheKey('watch')), isNull);
    final empty = Watch.payload(prefs, [i], (_) => null, 'en', now);
    expect(empty['at'], 0);
    expect(empty['findings'], isEmpty);
  });

  test('with several Sentinels each gets what its own view needs, with one nothing is doubled', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    phone(prefs: {'instances': jsonEncode([stored('home', server), stored('work', work)])});
    final prefs = await SharedPreferences.getInstance(), all = await InstanceStore.load(prefs);
    final now = DateTime.now(), at = now.millisecondsSinceEpoch;
    for (final (n, i) in all.indexed) {
      await prefs.setString(i.cacheKey('watch'), jsonEncode({
        'findings': [for (var k = 0; k < 8; k++) ['host$n', 'finding $n $k', at - k - n * 100]],
        'offline': ['off$n'],
        'alert': {'attacks': 5 + n, 'bans': 1, 'places': [['CN', 35, 105, 4]]},
      }));
    }
    final p = Watch.payload(prefs, all, (_) => (1, 1, at), 'en', now);
    expect(p['v'], 2);
    final second = (p['sentinels'] as List)[1] as Map;
    // Its newest findings are all older than the ten newest of both together would keep of it.
    expect([for (final f in second['f'] as List) f[1]], [for (var k = 0; k < 5; k++) 'finding 1 $k']);
    expect(second['d'], ['off1']);
    expect((second['a'] as Map)['attacks'], 6);
    expect((p['findings'] as List).length, 10);
    expect(utf8.encode(jsonEncode(p)).length, lessThan(20000));

    await prefs.setBool('sentinel_bio', true);
    final locked = (Watch.payload(prefs, all, (_) => (1, 1, at), 'en', now)['sentinels'] as List)[1] as Map;
    expect(locked['f'], everyElement(predicate((List f) => f[0] == '' && f[1] == '')));
    expect(locked, isNot(contains('d')));

    final one = Watch.payload(prefs, [all.first], (_) => (1, 1, at), 'en', now);
    expect((one['sentinels'] as List).single.keys, unorderedEquals(['n', 'c', 'o', 'at']));
  });

  test('one that only notifies says its unread critical notifications; how many were switched off', () async {
    final a = one('a', name: 'Home'), b = Instance(id: 'b', name: 'Work'), c = one('c');
    final prefs = await store({WatchSettings.key: WatchSettings(off: {'c'}).encode()});
    FlutterSecureStorage.setMockInitialValues({});
    final zero = Uint8List(32);
    await b.setPairing(Pairing(url: Uri.parse('https://notify.example.org'), device: 'd', deviceKey: 'k~', signPublic: zero, boxPublic: zero, boxPrivate: zero));
    for (final kind in ['critical', 'high']) {
      await StoredNotices.keep(prefs, b,
          Notice('e-$kind', kind, key: 'k-$kind', host: 'node-1', title: 't', text: 'Disk is full', at: DateTime(2026, 12, 31, 11), came: DateTime(2026, 12, 31, 11)));
    }
    final p = Watch.payload(prefs, [a, b, c], (i) => i == a ? (0, 0, ms(11)) : null, 'en', now);
    final work = (p['sentinels'] as List)[1] as Map;
    expect([work['q'], work['k'], work['at']], [true, 1, 0]);
    expect((p['sentinels'] as List)[0], isNot(contains('q')));
    expect(p['critical'], 1);
    expect(p['left'], 1);
    await StoredNotices.see(prefs, b, (_) => true);
    expect(Watch.payload(prefs, [a, b], (_) => null, 'en', now)['critical'], 0);
  });

  test('a Sentinel that does not answer is read for the watch without the strip of a failed read', () async {
    counted([]);
    final i = await signedIn();
    ApiReads.last.value = null;
    final f = FakeServer()..dead = true;
    expect(await f.run(() => Counts.refresh(i, Duration.zero)), isFalse);
    expect(f.seen, isNotEmpty);
    expect(ApiReads.last.value, isNull);
  });

  test('after an update of the app everything is read again and handed to the watch once, without a button', () async {
    phone(prefs: {
      'instances': jsonEncode([stored('home', server)]),
    }, secrets: {'inst_home_api_key': 'kh', 'inst_home_password': 'w~'});
    final calls = <MethodCall>[];
    counted(calls);
    final prefs = await SharedPreferences.getInstance();
    final i = (await InstanceStore.load(prefs)).single;
    // Numbers of a moment ago: without an update nothing would be asked again.
    await prefs.setString(i.cacheKey('counts'), jsonEncode([0, 0, DateTime.now().millisecondsSinceEpoch, 0, '']));
    final f = FakeServer()..dead = true;
    await f.run(() => Counts.afterUpdate('2027.01.005'));
    expect(prefs.getString('watch_handed_by'), isNull, reason: 'it did not answer, the next start asks again');

    f
      ..dead = false
      ..seen.clear()
      ..answers['GET /api/v1/issues'] = {'issues': []}
      ..answers['GET /api/agents/list'] = {'agents': []};
    calls.clear();
    await f.run(() => Counts.afterUpdate('2027.01.005'));
    expect(f.count('GET /api/agents/list'), 1);
    final shown = calls.lastWhere((c) => c.method == 'show').arguments as Map;
    expect((jsonDecode(shown['watch'] as String) as Map).containsKey('sent'), isTrue, reason: 'arrives also when nothing differs');
    expect(prefs.getString('watch_handed_by'), '2027.01.005');

    f.seen.clear();
    calls.clear();
    await f.run(() => Counts.afterUpdate('2027.01.005'));
    expect(f.seen, isEmpty);
    expect(calls.where((c) => c.method == 'show'), isEmpty);
  });

  testWidgets('"Send now" says per Sentinel what the watch got, and the end of the list is above the system bar', (t) async {
    counted([]);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async => c.method == 'watchState' ? jsonEncode({'sent': 0, 'nodes': []}) : null);
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null));
    final server = FakeServer()..dead = true;
    await scenario(t, server, const WatchScreen(), (hub) async {
      t.view.padding = const FakeViewPadding(bottom: 96);
      t.view.viewPadding = const FakeViewPadding(bottom: 96);
      addTearDown(t.view.reset);
      await settle(t);
      await t.scrollUntilVisible(find.text('Send now'), 200);
      await t.tap(find.text('Send now'));
      for (var n = 0; n < 8; n++) {
        await t.pump(const Duration(seconds: 5));
      }
      await t.scrollUntilVisible(find.textContaining('Not reachable'), 200);
      expect(find.textContaining('Not reachable, no data yet'), findsOneWidget);
      expect(ApiReads.last.value, isNull);
      await t.drag(find.byType(ListView), const Offset(0, -5000));
      await settle(t);
      final end = find.text('Vibrate on a new critical finding');
      final height = t.view.physicalSize.height / t.view.devicePixelRatio;
      expect(t.getBottomLeft(end).dy, lessThan(height - 96 / t.view.devicePixelRatio));
    });
  });

  test('only a watch with an older application that says its version is updated', () {
    expect(WatchUpdate.behind({'app': true, 'version': '2026.12.018'}, '2026.12.019'), isTrue);
    expect(WatchUpdate.behind({'app': true, 'version': '2026.12.019'}, '2026.12.019'), isFalse);
    expect(WatchUpdate.behind({'app': true, 'version': ''}, '2026.12.019'), isFalse, reason: '017 cannot receive one');
    expect(WatchUpdate.behind({'app': false, 'version': '2026.12.018'}, '2026.12.019'), isFalse);
  });

  testWidgets('the screen of the watch: versions, the hint to install, how an update goes', (t) async {
    t.view.physicalSize = const Size(360 * 2, 3000 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    counted([]);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async => c.method == 'watchState'
        ? jsonEncode({
            'sent': 0,
            'nodes': [
              {'name': 'Watch A', 'app': true, 'version': '2026.12.018', 'update': 'allow'},
              {'name': 'Watch B', 'app': false, 'version': ''},
            ]
          })
        : null);
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null));
    await scenario(t, FakeServer(), const WatchScreen(), (hub) async {
      await settle(t);
      expect(t.takeException(), isNull);
    expect(find.text('Sentinel on the watch 2026.12.018'), findsOneWidget);
    expect(find.textContaining('not found on the watch'), findsOneWidget);
    expect(find.textContaining('sentinel-watch-<version>.apk'), findsOneWidget);
      expect(find.textContaining('Watch A: updates are not allowed yet'), findsOneWidget);
    });
  });

  testWidgets('the screen of the watch: the attempt, why the last failed, and how it ended', (t) async {
    t.view.physicalSize = const Size(360 * 2, 3000 * 2);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    counted([]);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async => switch (c.method) {
          'watchState' => jsonEncode({
              'nodes': [
                {'name': 'Watch A', 'app': true, 'version': '2026.12.018', 'update': ''},
              ]
            }),
          'watchProgress' => jsonEncode({'watch': 'Watch A', 'attempt': 2, 'of': 3, 'last': 'no-answer'}),
          _ => null,
        });
    addTearDown(() {
      messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null);
      WatchUpdate.status.value = null;
    });
    // Started elsewhere, at the start of the app: the screen shows it too.
    WatchUpdate.status.value = WatchSend(DateTime.now(), transfer: true);
    await scenario(t, FakeServer(), const WatchScreen(), (hub) async {
      await settle(t);
      // The timer of the screen was made outside the clock of the test: it ticks in real time.
      for (var n = 0; n < 100 && find.textContaining('attempt 2 of 3').evaluate().isEmpty; n++) {
        await t.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
        await t.pump();
      }
      expect(find.textContaining('Watch A: sending to the watch, attempt 2 of 3'), findsOneWidget);
      expect(find.text('The attempt before failed (no-answer).'), findsOneWidget);
      expect(find.textContaining('keep its screen on'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      WatchUpdate.status.value = WatchSend(DateTime.now(), ended: DateTime.now());
      await settle(t);
      expect(find.textContaining('waiting for the installation'), findsOneWidget);
      WatchUpdate.status.value = WatchSend(DateTime.now(), ended: DateTime.now(), failed: 'transfer:not-confirmed');
      await settle(t);
      expect(find.textContaining('The transfer to the watch failed (not-confirmed).'), findsOneWidget);
    });
  });

  test('a second send while one runs joins it: one download, one hand-over', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final bytes = utf8.encode('a package');
    var downloads = 0, hands = 0;
    server.listen((r) {
      downloads++;
      r.response
        ..add(bytes)
        ..close();
    });
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async {
      hands++;
      return 'transfer:disconnected';
    });
    final base = Updater.base;
    Updater.base = 'http://127.0.0.1:${server.port}/';
    addTearDown(() async {
      Updater.base = base;
      messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null);
      await server.close(force: true);
    });
    final release = Release('2027.01.002', 'sentinel-watch-2027.01.002.apk', sha256.convert(bytes).toString());
    final both = await HttpOverrides.runWithHttpOverrides(
        () => Future.wait([WatchUpdate.send(release), WatchUpdate.send(release)]), _RealHttp());
    expect(both, ['transfer:disconnected', 'transfer:disconnected']);
    expect((downloads, hands), (1, 1));
    expect(WatchUpdate.status.value!.ended, isNotNull);
    expect(WatchUpdate.status.value!.failed, 'transfer:disconnected');
    WatchUpdate.status.value = null;
  });

  test('the usual build sends nothing for a watch', () async {
    final calls = <MethodCall>[];
    counted(calls, watch: false);
    final i = await signedIn();
    await Counts.show(await SharedPreferences.getInstance());
    expect(calls.lastWhere((c) => c.method == 'show').arguments['watch'], isNull);
    expect(i.id, isNotEmpty);
  });

  for (final watch in [false, true]) {
    testWidgets('More with watch = $watch, on a narrow phone', (t) async {
      counted([], watch: watch);
      await scenario(t, FakeServer(), const MoreScreen(), (hub) async {
        t.view.physicalSize = const Size(320, 2400);
        await settle(t);
        expect(t.takeException(), isNull);
        expect(find.text('Watch'), watch ? findsOneWidget : findsNothing);
        final note = find.text('Confirmed by the key of the phone (fingerprint).');
        expect(t.widget<Text>(note).overflow, isNull);
        expect(t.widget<Text>(note).maxLines, isNull);
      });
    });
  }

  testWidgets('AP-030, AP-031, AP-077: the screen says what the watch received and warns about one without a lock', (t) async {
    counted([]);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async => c.method == 'watchState'
        ? jsonEncode({
            'sent': 0,
            'nodes': [
              {'name': 'Watch A', 'app': true, 'version': '2027.01.006', 'unlocked': true, 'received': {'when': ms(11), 'data': ms(10), 'version': '2027.01.006'}},
              {'name': 'Watch B', 'app': true, 'version': '2027.01.005'},
            ]
          })
        : null);
    addTearDown(() => messenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), null));
    await scenario(t, FakeServer(), const WatchScreen(), (hub) async {
      t.view.physicalSize = const Size(1200, 9000);
      addTearDown(t.view.reset);
      await settle(t);
      expect(find.textContaining('Watch A: the watch received at'), findsOneWidget);
      expect(find.textContaining('Watch B: the watch has not confirmed'), findsOneWidget);
      expect(find.textContaining('Watch A has no screen lock'), findsOneWidget);
    });
  });
}
