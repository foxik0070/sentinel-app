import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../services/planner.dart' show shortDate;
import '../services/schedule.dart';
import '../services/storage_service.dart';

String hm(int minutes) => '${minutes ~/ 60}:${'${minutes % 60}'.padLeft(2, '0')}';

String weekdayName(BuildContext c, int weekday) => c.tr('wd_$weekday');

/// "pondělí 28. prosince", "Monday 28 December".
String longDate(BuildContext c, DateTime d) =>
    '${weekdayName(c, d.weekday)} ${d.day}${c.read<StorageService>().locale == 'cs' ? '.' : ''} ${c.tr('month_of_${d.month}')}';

/// The heading of a day in a list: "today, Monday 28 December".
String dayTitle(BuildContext c, DateTime day) {
  final today = dayOf(DateTime.now()), date = longDate(c, day);
  return day == today ? '${c.tr('word_today')}, $date' : day == addDays(today, -1) ? '${c.tr('word_yesterday')}, $date' : date;
}

String dateWords(BuildContext c, DateTime d) => shortDate(c.read<StorageService>().locale, d);

/// "8:00–16:00", "22:00–6:00 (next day)", "all day".
String oneHours(BuildContext c, Hours h) =>
    h.isAllDay ? c.tr('sch_all_day') : '${hm(h.from)}–${hm(h.to)}${h.to <= h.from ? ' ${c.tr('sch_next_day')}' : ''}';

String hoursWords(BuildContext c, List<Hours> h) => h.isEmpty ? c.tr('sch_quiet_day') : [for (final x in h) oneHours(c, x)].join(', ');

/// The state of one day of the calendar.
String dayWords(BuildContext c, Schedule s, DateTime day) => switch (s.kindOf(day)) {
      DayKind.holiday || DayKind.off => c.tr('sch_off'),
      DayKind.onCall => c.tr('sch_on_call'),
      _ => hoursWords(c, s.hoursOf(day)),
    };

/// "Mon 8:00", "tomorrow 8:00", "18:00" when it is today.
String momentWords(BuildContext c, DateTime t, DateTime now) {
  final time = hm(t.hour * 60 + t.minute), days = dayOf(t).difference(dayOf(now)).inHours / 24;
  if (days < 0.9) return time;
  if (days < 1.9) return '${c.tr('word_tomorrow')} $time';
  return days < 6.9 ? '${c.tr('wd_short_${t.weekday}').toLowerCase()} $time' : '${dateWords(c, t)} $time';
}

/// Null when notifications ring as usual, otherwise "quiet until Mon 8:00, critical ring".
String? quietWords(BuildContext c, Schedule s, DateTime now) {
  if (s.isActive(now)) return null;
  final next = s.nextStart(now);
  final until = next == null ? c.tr('sch_quiet_always') : c.tr('sch_quiet_until', args: [momentWords(c, next, now)]);
  return s.criticalPasses ? '$until, ${c.tr('sch_critical_ring')}' : until;
}

String stateWords(BuildContext c, Schedule s, DateTime now) => quietWords(c, s, now) ?? c.tr('sch_rings_now');
