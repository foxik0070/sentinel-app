// The person's own settings as one text, to move to a new phone. No key, password, account or message is ever part of
// it; the sounds are channels of Android, which an app can neither read nor set.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'instance.dart';
import 'planner.dart';
import 'watch.dart';

class SettingsBackup {
  SettingsBackup._();

  /// What is taken over as it is: look, language, filters, times.
  static const plain = [
    'sentinel_locale', 'sentinel_theme_preset', 'sentinel_poll_interval', 'sentinel_wallpaper', 'findings_view', 'machines_view',
    'sentinel_update_check', 'sentinel_l2_after', Planner.morningKey, Planner.dutyRemindersKey, 'full_screen_duty', 'client_report_off',
  ];

  /// Sentinels are told apart by their address: the ids are new on a new phone.
  static String collect(SharedPreferences prefs, List<Instance> instances) {
    final watch = WatchSettings.of(prefs), off = (prefs.getStringList('widget_off') ?? const []).toSet();
    return jsonEncode({
      'v': 1,
      'plain': {for (final k in plain) if (prefs.get(k) case final v?) k: v},
      'watch': jsonDecode(watch.encode()),
      'sentinels': [
        for (final i in instances)
          {'url': i.url, 'schedule': prefs.getString(Planner.scheduleKey(i.id)), 'widget': !off.contains(i.id), 'watch': !watch.off.contains(i.id)}
      ],
    });
  }

  /// How many Sentinels of the file are in this phone too. Throws [FormatException] for anything else than a backup;
  /// only the settings named above are ever written.
  static Future<int> apply(SharedPreferences prefs, List<Instance> instances, String text) async {
    final Map<String, dynamic> j;
    try {
      j = jsonDecode(text) as Map<String, dynamic>;
      if (j['v'] != 1) throw const FormatException('version');
    } catch (_) {
      throw const FormatException('not a backup');
    }
    for (final MapEntry(:key, :value) in (j['plain'] as Map? ?? const {}).entries) {
      if (!plain.contains(key)) continue;
      if (value is bool) await prefs.setBool('$key', value);
      if (value is int) await prefs.setInt('$key', value);
      if (value is String) await prefs.setString('$key', value);
    }
    var found = 0;
    final widgetOff = <String>[], watchOff = <String>{};
    for (final s in (j['sentinels'] as List? ?? const []).whereType<Map>()) {
      for (final i in instances.where((i) => i.url == s['url'])) {
        found++;
        if (s['schedule'] case final String schedule) await prefs.setString(Planner.scheduleKey(i.id), schedule);
        if (s['widget'] == false) widgetOff.add(i.id);
        if (s['watch'] == false) watchOff.add(i.id);
      }
    }
    await prefs.setStringList('widget_off', widgetOff);
    var watch = WatchSettings.decode(jsonEncode(j['watch'])).copyWith(off: watchOff);
    // What lets the watch see or do more is chosen again on the new phone.
    watch = WatchSettings(
        off: watch.off, order: watch.order, hidden: watch.hidden, vibrate: watch.vibrate, quietFrom: watch.quietFrom, quietTo: watch.quietTo,
        own: watch.own, mirror: watch.mirror, lockOnly: watch.lockOnly, wipe: watch.wipe);
    await prefs.setString(WatchSettings.key, watch.encode());
    return found;
  }
}
