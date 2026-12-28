import 'dart:convert';

import 'package:counts_widget/counts_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';
import '../models/issue_model.dart';
import 'api_ext_overview.dart';
import 'api_service.dart';
import 'instance.dart';
import 'json_util.dart';
import 'storage_service.dart';

/// The numbers of the widget on the home screen: critical findings and machines that are offline, of all Sentinels
/// together. The time is the one of the oldest answer, so an old number never looks like a new one.
class Counts {
  Counts._();
  static const _names = 'counts';

  static List<int>? _of(SharedPreferences prefs, Instance i) {
    try {
      return (jsonDecode(prefs.getString(i.cacheKey(_names)) ?? '') as List).cast<int>();
    } catch (_) {
      return null;
    }
  }

  static int critical(List<IssueModel> issues) => issues.where((i) => i.severity == 'critical').length;

  /// A machine that may be off (a notebook) is not counted, the same as in the list of machines.
  static int offline(List<Map<String, dynamic>> machines) => machines.where((a) => !agentOnline(a) && !asBool(a['ignore_offline'])).length;

  /// Asks the Sentinel unless its numbers are younger than [age]. [issues]: read by the app a moment ago.
  static Future<void> refresh(Instance i, Duration age, {List<IssueModel>? issues}) async {
    try {
      if (!await widgetPlaced()) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final at = _of(prefs, i)?[2] ?? 0, now = DateTime.now().millisecondsSinceEpoch;
      if (at <= now && now - at < age.inMilliseconds) return;
      final api = ApiService(i), era = i.era;
      final found = issues ?? await api.fetchActiveIssues();
      final machines = await api.read('/api/agents/list');
      if (!machines.ok || !i.hasSignIn || era != i.era) return;
      final list = [for (final a in machines.data!['agents'] as List? ?? const []) if (a is Map<String, dynamic>) a];
      await prefs.setString(i.cacheKey(_names), jsonEncode([critical(found), offline(list), now]));
      await show(prefs);
    } on MissingPluginException catch (_) {
    } catch (e) {
      debugPrint('Widget: ${e.runtimeType}'); // outside the network: the numbers stay, with their time
    }
  }

  /// Draws what is stored, for example after a sign-out or in another language.
  static Future<void> show(SharedPreferences prefs) async {
    try {
      final all = [for (final i in await InstanceStore.load(prefs)) _of(prefs, i)].nonNulls.toList(), locale = StorageService.localeOf(prefs);
      int sum(int n) => all.fold(0, (s, x) => s + x[n]);
      await showCounts(
        critical: sum(0),
        offline: sum(1),
        at: all.isEmpty ? null : all.map((x) => x[2]).reduce((a, b) => a < b ? a : b),
        criticalLabel: S.tr(locale, 'wi_critical'),
        offlineLabel: S.tr(locale, 'wi_offline'),
        last: S.tr(locale, 'wi_last'),
      );
    } on MissingPluginException catch (_) {}
  }
}
