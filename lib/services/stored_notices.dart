import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/issue_model.dart';
import 'instance.dart';
import 'notify_protocol.dart';

/// One notification about a finding, from the service or from the direct connection.
class Notice {
  /// The same event replaces the earlier notification.
  final String event;

  /// A severity, `resolved`, `info`, `status` or `message`.
  final String kind;
  final String key, host, title, text;

  /// The conversation of a message between people.
  final String talk;

  /// When the source says it happened, and when this phone got it.
  final DateTime at, came;

  /// The finding is older than the connection that brought it.
  final bool old;
  const Notice(this.event, this.kind, {required this.title, required this.text, this.key = '', this.host = '', this.talk = '', required this.at, required this.came, this.old = false});

  Notice.of(NotifyMessage m, this.kind, {DateTime? came})
      : event = m.event, key = m.key, host = m.host, title = m.title, text = m.text, talk = m.talk,
        at = DateTime.fromMillisecondsSinceEpoch(m.iat * 1000), came = came ?? DateTime.now(), old = false;

  /// Without the notification service a finding is its own event.
  static String directEvent(String key) => 'direct $key';

  Notice moved(Duration d) => Notice(event, kind, title: title, text: text, key: key, host: host, at: at, came: came.add(d));

  bool get isFinding => key.isNotEmpty && const {'critical', 'high', 'medium', 'low'}.contains(kind);

  Map<String, dynamic> toJson() => {
        'event': event, 'severity': kind, 'key': key, 'host': host, 'title': title, 'text': text,
        'at': at.millisecondsSinceEpoch, 'came': came.millisecondsSinceEpoch,
      };
  factory Notice.fromJson(Map<String, dynamic> j) => Notice('${j['event']}', '${j['severity']}', key: '${j['key']}', host: '${j['host']}', title: '${j['title']}',
      text: '${j['text']}', at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int), came: DateTime.fromMillisecondsSinceEpoch(j['came'] as int));
}

/// The findings that came as notifications: for reading without a connection to Sentinel and for the reminders.
/// Written where the notification is shown, read by the app. What the person has seen is written only by the app.
class StoredNotices {
  StoredNotices._();
  static const _most = 50;

  static List<Notice> all(SharedPreferences prefs, Instance i) {
    try {
      return [for (final x in jsonDecode(prefs.getString(i.cacheKey('notices')) ?? '[]') as List) Notice.fromJson(Map<String, dynamic>.from(x as Map))];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(SharedPreferences prefs, Instance i, List<Notice> all) {
    while (all.length > _most) {
      final n = all.indexWhere((x) => x.kind != 'critical');
      all.removeAt(n < 0 ? 0 : n); // critical ones stay the longest
    }
    return prefs.setString(i.cacheKey('notices'), jsonEncode(all));
  }

  /// A finding, or a trouble with the notifications, is added or replaced; the message about its end takes it away.
  static Future<void> keep(SharedPreferences prefs, Instance i, Notice n) =>
      _write(prefs, i, all(prefs, i)..removeWhere((x) => x.event == n.event)..addAll([if (n.isFinding || n.kind == 'status') n]));

  static Future<void> drop(SharedPreferences prefs, Instance i, String event) => _write(prefs, i, all(prefs, i)..removeWhere((x) => x.event == event));

  /// The clock of the phone was set back: what came "in the future" came just now.
  static Future<void> move(SharedPreferences prefs, Instance i, Duration back) =>
      _write(prefs, i, [for (final n in all(prefs, i)) n.moved(-back)]);

  static Map<String, int> _seen(SharedPreferences prefs, Instance i) {
    try {
      return Map<String, int>.from(jsonDecode(prefs.getString(i.cacheKey('seen')) ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  /// The person has opened the finding or done something with it, or Sentinel no longer has it. Returns the notices
  /// this ends; nothing is written when there are none.
  static Future<List<Notice>> see(SharedPreferences prefs, Instance i, bool Function(Notice) which) async {
    final now = unseen(prefs, i).where(which).toList();
    if (now.isEmpty) return now;
    await _mark(prefs, i, {for (final n in now) n.event: n.came.millisecondsSinceEpoch});
    return now;
  }

  static Future<void> _mark(SharedPreferences prefs, Instance i, Map<String, int> events) {
    final seen = _seen(prefs, i)..removeWhere((e, _) => events.containsKey(e));
    final all = [...seen.entries, ...events.entries];
    return prefs.setString(i.cacheKey('seen'), jsonEncode(Map.fromEntries(all.skip(max(0, all.length - 4 * _most)))));
  }

  /// The person has tapped a notification that belongs to no finding.
  static Future<void> open(SharedPreferences prefs, Instance i, String event) => _mark(prefs, i, {event: DateTime.now().millisecondsSinceEpoch});

  static bool opened(SharedPreferences prefs, Instance i, Notice n) => (_seen(prefs, i)[n.event] ?? -1) >= n.came.millisecondsSinceEpoch;

  /// A finding that came again after it was seen counts again.
  static List<Notice> unseen(SharedPreferences prefs, Instance i) {
    final seen = _seen(prefs, i);
    return [for (final n in all(prefs, i)) if ((seen[n.event] ?? -1) < n.came.millisecondsSinceEpoch) n];
  }

  static List<IssueModel> read(SharedPreferences prefs, Instance i) => [
        for (final n in all(prefs, i))
          if (n.isFinding) () {
            final at = n.at.toUtc().toIso8601String();
            return IssueModel.fromJson({'key': n.key, 'host': n.host, 'db_severity': n.kind, 'last_line': n.text, 'text': n.text,
              'first_seen': at, 'last_seen': at, 'status': 'active'});
          }()
      ];
}
