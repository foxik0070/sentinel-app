// The calendar of duties, what is said about the own duty, and the history of notifications.
import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show DynamicLibrary;
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' hide Person;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:sentinel_client/l10n/strings.dart';
import 'package:sentinel_client/screens/duty_screen.dart';
import 'package:sentinel_client/screens/finding_screen.dart';
import 'package:sentinel_client/screens/findings_screen.dart';
import 'package:sentinel_client/screens/more_screen.dart';
import 'package:sentinel_client/screens/notice_history_screen.dart';
import 'package:sentinel_client/screens/notices_screen.dart';
import 'package:sentinel_client/services/background_link.dart';
import 'package:sentinel_client/services/background_service.dart';
import 'package:sentinel_client/services/history.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/notify_link.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/secret_store.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:sentinel_client/widgets/look.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium.dart';

import 'package:sentinel_client/services/direct_link.dart';
import 'package:sentinel_client/services/presence.dart';
import 'helpers.dart';
import 'widget_helpers.dart';

Map<String, Object?> _who(String name, {bool me = false, bool unknown = false}) => {'name': name, 'me': me, 'unknown': unknown};

/// December 2026 as the server shows it: people on working days, the holidays in the old or in the new form.
Map<String, Object?> dutyMonth({bool asNote = false, String today = '2026-12-28', String state = 'ok'}) {
  Map<String, Object?> day(int d) {
    final t = DateTime(2026, 12, d), id = dayKey(t);
    final head = {'day': id, 'from': '${id}T08:00:00+01:00', 'to': '${id}T16:00:00+01:00'};
    if (d >= 24 && d <= 26) return {...head, if (asNote) 'note': 'Vánoční režim', 'l1': asNote ? null : _who('Vánoční režim', unknown: true), 'l2': asNote ? null : _who('Vánoční režim', unknown: true)};
    if (t.weekday > 5 || d == 31) return {'day': id, 'expected': d == 31};
    return {...head, 'note': '', 'l1': _who(d.isEven ? 'Petra Dlouhá-Příkladová' : 'eva / Jan Vzorek'), 'l2': _who(d == 28 || d == 29 ? 'J. Novak' : 'Karel Ukázka', me: d == 28 || d == 29)};
  }

  final days = [for (var d = 1; d <= 31; d++) day(d)];
  return {'today': today, 'current': days[27], 'next': days[28], 'nobody': false, 'hours': '08:00–16:00', 'levels': ['l1', 'l2'], 'month': '2026-12', 'state': state,
    'days': days, 'months': ['2026-12', '2027-01'], 'read': '2026-12-28T09:00:00+01:00', 'error': null};
}

Finder _day(int d) => find.byWidgetPredicate((w) => w is Semantics && (w.properties.label ?? '').contains(RegExp('(^| )$d\\.? (December|prosince)')));
String _label(WidgetTester t, int d) => t.widget<Semantics>(_day(d)).properties.label!;

class _Link implements BackgroundLink {
  @override
  final String state;
  _Link(this.state);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  final log = <MethodCall>[];

  setUpAll(() async {
    final s = await SodiumInit.init(() => DynamicLibrary.open('libsodium.so.23'));
    History.sodium = () async => s;
  });
  setUp(() {
    folder = Directory.systemTemp.createTempSync('history');
    History.place = () async => folder.path;
    log.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('sentinel/background'), (c) async {
      log.add(c);
      return c.method == 'first' ? true : null;
    });
  });
  tearDown(() async {
    await History.trim().timeout(const Duration(seconds: 5), onTimeout: () {}); // the last writes are over
    folder.deleteSync(recursive: true);
  });

  List<String> files() => [for (final f in Directory('${folder.path}/history').existsSync() ? Directory('${folder.path}/history').listSync() : <FileSystemEntity>[]) f.uri.pathSegments.last]..sort();
  Entry entry(String title, DateTime time, {String instance = 'home', String kind = 'high', String key = 'k'}) =>
      Entry(instance, kind, key: key, host: 'web1', title: title, text: 'text of $title', time: time, how: 'rang');
  Future<List<Entry>> read([Set<String> of = const {'home', 'work', History.phone}]) async {
    await History.trim();
    return (await History.read(of))!.all;
  }

  Future<StorageService> two({Map<String, Object> prefs = const {}}) async {
    phone(prefs: {'instances': jsonEncode([stored('home', server), stored('work', work)]), ...prefs}, secrets: {'inst_home_password': 'h~', 'inst_work_password': 'w~'});
    final st = StorageService();
    await st.loadSettings();
    return st;
  }

  group('the calendar', () {
    FakeServer with_(Map<String, Object?> d) => FakeServer()..answers.addAll({'GET /api/v1/issues': {'issues': []}, 'GET /api/duty': d});

    test('surnames, and initials for large letters', () {
      expect([shortNames('Jan Vzorek'), shortNames('eva / Jan Vzorek'), shortNames('J. Novak, Ph.D.'), shortNames('')], ['Vzorek', 'eva, Vzorek', 'Novak', '']);
      expect([shortNames('Jan Vzorek', tight: true), shortNames('eva / Jan Vzorek', tight: true)], ['JV', 'eva JV']);
    });

    for (final asNote in [false, true]) {
      testWidgets('a text that is no person stands once in a day${asNote ? ', as the new server sends it' : ''}', (t) async {
        await scenario(t, with_(dutyMonth(asNote: asNote)), const DutyScreen(), (hub) async {
          await settle(t);
          for (final d in [24, 25, 26]) {
            expect(find.descendant(of: _day(d), matching: find.text('Vánoční režim')), findsOneWidget, reason: '$d');
            expect(_label(t, d), endsWith('December, Vánoční režim'));
          }
          await t.tap(_day(25));
          await settle(t);
          expect(find.text('Vánoční režim'), findsNWidgets(4));
          expect(find.textContaining('(L1)'), findsNWidgets(2), reason: 'only the lines about now and next');
          expect(find.text('L1'), findsNothing);
        });
      });
    }

    testWidgets('a day opens with whole names, levels and hours; the reader hears the same', (t) async {
      await scenario(t, with_(dutyMonth()), const DutyScreen(), (hub) async {
        await settle(t);
        expect(find.textContaining('Now: Petra Dlouhá-Příkladová (L1), J. Novak (L2)'), findsOneWidget);
        expect(find.textContaining('Next tue 29 Dec: '), findsOneWidget);
        expect(_label(t, 28), 'Monday 28 December, today, L1 Petra Dlouhá-Příkladová, L2 J. Novak, your duty');
        expect(_label(t, 31), 'Thursday 31 December, Nobody is written in');
        await t.tap(_day(1));
        await settle(t);
        expect(find.text('eva, Jan Vzorek'), findsOneWidget);
        expect(find.text('L2'), findsOneWidget);
        expect(find.text('The duty is 8:00–16:00.'), findsOneWidget);
      });
    }, skip: DateTime(2026, 12, 28).timeZoneOffset != const Duration(hours: 1)); // the hours are those of the phone

    for (final (name, size, scale) in [('360 dp', const Size(360, 760), 1.0), ('letters 1.6x', const Size(360, 760), 1.6), ('on its side', const Size(760, 360), 1.0), ('on its side, 1.6x', const Size(760, 360), 1.6)]) {
      testWidgets('$name: nothing overflows and the days are big enough', (t) async {
        await t.runAsync(fonts);
        await scenario(t, with_(dutyMonth()), Builder(builder: (c) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: const DutyScreen())), (hub) async {
          t.view.physicalSize = size;
          await settle(t);
          expect(t.takeException(), isNull);
          await t.tap(find.widgetWithText(FilterChip, 'December 2026')); // opened again in this size
          await settle(t);
          final cell = t.getSize(_day(1));
          expect((cell.width >= 44, cell.height >= 48), (true, true), reason: '$cell');
          if (scale > 1 && size.width < 600) expect(find.descendant(of: _day(28), matching: find.text('JN')), findsOneWidget);
          final open = t.getRect(find.byType(SingleChildScrollView).last), today = t.getRect(_day(28));
          expect(open.contains(today.center), isTrue, reason: 'opens at today');
          await t.tap(_day(28));
          await settle(t);
          expect(t.takeException(), isNull);
          expect(find.text('J. Novak'), findsOneWidget);
        });
      });
    }

    testWidgets('old data, a month without a plan, nobody has the duty, not set up', (t) async {
      await scenario(t, with_({...dutyMonth(), 'error': {'code': 'network', 'detail': ''}, 'nobody': true, 'current': null}), const DutyScreen(), (hub) async {
        await settle(t);
        expect(find.textContaining('cannot be read now'), findsOneWidget);
        expect(find.text('Nobody has the duty now'), findsOneWidget);
        expect(_day(28), findsOneWidget, reason: 'the last known plan stays');
      });
      for (final state in ['unread', 'missing']) {
        await scenario(t, with_({...dutyMonth(state: state), 'days': [for (var d = 1; d <= 31; d++) {'day': dayKey(DateTime(2026, 12, d)), 'expected': true}]}), const DutyScreen(), (hub) async {
          await settle(t);
          expect(find.text('There is no plan of duties for this month yet.'), findsOneWidget);
        });
      }
      await scenario(t, FakeServer(), const DutyScreen(), (hub) async {
        await settle(t);
        expect(find.text('This Sentinel has no duties set up.'), findsOneWidget);
      });
    });

    testWidgets('a switch only between the Sentinels that have duties', (t) async {
      Future<void> look(bool both) async {
        final f = with_(dutyMonth());
        if (!both) f.answers['GET /api/duty'] = (http.Request r) async => r.url.host == 'work.example.org' ? http.Response('{}', 404) : http.Response.bytes(utf8.encode(jsonEncode(dutyMonth())), 200, headers: {'content-type': 'application/json; charset=utf-8'});
        await scenario(t, f, const DutyScreen(), two: true, (hub) async {
          await settle(t);
          await t.runAsync(() => Future.wait([for (final s in hub.sessions) s.refreshIssues()]));
          await settle(t);
          expect(find.widgetWithText(FilterChip, 'work.example.org'), both ? findsOneWidget : findsNothing);
        });
      }

      await look(true);
      await look(false);
    });
  });

  group('the own duty', () {
    // 2027-01-04 is a Monday.
    DateTime at(int d, [int h = 0, int m = 0]) => DateTime(2027, 1, d, h, m);
    final duty = [Duty(at(5, 8), at(5, 16), 'L2'), Duty(at(6, 8), at(6, 16), 'L1')];

    test('the words change in the evening, at midnight, at the start and at the end', () {
      String? say(DateTime t) => dutyWords('cs', duty.take(1).toList(), t);
      expect([say(at(4, 17, 59)), say(at(4, 18)), say(at(5)), say(at(5, 7, 59)), say(at(5, 8)), say(at(5, 15, 59)), say(at(5, 16))], [
        null, 'Zítra máte službu L2 od 8:00', 'Dnes máte službu L2 od 8:00', 'Dnes máte službu L2 od 8:00', 'Máte službu L2 do 16:00', 'Máte službu L2 do 16:00', null,
      ]);
      var t = at(4, 12);
      final changes = <DateTime>[];
      for (DateTime? n = t; (n = Duty.nextChange(duty.take(1).toList(), t)) != null;) {
        changes.add(t = n!);
      }
      expect(changes, [at(4, 18), at(5), at(5, 8), at(5, 16)]);
      expect(dutyWords('en', duty, at(5, 9), app: true), 'You are on duty L2 today until 16:00');
    });

    test('days without a gap and both levels at once are one duty', () {
      final week = [for (var d = 4; d < 9; d++) Duty(at(d), at(d + 1), 'L2')];
      expect(Duty.joined(week).map((d) => (d.from, d.to)), [(at(4), at(9))]);
      expect(dutyWords('cs', week, at(6, 12)), 'Máte službu L2 do so 0:00');
      expect(dutyWords('cs', [Duty(at(5), at(6), 'L1'), Duty(at(5), at(6), 'L2')], at(5, 12)), 'Máte službu L1+L2 do 24:00');
    });

    test('a holiday says nothing to anybody, in the old and in the new form', () {
      final day = {'from': '2026-12-24T08:00:00+01:00', 'to': '2026-12-24T16:00:00+01:00'};
      expect(Duty.mine([{...day, 'l1': _who('Svátek', unknown: true, me: true), 'l2': _who('Svátek', unknown: true, me: true)}]), isEmpty);
      expect(Duty.mine([{...day, 'note': 'Svátek', 'l1': null, 'l2': null}]), isEmpty);
      expect(Duty.note({'l1': _who('ABC', unknown: true), 'l2': _who('DEF', unknown: true)}), '');
      expect(Duty.mine([{...day, 'l1': _who('eva'), 'l2': _who('J. Novak', me: true)}]).single.level, 'L2');
      expect(dutyNames({'note': 'Svátek', 'l1': null, 'l2': null}), '');
    });

    Iterable<Map> dutyPlans() => planned.values.where((p) => '${(p['platformSpecifics'] as Map)['channelId']}'.endsWith('_duty'));
    Future<void> set(Instance i, List<Duty> all) => Planner.setDuty(i, {for (final d in all) dayKey(d.from).substring(0, 7): [for (final x in all) if (dayKey(x.from).substring(0, 7) == dayKey(d.from).substring(0, 7)) x]});

    test('one reminder in the evening by the schedule, one at the start with a sound; they go with the duty or the switch', () async {
      final now = DateTime.now(), start = DateTime(now.year, now.month, now.day + 3, 8), mine = Duty(start, start.add(const Duration(hours: 8)), 'L2');
      final st = await two(prefs: {Planner.scheduleKey('home'): const Schedule(week: Schedule.working).encode()}), i = st.byId('home')!;
      await set(i, [mine]);
      expect(i.duty, hasLength(1));
      expect(dutyPlans().map((p) => (p['title'], (p['platformSpecifics'] as Map)['silent'], (p['platformSpecifics'] as Map)['importance'])),
          unorderedEquals([('sentinel.example.org: You are on duty L2 tomorrow', true, Importance.defaultImportance.value), ('sentinel.example.org: Your duty L2 begins', false, Importance.defaultImportance.value)]));
      expect(dutyPlans().map((p) => p['body']), unorderedEquals(['From 8:00 until 16:00.', 'Until 16:00.']));
      final before = Map.of(planned);
      await st.plan();
      expect([for (final id in planned.keys) identical(planned[id], before[id])], everyElement(isTrue));
      await st.setDutyReminders(false);
      expect(dutyPlans(), isEmpty);
      await st.setDutyReminders(true);
      expect(dutyPlans(), hasLength(2));
      final month = dayKey(start).substring(0, 7);
      await Planner.setDuty(i, {'1999-01': const []});
      expect(dutyPlans(), hasLength(2), reason: 'nothing was read about its month');
      await Planner.setDuty(i, {month: const []});
      expect([...dutyPlans(), ...i.duty], isEmpty, reason: 'somebody else has it now');
      expect(log.where((c) => c.method == 'send' && c.arguments['name'] == 'duty'), isNotEmpty, reason: 'the permanent notification hears of it');
    });

    test('the message of Sentinel about the start takes the place of the planned one', () async {
      final st = await two(), i = st.byId('home')!, prefs = await SharedPreferences.getInstance(), now = DateTime.now();
      final from = now.add(const Duration(minutes: 1));
      final plan = planOf(i, 'en', const Schedule(), [Duty(from, from.add(const Duration(hours: 1)), 'L2')], const [], now);
      expect(plan.map((p) => p.title), [endsWith('Your duty L2 begins')]);
      expect(planOf(i, 'en', const Schedule(), [Duty(from, from.add(const Duration(hours: 1)), 'L2')], const [], now, told: now), isEmpty);
      final d = Duty(now.subtract(const Duration(seconds: 30)), now.add(const Duration(hours: 1)), 'L2');
      await prefs.setString(Planner.dutyKey('home'), jsonEncode([d]));
      active['duty home ${d.from.millisecondsSinceEpoch}'] = {'id': 1, 'tag': 'x', 'channel': 'inst_home_duty', 'at': 0, 'own': true};
      await Planner.dutyBegan(FlutterLocalNotificationsPlugin(), prefs, i, now);
      expect(active, isEmpty);
    });

    test('a locked phone shows only the word and the Sentinel', () async {
      final st = await two(), said = <Object?>[];
      active['duty work 5'] = {'id': 9, 'tag': 'duty work 5', 'channel': 'inst_work_duty', 'at': 0, 'own': true};
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(const MethodChannel('sentinel/lock_screen'), (c) async {
        if (c.method == 'active') return active.values.toList();
        said.add(c.arguments['title']);
        return true;
      });
      await lockDuty(st.instances);
      await lockDuty(st.instances);
      expect(said, ['Duty, work.example.org']);
    });

    test('the permanent notification: from the stored days, without a connection, and the next check at the change', () async {
      final now = DateTime.now(), d = Duty(now.subtract(const Duration(hours: 1)), now.add(const Duration(minutes: 5)), 'L2');
      phone(prefs: {'instances': jsonEncode([stored('home', 'http://127.0.0.1:1', background: true), stored('work', work)]), Planner.dutyKey('home'): jsonEncode([d])}, secrets: {'inst_home_password': 'h~'});
      onStart();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      Map said() => log.lastWhere((c) => c.method == 'say').arguments as Map;
      expect(said()['title'], startsWith('You are on duty L2 until '));
      expect(said()['title'], endsWith('(127.0.0.1)'));
      expect(said()['text'], allOf(contains('127.0.0.1: '), contains('work.example.org: ')));
      void message(String name) => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
          'sentinel/background', const StandardMethodCodec().encodeMethodCall(MethodCall('message', {'name': name, 'data': null})), (_) {});
      message('check');
      await Future<void>.delayed(const Duration(milliseconds: 800));
      final next = log.where((c) => c.method == 'next').last.arguments as int;
      expect(next, inInclusiveRange(290000, 302000));
      await (await SharedPreferences.getInstance()).remove(Planner.dutyKey('home'));
      message('duty');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(said()['title'], isNull);
      await (await SharedPreferences.getInstance()).setString('instances', '[]');
      message('settingsChanged'); // ends its connections
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });

    testWidgets('a line in Findings for the person on duty; the days are read from the calendar', (t) async {
      final now = DateTime.now(), id = dayKey(now), from = dayOf(now), to = DateTime(now.year, now.month, now.day + 1);
      Map<String, Object?> month(bool me) => {'month': id.substring(0, 7), 'months': [id.substring(0, 7)], 'state': 'ok', 'today': id, 'current': null, 'next': null,
        'days': [{'day': id, 'from': from.toUtc().toIso8601String(), 'to': to.toUtc().toIso8601String(), 'l1': _who('eva'), 'l2': _who('J. Novak', me: me)}]};
      final f = FakeServer()..answers['GET /api/duty'] = month(true);
      await scenario(t, f, const FindingsScreen(), (hub) async {
        await settle(t);
        await t.runAsync(() => hub.current!.refreshIssues());
        await settle(t);
        expect(find.text('You are on duty L2 today until 24:00'), findsOneWidget);
        await t.tap(find.text('You are on duty L2 today until 24:00'));
        await settle(t);
        expect(find.byType(DutyScreen), findsOneWidget);
      });
      f.answers['GET /api/duty'] = month(false);
      await scenario(t, f, const FindingsScreen(), (hub) async {
        await settle(t);
        expect(find.textContaining('on duty'), findsNothing);
      });
    });

    testWidgets('one switch, on by default', (t) async {
      await scenario(t, FakeServer(), const NoticesScreen(), (hub) async {
        await settle(t);
        final s = find.descendant(of: find.widgetWithText(ListTile, 'Remind me of my duty'), matching: find.byType(Switch));
        expect(t.widget<Switch>(s).value, isTrue);
        await t.runAsync(() async => t.widget<Switch>(s).onChanged!(false));
        await settle(t);
        expect(storage.dutyReminders, isFalse);
      });
    });
  });

  group('the states in the permanent notification', () {
    BackgroundLink link(String state) => _Link(state);
    test('a connection to the notification service says nothing about the Sentinel', () {
      List<String> said(String state, List<String?> app, [String? seen]) => [for (final m in app) linkWords(link(state), m, seen)];
      expect(said('bg_listening', [null, 'connecting', 'locked', 'notices', 'none', 'live']),
          ['mode_notices', 'mode_notices', 'mode_notices', 'mode_notices', 'mode_notices', 'mode_live']);
      expect(said('bg_listening', [null, 'refused', 'badCert'], 'live'), ['mode_live', 'mode_refused', 'mode_badCert']);
      expect(said('bg_listening', [null, 'live'], 'refused'), ['mode_refused', 'mode_live']); // the app knows better
      expect(said('bg_listening', [null, 'none'], 'live'), ['mode_live', 'mode_notices']);
      expect(said('bg_listening', [null], 'none'), ['mode_notices']);
      expect(said('bg_offline', [null, 'notices', 'live', 'refused']), ['mode_none', 'mode_none', 'bg_broken_line', 'mode_refused']);
      expect(said('bg_offline', [null], 'live'), ['bg_broken_line']); // it answers, but nothing would ring
      expect(said('nt_unauthorized', [null, 'live']), ['nt_unauthorized', 'nt_unauthorized']);
    });

    test('a direct connection is the Sentinel itself', () {
      BackgroundLink direct(String state) => DirectLink(Instance(id: 'd'), () {}, (_) async {}, () async {})..state = state;
      expect([for (final m in [null, 'none', 'refused']) linkWords(direct('bg_listening'), m)], ['mode_live', 'mode_live', 'mode_refused']);
      expect([for (final m in [null, 'live']) linkWords(direct('bg_offline'), m)], ['mode_none', 'mode_live']);
    });

    test('without a connection of the service only what was found out is said', () {
      expect([for (final m in [null, 'live', 'notices', 'refused']) restWords(m)], ['bg_unpaired', 'mode_live', 'bg_unpaired', 'mode_refused']);
      expect([for (final s in ['live', 'none', 'badCert']) restWords(null, s)], ['mode_live', 'mode_none', 'mode_badCert']);
    });

    test('one word for all only when they are in the same state', () {
      String line(List<String> keys) => stateLine([for (final (n, k) in keys.indexed) (name: ['Doma', 'Práce'][n], words: S.tr('cs', k))]);
      expect(line(['mode_live', 'mode_notices']), 'Doma: připojeno · Práce: jen upozornění');
      expect(line(['mode_live', 'mode_live']), 'Připojeno · Doma, Práce');
      expect(line(['mode_notices', 'mode_notices']), 'Jen upozornění · Doma, Práce');
      expect(line(['mode_live', 'mode_none']), 'Doma: připojeno · Práce: bez spojení');
      expect(line(['bg_unpaired', 'bg_unpaired']), 'Upozornění nespárovaná · Doma, Práce');
      expect(line(['mode_live']), 'Doma: připojeno');
      expect(line([]), '');
    });

    test('the service asks a Sentinel whether it answers, never with the password', () async {
      final i = await signedIn(apiKey: 'k'), p = Presence(), start = DateTime(2026, 12, 28, 12);
      Object answer = <String, Object>{};
      final f = FakeServer()..answers['GET /api/status_check'] = (http.Request r) async => answer is int
          ? http.Response('', answer as int, headers: {'location': '/login'})
          : http.Response('{}', 200, headers: {'content-type': 'application/json'});
      String? now([Duration after = Duration.zero]) => p.of(i, start.add(after));
      await f.run(() async {
        expect(now(), isNull);
        await p.look([i], now: start);
        await p.look([i], now: start.add(const Duration(minutes: 4)));
        expect((now(), f.seen.length), ('live', 1));
        expect(f.seen.single.headers['X-API-Key'], 'k');
        expect(f.seen.single.headers.containsKey('Authorization'), isFalse);
        expect(now(const Duration(minutes: 21)), isNull, reason: 'an old answer is not a present one');
        p.clear(); // another network
        expect(now(), isNull);
        f.dead = true;
        await p.look([i], now: start);
        expect(now(), 'none');
        f.dead = false;
        answer = 302; // to the sign-in page
        await p.look([i], now: start.add(const Duration(minutes: 6)));
        await p.look([i], now: start.add(const Duration(minutes: 12)));
        expect(now(const Duration(minutes: 12)), 'refused');
        expect(f.seen.length, 3, reason: 'a refused key is not tried again');
      });
    });

    test('without a key the answer to nobody shows that it is there; a page of somebody else does not', () async {
      final i = await signedIn(), p = Presence(), at = DateTime(2026, 12, 28, 12);
      final f = FakeServer()..answers['GET /api/status_check'] = 401;
      await f.run(() async {
        await p.look([i], now: at);
        expect(p.of(i, at), 'live');
        expect(f.seen.single.headers.keys, isNot(contains('Authorization')));
        f.answers['GET /api/status_check'] = http.Response('<html>sign in to the hotel</html>', 200);
        p.clear();
        await p.look([i], now: at);
        expect(p.of(i, at), 'none');
      });
    });

    test('what the app reported ends with a change of the network and when the app is left', () async {
      phone(prefs: {'instances': jsonEncode([stored('home', 'http://127.0.0.1:1', background: true), stored('work', work)])}, secrets: {'inst_home_password': 'h~'});
      onStart();
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      Future<String> after(String name, [Object? data]) async {
        unawaited(TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.handlePlatformMessage(
            'sentinel/background', const StandardMethodCodec().encodeMethodCall(MethodCall('message', {'name': name, 'data': data})), (_) {}));
        await Future<void>.delayed(const Duration(milliseconds: 200));
        return (log.lastWhere((c) => c.method == 'say').arguments as Map)['text'] as String;
      }

      const live = {'home': 'live', 'work': 'live'};
      expect(await after('modes', live), 'Connected · 127.0.0.1, work.example.org');
      expect(await after('network'), '127.0.0.1: no connection · work.example.org: notifications not paired');
      expect(await after('modes', live), startsWith('Connected'));
      expect(await after('modes', const <String, String>{}), isNot(contains('onnected')));
      await (await SharedPreferences.getInstance()).setString('instances', '[]');
      await after('settingsChanged');
    });

    testWidgets('an answer that comes after the app was left reports nothing', (t) async {
      await scenario(t, FakeServer()..answers['GET /api/v1/issues'] = {'issues': []}, const SizedBox(), (hub) async {
        await settle(t);
        Iterable<MethodCall> modes() => log.where((c) => c.method == 'send' && c.arguments['name'] == 'modes');
        expect(modes().last.arguments['data'], isNotEmpty);
        hub.paused();
        await t.runAsync(() => hub.current!.refreshIssues());
        await settle(t);
        expect(modes().last.arguments['data'], isEmpty);
        hub.resumed();
        await t.runAsync(() => hub.current!.refreshIssues());
        await settle(t);
        expect(modes().last.arguments['data'], isNotEmpty);
      });
    });
  });

  group('the history', () {
    test('is encrypted, the newest first, and nothing of it is in the settings', () async {
      await two();
      final now = DateTime.now();
      unawaited(History.add(entry('secret one', now.subtract(const Duration(hours: 1)))));
      unawaited(History.add(entry('two', now, instance: 'work', kind: 'critical')));
      expect((await read()).map((e) => (e.instance, e.title, e.kind, e.text)), [('work', 'two', 'critical', 'text of two'), ('home', 'secret one', 'high', 'text of secret one')]);
      for (final f in Directory('${folder.path}/history').listSync().whereType<File>()) {
        expect(latin1.decode(f.readAsBytesSync()), isNot(contains('secret')));
        expect(f.path, isNot(contains('half')));
      }
      expect('${{for (final k in (await SharedPreferences.getInstance()).getKeys()) k: (await SharedPreferences.getInstance()).get(k)}}', isNot(contains('secret one')));
    });

    test('at most 30 days and 500; what is planned does not count', () async {
      await two();
      final now = DateTime.now(), d = Directory('${folder.path}/history')..createSync();
      for (var n = 0; n < 520; n++) {
        File('${d.path}/${now.subtract(Duration(minutes: n)).millisecondsSinceEpoch}-home-r$n').writeAsStringSync('x');
      }
      File('${d.path}/${now.subtract(const Duration(days: 31)).millisecondsSinceEpoch}-home-raa').writeAsStringSync('x');
      File('${d.path}/${now.add(const Duration(hours: 1)).millisecondsSinceEpoch}-home-p1-1').writeAsStringSync('x');
      File('${d.path}/half-old').writeAsStringSync('x');
      File('${d.path}/half-old').setLastModifiedSync(now.subtract(const Duration(hours: 1)));
      await History.trim();
      expect(files(), hasLength(501));
      expect(files().where((f) => f.endsWith('-raa') || f.endsWith('-r519') || f.startsWith('half')), isEmpty);
      expect(files().where((f) => f.endsWith('-r0') || f.endsWith('-p1-1')), hasLength(2));
    });

    test('two isolates write at once, also the first one of a Sentinel: nothing is lost', () async {
      await two();
      final now = DateTime.now(), d = Directory('${folder.path}/history');
      // The other isolate has the same folder and keystore, and its own row of writes. Here: the first key is being made there.
      d.createSync();
      File('${d.path}/home.key').createSync();
      final wait = Future.wait([History.add(entry('ours', now))]);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await SecretStore.write(History.keyOf('home'), 'ab' * 32);
      await wait;
      expect(await SecretStore.read(History.keyOf('home')), 'ab' * 32, reason: 'the key of the other one is used, not replaced');
      expect((await read()).single.title, 'ours');
      // Files of the other isolate come between ours at any moment.
      final ours = files().firstWhere((f) => f.contains('-home-r')), copy = File('${d.path}/$ours').readAsBytesSync();
      final writes = [for (var n = 0; n < 20; n++) History.add(entry('n$n', now))];
      for (var n = 0; n < 20; n++) {
        File('${d.path}/half-$n').writeAsBytesSync(copy);
        File('${d.path}/half-$n').renameSync('${d.path}/${now.millisecondsSinceEpoch + n}-home-rff$n');
        await Future<void>.delayed(Duration.zero);
      }
      await Future.wait(writes);
      expect(await read(), hasLength(41));
    });

    test('a key that somebody began and did not finish is made again', () async {
      await two();
      Directory('${folder.path}/history').createSync();
      File('${folder.path}/history/home.key').createSync();
      await History.add(entry('x', DateTime.now()));
      expect(await read(), hasLength(1));
      expect(files().where((f) => f.endsWith('.key')), isEmpty);
    });

    test('a broken or stuck storage costs only the history, never the notification or a sign-out', () async {
      final st = await two(), i = st.byId('home')!, prefs = await SharedPreferences.getInstance();
      final out = AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin());
      Notice crit(String e) => Notice(e, 'critical', key: e, title: 'web1', text: 'x', at: DateTime.now(), came: DateTime.now());
      History.place = () async => '/dev/null/nothing';
      expect(await out.announce(crit('a')), Shown.heard);
      expect(await History.read({'home'}), isNotNull);
      History.place = () async => throw PlatformException(code: 'x');
      expect(await out.announce(crit('b')), Shown.heard);
      expect(await History.read({'home'}), isNull);
      await History.trim();
      final never = Completer<String?>();
      History.place = () => never.future;
      expect(await out.announce(crit('c')).timeout(const Duration(seconds: 2)), Shown.heard);
      expect(shown, hasLength(3));
      History.place = () async => folder.path;
      await i.clearSecrets().timeout(const Duration(seconds: 2));
      never.complete(null);
    });

    test('goes with its Sentinel and with the sign-out, not with the pairing; the others stay', () async {
      final st = await two(), now = DateTime.now();
      Future<void> fill() async {
        for (final i in ['home', 'work', History.phone]) {
          await History.add(entry(i, now, instance: i));
        }
      }

      await fill();
      await st.byId('home')!.setPairing(null);
      expect((await read()).map((e) => e.instance), unorderedEquals(['home', 'work', 'phone']));
      final prefs = await SharedPreferences.getInstance(), out = AndroidOutput(st.byId('home')!, prefs, FlutterLocalNotificationsPlugin());
      await out.gone();
      await out.notKnown();
      expect((await read()).map((e) => e.instance), containsAll(['home', 'work', 'phone']), reason: 'a word of the service deletes nothing');
      await st.byId('home')!.clearSecrets();
      expect((await read()).map((e) => e.instance), unorderedEquals(['work', 'phone']));
      expect(await SecretStore.read(History.keyOf('home')), '');
      await fill();
      await st.removeInstance(st.byId('home')!);
      expect((await read()).map((e) => e.instance).toSet(), {'work', 'phone'});
      await History.add(entry('late', now));
      expect((await read()).map((e) => e.instance), isNot(contains('home')), reason: 'one that comes just after the removal');
      expect(files().where((f) => f.contains('home')), isEmpty);
      await History.clear(['work']);
      expect(files(), isEmpty);
    });

    test('says whether it rang, why not, and that it came late', () async {
      final st = await two(), i = st.byId('home')!, prefs = await SharedPreferences.getInstance(), now = DateTime.now();
      final out = AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin());
      Future<(String, bool)> how(Notice n, {bool quietly = false}) async {
        await out.announce(n, quietly: quietly);
        final e = (await read({'home'})).firstWhere((e) => e.title == n.title);
        return (e.how, e.late);
      }

      Notice notice(String t, String kind, {Duration age = Duration.zero}) => Notice(t, kind, key: kind == 'info' ? '' : t, title: t, text: 'x', at: now.subtract(age), came: now);
      expect(await how(notice('a', 'critical')), ('rang', false));
      expect(await how(notice('b', 'high', age: const Duration(hours: 2))), ('rang', true));
      expect(await how(notice('c', 'low')), ('category', false));
      expect(await how(notice('d', 'critical'), quietly: true), ('duty', false));
      muted = 'dnd';
      expect(await how(notice('e', 'critical')), ('phone', false));
      muted = 'silent';
      expect(await how(notice('f', 'high')), ('category', false));
      muted = null;
      await prefs.setString(Planner.scheduleKey('home'), const Schedule(week: Schedule.never, criticalPasses: false).encode());
      expect(await how(notice('g', 'critical')), ('schedule', false));
      await prefs.setString(Planner.dutyKey('home'), jsonEncode([Duty(now.subtract(const Duration(hours: 1)), now.add(const Duration(hours: 1)), 'L2')]));
      expect(await how(notice('h', 'critical')), ('rang_duty', false));
      expect(await how(notice('i', 'info')), ('schedule', false), reason: 'a digest');
    });

    test('what Android shows by itself: reminders appear when their time comes, cancelled ones never', () async {
      await two();
      final now = DateTime.now();
      Coming one(int id, DateTime at, String title, {DateTime Function(DateTime)? step}) => (id: id, at: at, step: step, entry: entry(title, at));
      await History.plan([one(1, now.add(const Duration(milliseconds: 900)), 'soon'), one(2, now.add(const Duration(hours: 1)), 'later')], now);
      expect(await read(), isEmpty);
      await History.plan([one(1, now.add(const Duration(milliseconds: 900)), 'soon'), one(2, now.add(const Duration(hours: 1)), 'changed')], now);
      expect(files(), hasLength(2), reason: 'the old words are gone');
      await Future<void>.delayed(const Duration(seconds: 1));
      await History.plan([], DateTime.now());
      expect((await read()).map((e) => e.title), ['soon']);
      await History.notShown({1});
      expect(await read(), isEmpty, reason: 'the phone was off');
      DateTime day(DateTime t) => t.add(const Duration(days: 1));
      final first = now.subtract(const Duration(days: 3, hours: 1));
      await History.plan([one(3, first, 'daily', step: day)], first.subtract(const Duration(hours: 1)));
      await History.plan([one(3, now.add(const Duration(hours: 23)), 'daily', step: day)], now);
      expect(await read(), hasLength(4), reason: 'also the days when nobody opened the app');
    });

    test('reminders of a finding, of the person and of the duty get into the plan', () async {
      final now = DateTime.now();
      final st = await two(prefs: {'inst_home_cache_notices': jsonEncode([Notice('1', 'critical', key: 'k', title: 'web1', text: 'x', at: now, came: now)])});
      await Planner.setDuty(st.byId('work')!, {'x': [Duty(DateTime(now.year, now.month, now.day + 2, 8), DateTime(now.year, now.month, now.day + 2, 16), 'L1')]});
      await st.setReminders([Reminder('a', 'check the backups', now.add(const Duration(hours: 1)))]);
      await History.trim();
      expect([for (final i in ['home', 'work', 'phone']) files().where((f) => f.contains('-$i-p')).length], [3, 2, 1]);
      expect(await read(), isEmpty);
    });
  });

  group('the screen of the history', () {
    Future<void> fill(WidgetTester t) => t.runAsync(() async {
          final now = DateTime.now(), noon = DateTime(now.year, now.month, now.day - 1, 12);
          await History.add(Entry('home', 'critical', key: 'gone', host: 'web1', title: 'web1', text: 'The disk is full', time: now, how: 'rang'));
          await History.add(Entry('work', 'low', key: 'k2', host: 'db-01', title: 'Old certificate', text: 'x', time: noon, how: 'category', late: true));
          await History.add(Entry('work', 'info', title: 'Weekly digest', text: 'All is well', time: noon.subtract(const Duration(hours: 1)), how: 'schedule'));
          await History.add(Entry(History.phone, 'info', what: 'own', title: 'check the backups', text: '', time: noon.subtract(const Duration(hours: 2))));
        });
    Future<void> reload(WidgetTester t) async {
      await t.runAsync(() => (t.state(find.byType(RefreshIndicator).last) as RefreshIndicatorState).widget.onRefresh());
      await settle(t);
    }

    testWidgets('by days, filters, a finding that is gone shows what was stored', (t) async {
      final f = FakeServer();
      await scenario(t, f, const NoticeHistoryScreen(), two: true, (hub) async {
        await fill(t);
        await reload(t);
        expect(find.byType(SectionTitle), findsNWidgets(2));
        expect(find.textContaining('today, '), findsOneWidget);
        expect([for (final r in t.widgetList<ListRow>(find.byType(ListRow))) r.title], ['The disk is full', 'Old certificate', 'Weekly digest', 'check the backups']);
        expect(find.text('quiet, this kind does not ring, late'), findsOneWidget);
        expect(find.byType(InstanceTag), findsNWidgets(3));
        await t.tap(find.text('Critical 1'));
        await settle(t);
        expect(find.byType(ListRow), findsOneWidget);
        await t.tap(find.text('The disk is full'));
        await settle(t);
        expect(find.byType(FindingScreen), findsOneWidget);
        expect(find.text('The disk is full'), findsWidgets);
        expect(f.seen.where((r) => r.method != 'GET' && !renewsKey(r)), isEmpty, reason: 'nothing is sent anywhere');
        Navigator.pop(t.element(find.byType(FindingScreen)));
        await settle(t);
        await t.tap(find.textContaining('All').first);
        await settle(t);
        await t.tap(find.widgetWithText(FilterChip, 'work.example.org'));
        await t.pump();
        await t.tap(find.textContaining('Critical'), warnIfMissed: false);
        await settle(t);
        expect(find.text('check the backups'), findsNothing);
      });
    });

    testWidgets('a locked Sentinel shows nothing of its history', (t) async {
      await scenario(t, FakeServer(), const NoticeHistoryScreen(), two: true, (hub) async {
        await fill(t);
        storage.byId('work')!.setAuthenticated(false);
        await reload(t);
        expect(find.text('Old certificate'), findsNothing);
        expect(find.textContaining('work.example.org: locked'), findsOneWidget);
        expect(find.text('The disk is full'), findsOneWidget);
      });
    });

    testWidgets('is deleted only after a question', (t) async {
      await scenario(t, FakeServer(), const NoticeHistoryScreen(), (hub) async {
        await fill(t);
        await reload(t);
        await t.tap(find.byTooltip('Delete the history'));
        await settle(t);
        await t.tap(find.text('Cancel'));
        await settle(t);
        expect(files(), isNotEmpty);
        // Files are not of the clock of the test.
        await t.runAsync(() async {
          t.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.delete_outline_rounded)).onPressed!(); // not waited for: it asks first
        });
        await settle(t);
        await t.tap(find.widgetWithText(FilledButton, 'Delete'));
        await settle(t);
        await settle(t);
        await settle(t);
        expect(files(), isEmpty);
        expect(find.text('No notifications yet'), findsOneWidget);
      });
    });

    for (final scale in [1.0, 1.6]) {
      testWidgets('360 dp, letters ${scale}x: nothing overflows', (t) async {
        await t.runAsync(fonts);
        await scenario(t, FakeServer(), two: true, Builder(builder: (c) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: const NoticeHistoryScreen())), (hub) async {
          t.view.physicalSize = const Size(360, 760);
          await fill(t);
          await reload(t);
          expect(find.byType(ListRow), findsWidgets);
          expect(t.takeException(), isNull);
        });
      });
    }

    testWidgets('is in More next to the notifications', (t) async {
      await scenario(t, FakeServer(), const MoreScreen(), (hub) async {
        await settle(t);
        await t.tap(find.text('Notification history'));
        await settle(t);
        expect(find.byType(NoticeHistoryScreen), findsOneWidget);
      });
    });
  });

  test('every kind and reason has its words', () {
    for (final k in ['again', 'own', 'summary', 'duty', 'chat', 'resolved', 'status', 'info']) {
      expect(S.tr('cs', 'hi_k_$k'), isNot('hi_k_$k'));
    }
    for (final k in ['rang', 'rang_duty', 'schedule', 'duty', 'category', 'phone', 'hidden']) {
      expect(S.tr('cs', 'hi_$k'), isNot('hi_$k'));
    }
  });
}
