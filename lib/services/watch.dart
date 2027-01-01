import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/issue_model.dart';
import '../screens/duty_screen.dart' show shortNames;
import '../widgets/read_screen.dart' show asInt, asMaps;
import 'api_ext_overview.dart';
import 'api_http.dart';
import 'api_service.dart';
import 'instance.dart';
import 'json_util.dart';
import 'planner.dart';
import 'schedule.dart';
import 'stored_notices.dart';

/// What the build with a Wear OS watch sends to the watch, and how the person wants it. No address, no user name, no
/// password and no key is ever part of it.
class WatchSettings {
  static const key = 'watch_settings';
  static const sections = ['offline', 'duty', 'alert', 'numbers', 'findings'];

  /// Ids of the Sentinels that are not shown; a new one is shown.
  final Set<String> off;

  /// All sections, in the order of the tile and of the screen of the watch.
  final List<String> order;
  final Set<String> hidden;

  /// Names of machines, people and texts of findings. Null: yes without the app lock, no with it.
  final bool? names;
  final bool vibrate;

  /// Quiet hours of the vibration, minutes from midnight; equal = none.
  final int quietFrom, quietTo;

  const WatchSettings(
      {this.off = const {}, this.order = sections, this.hidden = const {}, this.names, this.vibrate = false, this.quietFrom = 22 * 60, this.quietTo = 7 * 60});

  List<String> get shown => [for (final s in order) if (!hidden.contains(s)) s];
  bool namesShown(bool locked) => names ?? !locked;

  WatchSettings copyWith({Set<String>? off, List<String>? order, Set<String>? hidden, bool? names, bool? vibrate, int? quietFrom, int? quietTo}) => WatchSettings(
      off: off ?? this.off, order: order ?? this.order, hidden: hidden ?? this.hidden, names: names ?? this.names,
      vibrate: vibrate ?? this.vibrate, quietFrom: quietFrom ?? this.quietFrom, quietTo: quietTo ?? this.quietTo);

  String encode() => jsonEncode(
      {'off': [...off], 'order': order, 'hidden': [...hidden], if (names != null) 'names': names, 'vibrate': vibrate, 'from': quietFrom, 'to': quietTo});

  /// Anything unreadable is the setting of a new installation.
  static WatchSettings decode(String? text) {
    try {
      final j = jsonDecode(text!) as Map<String, dynamic>;
      final order = [for (final s in j['order'] as List) if (sections.contains(s)) s as String];
      return WatchSettings(
          off: {for (final s in j['off'] as List) '$s'},
          order: [...order, for (final s in sections) if (!order.contains(s)) s],
          hidden: {for (final s in j['hidden'] as List) '$s'},
          names: j['names'] as bool?,
          vibrate: j['vibrate'] == true,
          quietFrom: j['from'] as int,
          quietTo: j['to'] as int);
    } catch (_) {
      return const WatchSettings();
    }
  }

  static WatchSettings of(SharedPreferences prefs) => decode(prefs.getString(key));
}

class Watch {
  Watch._();
  static const _cache = 'watch', _findings = 10, _own = 5, _machines = 20, _places = 40;

  static Map<String, dynamic> _stored(SharedPreferences prefs, Instance i) {
    try {
      return jsonDecode(prefs.getString(i.cacheKey(_cache)) ?? '') as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  /// Keeps what the watch may show of one Sentinel. [found] and [machines] are what was just read for the widget; the
  /// duty and the two views of Alert are asked here, and what does not answer keeps what was known.
  static Future<void> collect(Instance i, ApiService api, SharedPreferences prefs, List<IssueModel> found, List<Map<String, dynamic>> machines) =>
      ApiReads.quiet(() async {
        final s = WatchSettings.of(prefs), era = i.era, old = _stored(prefs, i);
        final names = s.namesShown(prefs.getBool('sentinel_bio') ?? false), shown = s.shown.toSet();
        final critical = [for (final x in found) if (x.severity == 'critical') x]..sort((a, b) => _at(b).compareTo(_at(a)));
        final out = <String, dynamic>{
          'findings': [
            for (final x in critical.take(_findings)) [names ? x.host : '', names ? x.title : '', _at(x)]
          ],
          'offline': [
            if (names)
              for (final a in machines)
                if (!agentOnline(a) && !agentWaiting(a) && !asBool(a['ignore_offline'])) '${a['hostname']}'
          ],
        };
        if (!s.off.contains(i.id) && shown.contains('duty')) {
          final r = await api.read('/api/duty');
          final d = r.data?['current'];
          if (r.ok) {
            if (d is Map) {
              String who(String level) => names && Duty.note(d).isEmpty && d[level] is Map ? shortNames('${d[level]['name'] ?? ''}'.trim()) : '';
              out['duty'] = {'l1': who('l1'), 'l2': who('l2'), 'to': DateTime.tryParse('${d['to']}')?.millisecondsSinceEpoch ?? 0};
            }
          } else if (r.error != 'notfound' && r.error != 'forbidden') {
            out['duty'] = old['duty'];
          }
        }
        if (!s.off.contains(i.id) && shown.contains('alert')) {
          final sum = await api.read('/api/alert/view/summary');
          if (sum.ok) {
            final trends = await api.read('/api/alert/view/trends'), places = await api.read('/api/alert/view/places');
            final days = asMaps(trends.data?['data']?['per_day']);
            out['alert'] = {
              'attacks': asInt(sum.data!['data']?['attacks_today']),
              'bans': days.isEmpty ? -1 : asInt(days.last['bans']),
              'places': [
                for (final p in asMaps(places.data?['data']?['rows']).take(_places)) ['${p['code']}', asInt(p['lat']), asInt(p['lon']), asInt(p['n'])]
              ],
            };
          } else if (sum.error != 'notfound' && sum.error != 'forbidden') {
            out['alert'] = old['alert'];
          }
        }
        if (era != i.era) return; // signed out meanwhile
        await prefs.setString(i.cacheKey(_cache), jsonEncode(out));
      });

  static int _at(IssueModel i) => DateTime.tryParse(i.firstSeen.isEmpty ? i.lastSeen : i.firstSeen)?.millisecondsSinceEpoch ?? 0;

  /// The whole of what goes to the watch. [counts]: critical, offline and their time of one Sentinel, null without (also
  /// one that only sends notifications).
  static Map<String, dynamic> payload(SharedPreferences prefs, List<Instance> instances, (int, int, int)? Function(Instance) counts, String lang, DateTime now,
      {bool resend = false}) {
    final s = WatchSettings.of(prefs), names = s.namesShown(prefs.getBool('sentinel_bio') ?? false);
    final chosen = [for (final i in instances) if (!s.off.contains(i.id)) i];
    final sentinels = <Map<String, dynamic>>[], findings = <List<dynamic>>[], offline = <List<String>>[], today = <Map<String, dynamic>>[];
    var critical = 0, down = 0, at = 0, missing = 0, attacks = 0, bans = 0, newest = 0, alerts = 0, noBans = false;
    final places = <String, List<dynamic>>{};
    for (var n = 0; n < chosen.length; n++) {
      // The name the person gave; the other name of an instance is the host of its address.
      final i = chosen[n], name = i.ownName.isNotEmpty ? i.ownName : 'Sentinel${chosen.length > 1 ? ' ${n + 1}' : ''}';
      final c = counts(i), data = _stored(prefs, i);
      // Every chosen one is said, also one without numbers (at 0): the watch must not call all well without it.
      // One that only notifies has no numbers; its critical notifications not yet seen on the phone are said instead.
      final received = i.noticesOnly ? [for (final x in StoredNotices.unseen(prefs, i)) if (x.kind == 'critical' && x.isFinding) x].length : 0;
      final sentinel = <String, dynamic>{'n': name, 'c': c?.$1 ?? 0, 'o': c?.$2 ?? 0, 'at': c?.$3 ?? 0, if (i.noticesOnly) 'q': true, if (i.noticesOnly) 'k': received};
      sentinels.add(sentinel);
      critical += received;
      if (c == null) {
        missing++;
      } else {
        critical += c.$1;
        down += c.$2;
        at = at == 0 || c.$3 < at ? c.$3 : at;
      }
      var rows = (data['findings'] as List? ?? const []).cast<List<dynamic>>();
      if (i.noticesOnly) {
        rows = [
          for (final x in StoredNotices.all(prefs, i))
            if (x.kind == 'critical' && x.isFinding) [x.host, IssueModel.headline(x.text), x.at.millisecondsSinceEpoch]
        ];
      }
      // The watch has a view of each Sentinel when there are several: what only that one needs goes with it, the newest
      // few findings of its own, which the newest of all of them may not include.
      if (chosen.length > 1) {
        final own = [...rows]..sort((a, b) => (b[2] as int).compareTo(a[2] as int));
        sentinel['f'] = [for (final x in own.take(_own)) [names ? x[0] : '', names ? x[1] : '', x[2]]];
        if (names) sentinel['d'] = (data['offline'] as List? ?? const []).take(_machines).toList();
        final duties = Planner.dutyOf(prefs, i), runs = [for (final d in Duty.joined(duties)) if (d.covers(now)) d.to.millisecondsSinceEpoch];
        if (runs.isNotEmpty) sentinel['u'] = runs.reduce((a, b) => a > b ? a : b);
        final after = Duty.joined(duties).where((d) => d.from.isAfter(now)).firstOrNull;
        if (after != null) sentinel['next'] = {'from': after.from.millisecondsSinceEpoch, 'to': after.to.millisecondsSinceEpoch, 'level': after.level};
      }
      for (final x in rows) {
        findings.add([names ? x[0] : '', names ? x[1] : '', x[2], chosen.length > 1 ? name : '']);
        if ((x[2] as int) > newest && !Planner.muted(prefs, i.id, 'critical', now)) newest = x[2] as int;
      }
      if (names) offline.addAll([for (final h in data['offline'] as List? ?? const []) ['$h', chosen.length > 1 ? name : '']]);
      if (data['duty'] case final Map d when (d['to'] as int) > now.millisecondsSinceEpoch && '${d['l1']}${d['l2']}' != '' && names) {
        today.add({'s': chosen.length > 1 ? name : '', 'l1': d['l1'], 'l2': d['l2'], 'to': d['to']});
        if (chosen.length > 1) sentinel['t'] = {'l1': d['l1'], 'l2': d['l2'], 'to': d['to']};
      }
      if (data['alert'] case final Map a) {
        if (chosen.length > 1) sentinel['a'] = a;
        alerts++;
        attacks += asInt(a['attacks']);
        asInt(a['bans']) < 0 ? noBans = true : bans += asInt(a['bans']);
        for (final p in (a['places'] as List).cast<List<dynamic>>()) {
          final sum = places['${p[0]}'];
          sum == null ? places['${p[0]}'] = [...p] : sum[3] = (sum[3] as int) + (p[3] as int);
        }
      }
    }
    findings.sort((a, b) => (b[2] as int).compareTo(a[2] as int));
    final mine = [for (final i in chosen) ...Planner.dutyOf(prefs, i)];
    final next = Duty.joined(mine).where((d) => d.from.isAfter(now)).firstOrNull;
    final running = [for (final d in Duty.joined(mine)) if (d.covers(now)) d.to.millisecondsSinceEpoch];
    return {
      'v': 2, // 2: each Sentinel has what its own view needs
      'lang': lang,
      'at': at,
      'order': s.shown,
      'names': names,
      'critical': critical,
      'offline': down,
      'missing': missing,
      'left': instances.length - chosen.length,
      'dutyUntil': running.isEmpty ? 0 : running.reduce((a, b) => a > b ? a : b),
      'sentinels': sentinels,
      'findings': findings.take(_findings).toList(),
      'down': offline.take(_machines).toList(),
      'today': today,
      if (next != null) 'next': {'from': next.from.millisecondsSinceEpoch, 'to': next.to.millisecondsSinceEpoch, 'level': next.level},
      if (alerts > 0)
        'alert': {'attacks': attacks, 'bans': noBans ? -1 : bans, 'places': (places.values.toList()..sort((a, b) => (b[3] as int) - (a[3] as int))).take(_places).toList()},
      'vibrate': s.vibrate,
      'quiet': [s.quietFrom, s.quietTo],
      'newest': newest,
      // The Data Layer passes on only what has changed; "Send now" must arrive even then.
      if (resend) 'sent': now.millisecondsSinceEpoch,
    };
  }
}
