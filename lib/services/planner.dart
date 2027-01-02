import 'dart:typed_data';
import 'dart:async';
import 'dart:convert';

import 'package:background/background.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:lock_screen/lock_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../l10n/strings.dart';
import '../theme/app_theme.dart';
import 'history.dart';
import 'instance.dart';
import 'notifier.dart';
import 'pause.dart';
import 'schedule.dart';
import 'stored_notices.dart';

/// One notification handed over to Android in advance. Android shows it even when the app does not run and there is no
/// network, and again after a restart of the phone, so nothing here has to wake up regularly.
class Planned {
  /// `daily 10:00`, `weekly 3 10:00` or the moment; with [name] it makes the id.
  final String name, when;
  final DateTime at;
  final DateTimeComponents? repeat;
  final String channel, channelName, title, body, tag, payload;

  /// Android takes the notification away after this time.
  final Duration? lasts;

  /// Without a sound; and how loud the channel is when this makes it.
  final bool silent;
  final Importance importance;

  /// What the history says about it after it has come.
  final Entry? entry;
  const Planned(this.name, this.at,
      {this.silent = false, this.importance = Importance.high, this.entry, this.when = '', this.repeat, required this.channel, required this.channelName, required this.title, required this.body, required this.tag, this.payload = '', this.lasts});

  /// Stable, and far from the ids of the notifications shown at once.
  int get id => idOf(name);
  static int idOf(String name) {
    var h = 0x811c9dc5;
    for (final b in utf8.encode(name)) {
      h = ((h ^ b) * 0x01000193) & 0xffffffff;
    }
    return 0x10000000 | (h & 0x3fffffff);
  }

  /// The moment in a [stamp]; null for a repeated one.
  static DateTime? timeOf(String? stamp) {
    try {
      return DateTime.tryParse('${(jsonDecode(stamp ?? '') as Map)['w']}');
    } catch (_) {
      return null;
    }
  }

  /// Android knows a planned notification only by its id and its texts: the time goes with the payload.
  String stamp(String zone) => jsonEncode({'w': repeat == null ? at.toUtc().toIso8601String() : '$when $zone', 'p': payload, if (silent) 'q': 1});
}

/// The summary of a quiet time: how many findings came, since when, and when it is to be told; and what went wrong
/// with the notifications.
typedef Summary = ({DateTime at, int count, DateTime? since, List<String> troubles});

/// Null when it is not quiet, when nothing waits, or when there is no next active time.
Summary? summaryOf(DateTime now, Schedule s, List<Duty> duty, List<Notice> unseen) {
  if (s.isActive(now)) return null;
  final at = s.nextStart(now), since = s.quietSince(now);
  if (at == null) return null;
  final all = unseen.where((n) => (since == null || !n.came.isBefore(since)) && !n.came.isAfter(now) && ringOf(n.came, s, n.kind, duty) == Ring.summary);
  final troubles = [for (final n in all) if (!n.isFinding) n.title];
  return all.isEmpty ? null : (at: at, count: all.length - troubles.length, since: since, troubles: troubles);
}

/// "since Friday 16:00", with the date when it is longer than six days.
String sinceWords(String locale, DateTime since, DateTime at) {
  final time = '${since.hour}:${'${since.minute}'.padLeft(2, '0')}';
  final day = at.difference(since).inDays < 6 ? S.tr(locale, 'since_wd_${since.weekday}') : S.tr(locale, 'since_date').replaceAll('{0}', shortDate(locale, since));
  return '$day $time';
}

String shortDate(String locale, DateTime d) => locale == 'cs' ? '${d.day}. ${d.month}.' : '${d.day} ${S.tr(locale, 'month_${d.month}').substring(0, 3)}';

/// "16:00", "24:00", "Fri 6:00" or with a date: the end of a duty.
String _endWords(String locale, DateTime t, DateTime now) {
  final days = (dayOf(t).difference(dayOf(now)).inHours / 24).round(), time = '${t.hour}:${'${t.minute}'.padLeft(2, '0')}';
  if (days < 1) return time;
  if (days == 1 && t.hour == 0 && t.minute == 0) return '24:00';
  return '${days < 7 ? S.tr(locale, 'wd_short_${t.weekday}').toLowerCase() : shortDate(locale, t)} $time';
}

/// "You are on duty L2 until 16:00", or from the evening before "Tomorrow you are on duty L2 from 8:00"; null otherwise.
String? dutyWords(String locale, List<Duty> all, DateTime now, {bool app = false}) {
  final d = Duty.near(all, now);
  if (d == null) return null;
  final has = d.covers(now), key = has ? (app ? 'duty_me_app' : 'duty_me_now') : dayOf(d.from) == dayOf(now) ? 'duty_me_today' : 'duty_me_tomorrow';
  return S.tr(locale, key).replaceAll('{0}', d.level).replaceAll('{1}', has ? _endWords(locale, d.to, now) : _endWords(locale, d.from, d.from));
}

/// The same for the permanent notification, with the names when there are several Sentinels.
String? dutyLine(SharedPreferences prefs, List<Instance> all, String locale, DateTime now) {
  final words = [
    for (final i in all)
      if (dutyWords(locale, Planner.dutyOf(prefs, i), now) case final w?) all.length > 1 ? '$w (${i.name})' : w
  ];
  return words.isEmpty ? null : words.join(' · ');
}

String _dutyName(Instance i, Duty d) => 'duty ${i.id} ${d.from.millisecondsSinceEpoch}';

/// The evening before a duty and its start. The evening follows the hours of the person, the start always rings.
/// [told]: the start was announced by Sentinel already.
List<Planned> _dutyPlan(Instance i, String locale, Schedule s, List<Duty> duty, DateTime now, DateTime? told) => [
      for (final d in Duty.joined(duty).where((d) => d.from.isAfter(now)).take(5))
        for (final (eve, at) in [(true, d.eve), (false, d.from)])
          if (at.isAfter(now) && (eve || told == null || at.difference(told).abs() > sameNews))
            () {
              final silent = eve && ringOf(at, s, 'duty') != Ring.ring, name = _dutyName(i, d);
              final title = S.tr(locale, eve ? 'duty_eve' : 'duty_starts').replaceAll('{0}', d.level);
              final end = S.tr(locale, 'duty_until').replaceAll('{0}', _endWords(locale, d.to, d.from));
              final text = eve ? '${S.tr(locale, 'duty_from').replaceAll('{0}', _endWords(locale, d.from, d.from))} $end' : '${end[0].toUpperCase()}${end.substring(1)}';
              return Planned('$name ${eve ? 'eve' : 'start'}', at,
                  silent: silent, importance: Importance.defaultImportance, lasts: eve ? d.from.difference(at) : null,
                  channel: AndroidOutput.channelOf(i.id, 'duty'), channelName: S.tr(locale, 'nch_duty'), tag: name,
                  title: '${i.name}: $title', body: '$text.', payload: Notifier.payload(i.id, event: 'duty', title: title, text: '$text.'),
                  entry: Entry(i.id, 'info', what: 'duty', title: title, text: '$text.', time: at, how: silent ? 'schedule' : 'planned'));
            }(),
    ];

/// How far apart the summary and the message about the start of a duty may be to count as the same news.
const sameNews = Duration(minutes: 15);

/// Everything one Sentinel wants to say later. [told] is when the message about the start of a duty rang.
List<Planned> planOf(Instance i, String locale, Schedule s, List<Duty> duty, List<Notice> unseen, DateTime now, {DateTime? told, bool dutyReminders = true, Planned? morning}) {
  final all = summaryOf(now, s, duty, unseen);
  // The morning summary at the same time says it already.
  final sum = all == null || told != null && all.at.difference(told).abs() <= sameNews || morning != null && all.at.difference(morning.at).abs() <= sameNews ? null : all;
  final sumTitle = sum == null ? '' : sum.count == 0 ? sum.troubles.first : '${S.count(locale, 'n_findings', sum.count)}${sum.since == null ? '' : ' ${sinceWords(locale, sum.since!, sum.at)}'}';
  final sumText = [...?sum?.troubles, S.tr(locale, 'rem_summary')].join('\n');
  return [
    if (morning != null) morning,
    if (dutyReminders) ..._dutyPlan(i, locale, s, duty, now, told),
    for (final n in unseen)
      if (n.kind == 'critical')
        // All of them now: a sleeping phone gives nobody the time to plan the next one. After a start of the phone
        // StartReceiver leaves only one of those that are overdue.
        for (final (k, at, next) in _numbered(remindersOf(n.came, s, duty)))
          if (at.isAfter(now))
            Planned(Planner._again(i.id, n.event, k), at,
                // The first one takes the place of the notification itself and stays, the second one makes room for the third.
                lasts: k > 0 && next != null ? next.difference(at) + const Duration(minutes: 1) : null,
                channel: AndroidOutput.channelOf(i.id, 'critical'), channelName: S.tr(locale, 'nch_critical'), tag: '${i.id} ${n.event}',
                title: '${i.name}: ${S.tr(locale, 'rem_again')}', body: n.title.isEmpty ? n.text : '${n.title}\n${n.text}',
                payload: Notifier.payload(i.id, event: n.event, key: n.key, title: n.title, text: n.text),
                entry: Entry(i.id, 'critical', what: 'again', key: n.key, host: n.host, title: n.title, text: n.text, time: at)),
    if (sum != null)
      Planned('summary ${i.id}', sum.at,
          channel: AndroidOutput.channelOf(i.id, 'summary'), channelName: S.tr(locale, 'nch_summary'), tag: 'summary ${i.id}',
          title: '${i.name}: $sumTitle', body: sumText,
          entry: Entry(i.id, 'info', what: 'summary', title: sumTitle, text: sumText, time: sum.at)),
  ];
}

/// How long before the morning summary the night began.
const night = Duration(hours: 12);

/// The findings that came during the night, at [minutes] after midnight; null when there are none. [notices] are all the
/// phone keeps, opened ones too.
Planned? morningPlan(Instance i, String locale, int minutes, List<Notice> notices, DateTime now) {
  var at = DateTime(now.year, now.month, now.day, minutes ~/ 60, minutes % 60);
  if (!at.isAfter(now)) at = DateTime(now.year, now.month, now.day + 1, minutes ~/ 60, minutes % 60);
  final from = at.subtract(night);
  final found = [for (final n in notices) if (n.isFinding && !n.came.isBefore(from) && !n.came.isAfter(now)) n];
  if (found.isEmpty) return null;
  const kinds = ['critical', 'high', 'medium', 'low'];
  found.sort((a, b) => kinds.indexOf(a.kind) - kinds.indexOf(b.kind));
  final title = '${S.tr(locale, 'morning_title')}: ${S.count(locale, 'n_findings', found.length)}';
  final text = [
    [for (final k in kinds) if (found.any((n) => n.kind == k)) '${S.tr(locale, 'nch_$k')} ${found.where((n) => n.kind == k).length}'].join(', '),
    for (final n in found.take(3)) n.title.isEmpty ? n.text : n.title,
  ].join('\n');
  return Planned('morning ${i.id}', at,
      channel: AndroidOutput.channelOf(i.id, 'summary'), channelName: S.tr(locale, 'nch_summary'), tag: 'morning ${i.id}',
      title: '${i.name}: $title', body: text, payload: Notifier.payload(i.id),
      entry: Entry(i.id, 'info', what: 'summary', title: title, text: text, time: at));
}

Iterable<(int, DateTime, DateTime?)> _numbered(List<DateTime> all) sync* {
  for (var k = 0; k < all.length; k++) {
    yield (k, all[k], k + 1 < all.length ? all[k + 1] : null);
  }
}

/// The reminders of the person. Android repeats the daily and weekly ones itself, in the time zone of the phone.
List<Planned> remindersPlan(List<Reminder> all, String Function(String id) nameOf, String locale, DateTime now, {required bool zoneKnown}) {
  Planned one(Reminder r, DateTime at, {String when = '', DateTimeComponents? repeat, String part = ''}) => Planned('own ${r.id} $part', at,
      when: when, repeat: repeat, channel: 'sentinel_reminders', channelName: S.tr(locale, 'rem_title'), tag: 'own ${r.id}',
      title: r.instance.isEmpty ? S.tr(locale, 'rem_one') : '${nameOf(r.instance)}: ${S.tr(locale, 'rem_one')}', body: r.text,
      payload: r.instance.isEmpty ? '' : Notifier.payload(r.instance, key: r.key, title: S.tr(locale, 'rem_one'), text: r.text),
      entry: Entry(r.instance.isEmpty ? History.phone : r.instance, 'info', what: 'own', key: r.key, title: r.text, text: '', time: at));
  final out = <Planned>[];
  for (final r in all) {
    final time = '${r.at.hour}:${r.at.minute}';
    if (r.repeat == 'daily' && zoneKnown) {
      out.addAll([for (final at in r.next(now, 1)) one(r, at, when: 'daily $time', repeat: DateTimeComponents.time)]);
    } else if (r.repeat == 'weekly' && zoneKnown) {
      out.addAll([for (final at in r.next(now, r.days.length)) one(r, at, when: 'weekly ${at.weekday} $time', repeat: DateTimeComponents.dayOfWeekAndTime, part: '${at.weekday}')]);
    } else {
      out.addAll([for (final at in r.next(now, 12)) one(r, at, part: dayKey(at))]);
    }
  }
  return out;
}

class Planner {
  Planner._();
  static const remindersKey = 'reminders', dutyRemindersKey = 'duty_reminders', morningKey = 'morning_summary';
  static String scheduleKey(String instance) => 'inst_${instance}_schedule';
  static String dutyToldKey(String instance) => 'inst_${instance}_duty_told';
  static String dutyKey(String instance) => 'inst_${instance}_duty';

  static String pauseKey(String instance) => 'inst_${instance}_pause';
  static Pause? pauseOf(SharedPreferences prefs, Instance i, [DateTime? now]) => Pause.decode(prefs.getString(pauseKey(i.id)), now ?? DateTime.now());

  /// Whether a notification of [kind] of a Sentinel is muted at [t].
  static bool muted(SharedPreferences prefs, String instance, String kind, DateTime t) =>
      Pause.decode(prefs.getString(pauseKey(instance)), DateTime.now())?.blocks(kind, t) ?? false;

  static Schedule scheduleOf(SharedPreferences prefs, Instance i) => Schedule.decode(prefs.getString(scheduleKey(i.id)));
  static List<Duty> dutyOf(SharedPreferences prefs, Instance i) => Duty.decode(prefs.getString(dutyKey(i.id)));

  static Ring ring(SharedPreferences prefs, Instance i, String kind, DateTime now) => ringOf(now, scheduleOf(prefs, i), kind, dutyOf(prefs, i));

  /// Whether the summary of the quiet time came a moment ago.
  static bool summaryRang(SharedPreferences prefs, Instance i, DateTime now) {
    final s = scheduleOf(prefs, i), before = now.subtract(sameNews), at = s.isActive(before) ? null : s.nextStart(before);
    if (at == null || at.isAfter(now) || muted(prefs, i.id, 'summary', at)) return false;
    return summaryOf(at.subtract(const Duration(seconds: 1)), s, dutyOf(prefs, i), StoredNotices.unseen(prefs, i)) != null;
  }

  static DateTime? _told(SharedPreferences prefs, Instance i) {
    final ms = prefs.getInt(dutyToldKey(i.id));
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Sentinel itself announced the start of the duty at [now]: the planned notification about it is not needed.
  static Future<void> dutyBegan(FlutterLocalNotificationsPlugin plugin, SharedPreferences prefs, Instance i, DateTime now) async {
    for (final d in Duty.joined(dutyOf(prefs, i))) {
      final name = _dutyName(i, d);
      if (d.covers(now) && now.difference(d.from) <= sameNews) await plugin.cancel(id: Planned.idOf('$name start'), tag: name);
    }
  }

  /// The own duties as Sentinel has just shown them, by months ("2026-12"). Those of other months stay.
  static Future<void> setDuty(Instance i, Map<String, List<Duty>> months) async {
    final prefs = await SharedPreferences.getInstance(), now = DateTime.now();
    await prefs.reload();
    final read = [for (final m in months.values) ...m], old = dutyOf(prefs, i);
    final all = [
      for (final d in old)
        if (!months.containsKey(dayKey(d.from).substring(0, 7)) && d.to.isAfter(addDays(now, -31)) && !read.any((r) => r.from == d.from)) d,
      ...read,
    ]..sort((a, b) => a.from.compareTo(b.from));
    if (jsonEncode(all) == jsonEncode(old)) return;
    await prefs.setString(dutyKey(i.id), jsonEncode(all));
    i.readDuty(prefs);
    await sync(prefs, await InstanceStore.load(prefs), i.locale);
    await Background.send('duty').catchError((Object e) => debugPrint('Duty: ${e.runtimeType}'));
  }

  static String _again(String instance, String event, int k) => 'again $instance $event${k == 0 ? '' : ' $k'}';

  /// The id of the notification of an event and of its reminders, [k] from 0; the first one takes its place.
  static int idOf(String instance, String event, [int k = 0]) => Planned.idOf(_again(instance, event, k));

  static Future<void>? _running;

  /// Makes the plan in Android the same as the settings and the open findings say. Called after every change of them,
  /// at the start of the app and when the time zone changes; it touches only what is different.
  static Future<void> sync(SharedPreferences prefs, List<Instance> instances, String locale) async {
    while (_running != null) {
      await _running;
    }
    try {
      await (_running = _sync(prefs, instances, locale));
    } catch (e) {
      debugPrint('Plan of reminders: $e');
    } finally {
      _running = null;
    }
  }

  static Future<void> _sync(SharedPreferences prefs, List<Instance> instances, String locale) async {
    final plugin = FlutterLocalNotificationsPlugin();
    final String? zone = await phoneZone();
    await prefs.reload(); // the other isolate may have muted a Sentinel
    // What is muted at its time is not given to Android at all, so it stays quiet when the app does not run.
    bool quiet(Planned p) => muted(prefs, p.entry?.instance ?? '', p.channel.endsWith('_critical') ? 'critical' : '', p.at);
    List<Planned> all(DateTime now) => [
          for (final i in instances)
            if (i.pairing != null || i.hasSignIn || i.unreadable) ...planOf(i, locale, scheduleOf(prefs, i), dutyOf(prefs, i), StoredNotices.unseen(prefs, i), now, told: _told(prefs, i), dutyReminders: prefs.getBool(dutyRemindersKey) ?? true,
                morning: prefs.getInt(morningKey) == null ? null : morningPlan(i, locale, prefs.getInt(morningKey)!, StoredNotices.all(prefs, i), now)),
          ...remindersPlan(Reminder.decodeAll(prefs.getString(remindersKey)), (id) => instances.where((i) => i.id == id).firstOrNull?.name ?? 'Sentinel', locale, now, zoneKnown: zone != null),
        ];
    List<Planned> plan(DateTime now) => all(now).where((p) => !quiet(p)).toList();
    final now = DateTime.now();
    final wanted = {for (final p in plan(now)) p.id: p};
    // Android may be a while late in its saving mode: what was due a moment ago and still waits is left to come.
    final late = {for (final p in plan(now.subtract(const Duration(hours: 1)))) if (!p.at.isAfter(now)) p.id};
    final waiting = <int>{};
    for (final w in await plugin.pendingNotificationRequests()) {
      final p = wanted[w.id], at = Planned.timeOf(w.payload);
      if (late.contains(w.id) && at != null && !at.isAfter(now) && at.isAfter(now.subtract(const Duration(hours: 1)))) {
        waiting.add(w.id);
      } else if (p != null && w.payload == p.stamp(zone ?? '') && w.title == p.title && w.body == p.body) {
        waiting.add(w.id);
      } else if (p == null) {
        await plugin.cancel(id: w.id);
      }
    }
    for (final p in wanted.values) {
      if (!waiting.contains(p.id)) {
        await _schedule(plugin, p, zone, locale, AndroidOutput.localOnly(prefs, criticalFinding: false));
      }
    }
    unawaited(History.plan([
      for (final p in wanted.values)
        if (p.entry case final e?)
          (id: p.id, at: p.at, entry: e, step: switch (p.repeat) {
            DateTimeComponents.time => (t) => DateTime(t.year, t.month, t.day + 1, t.hour, t.minute),
            DateTimeComponents.dayOfWeekAndTime => (t) => DateTime(t.year, t.month, t.day + 7, t.hour, t.minute),
            _ => null,
          })
    ], now));
  }

  static Future<void> _schedule(FlutterLocalNotificationsPlugin plugin, Planned p, String? zone, String locale, Int32List? flags) async {
    final tz.TZDateTime at;
    if (p.repeat == null || zone == null) {
      at = tz.TZDateTime.from(p.at, tz.UTC);
    } else {
      // Only the name and the present offset are needed here: Android counts the repetitions with its own data.
      final t = p.at;
      at = tz.TZDateTime(
          tz.Location(zone, [tz.minTime], [0], [tz.TimeZone(t.timeZoneOffset, isDst: false, abbreviation: 'LOC')]), t.year, t.month, t.day, t.hour, t.minute);
    }
    Future<void> put(AndroidScheduleMode mode) => plugin.zonedSchedule(
        id: p.id, title: p.title, body: p.body, scheduledDate: at, payload: p.stamp(zone ?? ''), matchDateTimeComponents: p.repeat, androidScheduleMode: mode,
        notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(p.channel, p.channelName,
                importance: p.importance, priority: p.importance == Importance.high ? Priority.high : Priority.defaultPriority, silent: p.silent, additionalFlags: flags, icon: Notifier.icon, color: AppTheme.light.accent, tag: p.tag, timeoutAfter: p.lasts?.inMilliseconds,
                // Without a group of its own Android bundles it with others and takes its sound away.
                category: AndroidNotificationCategory.reminder, groupKey: 'plan ${p.channel}',
                styleInformation: BigTextStyleInformation(p.body), visibility: NotificationVisibility.private,
                actions: [
                  if (p.payload.isNotEmpty && p.importance == Importance.high && p.entry?.what != 'morning')
                    ...findingActions(locale, open: p.entry?.key.isNotEmpty ?? false)
                ])));
    try {
      await put(AndroidScheduleMode.exactAllowWhileIdle);
    } on PlatformException {
      await put(AndroidScheduleMode.inexactAllowWhileIdle); // Android 12 lets the person take the permission away
    }
  }

  /// The person has seen the finding, so it is not reminded any more.
  static Future<void> seen(Instance i, String key) => _over(i, (n) => n.key == key);

  /// Sentinel no longer has these findings: [open] is its list as it was asked for at [asked].
  static Future<void> closed(Instance i, Set<String> open, DateTime asked) => _over(i, (n) => n.came.isBefore(asked) && !open.contains(n.key));

  static Future<void> _over(Instance i, bool Function(Notice) which) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final over = await StoredNotices.see(prefs, i, which);
      if (over.isEmpty) return;
      await forget(i, over);
      await sync(prefs, await InstanceStore.load(prefs), i.locale);
    } catch (e) {
      debugPrint('Plan of reminders: $e');
    }
  }

  /// Takes away what Android shows about critical findings that are over, and the reminders that wait.
  static Future<void> forget(Instance i, Iterable<Notice> notices) async {
    final plugin = FlutterLocalNotificationsPlugin();
    for (final n in notices) {
      if (n.kind != 'critical') continue;
      for (var k = 0; k < 3; k++) {
        await plugin.cancel(id: idOf(i.id, n.event, k), tag: '${i.id} ${n.event}');
      }
    }
  }
}
