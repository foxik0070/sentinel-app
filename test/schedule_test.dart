// When a notification rings, what is planned in Android, reminders. The hours are those of the phone.
// The tests of the summer time need TZ=Europe/Prague and are skipped elsewhere.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentinel_client/services/background_service.dart';
import 'package:sentinel_client/screens/reminders_screen.dart';
import 'package:sentinel_client/screens/schedule_screen.dart';
import 'package:sentinel_client/services/instance.dart';
import 'package:sentinel_client/services/notifier.dart';
import 'package:sentinel_client/services/planner.dart';
import 'package:sentinel_client/services/schedule.dart';
import 'package:sentinel_client/services/storage_service.dart';
import 'package:sentinel_client/services/stored_notices.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';
import 'widget_helpers.dart';

const _never = Schedule(week: Schedule.never), _work = Schedule(week: Schedule.working);
// 2027-01-04 is a Monday.
DateTime at(int d, [int h = 0, int m = 0]) => DateTime(2027, 1, d, h, m);
Duty duty(DateTime from, DateTime to, [String level = 'L2']) => Duty(from, to, level);
Notice notice(String event, String kind, DateTime came, {String key = ''}) =>
    Notice(event, kind, title: 'T $event', text: 'text $event', key: key.isEmpty ? 'k$event' : key, at: came, came: came);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the rule', () {
    test('(time, schedule, kind, duty) gives ring, silent or summary', () {
      const strict = Schedule(week: Schedule.working, criticalPasses: false);
      final l2 = [duty(at(4, 18), at(4, 20))], l1 = [duty(at(4, 18), at(4, 20), 'L1')];
      for (final (t, s, kind, d, want) in <(DateTime, Schedule, String, List<Duty>, Ring)>[
        (at(4, 10), _work, 'low', [], Ring.ring),
        (at(4, 8), _work, 'low', [], Ring.ring), // the start belongs to the hours
        (at(4, 16), _work, 'low', [], Ring.summary), // the end does not
        (at(4, 7, 59), _work, 'high', [], Ring.summary),
        (at(4, 19), _work, 'critical', [], Ring.ring),
        (at(4, 19), strict, 'critical', [], Ring.summary),
        (at(4, 19), strict, 'critical', l2, Ring.ring), // the duty beats "everything quiet"
        (at(4, 19), strict, 'high', l2, Ring.summary), // but only for critical ones
        (at(4, 20), strict, 'critical', l2, Ring.summary), // and only during it
        (at(4, 19), strict, 'critical', l1, Ring.summary), // L1 is only shown
        (at(4, 19), _work, 'resolved', [], Ring.silent),
        (at(4, 19), _work, 'info', [], Ring.silent),
        (at(4, 19), _work, 'status', [], Ring.ring), // the notifications themselves do not work: like a critical one
        (at(4, 19), strict, 'status', [], Ring.summary),
        (at(4, 3), const Schedule(), 'low', [], Ring.ring), // a new Sentinel: always
        (at(4, 10), _never, 'medium', [], Ring.summary),
        (at(4, 10), _never, 'critical', [], Ring.ring),
      ]) {
        expect(ringOf(t, s, kind, d), want, reason: '$t $kind ${s.encode()}');
      }
    });

    test('an exception beats the week, for the whole day', () {
      final s = _work.copyWith(exceptions: {
        '2027-01-05': const DayException([]), '2027-01-09': const DayException([Hours.allDay]), '2027-01-06': const DayException([Hours(600, 720), Hours(780, 840)]),
      });
      expect([for (final t in [at(5, 10), at(9, 3), at(6, 9), at(6, 11), at(6, 12, 30), at(6, 13), at(7, 9)]) s.isActive(t)], [false, true, false, true, false, true, true]);
      expect([for (final d in [4, 5, 9, 6]) s.kindOf(at(d))], [DayKind.week, DayKind.off, DayKind.onCall, DayKind.own]);
    });

    test('hours over midnight go to the next morning, but not into a day with its own exception', () {
      final s = Schedule(week: [for (var i = 0; i < 7; i++) const [Hours(1320, 360)]]); // 22 to 6
      expect([for (final h in [5, 6, 21, 22]) s.isActive(at(5, h))], [true, false, false, true]);
      final off = s.copyWith(exceptions: {'2027-01-05': const DayException([])});
      expect([off.isActive(at(4, 23, 59)), off.isActive(at(5, 0)), off.isActive(at(5, 23)), off.isActive(at(6, 1)), off.isActive(at(6, 22))], [true, false, false, false, true]);
      expect(off.quietSince(at(5, 12)), at(5, 0));
    });

    test('the next start and the last end, over a weekend, months and nothing at all', () {
      expect(_work.nextStart(at(8, 17)), at(11, 8));
      expect(_work.quietSince(at(10, 12)), at(8, 16));
      expect(_work.nextStart(DateTime(2027, 1, 29, 17)), DateTime(2027, 2, 1, 8));
      expect(_work.nextStart(DateTime(2027, 12, 31, 17)), DateTime(2028, 1, 3, 8));
      expect(_never.nextStart(at(4)), isNull);
      expect(_never.quietSince(at(4)), isNull);
    });

    test('Czech holidays, with Easter', () {
      expect([for (final y in [2024, 2025, 2026, 2027, 2028, 2038]) dayKey(easterSunday(y))], ['2024-03-31', '2025-04-20', '2026-04-05', '2027-03-28', '2028-04-16', '2038-04-25']);
      expect(czechHoliday(DateTime(2027, 3, 26)), 'hol_good_friday');
      expect(czechHoliday(DateTime(2027, 3, 29, 15)), 'hol_easter_monday');
      expect(czechHoliday(DateTime(2027, 3, 28)), isNull);
      var n = 0;
      for (var d = DateTime(2027); d.year == 2027; d = addDays(d, 1)) {
        if (czechHoliday(d) != null) n++;
      }
      expect(n, 13);
      final s = _work.copyWith(holidays: true);
      expect(s.isActive(DateTime(2027, 9, 28, 10)), isFalse);
      expect(_work.isActive(DateTime(2027, 9, 28, 10)), isTrue);
      expect(s.copyWith(exceptions: {'2027-09-28': const DayException([Hours.allDay])}).isActive(DateTime(2027, 9, 28, 10)), isTrue);
    });

    test('is stored whole; a damaged setting rings', () {
      final s = _work.copyWith(exceptions: {'2027-01-05': const DayException([Hours(1320, 360)], note: 'noc')}, holidays: true, criticalPasses: false, remindAfter: 0);
      final again = Schedule.decode(s.encode());
      expect(again.encode(), s.encode());
      expect(again.exceptions['2027-01-05']!.note, 'noc');
      for (final bad in [null, '', '{}', '[]', '{"week": [[]]}', '{"week": 1}']) {
        expect(Schedule.decode(bad).isActive(at(4, 3)), isTrue, reason: '$bad');
      }
      expect(Duty.decode('junk'), isEmpty);
    });

    final prague = DateTime(2027, 1, 1).timeZoneOffset == const Duration(hours: 1) && DateTime(2027, 7, 1).timeZoneOffset == const Duration(hours: 2);
    test('summer and winter time', () {
      const s = Schedule(week: [[Hours(60, 240)], [Hours(60, 240)], [Hours(60, 240)], [Hours(60, 240)], [Hours(60, 240)], [Hours(60, 240)], [Hours(60, 240)]]); // 1 to 4
      Duration length(DateTime day) => s.quietSince(addDays(day, 1))!.difference(s.nextStart(day)!);
      expect([length(DateTime(2027, 3, 27)), length(DateTime(2027, 3, 28)), length(DateTime(2027, 10, 31))], const [Duration(hours: 3), Duration(hours: 2), Duration(hours: 4)]);
      // 2:30 comes twice in the autumn, both are inside; in the spring it does not exist and the hours still end at 4.
      final twice = DateTime.utc(2027, 10, 31, 0, 30).toLocal(), second = DateTime.utc(2027, 10, 31, 1, 30).toLocal();
      expect([twice.hour, second.hour, s.isActive(twice), s.isActive(second)], [2, 2, true, true]);
      expect(_work.nextStart(DateTime(2027, 3, 26, 17)), DateTime(2027, 3, 29, 8));
      final daily = Reminder('r', 'x', DateTime(2027, 3, 1, 10), repeat: 'daily');
      expect([for (final t in daily.next(DateTime(2027, 3, 27, 9), 3)) (t.day, t.hour, t.toUtc().hour)], [(27, 10, 9), (28, 10, 8), (29, 10, 8)]);
      // the duty is a moment: 8:00+02:00 is 7 in the winter
      expect(Duty.decode('[{"from": "2027-01-04T08:00:00+02:00", "to": "2027-01-04T16:00:00+02:00", "level": "L2"}]').single.from, at(4, 7));
    }, skip: prague ? null : 'needs TZ=Europe/Prague');
  });

  group('what is planned', () {
    Instance home() => Instance(id: 'home', name: 'Práce', url: server);

    test('a critical one three times, only when it may ring then', () {
      expect(remindersOf(at(4, 10), const Schedule(), []), [at(4, 10, 15), at(4, 10, 30), at(4, 10, 45)]);
      expect(remindersOf(at(4, 10), const Schedule(remindAfter: 0), []), isEmpty);
      expect(remindersOf(at(4, 15, 40), _work.copyWith(criticalPasses: false), []), [at(4, 15, 55)]);
      expect(remindersOf(at(4, 15, 40), _work.copyWith(criticalPasses: false), [duty(at(4, 16, 20), at(4, 17))]), [at(4, 15, 55), at(4, 16, 25)]);
    });

    test('the summary counts what came quietly since the last hours and is still open', () {
      final now = at(10, 12), s = _work;
      final all = [notice('1', 'high', at(8, 17)), notice('2', 'low', at(9, 3)), notice('3', 'critical', at(9, 4)), notice('4', 'high', at(8, 15))];
      final sum = summaryOf(now, s, [], all)!;
      expect((sum.at, sum.count, sum.since, sum.troubles.length), (at(11, 8), 2, at(8, 16), 0));
      expect(summaryOf(now, s, [], [all[2], all[3]]), isNull);
      expect(summaryOf(now, s, [], []), isNull);
      expect(summaryOf(at(8, 12), s, [], all), isNull, reason: 'it rings now');
      expect(summaryOf(now, _never, [], all), isNull);
      final plan = planOf(home(), 'cs', s, [], all, now).where((p) => p.name.startsWith('summary')).single;
      expect(plan.title, 'Práce: 2 nálezy od pátku 16:00');
      expect(sinceWords('cs', at(1, 16), at(11, 8)), 'od 1. 1. 16:00');
      expect(sinceWords('en', at(1, 16), at(11, 8)), 'since 1 Jan 16:00');
    });

    test('reminders of the person: month ends, weekdays, once', () {
      final monthly = Reminder('r', 'x', DateTime(2027, 1, 31, 10), repeat: 'monthly');
      expect([for (final t in monthly.next(DateTime(2027, 1, 31, 11), 4)) dayKey(t)], ['2027-02-28', '2027-03-31', '2027-04-30', '2027-05-31']);
      expect(dayKey(monthly.next(DateTime(2028, 2, 1), 1).single), '2028-02-29');
      final weekly = Reminder('r', 'x', at(1, 10), repeat: 'weekly', days: const [1, 3]);
      expect(weekly.next(at(4, 10), 3), [at(6, 10), at(11, 10), at(13, 10)]);
      expect(Reminder('r', 'x', at(4, 10)).next(at(4, 10), 5), isEmpty);
      final own = Reminder.fromJson(jsonDecode(jsonEncode(weekly.toJson())) as Map<String, dynamic>);
      expect([own.at, own.days, jsonEncode(own.toJson()).contains('Z"')], [at(1, 10), [1, 3], false]);
      final later = Reminder('r', 'x', at(4, 10), instance: 'home', key: 'k');
      expect(jsonEncode(later.toJson()), contains('Z"'), reason: 'a moment, not an hour of the day');
      expect(Reminder.fromJson(later.toJson()).at, at(4, 10));
      expect(laterTimes(at(4, 15)).keys, ['later_hour', 'later_evening', 'later_morning']);
      expect(laterTimes(at(4, 22))['later_morning'], at(5, 8));
      expect(laterTimes(at(4, 2)), {'later_hour': at(4, 3), 'later_this_morning': at(4, 8)});
    });
  });

  group('in Android', () {
    Iterable<String> titles() => (planned.values.map((p) => '${p['title']}').toList()..sort());

    Future<StorageService> start(Schedule s, {List<Notice> notices = const []}) async {
      zone = 'Europe/Prague';
      phone(prefs: {
        'instances': jsonEncode([stored('home', server), stored('work', work)]),
        Planner.scheduleKey('home'): s.encode(), 'inst_home_cache_notices': jsonEncode(notices),
      }, secrets: {'inst_home_password': 'h~', 'inst_work_password': 'w~'});
      final st = StorageService();
      await st.loadSettings();
      await st.plan();
      return st;
    }

    test('nothing twice, a seen finding is forgotten, another Sentinel is not touched', () async {
      final now = DateTime.now();
      final st = await start(const Schedule(), notices: [notice('1', 'critical', now), notice('2', 'critical', now), notice('3', 'high', now)]);
      expect(planned, hasLength(6));
      final before = Map.of(planned);
      await st.plan();
      expect([for (final id in planned.keys) identical(planned[id], before[id])], everyElement(isTrue), reason: 'the same plan is left alone');
      await Planner.seen(st.byId('work')!, 'k1');
      expect(planned, hasLength(6));
      await Planner.seen(st.byId('home')!, 'k1');
      expect(planned, hasLength(3));
      await Planner.closed(st.byId('home')!, {'k2'}, now.add(const Duration(seconds: 1)));
      expect(planned, hasLength(3));
      await Planner.closed(st.byId('home')!, {}, now.subtract(const Duration(seconds: 1)));
      expect(planned, hasLength(3), reason: 'it came after the list was read');
      await Planner.closed(st.byId('home')!, {}, now.add(const Duration(seconds: 1)));
      expect(planned, isEmpty);
      await st.setSchedule(st.byId('home')!, const Schedule(remindAfter: 5));
      expect(planned, isEmpty);
    });

    test('a finding that comes again after it was seen is reminded again, its end takes the reminders away', () async {
      final st = await start(const Schedule()), i = st.byId('home')!, prefs = await SharedPreferences.getInstance();
      final out = AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin(), () {});
      final now = DateTime.now();
      await out.announce(notice('1', 'critical', now));
      expect([shown, planned.length], [['T 1 text 1'], 3]);
      final reminder = planned[Planner.idOf('home', '1')]!, first = active['home 1']!;
      expect((reminder['id'], (reminder['platformSpecifics'] as Map)['tag']), (first['id'], first['tag']), reason: 'the reminder takes the place of the notification');
      await Planner.seen(i, 'k1');
      expect(planned, isEmpty);
      expect(active.keys, isNot(contains('home 1')));
      await out.announce(notice('1', 'critical', now.add(const Duration(seconds: 5))));
      expect(planned, hasLength(3));
      await out.announce(notice('1', 'resolved', now.add(const Duration(seconds: 9))));
      expect(planned, isEmpty);
      expect(StoredNotices.all(prefs, i), isEmpty);
    });

    // A DateTime of Dart gives its offset in the zone of the phone at the moment of the question, also an old one.
    test('another time zone and a clock set back are noticed once', () {
      final t = DateTime.utc(2026, 12, 28, 4);
      phoneOffset = const Duration(hours: 1);
      final w = ClockWatch(_Moment(t));
      DateTime at(int minutes) => _Moment(t.add(Duration(minutes: minutes)));
      expect(w.changed(at(1)), isNull);
      phoneOffset = const Duration(hours: 9);
      expect(w.changed(at(2)), Duration.zero);
      expect(w.changed(at(3)), isNull);
      expect(w.changed(at(-60)), const Duration(minutes: 63));
      expect(w.changed(at(-59)), isNull);
    });

    // Seen in Android 16: it bundles notifications without a group of their own and takes their sound away, and for two
    // minutes after a restart or the airplane mode only reminders, events, alarms and calls may ring.
    test('Android has no reason to take the sound away', () async {
      final st = await start(const Schedule(remindAfter: 5)), i = st.byId('home')!, prefs = await SharedPreferences.getInstance();
      await st.setReminders([Reminder('r', 'x', DateTime.now().add(const Duration(hours: 2)))]);
      final out = AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin(), () {});
      bool rings(Map p) => p['category'] == 'reminder' && '${p['groupKey'] ?? ''}'.isNotEmpty && p['silent'] != true;
      for (final kind in ['critical', 'status']) {
        await out.announce(notice(kind, kind, DateTime.now()));
        expect(rings(lastDetails), isTrue, reason: kind);
      }
      await out.announce(notice('h', 'high', DateTime.now()));
      expect(lastDetails['category'], isNull, reason: 'the others wait like those of any app');
      expect(planned, hasLength(4));
      for (final p in planned.values) {
        expect(rings(p['platformSpecifics'] as Map), isTrue, reason: '${p['title']}');
      }
    });

    test('a reminder Android has not brought yet is left to come', () async {
      final now = DateTime.now();
      final st = await start(const Schedule(remindAfter: 5), notices: [notice('1', 'critical', now.subtract(const Duration(minutes: 2)))]);
      expect(planned, hasLength(3));
      // four minutes later the first one is due and Android still has it
      final prefs = await SharedPreferences.getInstance(), i = st.byId('home')!, first = Planner.idOf('home', '1');
      await StoredNotices.move(prefs, i, const Duration(minutes: 4));
      planned[first] = {...planned[first]!, 'payload': jsonEncode({'w': now.subtract(const Duration(minutes: 1)).toUtc().toIso8601String(), 'p': ''})};
      await st.plan();
      expect(planned.keys, containsAll([for (var k = 0; k < 3; k++) Planner.idOf('home', '1', k)]));
    });

    // Nobody has to run after the notification has come: the phone sleeps, or the app alone has shown it.
    test('all reminders are planned at once, also 5 minutes apart; reading takes every one away, shown or planned', () async {
      final st = await start(const Schedule(remindAfter: 5)), i = st.byId('home')!, prefs = await SharedPreferences.getInstance(), now = DateTime.now();
      final cancelled = <int>{}, messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      await AndroidOutput(i, prefs, FlutterLocalNotificationsPlugin(), () {}).announce(notice('1', 'critical', now));
      expect([for (var k = 0; k < 3; k++) (Planned.timeOf('${planned[Planner.idOf('home', '1', k)]!['payload']}')!.difference(now).inSeconds / 60).round()], [5, 10, 15]);
      expect([for (var k = 0; k < 3; k++) (planned[Planner.idOf('home', '1', k)]!['platformSpecifics'] as Map)['timeoutAfter']], [null, 6 * 60000, null], reason: 'at most two of one finding are shown');
      const channel = MethodChannel('dexterous.com/flutter/local_notifications');
      messenger.setMockMethodCallHandler(channel, (c) async {
        if (c.method == 'cancel') cancelled.add((c.arguments as Map)['id'] as int);
        return c.method == 'pendingNotificationRequests' ? <Object>[] : null;
      });
      await Planner.seen(i, 'k1');
      expect(cancelled, {for (var k = 0; k < 3; k++) Planner.idOf('home', '1', k)});
    });

    test('own reminders: Android repeats them in the zone of the phone, and in another one after a flight', () async {
      final st = await start(const Schedule());
      final d = DateTime.now();
      await st.setReminders([
        Reminder('a', 'každý den', DateTime(d.year, d.month, d.day, 10), repeat: 'daily'),
        Reminder('b', 'po a st', DateTime(d.year, d.month, d.day, 10), repeat: 'weekly', days: const [1, 3]),
        Reminder('c', 'pryč', d.subtract(const Duration(minutes: 1))),
        Reminder('d', 'nález', d.add(const Duration(hours: 1)), instance: 'home', key: 'k'),
      ]);
      expect(st.reminders.map((r) => r.id), ['a', 'b', 'd'], reason: 'one that has passed is gone');
      expect(planned, hasLength(4));
      final daily = planned.values.firstWhere((p) => p['body'] == 'každý den');
      expect((daily['timeZoneName'], '${daily['scheduledDateTime']}'.substring(11), daily['matchDateTimeComponents']), ('Europe/Prague', '10:00:00', DateTimeComponents.time.index));
      final once = planned.values.firstWhere((p) => p['body'] == 'nález');
      expect((once['timeZoneName'], Notifier.parse('${once['payload']}')!.key), ('UTC', 'k'));
      zone = 'America/New_York';
      await st.plan();
      expect({for (final p in planned.values) p['timeZoneName']}, {'America/New_York', 'UTC'});
      zone = null; // unknown: single ones instead of a repetition in a wrong zone
      await st.plan();
      expect(planned.values.where((p) => p['body'] == 'každý den'), hasLength(12));
      expect({for (final p in planned.values) p['timeZoneName']}, {'UTC'});
    });

    test('without the permission for the exact time they come later, not never', () async {
      final st = await start(const Schedule());
      exactAllowed = false;
      await st.setReminders([Reminder('a', 'x', DateTime.now().add(const Duration(hours: 1)))]);
      expect(titles(), ['Reminder']);
      expect('${(planned.values.single['platformSpecifics'] as Map)['scheduleMode']}', startsWith('inexact'));
    });

    test('removing a Sentinel takes its reminders along', () async {
      final now = DateTime.now();
      final st = await start(const Schedule(), notices: [notice('1', 'critical', now)]);
      await st.setReminders([Reminder('d', 'nález', now.add(const Duration(hours: 1)), instance: 'home', key: 'k'), Reminder('e', 'own', now.add(const Duration(hours: 1)))]);
      expect(planned, hasLength(5));
      await st.removeInstance(st.byId('home')!);
      expect(planned.values.map((p) => p['body']), ['own']);
    });
  });

  group('screens', () {
    testWidgets('the week, a day off, the other Sentinel stays as it was', (t) async {
      final f = FakeServer();
      await scenario(t, f, Builder(builder: (c) => ScheduleScreen(storage.byId('home')!)), two: true, (hub) async {
        await settle(t);
        final i = storage.byId('home')!;
        expect(find.textContaining('rings now'), findsOneWidget);
        await t.tap(find.text('Mon–Fri 8–16'));
        await settle(t);
        expect(i.schedule.week[0], const [Hours(480, 960)]);
        expect(find.text('8:00–16:00'), findsNWidgets(5));

        final now = DateTime.now(), last = DateTime(now.year, now.month + 1, 0);
        await t.tap(find.text('${last.day}'));
        await settle(t);
        await t.tap(find.widgetWithText(ListTile, 'On call'));
        await settle(t);
        await t.tap(find.text('Save'));
        await settle(t);
        expect(i.schedule.kindOf(last), DayKind.onCall);
        expect(find.bySemanticsLabel(RegExp('${last.day} .*On call')), findsOneWidget, reason: 'the state of the day is read aloud');

        expect(storage.byId('work')!.schedule.encode(), const Schedule().encode());
        await t.tap(find.text('Use the same for the others'));
        await settle(t);
        await t.tap(find.text('Replace'));
        await settle(t);
        expect(storage.byId('work')!.schedule.encode(), i.schedule.encode());
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('with large text nothing overflows and the days are big enough', (t) async {
      await scenario(t, FakeServer(), Builder(builder: (c) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(2)), child: ScheduleScreen(storage.byId('home')!))),
          (hub) async {
        t.view.physicalSize = const Size(393, 6000);
        await settle(t);
        expect(t.takeException(), isNull);
        final day = t.getSize(find.ancestor(of: find.text('15'), matching: find.byType(InkWell)).first);
        expect([day.width >= 44, day.height >= 44], [true, true], reason: '$day');
      });
    });

    testWidgets('a new reminder', (t) async {
      await scenario(t, FakeServer(), const RemindersScreen(), (hub) async {
        await settle(t);
        expect(find.text('No reminders'), findsOneWidget);
        await t.tap(find.text('New'));
        await settle(t);
        expect(t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNull);
        await t.enterText(find.byType(TextField), 'check the backups');
        await t.tap(find.text('Daily'));
        await settle(t);
        await t.tap(find.text('Save'));
        await settle(t);
        expect(find.text('check the backups'), findsOneWidget);
        expect(planned.values.single['body'], 'check the backups');
        await t.tap(find.byTooltip('Delete the reminder'));
        await settle(t);
        expect(planned, isEmpty);
        expect(t.takeException(), isNull);
      });
    });

    testWidgets('remind later from a finding', (t) async {
      await scenario(t, FakeServer(), Builder(builder: (c) => TextButton(onPressed: () => remindLater(c, storage.byId('home')!, 'k', 'disk full'), child: const Text('go'))), (hub) async {
        await t.tap(find.text('go'));
        await settle(t);
        await t.tap(find.text('In an hour'));
        await settle(t);
        final r = storage.reminders.single;
        expect((r.instance, r.key, r.text), ('home', 'k', 'disk full'));
        expect(r.at.difference(DateTime.now()).inMinutes, inInclusiveRange(58, 60));
        await t.pump(const Duration(seconds: 3));
      });
    });
  });
}

Duration phoneOffset = Duration.zero;

class _Moment implements DateTime {
  final DateTime at;
  _Moment(this.at);
  @override
  Duration get timeZoneOffset => phoneOffset;
  @override
  Duration difference(DateTime other) => at.difference((other as _Moment).at);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
