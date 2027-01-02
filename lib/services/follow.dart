// A finding or a machine the person follows: every change of it rings once. Looked at by the service in the background
// every few minutes, so only with an API key and running in the background.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';
import '../models/issue_model.dart';
import 'api_ext_overview.dart';
import 'api_http.dart' show ApiReads;
import 'api_service.dart';
import 'instance.dart';
import 'json_util.dart';
import 'notifier.dart';

class Follow {
  Follow._();
  static const key = 'followed';

  /// "instance|kind|id" -> what was seen last; null before the first look.
  static Map<String, dynamic> all(SharedPreferences prefs) {
    try {
      return jsonDecode(prefs.getString(key) ?? '{}') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static String _of(Instance i, String kind, String id) => '${i.id}|$kind|$id';

  /// [kind]: `finding` (id is its key) or `machine` (its name).
  static bool followed(SharedPreferences prefs, Instance i, String kind, String id) => all(prefs).containsKey(_of(i, kind, id));

  static Future<void> set(SharedPreferences prefs, Instance i, String kind, String id, bool on) async {
    await prefs.reload(); // the service in the background keeps what it has seen here
    final m = all(prefs);
    on ? m[_of(i, kind, id)] = null : m.remove(_of(i, kind, id));
    await prefs.setString(key, jsonEncode(m));
  }

  /// What a followed finding is now.
  static Map<String, dynamic> ofFinding(String key, List<IssueModel> open) {
    final f = open.where((x) => x.key == key).firstOrNull;
    return f == null ? {'open': false} : {'open': true, 'severity': f.severity, 'by': f.acknowledgedBy, 'count': f.count, 'snoozed': f.snoozedUntil};
  }

  static Map<String, dynamic> ofMachine(String host, List<IssueModel> open, List<Map<String, dynamic>> machines) {
    final a = machines.where((a) => '${a['hostname']}' == host).firstOrNull;
    return {
      'state': a == null ? 'gone' : agentOnline(a) ? 'online' : 'offline',
      'maintenance': a != null && '${a['maintenance_until'] ?? ''}'.isNotEmpty,
      'findings': [for (final x in open) if (x.host == host) x.key]..sort(),
    };
  }

  /// The words for what has changed, as codes of `fw_<code>`; empty when nothing did, also at the first look.
  static List<String> changes(Map<String, dynamic>? was, Map<String, dynamic> now) {
    if (was == null) return const [];
    if (now.containsKey('open')) {
      if (was['open'] != now['open']) return [now['open'] == true ? 'again' : 'closed'];
      return [
        if (was['severity'] != now['severity']) 'severity',
        if (was['by'] != now['by']) 'taken',
        if (was['count'] != now['count']) 'repeated',
        if (was['snoozed'] != now['snoozed']) 'snoozed',
      ];
    }
    final before = {...was['findings'] as List? ?? const []}, after = {...now['findings'] as List? ?? const []};
    return [
      if (was['state'] != now['state']) '${now['state']}',
      if (was['maintenance'] != now['maintenance']) 'maintenance',
      if (after.difference(before).isNotEmpty) 'new_finding',
      if (before.difference(after).isNotEmpty) 'finding_closed',
    ];
  }

  /// Looks at everything followed of [i] and says the changes. A Sentinel that does not answer changes nothing.
  static Future<void> check(SharedPreferences prefs, Instance i, String locale,
          {Future<(List<IssueModel>, List<Map<String, dynamic>>)?> Function()? read, Future<void> Function(String title, String body, String tag)? tell}) =>
      ApiReads.quiet(() async {
        try {
          await prefs.reload();
          final mine = all(prefs).keys.where((k) => k.startsWith('${i.id}|')).toList();
          if (mine.isEmpty) return;
          final seen = await (read ?? () => _read(i))();
          if (seen == null) return;
          final (open, machines) = seen;
          await prefs.reload(); // the person may have stopped following meanwhile
          final m = all(prefs);
          for (final k in mine) {
            if (!m.containsKey(k)) continue;
            final [_, kind, ...rest] = k.split('|');
            final id = rest.join('|');
            final now = kind == 'finding' ? ofFinding(id, open) : ofMachine(id, open, machines);
            final changed = changes(m[k] as Map<String, dynamic>?, now);
            // A closed finding keeps its last words: the title.
            final title = kind == 'machine' ? id : open.where((x) => x.key == id).map((x) => '${x.host}: ${x.title}').firstOrNull ?? '${(m[k] as Map?)?['title'] ?? ''}';
            m[k] = {...now, 'title': title};
            if (changed.isNotEmpty) {
              await (tell ?? (t, b, tag) => _tell(prefs, i, t, b, tag))('${i.name}: ${S.tr(locale, 'fw_title')}', '$title: ${changed.map((c) => S.tr(locale, 'fw_$c')).join(', ')}', k);
            }
          }
          await prefs.setString(key, jsonEncode(m));
        } catch (e) {
          debugPrint('Follow: ${e.runtimeType}');
        }
      });

  static Future<(List<IssueModel>, List<Map<String, dynamic>>)?> _read(Instance i) async {
    final api = ApiService(i);
    final open = await api.fetchActiveIssues(), machines = await api.read('/api/agents/list');
    if (!machines.ok) return null;
    return (open, [for (final a in machines.data!['agents'] as List? ?? const []) if (a is Map<String, dynamic>) a]);
  }

  static Future<void> _tell(SharedPreferences prefs, Instance i, String title, String body, String tag) => FlutterLocalNotificationsPlugin().show(
      id: tag.hashCode & 0x3fffffff,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(AndroidOutput.channelOf(i.id, 'status'), S.tr(i.locale, 'nch_status'),
              icon: Notifier.icon, tag: 'follow $tag', visibility: NotificationVisibility.private,
              additionalFlags: AndroidOutput.localOnly(prefs, criticalFinding: false))));
}
