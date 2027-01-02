import 'dart:convert';

import 'package:counts_widget/counts_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';
import '../models/issue_model.dart';
import '../screens/duty_screen.dart' show shortNames;
import 'api_ext_overview.dart';
import 'api_http.dart' show ApiReads;
import 'api_service.dart';
import 'instance.dart';
import 'json_util.dart';
import 'planner.dart' show Planner, shortDate;
import 'schedule.dart';
import 'stored_notices.dart';
import 'storage_service.dart';
import 'watch.dart';

/// What the widget on the home screen shows: the numbers of critical findings and of machines that are offline, of all
/// Sentinels together, and in its larger size the last critical finding. The time of the numbers is the one of the oldest
/// answer, so an old number never looks like a new one. While a Sentinel has no numbers at all, the sums are only a lower
/// bound and the widget says so and names it. With the app lock on, only the time of the finding is shown.
class Counts {
  Counts._();
  static const _names = 'counts';

  /// Critical, offline, time of the answer, time of the last critical finding (0 = none), its words.
  static List<dynamic>? _of(SharedPreferences prefs, Instance i) {
    try {
      final v = jsonDecode(prefs.getString(i.cacheKey(_names)) ?? '') as List;
      return v.length == 5 ? v : null; // what an older version stored is read anew
    } catch (_) {
      return null;
    }
  }

  static String _line(String host, String title) => host.isEmpty ? title : '$host: $title';

  /// The newest critical finding: when it appeared, in ms, and what it says.
  static (int, String)? latest(List<IssueModel> issues) {
    (int, String)? out;
    for (final i in issues.where((i) => i.severity == 'critical')) {
      final at = DateTime.tryParse(i.firstSeen.isEmpty ? i.lastSeen : i.firstSeen)?.millisecondsSinceEpoch ?? 0;
      if (out == null || at > out.$1) out = (at, _line(i.host, i.title));
    }
    return out;
  }

  static int critical(List<IssueModel> issues) => issues.where((i) => i.severity == 'critical').length;

  /// A machine that may be off (a notebook) is not counted, the same as in the list of machines.
  static int offline(List<Map<String, dynamic>> machines) => machines.where((a) => !agentOnline(a) && !agentWaiting(a) && !asBool(a['ignore_offline'])).length;

  /// The critical findings, machines offline and their time of one Sentinel; null without any.
  static (int, int, int)? numbers(SharedPreferences prefs, Instance i) {
    final v = _of(prefs, i);
    return v == null ? null : (v[0] as int, v[1] as int, v[2] as int);
  }

  /// The time, in ms, of the numbers kept of one Sentinel; null without any.
  static int? at(SharedPreferences prefs, Instance i) => _of(prefs, i)?[2] as int?;

  /// Asks the Sentinel unless its numbers are younger than [age]. [issues]: read by the app a moment ago. True when the
  /// numbers are current, false when it did not answer, null when it is not to be asked. Nobody waits for this on a
  /// screen, so a failure never raises the "could not be read" strip.
  static Future<bool?> refresh(Instance i, Duration age, {List<IssueModel>? issues}) => ApiReads.quiet(() async {
    try {
      if (!await widgetPlaced()) return null;
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      if (i.noticesOnly) {
        await show(prefs); // only its notifications say anything
        return null;
      }
      final at = _of(prefs, i)?[2] as int? ?? 0, now = DateTime.now().millisecondsSinceEpoch;
      if (at <= now && now - at < age.inMilliseconds) return true;
      final api = ApiService(i), era = i.era;
      final found = issues ?? await api.fetchActiveIssues();
      final machines = await api.read('/api/agents/list');
      if (!machines.ok || !i.hasSignIn || era != i.era) return false;
      final list = [for (final a in machines.data!['agents'] as List? ?? const []) if (a is Map<String, dynamic>) a];
      if (await watchBuild()) await Watch.collect(i, api, prefs, found, list);
      if (await _dutyPlaced()) await _readDuty(i, api, prefs, now);
      if (era != i.era) return false;
      final last = latest(found), locked = prefs.getBool('sentinel_bio') ?? false;
      await prefs.setString(i.cacheKey(_names), jsonEncode([critical(found), offline(list), now, last?.$1 ?? 0, locked ? '' : last?.$2 ?? '']));
      await show(prefs);
      return true;
    } on MissingPluginException catch (_) {
      return null;
    } catch (e) {
      debugPrint('Widget: ${e.runtimeType}'); // outside the network: the numbers stay, with their time
      return false;
    }
  });

  /// When the widget and the watch were last given something, for the diagnostics.
  static const shownKey = 'counts_shown';

  static Future<bool> _dutyPlaced() async {
    try {
      return await dutyWidgetPlaced();
    } on MissingPluginException {
      return false;
    }
  }

  /// Who has the duty of one Sentinel, for its widget: [time, L1, L2]. One that does not answer keeps what was known.
  static Future<void> _readDuty(Instance i, ApiService api, SharedPreferences prefs, int now) async {
    final r = await api.read('/api/duty');
    final d = r.data?['current'];
    if (!r.ok) return;
    String who(String level) => d is Map && Duty.note(d).isEmpty && d[level] is Map ? shortNames('${d[level]['name'] ?? ''}'.trim()) : '';
    await prefs.setString(i.cacheKey('dutyw'), jsonEncode([now, who('l1'), who('l2')]));
  }

  /// The words of the widget of the duty and the time of the oldest of them. With the app lock on no names; the person's
  /// own next duty is said in both.
  static (String, int?) dutyWords(SharedPreferences prefs, List<Instance> instances, String locale, DateTime now) {
    final locked = prefs.getBool('sentinel_bio') ?? false, off = (prefs.getStringList(widgetOffKey) ?? const []).toSet();
    final lines = <String>[];
    final mine = <Duty>[];
    int? oldest;
    for (final i in instances.where((i) => !off.contains(i.id))) {
      mine.addAll(Planner.dutyOf(prefs, i));
      List<dynamic>? v;
      try {
        v = jsonDecode(prefs.getString(i.cacheKey('dutyw')) ?? '') as List;
      } catch (_) {}
      if (v == null) continue;
      oldest = oldest == null || (v[0] as int) < oldest ? v[0] as int : oldest;
      final who = [if ('${v[1]}'.isNotEmpty) 'L1 ${v[1]}', if ('${v[2]}'.isNotEmpty) 'L2 ${v[2]}'].join(' · ');
      final name = i.ownName.isNotEmpty ? i.ownName : 'Sentinel';
      if (who.isNotEmpty) lines.add(locked ? '$name: ${S.tr(locale, 'wi_hidden')}' : '$name: $who');
    }
    String when(DateTime t) => '${shortDate(locale, t)} ${t.hour}:${'${t.minute}'.padLeft(2, '0')}';
    final joined = Duty.joined(mine);
    final running = joined.where((d) => d.covers(now)).firstOrNull;
    final next = joined.where((d) => d.from.isAfter(now)).firstOrNull;
    if (running != null) lines.add('${S.tr(locale, 'wd_now')} ${when(running.to)}');
    if (next != null) lines.add('${S.tr(locale, 'wd_next')} ${when(next.from)}');
    return (lines.join('\n'), oldest);
  }

  /// Ids of the Sentinels the widget does not count; a new one is counted. The watch has its own choice.
  static const widgetOffKey = 'widget_off';

  static const _handed = 'watch_handed_by';

  /// What the watch holds was put together by the version of the app that sent it. At the first start of another version
  /// every Sentinel is read again and all goes to the watch once more, as with "Send now". One that did not answer is
  /// asked again at the next start.
  static Future<void> afterUpdate(String version) => ApiReads.quiet(() async {
        try {
          if (!await watchBuild()) return;
          final prefs = await SharedPreferences.getInstance();
          await prefs.reload();
          if (prefs.getString(_handed) == version) return;
          var all = true;
          for (final i in await InstanceStore.load(prefs)) {
            // Never with a password: a refused one would lock the account.
            if (i.apiKey.isEmpty || i.noticesOnly) continue;
            if (await refresh(i, Duration.zero) != true) all = false;
          }
          await show(prefs, resend: true);
          if (all) await prefs.setString(_handed, version);
        } on MissingPluginException catch (_) {
        } catch (e) {
          debugPrint('Watch: ${e.runtimeType}');
        }
      });

  /// The end, in ms, of the own duty that runs at [now] on any of the Sentinels; null without one.
  static int? dutyUntil(Iterable<List<Duty>> duties, DateTime now) {
    final ends = [for (final d in duties) for (final x in Duty.joined(d)) if (x.covers(now)) x.to.millisecondsSinceEpoch];
    return ends.isEmpty ? null : ends.reduce((a, b) => a > b ? a : b);
  }

  /// Draws what is stored, for example after a sign-out or in another language. [resend]: the watch gets it even when
  /// nothing has changed.
  static Future<void> show(SharedPreferences prefs, {bool resend = false}) async {
    try {
      final all = <List<dynamic>>[], found = <(int, String)>[], missing = <String>[], locale = StorageService.localeOf(prefs);
      final instances = await InstanceStore.load(prefs);
      final off = (prefs.getStringList(widgetOffKey) ?? const []).toSet();
      for (var n = 0; n < instances.length; n++) {
        final i = instances[n], v = _of(prefs, i);
        if (off.contains(i.id)) continue;
        if (v != null) {
          all.add(v);
          if (v[3] as int > 0) found.add((v[3] as int, v[4] as String));
        } else if (i.noticesOnly) {
          found.addAll([
            for (final n in StoredNotices.all(prefs, i))
              if (n.kind == 'critical' && n.isFinding) (n.at.millisecondsSinceEpoch, _line(n.host, IssueModel.headline(n.text)))
          ]);
        } else {
          // Never the address, which [Instance.name] falls back to: the widget is on the home screen.
          // One that only sends notifications never has numbers, by its own setting.
          missing.add(i.ownName.isNotEmpty ? i.ownName : 'Sentinel${instances.length > 1 ? ' ${n + 1}' : ''}');
        }
      }
      int sum(int n) => all.fold(0, (s, x) => s + (x[n] as int));
      final locked = prefs.getBool('sentinel_bio') ?? false; // then only how many, no names
      final unknown = missing.isEmpty ? '' : S.tr(locale, locked ? 'wi_missing_count' : 'wi_missing').replaceFirst('{0}', locked ? '${missing.length}' : missing.join(', '));
      var last = missing.isNotEmpty ? unknown : all.isEmpty ? '' : S.tr(locale, 'wi_none');
      if (found.isNotEmpty) {
        final (ms, words) = found.reduce((a, b) => a.$1 >= b.$1 ? a : b);
        final at = DateTime.fromMillisecondsSinceEpoch(ms);
        final time = '${shortDate(locale, at)} ${at.hour}:${'${at.minute}'.padLeft(2, '0')}';
        last = locked ? '$time · ${S.tr(locale, 'wi_hidden')}' : words.isEmpty ? time : '$time · $words';
      }
      final watch = !await watchBuild()
          ? null
          : Watch.payload(prefs, instances, (i) => numbers(prefs, i), locale, DateTime.now(), resend: resend);
      final (duty, dutyAt) = dutyWords(prefs, instances, locale, DateTime.now());
      await prefs.setInt(shownKey, DateTime.now().millisecondsSinceEpoch);
      await showCounts(
        duty: duty.isEmpty ? S.tr(locale, 'wd_none') : duty,
        dutyAt: dutyAt,
        watch: watch == null ? null : jsonEncode(watch),
        critical: sum(0),
        offline: sum(1),
        partial: missing.isNotEmpty,
        at: all.isEmpty ? null : all.map((x) => x[2] as int).reduce((a, b) => a < b ? a : b),
        criticalLabel: S.tr(locale, 'wi_critical'),
        offlineLabel: S.tr(locale, 'wi_offline'),
        last: missing.isEmpty ? S.tr(locale, 'wi_last') : '$unknown · {0}',
        finding: last,
        dutyUntil: dutyUntil([for (final i in instances) Planner.dutyOf(prefs, i)], DateTime.now()),
        lang: locale,
      );
    } on MissingPluginException catch (_) {}
  }
}
