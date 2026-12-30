import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../l10n/tr_extension.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../services/json_util.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';
import 'agent_compare_screen.dart';
import 'agent_detail_screen.dart';

/// Reads the same things of every shown instance and keeps them side by side. A Sentinel that starts to answer is asked
/// again, and so is one whose answer is old when the person comes back; nothing is asked regularly.
class EachSession extends StatefulWidget {
  final List<SentinelProvider> sessions;
  final Future<Map<String, ApiReply>> Function(SentinelProvider session) load;
  final Widget Function(BuildContext context, Map<SentinelProvider, Map<String, ApiReply>> read, Future<void> Function() reload) builder;
  /// Whether its page is the one on the screen; coming back to it reads an old answer again.
  final bool visible;

  /// Says above the content from when it is.
  final bool saysWhen;
  const EachSession(this.sessions, this.load, this.builder, {this.visible = true, this.saysWhen = false, super.key});

  /// After this long a kept answer is read again.
  @visibleForTesting
  static Duration stale = const Duration(minutes: 3);
  @override
  State<EachSession> createState() => _EachSessionState();
}

class _EachSessionState extends State<EachSession> with WidgetsBindingObserver {
  final Map<SentinelProvider, Map<String, ApiReply>> _read = {};
  final Map<SentinelProvider, bool> _live = {};
  final Map<SentinelProvider, DateTime> _at = {}; // of the last answer that brought something
  final Set<SentinelProvider> _asking = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(EachSession old) {
    super.didUpdateWidget(old);
    _check();
    if (widget.visible && !old.visible) _renew();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.visible) _renew();
  }

  void _renew() {
    for (final s in widget.sessions) {
      final at = _at[s];
      if (at != null && !_asking.contains(s) && s.isLive && DateTime.now().difference(at) >= EachSession.stale) _one(s);
    }
  }

  void _check() {
    for (final s in widget.sessions) {
      final before = _live[s];
      _live[s] = s.isLive;
      if (before == null || !before && s.isLive) _one(s);
    }
  }

  Future<void> _one(SentinelProvider s) async {
    _asking.add(s);
    final Map<String, ApiReply> r;
    try {
      r = await widget.load(s);
    } finally {
      _asking.remove(s);
    }
    // What was read before stays readable when the connection is gone; the strip says that it is old.
    if (mounted) {
      setState(() {
        if (r.values.any((v) => v.ok)) _at[s] = DateTime.now();
        _read[s] = {for (final e in r.entries) e.key: e.value.ok ? e.value : (_read[s]?[e.key]?.ok ?? false) ? _read[s]![e.key]! : e.value};
      });
    }
  }

  Future<void> _reload() => Future.wait([for (final s in widget.sessions) _one(s)]);

  /// The oldest of what is on the screen.
  DateTime? get _since => [for (final s in widget.sessions) if (_at[s] case final t?) t].fold(null, (a, t) => a == null || t.isBefore(a) ? t : a);

  @override
  Widget build(BuildContext context) {
    final content = widget.builder(context, {for (final s in widget.sessions) if (_read[s] != null) s: _read[s]!}, _reload);
    final since = widget.saysWhen ? _since : null;
    return RefreshIndicator(
        onRefresh: _reload,
        child: since == null
            ? content
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                    padding: const EdgeInsets.fromLTRB(side, 0, side, 2),
                    child: Text(context.tr('state_at', args: [dayTime(context, since.toUtc().toIso8601String())]),
                        textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: AppTheme.muted))),
                Expanded(child: content),
              ]));
  }
}

/// Machines with an agent: the ones that do not report come first.
class MachinesScreen extends StatefulWidget {
  final bool visible;
  const MachinesScreen({this.visible = true, super.key});
  @override
  State<MachinesScreen> createState() => _MachinesScreenState();
}

class _MachinesScreenState extends State<MachinesScreen> {
  String _q = '';

  /// '' all, 'silent' or 'found'.
  String _only = '';

  void _compare(BuildContext context, SentinelProvider s, List<Map<String, dynamic>> agents) =>
      openIn(context, s, AgentCompareScreen(agentHostnames: [for (final a in agents) '${a['hostname']}']));

  @override
  Widget build(BuildContext context) => MainPage(
        context.tr('nav_machines'),
        onSearch: (q) => setState(() => _q = q),
        (context, sessions) => EachSession(
          key: ValueKey(sessions.map((s) => s.apiService.storage.id).join(' ')),
          sessions,
          visible: widget.visible,
          saysWhen: true,
          (s) async => {'agents': await s.apiService.read('/api/agents/list')},
          (context, read, reload) {
            final several = sessions.length > 1;
            final all = [
              for (final MapEntry(key: s, value: r) in read.entries)
                for (final a in asMaps(r['agents']!.data?['agents'])) (s, a)
            ];
            // A machine that may be off (a notebook) is not a trouble.
            bool rest(Map<String, dynamic> a) => !agentOnline(a) && asBool(a['ignore_offline']);
            bool silent(Map<String, dynamic> a) => !agentOnline(a) && !rest(a);
            final open = <(SentinelProvider, String), List<String>>{};
            for (final s in sessions) {
              for (final i in s.listed) {
                (open[(s, i.host.trim().toLowerCase())] ??= []).add(i.severity);
              }
            }
            List<String> found((SentinelProvider, Map<String, dynamic>) x) => open[(x.$1, '${x.$2['hostname']}'.trim().toLowerCase())] ?? const [];
            int worst((SentinelProvider, Map<String, dynamic>) x) => found(x).fold(0, (n, s) => max(n, severityRank(s)));
            final off = all.where((x) => silent(x.$2)).length, withFound = all.where((x) => found(x).isNotEmpty).length;
            final rows = [for (final x in all) if ((_only != 'silent' || silent(x.$2)) && (_only != 'found' || found(x).isNotEmpty) && '${x.$2['hostname']} ${x.$2['agent_group'] ?? ''}'.toLowerCase().contains(_q)) x]
              ..sort((x, y) {
                final on = (silent(x.$2) ? 0 : 1) - (silent(y.$2) ? 0 : 1);
                if (on != 0) return on;
                final sev = worst(y) - worst(x);
                return sev != 0 ? sev : '${x.$2['hostname']}'.compareTo('${y.$2['hostname']}');
              });
            final resting = [for (final x in rows) if (rest(x.$2)) x];
            final failed = [for (final e in read.entries) if (!e.value['agents']!.ok) e.key];
            final silentOnes = [for (final s in read.keys) if (!s.isLive && s.mode != Mode.connecting) s], someone = anyAnswers(sessions);
            void only(String what) => setState(() => _only = _only == what ? '' : what);
            Widget row((SentinelProvider, Map<String, dynamic>) x) => _row(context, x.$1, x.$2, found(x), several, reload);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ChipRow([
                ChipRow.chip(all.isEmpty ? context.tr('all_short') : '${context.tr('all_short')} ${all.length}', _only.isEmpty, () => only('')),
                if (off > 0 || _only == 'silent') ChipRow.chip('${context.tr('ma_silent_n')} $off', _only == 'silent', () => only('silent')),
                if (withFound > 0 || _only == 'found') ChipRow.chip('${context.tr('ma_found_n')} $withFound', _only == 'found', () => only('found')),
              ]),
              Expanded(
                child: ListView(padding: pagePadding(context), children: [
                  if (read.length < sessions.length) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
                  for (final s in failed)
                    if (!silentOnes.contains(s)) EmptyState(context.tr('err_${read[s]!['agents']!.error}'), text: several ? s.name : null) else if (!someone) NeedsServer(s),
                  for (final x in rows) if (!rest(x.$2)) row(x),
                  if (_q.isNotEmpty || _only.isNotEmpty) for (final x in resting) row(x),
                  if (_q.isEmpty && _only.isEmpty && resting.isNotEmpty)
                    RowGroup('${context.tr('ma_ignored')} ${resting.length}', [for (final x in resting) row(x)],
                        icon: Icons.power_settings_new_rounded, lines: [context.tr('ma_ignored_sub')]),
                  if (rows.isEmpty && failed.length < read.length && read.length == sessions.length) EmptyState(context.tr(all.isEmpty ? 'empty_agents' : 'no_match')),
                  for (final e in read.entries)
                    if (asMaps(e.value['agents']!.data?['agents']).length > 1)
                      SettingsTile(Icons.compare_arrows_rounded, '${context.tr('title_agent_compare')}${several ? ' (${e.key.apiService.storage.name})' : ''}',
                          onTap: () => _compare(context, e.key, asMaps(e.value['agents']!.data!['agents']))),
                  if (someone) for (final s in silentOnes) SilentRow(s),
                ]),
              ),
            ]);
          },
        ),
      );

  Widget _row(BuildContext context, SentinelProvider s, Map<String, dynamic> a, List<String> open, bool several, Future<void> Function() reload) {
    final host = '${a['hostname']}', up = agentOnline(a), rest = !up && asBool(a['ignore_offline']);
    final critical = open.where((x) => x == 'critical').length, worst = severities.where((x) => open.contains(x) || x == 'medium' && open.contains('warning')).firstOrNull;
    return ListRow(host,
        titleLines: 1,
        icon: Icons.dns_outlined,
        edge: up ? AppTheme.green : rest ? AppTheme.muted : AppTheme.red,
        // A silent machine is red, the others have the colour of their worst finding.
        tint: !up ? (rest ? null : AppTheme.red) : worst == null ? AppTheme.green : severityColor(worst),
        iconLabel: context.tr(up ? 'ma_online' : 'ma_offline'),
        right: critical > 0 ? context.trn('n_crit', critical) : open.isEmpty ? null : context.trn('n_findings', open.length),
        rightColor: critical > 0 ? AppTheme.red : null,
        tag: instanceTag(context, s, several),
        lines: [
          [
            if (!up) context.tr(rest ? 'ma_off_for' : 'ma_silent', args: [age(a['last_seen'])]), if (up) (a['load'] as Map?)?['disk'] is num ? context.tr('ma_disk_n', args: ['${(a['load']['disk'] as num).round()}']) : '${a['os_name'] ?? ''}',
            if (inMaintenance(a)) context.tr('lbl_maintenance').toLowerCase(),
          ].where((x) => x.isNotEmpty).join(' · ')
        ],
        onTap: () async {
          await openIn(context, s, AgentDetailScreen(hostname: host, agentData: a));
          unawaited(reload());
        });
  }
}
