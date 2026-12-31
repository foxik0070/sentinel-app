import 'dart:convert';

/// Notifications of one Sentinel muted by the person, until a moment or (null) until switched on again. Nothing of it
/// reaches Android then; the findings and the history stay in the app.
class Pause {
  final DateTime? until;

  /// Critical findings, and troubles with the notifications themselves, come as usual.
  final bool criticalThrough;
  const Pause(this.until, {this.criticalThrough = false});

  bool covers(DateTime t) => until == null || t.isBefore(until!);

  /// Whether a notification of [kind] at [t] is muted.
  bool blocks(String kind, DateTime t) => covers(t) && !(criticalThrough && (kind == 'critical' || kind == 'status'));

  String encode() => jsonEncode({'u': until?.toUtc().toIso8601String(), 'c': criticalThrough});

  /// Null when not muted at [now]. Anything unreadable rings: nothing is missed because of a damaged setting.
  static Pause? decode(String? text, DateTime now) {
    try {
      final j = jsonDecode(text!) as Map<String, dynamic>;
      final p = Pause(j['u'] == null ? null : DateTime.parse(j['u'] as String).toLocal(), criticalThrough: j['c'] == true);
      return p.covers(now) ? p : null;
    } catch (_) {
      return null;
    }
  }
}

/// The offers of "Mute": the key of the words and the end. "Tomorrow morning" after midnight is this morning.
Map<String, DateTime> pauseTimes(DateTime now) => {
      'mute_1h': now.add(const Duration(hours: 1)),
      'mute_8h': now.add(const Duration(hours: 8)),
      if (now.hour < 6) 'later_this_morning': DateTime(now.year, now.month, now.day, 8) else 'later_morning': DateTime(now.year, now.month, now.day + 1, 8),
      'mute_7d': now.add(const Duration(days: 7)),
    };
