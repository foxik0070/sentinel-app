import 'dart:convert';

/// When one Sentinel may ring in this phone: a week, exceptions of single days, Czech holidays and the duty.
/// Everything here is in the local time of the phone and without any input or output.

/// Hours of a day in minutes from midnight. An end that is not after the start is on the next day; 0 to 1440 is a whole day.
class Hours {
  final int from, to;
  const Hours(this.from, this.to);
  static const allDay = Hours(0, 1440);

  bool get isAllDay => from == 0 && to == 1440;
  DateTime start(DateTime day) => DateTime(day.year, day.month, day.day, 0, from);
  DateTime end(DateTime day) => DateTime(day.year, day.month, day.day + (to <= from ? 1 : 0), 0, to);

  List<int> toJson() => [from, to];
  factory Hours.fromJson(dynamic j) => Hours((j as List)[0] as int, j[1] as int);

  @override
  bool operator ==(Object other) => other is Hours && other.from == from && other.to == to;
  @override
  int get hashCode => Object.hash(from, to);
}

/// A day that differs from the week. [hours] empty = off.
class DayException {
  final List<Hours> hours;
  final String note;
  const DayException(this.hours, {this.note = ''});

  Map<String, dynamic> toJson() => {'h': hours, if (note.isNotEmpty) 'n': note};
  factory DayException.fromJson(Map<String, dynamic> j) => DayException([for (final h in j['h'] as List) Hours.fromJson(h)], note: '${j['n'] ?? ''}');
}

/// The person's own duty as Sentinel announced it. Only L2 has an effect on ringing.
class Duty {
  final DateTime from, to;
  final String level;
  const Duty(this.from, this.to, this.level);

  bool covers(DateTime t) => !t.isBefore(from) && t.isBefore(to);
  static bool rings(List<Duty> duty, DateTime t) => duty.any((d) => d.level == 'L2' && d.covers(t));

  Map<String, dynamic> toJson() => {'from': from.toUtc().toIso8601String(), 'to': to.toUtc().toIso8601String(), 'level': level};

  /// The evening before, when the person is told about it.
  DateTime get eve => DateTime(from.year, from.month, from.day - 1, 18);

  /// In order; two levels in the same hours are one duty, and so are days that follow without a gap.
  static List<Duty> joined(List<Duty> all) {
    final levels = <(DateTime, DateTime), Set<String>>{};
    for (final d in all) {
      (levels[(d.from, d.to)] ??= {}).add(d.level);
    }
    final out = <Duty>[];
    for (final MapEntry(key: (from, to), value: l) in levels.entries.toList()..sort((a, b) => a.key.$1.compareTo(b.key.$1))) {
      final level = (l.toList()..sort()).join('+'), last = out.lastOrNull;
      if (last != null && last.level == level && !from.isAfter(last.to)) {
        out.last = Duty(last.from, to.isAfter(last.to) ? to : last.to, level);
      } else {
        out.add(Duty(from, to, level));
      }
    }
    return out;
  }

  /// The duty the person has now, otherwise the next one from the evening before on.
  static Duty? near(List<Duty> all, DateTime now) {
    final j = joined(all);
    return j.where((d) => d.covers(now)).firstOrNull ?? j.where((d) => d.from.isAfter(now) && !now.isBefore(d.eve)).firstOrNull;
  }

  /// When what is said about the duties changes next.
  static DateTime? nextChange(List<Duty> all, DateTime now) => ([
        for (final d in joined(all))
          for (final t in [d.eve, dayOf(d.from), d.from, d.to]) if (t.isAfter(now)) t
      ]..sort()).firstOrNull;

  /// The text of a day that names no person, for example a public holiday; '' for any other. An older server sends it as
  /// the same unknown name in both levels.
  static String note(Map<dynamic, dynamic> day) {
    if (day['note'] case final String n when n.trim().isNotEmpty) return n.trim();
    final a = day['l1'], b = day['l2'];
    return a is Map && b is Map && a['unknown'] == true && b['unknown'] == true && a['name'] == b['name'] ? '${a['name'] ?? ''}'.trim() : '';
  }

  /// The duties of the person in the [days] of /api/duty.
  static List<Duty> mine(Iterable<Map<dynamic, dynamic>> days) => [
        for (final x in days)
          if (note(x).isEmpty && DateTime.tryParse('${x['from']}') != null && DateTime.tryParse('${x['to']}') != null)
            for (final l in const ['l1', 'l2'])
              if (x[l] case final Map p when p['me'] == true) Duty(DateTime.parse('${x['from']}').toLocal(), DateTime.parse('${x['to']}').toLocal(), l.toUpperCase())
      ];

  static List<Duty> decode(String? text) {
    try {
      return [
        for (final d in jsonDecode(text ?? '[]') as List)
          Duty(DateTime.parse('${d['from']}').toLocal(), DateTime.parse('${d['to']}').toLocal(), '${d['level']}')
      ];
    } catch (_) {
      return [];
    }
  }
}

/// What happens with one notification.
enum Ring {
  /// As the settings of Android say for its kind.
  ring,

  /// Shown without a sound.
  silent,

  /// Shown without a sound and counted in the summary at the start of the next active time.
  summary,
}

enum DayKind { week, holiday, off, onCall, own }

DateTime dayOf(DateTime t) => DateTime(t.year, t.month, t.day);
DateTime addDays(DateTime day, int n) => DateTime(day.year, day.month, day.day + n);
String dayKey(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

class Schedule {
  /// Monday first.
  final List<List<Hours>> week;
  final Map<String, DayException> exceptions;

  /// Czech public holidays are days off, unless the day has its own exception.
  final bool holidays;

  /// Outside the hours: critical findings ring (true), or nothing does.
  final bool criticalPasses;

  /// A critical finding nobody opened is reminded after so many minutes; 0 = never.
  final int remindAfter;

  const Schedule({this.week = always, this.exceptions = const {}, this.holidays = false, this.criticalPasses = true, this.remindAfter = 15});

  static const always = [[Hours.allDay], [Hours.allDay], [Hours.allDay], [Hours.allDay], [Hours.allDay], [Hours.allDay], [Hours.allDay]];
  static const never = [<Hours>[], <Hours>[], <Hours>[], <Hours>[], <Hours>[], <Hours>[], <Hours>[]];
  static const _work = [Hours(480, 960)];
  static const working = [_work, _work, _work, _work, _work, <Hours>[], <Hours>[]];

  Schedule copyWith({List<List<Hours>>? week, Map<String, DayException>? exceptions, bool? holidays, bool? criticalPasses, int? remindAfter}) => Schedule(
      week: week ?? this.week, exceptions: exceptions ?? this.exceptions, holidays: holidays ?? this.holidays,
      criticalPasses: criticalPasses ?? this.criticalPasses, remindAfter: remindAfter ?? this.remindAfter);

  String encode() => jsonEncode({
        'week': week, 'exceptions': exceptions, 'holidays': holidays, 'critical': criticalPasses, 'remind': remindAfter,
      });

  /// Anything unreadable is the setting of a new Sentinel: it rings, so nothing is missed because of a damaged setting.
  static Schedule decode(String? text) {
    try {
      final j = jsonDecode(text!) as Map<String, dynamic>;
      final week = [for (final d in j['week'] as List) [for (final h in d as List) Hours.fromJson(h)]];
      if (week.length != 7) return const Schedule();
      return Schedule(
          week: week,
          exceptions: {for (final e in (j['exceptions'] as Map).entries) '${e.key}': DayException.fromJson(Map<String, dynamic>.from(e.value as Map))},
          holidays: j['holidays'] == true, criticalPasses: j['critical'] != false, remindAfter: j['remind'] as int? ?? 15);
    } catch (_) {
      return const Schedule();
    }
  }

  bool _isException(DateTime day) => exceptions.containsKey(dayKey(day)) || (holidays && czechHoliday(day) != null);

  DayKind kindOf(DateTime day) {
    final e = exceptions[dayKey(day)];
    if (e == null) return holidays && czechHoliday(day) != null ? DayKind.holiday : DayKind.week;
    if (e.hours.isEmpty) return DayKind.off;
    return e.hours.length == 1 && e.hours.first.isAllDay ? DayKind.onCall : DayKind.own;
  }

  List<Hours> hoursOf(DateTime day) {
    final e = exceptions[dayKey(day)];
    if (e != null) return e.hours;
    return holidays && czechHoliday(day) != null ? const [] : week[day.weekday - 1];
  }

  /// The active time that starts on [day]. Hours over midnight end at midnight when the next day is an exception:
  /// what was set for a day is valid for the whole of it.
  List<(DateTime, DateTime)> _spans(DateTime day) => [
        for (final h in hoursOf(day))
          if (h.to <= h.from && _isException(addDays(day, 1))) (h.start(day), addDays(day, 1)) else (h.start(day), h.end(day))
      ];

  bool isActive(DateTime t) {
    final day = dayOf(t);
    return [..._spans(addDays(day, -1)), ..._spans(day)].any((s) => !t.isBefore(s.$1) && t.isBefore(s.$2));
  }

  /// The next start of an active time after [t]; null when there is none in a year.
  DateTime? nextStart(DateTime t) {
    for (var i = 0; i < 370; i++) {
      final starts = [for (final s in _spans(addDays(dayOf(t), i))) if (s.$1.isAfter(t) && s.$2.isAfter(s.$1)) s.$1]..sort();
      if (starts.isNotEmpty) return starts.first;
    }
    return null;
  }

  /// Since when it has been quiet at [t]: the last end of an active time; null when there was none in a year.
  DateTime? quietSince(DateTime t) {
    for (var i = 0; i < 370; i++) {
      final ends = [for (final s in _spans(addDays(dayOf(t), -i))) if (!s.$2.isAfter(t)) s.$2]..sort();
      if (ends.isNotEmpty) return ends.last;
    }
    return null;
  }
}

/// The only rule about sound: [kind] is the kind of the notification (a severity, `resolved`, `info`, `status`).
Ring ringOf(DateTime t, Schedule s, String kind, [List<Duty> duty = const []]) {
  if (s.isActive(t)) return Ring.ring;
  // Without connections nothing critical would come either.
  if ((kind == 'critical' || kind == 'status') && (s.criticalPasses || Duty.rings(duty, t))) return Ring.ring;
  return const {'critical', 'high', 'medium', 'low', 'status'}.contains(kind) ? Ring.summary : Ring.silent;
}

/// When to remind a critical finding that came at [came]: at most three times and only when it may ring then.
List<DateTime> remindersOf(DateTime came, Schedule s, List<Duty> duty) => [
      if (s.remindAfter > 0)
        for (var i = 1; i <= 3; i++)
          if (ringOf(came.add(Duration(minutes: s.remindAfter * i)), s, 'critical', duty) == Ring.ring) came.add(Duration(minutes: s.remindAfter * i))
    ];

/// The key of the name of a Czech public holiday, or null.
String? czechHoliday(DateTime d) {
  final easter = easterSunday(d.year);
  if (dayOf(d) == addDays(easter, -2)) return 'hol_good_friday';
  if (dayOf(d) == addDays(easter, 1)) return 'hol_easter_monday';
  return const {
    101: 'hol_0101', 501: 'hol_0501', 508: 'hol_0508', 705: 'hol_0705', 706: 'hol_0706', 928: 'hol_0928',
    1028: 'hol_1028', 1117: 'hol_1117', 1224: 'hol_1224', 1225: 'hol_1225', 1226: 'hol_1226',
  }[d.month * 100 + d.day];
}

/// The Gregorian calendar, the method of Meeus, Jones and Butcher.
DateTime easterSunday(int year) {
  final a = year % 19, b = year ~/ 100, c = year % 100;
  final h = (19 * a + b - b ~/ 4 - (b - (b + 8) ~/ 25 + 1) ~/ 3 + 15) % 30;
  final l = (32 + 2 * (b % 4) + 2 * (c ~/ 4) - h - c % 4) % 7;
  final m = (a + 11 * h + 22 * l) ~/ 451;
  final x = h + l - 7 * m + 114;
  return DateTime(year, x ~/ 31, x % 31 + 1);
}

/// A reminder the person made: an own text, or a finding put off for later.
class Reminder {
  final String id, text;

  /// The first time; a repeated one keeps its hour, its weekday or its day of the month.
  final DateTime at;

  /// `once`, `daily`, `weekly` (on [days], Monday is 1) or `monthly`.
  final String repeat;
  final List<int> days;

  /// The finding it belongs to; empty for an own reminder.
  final String instance, key;
  const Reminder(this.id, this.text, this.at, {this.repeat = 'once', this.days = const [], this.instance = '', this.key = ''});

  // Without a time zone on purpose: "at 10" stays at 10 after a flight. A finding is put off to a moment.
  Map<String, dynamic> toJson() => {
        'id': id, 'text': text, 'at': (instance.isEmpty ? at : at.toUtc()).toIso8601String(), 'repeat': repeat, if (days.isNotEmpty) 'days': days,
        if (instance.isNotEmpty) 'i': instance, if (key.isNotEmpty) 'k': key,
      };
  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder('${j['id']}', '${j['text']}', DateTime.parse('${j['at']}').toLocal(),
      repeat: '${j['repeat'] ?? 'once'}', days: [for (final d in j['days'] as List? ?? const []) d as int], instance: '${j['i'] ?? ''}', key: '${j['k'] ?? ''}');

  static List<Reminder> decodeAll(String? text) {
    try {
      return [for (final j in jsonDecode(text ?? '[]') as List) Reminder.fromJson(Map<String, dynamic>.from(j as Map))];
    } catch (_) {
      return [];
    }
  }

  DateTime _on(DateTime day) => DateTime(day.year, day.month, day.day, at.hour, at.minute);

  /// The next [n] times after [now]. The 31st of a short month is its last day.
  List<DateTime> next(DateTime now, int n) {
    if (repeat == 'once') return [if (at.isAfter(now)) at];
    final out = <DateTime>[];
    if (repeat == 'monthly') {
      for (var m = 0; out.length < n; m++) {
        final last = DateTime(now.year, now.month + m + 1, 0);
        final t = _on(at.day > last.day ? last : DateTime(last.year, last.month, at.day));
        if (t.isAfter(now)) out.add(t);
      }
      return out;
    }
    if (repeat == 'weekly' && days.isEmpty) return out;
    for (var i = 0; out.length < n; i++) {
      final t = _on(addDays(dayOf(now), i));
      if (t.isAfter(now) && (repeat == 'daily' || days.contains(t.weekday))) out.add(t);
    }
    return out;
  }
}

/// The offers of "Remind later": in an hour, this evening (18:00), tomorrow morning (8:00), after midnight this morning.
Map<String, DateTime> laterTimes(DateTime now) => {
      'later_hour': now.add(const Duration(hours: 1)),
      if (now.hour < 6) 'later_this_morning': DateTime(now.year, now.month, now.day, 8),
      if (now.hour >= 6 && now.hour < 17) 'later_evening': DateTime(now.year, now.month, now.day, 18),
      if (now.hour >= 6) 'later_morning': DateTime(now.year, now.month, now.day + 1, 8),
    };
