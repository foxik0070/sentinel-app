// The P2 items of 2027.01.006, one test or more for each on the side of Dart.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/l10n/strings.dart';
import 'package:sentinel_client/models/issue_model.dart';
import 'package:sentinel_client/screens/handover_screen.dart';
import 'package:sentinel_client/screens/watch_extras.dart';
import 'package:sentinel_client/services/background_service.dart' show countIfDue, mayCount;
import 'package:sentinel_client/services/client_report.dart';
import 'package:sentinel_client/services/counts.dart';
import 'package:sentinel_client/services/follow.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/settings_backup.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:sentinel_client/services/watch.dart';
import 'package:sentinel_client/services/watch_asks.dart';
import 'package:sentinel_client/services/watch_update.dart';
import 'package:sentinel_client/widgets/guarded.dart';
import 'package:sentinel_client/widgets/update_offer.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

final now = DateTime(2027, 1, 1, 12);
Instance one(String id, {String name = ''}) => Instance(id: id, name: name, url: 'https://$id.example.org', username: 'alice');

/// With its secrets, as the app reads it.
Future<Instance> loaded(String id, {String key = '', String password = ''}) async {
  phone(prefs: {'instances': jsonEncode([stored(id, 'https://$id.example.org')])}, secrets: {'inst_${id}_api_key': key, 'inst_${id}_password': password});
  return (await InstanceStore.load(await SharedPreferences.getInstance())).single;
}

IssueModel issue(String key, {String severity = 'critical', String by = '', String host = 'node-1'}) => IssueModel.fromJson(
    {'key': key, 'host': host, 'last_line': 'Disk is full', 'severity': severity.toUpperCase(), 'acknowledged_by': by, 'channel_type': 'INFRA'});

Future<SharedPreferences> store(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return SharedPreferences.getInstance();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AP-065: a Sentinel that does not answer is asked every half hour', () {
    final asked = <String, DateTime>{};
    expect(mayCount(asked, 'a', now), isTrue);
    expect(mayCount(asked, 'a', now.add(const Duration(minutes: 1))), isFalse);
    expect(mayCount(asked, 'a', now.add(const Duration(minutes: 30))), isTrue);
  });

  test('AP-065: one that answers is looked at again the next minute', () async {
    final asked = <String, DateTime>{};
    var looks = 0;
    Future<void> at(int minute, bool ok) => countIfDue(asked, 'a', now.add(Duration(minutes: minute)), () async {
          looks++;
          return ok;
        });
    await at(0, true);
    await at(1, false);
    await at(2, true);
    expect(looks, 2);
  });

  test('following one more keeps what the background has seen of the others', () async {
    final prefs = await store({});
    await Follow.set(prefs, one('a'), 'machine', 'web1', true);
    // The service writes from its own isolate: the app's copy does not know of it.
    SharedPreferences.setMockInitialValues({Follow.key: jsonEncode({'a|machine|web1': {'state': 'online'}})});
    await Follow.set(prefs, one('a'), 'machine', 'web2', true);
    expect(Follow.all(prefs)['a|machine|web1'], {'state': 'online'});
  });

  test('AP-080: settings read again leave the instances as they are', () async {
    phone(prefs: {'instances': jsonEncode([stored('home', server)])}, secrets: {'inst_home_api_key': 'k~'});
    final storage = StorageService();
    await storage.loadSettings();
    final i = storage.instances.single..setAuthenticated(true);
    await (await SharedPreferences.getInstance()).setString('sentinel_theme_preset', 'dark');
    await storage.loadSettings(keepInstances: true);
    expect(storage.instances.single, same(i));
    expect(i.isAuthenticated, isTrue);
    expect(storage.themePreset, 'dark');
  });

  test('AP-066: a package handed to the watch is not sent again while the watch has it or waits', () {
    final sent = '2027.01.006|${now.millisecondsSinceEpoch}';
    bool wanted(String? was, String state, [Duration after = const Duration(hours: 1)]) =>
        WatchUpdate.wanted(was, '2027.01.006', [{'update': state}], now.add(after));
    expect(wanted(null, ''), isTrue);
    expect(wanted(sent, 'allow'), isFalse);
    expect(wanted(sent, 'confirm'), isFalse);
    expect(wanted(sent, 'failed:signer'), isTrue);
    expect(wanted(sent, 'allow', const Duration(hours: 25)), isTrue);
    expect(wanted('2027.01.005|1', ''), isTrue);
  });

  test('AP-034: on a metered network, or when it cannot be asked, nothing is downloaded by itself', () async {
    expect(await WatchUpdate.metered(), isTrue);
  });

  test('AP-068: every reason of Android has words', () {
    for (final code in ['package', 'signer', 'older', 'storage', 'nonsense', null]) {
      expect(S.tr('en', installFailureKey(code)), isNot(installFailureKey(code)));
    }
    expect(installFailureKey('something new'), 'upd_f_other');
  });

  testWidgets('AP-079: overlays are hidden while a question is on the screen', (t) async {
    final calls = <Object?>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/system'), (c) async {
      if (c.method == 'guard') calls.add(c.arguments);
      return null;
    });
    await t.pumpWidget(const Guarded(child: Guarded(child: SizedBox())));
    await t.pumpWidget(const SizedBox());
    expect(calls, [true, false]);
  });

  test('AP-067: every download has a folder of its own', () {
    // The clash needs two downloads of one file at once; watch_test runs the hand-over, this pins the folder.
    expect(File('lib/services/updater.dart').readAsStringSync(), contains("createTemp('update-')"));
  });

  test('AP-041, AP-046, AP-051: the watch targets Android 15, versions of libraries are in one place, every branch is checked', () {
    expect(File('wear/build.gradle.kts').readAsStringSync(), contains('targetSdk = 35'));
    for (final f in ['android/app/build.gradle.kts', 'android/watchlink/build.gradle.kts', 'wear/build.gradle.kts']) {
      expect(File(f).readAsStringSync(), isNot(matches(RegExp(r'mplementation\("[^"]+:[^"]+:[0-9]'))), reason: f);
    }
    expect(File('.gitea/workflows/${Directory('.gitea/workflows').listSync().single.uri.pathSegments.last}').readAsStringSync(), isNot(contains('branches: [main]\n  pull')));
  });

  test('AP-078: notifications stay on the phone when asked', () async {
    Future<Object?> local(WatchSettings s, bool critical) async =>
        AndroidOutput.localOnly(await store({WatchSettings.key: s.encode()}), criticalFinding: critical);
    expect(await local(const WatchSettings(), true), isNull);
    expect(await local(const WatchSettings(mirror: false), false), [0x100]);
    expect(await local(const WatchSettings(own: true, vibrate: true), true), [0x100]);
    expect(await local(const WatchSettings(own: true), true), isNull, reason: 'a watch that says nothing gets the copy');
    expect(await local(const WatchSettings(own: true, vibrate: true), false), isNull);
    final prefs = await store({WatchSettings.key: const WatchSettings(own: true, vibrate: true, off: {'a'}).encode()});
    final off = await loaded('a', key: 'k~'), on = await loaded('b', key: 'k~'), password = await loaded('c', password: 'p~');
    final again = await store({WatchSettings.key: prefs.getString(WatchSettings.key)!});
    expect(AndroidOutput.localOnly(again, criticalFinding: true, instance: on), [0x100]);
    for (final unknown in [off, password]) {
      expect(AndroidOutput.localOnly(again, criticalFinding: true, instance: unknown), isNull);
    }
  });

  test('AP-057: settings of an older version are read with the careful defaults', () {
    final s = WatchSettings.decode(jsonEncode({'off': ['b'], 'order': ['offline'], 'hidden': [], 'vibrate': true, 'from': 1, 'to': 2}));
    expect(s.off, {'b'});
    expect((s.vibrate, s.own, s.ack, s.mirror, s.lockOnly, s.wipe), (true, false, false, true, false, 24));
    expect(Watch.find(_empty, [one('a')], 'x'), isNull);
  });

  test('AP-017, AP-018, AP-025: the watch names a finding by a reference; the phone decides what it may', () async {
    final a = one('a'), b = one('b');
    final prefs = await store({
      'instances': jsonEncode([stored('a', a.url)]),
      a.cacheKey('watch'): jsonEncode({'findings': [['node-1', 'Disk is full', 1, 'node-1|disk']]}),
    });
    final ref = Watch.refOf('a', 'node-1|disk');
    expect(ref, isNot(contains('node')));
    expect(Watch.find(prefs, [a, b], ref)!.key, 'node-1|disk');
    expect(Watch.find(prefs, [a, b], 'ffff'), isNull);
    phone(prefs: {'instances': jsonEncode([stored('a', a.url)]), a.cacheKey('watch'): prefs.getString(a.cacheKey('watch'))!}, secrets: {'inst_a_api_key': 'k~'});
    final p = await SharedPreferences.getInstance();
    final taken = <String>[], read = <String>[];
    Future<void> ask(List<String> asks) => answerWatch(p, asks, acknowledge: (i, key) async {
          taken.add(key);
          return null;
        }, refresh: (i) async {
          read.add(i.id);
          return true;
        });
    await ask(['ack|$ref']);
    expect(taken, isEmpty, reason: 'off until the person allows it');
    await p.setString(WatchSettings.key, const WatchSettings(ack: true).encode());
    await ask(['ack|$ref']);
    expect(taken, ['node-1|disk']);
    // How it ended goes back to the watch that asked; success only after the server has accepted.
    final told = <String>[];
    Future<void> ack(String of, String? Function() server) => answerWatch(p, ['ack|$of|w1'],
        acknowledge: (i, key) async => server(), refresh: (i) async => true, tell: (watch, code) async => told.add('$watch $code'));
    for (final error in [null, 'notsent', 'unknown', 'refused', 'notallowed']) {
      await ack(ref, () => error);
    }
    await ack(ref, () => throw StateError('x'));
    await ack('0000', () => null);
    await p.setString(WatchSettings.key, const WatchSettings().encode());
    await ack(ref, () => null);
    expect(told, [for (final c in ['acked', 'ack_net', 'ack_unknown', 'ack_refused', 'ack_denied', 'ack_unknown', 'ack_gone', 'ack_off']) 'w1 $c']);
    await p.setString(WatchSettings.key, const WatchSettings(ack: true).encode());
    phone(prefs: {'instances': jsonEncode([stored('a', a.url)]), WatchSettings.key: const WatchSettings(ack: true).encode(),
      a.cacheKey('watch'): p.getString(a.cacheKey('watch'))!}, secrets: {'inst_a_password': 'p~'});
    told.clear();
    await ack(ref, () => null);
    expect(told, ['w1 ack_key']);
    phone(prefs: {'instances': jsonEncode([stored('a', a.url)]), a.cacheKey('watch'): p.getString(a.cacheKey('watch'))!}, secrets: {'inst_a_api_key': 'k~'});
    read.clear();
    await ask(['refresh|']);
    expect(read, ['a']);
  });

  test('AP-032 and AP-098: why the watch has old data, and what helps', () async {
    final fresh = now.millisecondsSinceEpoch - 60000;
    expect(watchRemedies(await loaded('a', key: 'k~'), at: fresh, now: now), isEmpty);
    expect(watchRemedies(await loaded('a', key: 'k~'), at: null, now: now, service: false, battery: false), ['service', 'battery', 'network']);
    expect(watchRemedies(await loaded('a', password: 'p~'), at: null, now: now), ['key']);
    expect(watchRemedies(one('a'), at: null, now: now), ['signin']);
    for (final code in ['signin', 'key', 'service', 'battery', 'network']) {
      expect(S.tr('cs', 'wa_fix_$code'), isNot('wa_fix_$code'));
    }
    expect(S.tr('en', 'wa_i_password'), contains('API key'));
  });

  test('AP-094: the preview shows what goes to the watch and nothing else', () {
    final lines = previewLines({'sentinels': [{'n': 'Home', 'c': 1, 'o': 0}], 'findings': [['node-1', 'Disk', 5, '', 'abc']], 'down': [], 'today': []});
    expect(lines.first.$2, ['Home: 1 / 0']);
    expect(lines[1].$2, ['node-1 · Disk']);
  });

  test('AP-092: every step of the installation has words, and only what the phone sees is checked', () {
    for (final (text, _) in watchSteps) {
      expect(S.tr('cs', text), isNot(text));
    }
    expect(watchStepDone(3, [{'app': false}]), isFalse);
    expect(watchStepDone(3, [{'app': true}]), isTrue);
    expect(watchStepDone(0, const []), isNull);
    expect(watchStepDone(4, [{'app': true}]), isNull);
  });

  test('AP-001: an answer from a notification goes only from an unlocked phone, with a key', () async {
    phone(prefs: {'instances': jsonEncode([stored('home', server)]), 'notice_secret': 'secret of the phone'}, secrets: {'inst_home_api_key': 'k~'});
    final payload = Notifier.payload('home', event: 'e1', talk: 'general');
    final sent = <String>[];
    Future<void> reply(bool locked, String? p, String text) => replyFromNotice(p, text, 7, locked: () async => locked, send: (i, talk, words) async {
          sent.add('$talk $words');
          return null;
        });
    await reply(true, payload, 'on it');
    await reply(false, '{"s":"wrong"}', 'on it');
    await reply(false, payload, '  ');
    expect(sent, isEmpty);
    await reply(false, payload, ' on it ');
    expect(sent, ['general on it']);
  });

  test('AP-002: the whole screen only for a critical finding during the own duty, and only when switched on', () async {
    final i = one('a');
    final duty = jsonEncode([{'from': now.subtract(const Duration(hours: 1)).toIso8601String(), 'to': now.add(const Duration(hours: 1)).toIso8601String(), 'level': 'L1'}]);
    final notice = Notice('e', 'critical', key: 'k', host: 'h', title: 't', text: 'x', at: now, came: now);
    var prefs = await store({Planner.dutyKey('a'): duty});
    final covers = Duty.joined(Planner.dutyOf(prefs, i)).any((d) => d.covers(now));
    expect(wantsAlarm(prefs, i, notice, now), isFalse);
    prefs = await store({Planner.dutyKey('a'): duty, fullScreenKey: true});
    expect(wantsAlarm(prefs, i, notice, now), covers && notice.isFinding);
    expect(wantsAlarm(prefs, i, notice, now.add(const Duration(days: 2))), isFalse);
  });

  test('AP-004: every change of a followed finding or machine is said once', () async {
    final i = await loaded('a', key: 'k~');
    final prefs = await store({});
    await Follow.set(prefs, i, 'finding', 'node-1|disk', true);
    await Follow.set(prefs, i, 'machine', 'node-1', true);
    final said = <String>[];
    var open = [issue('node-1|disk')];
    var machines = [<String, dynamic>{'hostname': 'node-1', 'online': true}];
    Future<void> check() => Follow.check(prefs, i, 'en', read: () async => (open, machines), tell: (t, b, tag) async => said.add(b));
    await check();
    expect(said, isEmpty, reason: 'the first look only remembers');
    open = [issue('node-1|disk', by: 'bob')];
    await check();
    expect(said, ['node-1: Disk is full: taken over or released']);
    said.clear();
    await check();
    expect(said, isEmpty);
    open = [];
    await check();
    expect(said.join(), allOf(contains('the finding is closed'), contains('a finding closed')));
    await Follow.set(prefs, i, 'machine', 'node-1', false);
    expect(Follow.followed(prefs, i, 'machine', 'node-1'), isFalse);
  });

  test('AP-005: the widget of the duty names who serves, without names under the app lock', () async {
    final a = one('a', name: 'Home'), values = <String, Object>{a.cacheKey('dutyw'): jsonEncode([5, 'Novak', ''])};
    expect(Counts.dutyWords(await store(values), [a], 'en', now), ('Home: L1 Novak', 5));
    final locked = Counts.dutyWords(await store({...values, 'sentinel_bio': true}), [a], 'en', now).$1;
    expect(locked, isNot(contains('Novak')));
    expect(Counts.dutyWords(await store({...values, Counts.widgetOffKey: ['a']}), [a], 'en', now).$1, isEmpty);
  });

  test('AP-007: a Sentinel switched off for the widget is not counted', () async {
    phone(prefs: {
      'instances': jsonEncode([stored('home', server), stored('work', work)]),
      'inst_home_cache_counts': jsonEncode([2, 1, 10, 0, '']),
      'inst_work_cache_counts': jsonEncode([5, 5, 10, 0, '']),
      Counts.widgetOffKey: ['work'],
    });
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/counts'), (c) async {
      calls.add(c);
      return c.method == 'watch' ? false : null;
    });
    await Counts.show(await SharedPreferences.getInstance());
    final shown = calls.lastWhere((c) => c.method == 'show').arguments as Map;
    expect((shown['critical'], shown['offline']), (2, 1));
    expect((await SharedPreferences.getInstance()).getInt(Counts.shownKey), isNotNull, reason: 'AP-037: for the diagnostics');
  });

  test('AP-008: the handover lists the critical and the taken over, and never grows past the limit', () {
    final text = handoverText([issue('a'), issue('b', severity: 'warning', by: 'bob'), issue('c', severity: 'warning')], ' keep an eye ',
        head: 'H', critical: 'C', taken: 'T', more: 'more');
    expect(text, 'H\nkeep an eye\nC: 1\n• node-1: Disk is full\nT: 1\n• node-1: Disk is full (bob)');
    final long = handoverText([for (var i = 0; i < 100; i++) issue('$i')], '', head: 'H', critical: 'C', taken: 'T', more: 'more', limit: 300);
    expect(long.length, lessThanOrEqualTo(300));
    expect(long, contains('more'));
  });

  test('AP-015: settings move without keys, and what widens the watch is chosen again', () async {
    final old = await loaded('old', key: 'secret~key');
    var prefs = await store({
      'sentinel_theme_preset': 'dark', 'sentinel_l2_after': 30, Planner.scheduleKey('old'): '{"x":1}', 'widget_off': ['old'], 'notice_secret': 'never',
      WatchSettings.key: const WatchSettings(ack: true, names: true, wipe: 6).encode(),
    });
    final text = SettingsBackup.collect(prefs, [old]);
    for (final never in ['secret~key', 'never', 'alice']) {
      expect(text, isNot(contains(never)));
    }
    prefs = await store({});
    final same = Instance(id: 'new', url: old.url, username: 'alice');
    expect(await SettingsBackup.apply(prefs, [same], text), 1);
    expect(prefs.getString('sentinel_theme_preset'), 'dark');
    expect(prefs.getString(Planner.scheduleKey('new')), '{"x":1}');
    expect(prefs.getStringList('widget_off'), ['new']);
    final watch = WatchSettings.of(prefs);
    expect((watch.ack, watch.names, watch.wipe), (false, null, 6));
    await expectLater(SettingsBackup.apply(prefs, [same], 'nonsense'), throwsFormatException);
    await SettingsBackup.apply(prefs, [same], jsonEncode({'v': 1, 'plain': {'sentinel_bio': false}}));
    expect(prefs.containsKey('sentinel_bio'), isFalse, reason: 'only the listed settings are written');
  });

  test('AP-081: the report about the phone can be switched off', () async {
    final a = await api(apiKey: 'k~');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(ClientReport.offKey, true);
    final f = FakeServer();
    ClientReport.reset();
    await f.run(() => ClientReport.send(a));
    expect(f.seen, isEmpty);
  });

  test('AP-061: the documents are of this version', () async {
    final r = await Process.run('bash', ['tool/check_docs.sh']);
    expect(r.exitCode, 0, reason: '${r.stderr}');
  });

}

final SharedPreferences _empty = _NoPrefs();

class _NoPrefs implements SharedPreferences {
  @override
  String? getString(String key) => null;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
