import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/mode.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../services/json_util.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/connection_header.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/settings_tiles.dart';
import 'agent_actions.dart';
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
    var since = widget.saysWhen ? _since : null;
    final header = widget.saysWhen ? HeaderNote.of(context) : null;
    if (header != null) {
      final words = since == null ? null : context.tr('state_at', args: [dayTime(context, since.toUtc().toIso8601String())]);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) header.value = words;
      });
      since = null; // said there, not here
    }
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

/// By the name of the system; an unknown one is a server.
IconData _systemIcon(Map<String, dynamic> a) {
  final os = '${a['os_id'] ?? ''} ${a['os_name'] ?? ''}'.toLowerCase();
  if (os.contains('windows')) return Icons.window_rounded;
  if (os.contains('raspb') || os.contains('raspberry')) return Icons.developer_board_rounded;
  if (os.contains('routeros') || os.contains('openwrt')) return Icons.router_outlined;
  if (os.contains('macos') || os.contains('darwin')) return Icons.laptop_mac_rounded;
  return Icons.dns_outlined;
}

/// Machines with an agent: the ones that do not report come first, unless another order is chosen.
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

  /// Machines whose decision is being sent: nothing goes out twice.
  final Set<(SentinelProvider, String)> _busy = {};

  Future<void> _decide(BuildContext context, SentinelProvider s, String host, bool approve, Future<void> Function() reload) async {
    if (!_busy.add((s, host))) return;
    setState(() {});
    try {
      if (approve ? await approveMachine(context, s, host) : await removeMachine(context, s, host, waiting: true)) await reload();
    } finally {
      if (mounted) setState(() => _busy.remove((s, host)));
    }
  }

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
            bool rest(Map<String, dynamic> a) => !agentWaiting(a) && !agentOnline(a) && asBool(a['ignore_offline']);
            bool silent(Map<String, dynamic> a) => !agentWaiting(a) && !agentOnline(a) && !rest(a);
            final open = <(SentinelProvider, String), List<String>>{};
            for (final s in sessions) {
              for (final i in s.listed) {
                (open[(s, i.host.trim().toLowerCase())] ??= []).add(i.severity);
              }
            }
            List<String> found((SentinelProvider, Map<String, dynamic>) x) => open[(x.$1, '${x.$2['hostname']}'.trim().toLowerCase())] ?? const [];
            int worst((SentinelProvider, Map<String, dynamic>) x) => found(x).fold(0, (n, s) => max(n, severityRank(s)));
            final view = context.watch<StorageService>().machinesView, order = view['sort'] ?? '';
            final closed = {...?view['closed']?.split('\n')};
            double disk((SentinelProvider, Map<String, dynamic>) x) => ((x.$2['load'] as Map?)?['disk'] as num?)?.toDouble() ?? -1;
            final off = all.where((x) => silent(x.$2)).length, withFound = all.where((x) => found(x).isNotEmpty).length;
            final rows = [for (final x in all) if ((_only != 'silent' || silent(x.$2)) && (_only != 'found' || found(x).isNotEmpty) && '${x.$2['hostname']} ${x.$2['agent_group'] ?? ''}'.toLowerCase().contains(_q)) x]
              ..sort((x, y) {
                final name = '${x.$2['hostname']}'.toLowerCase().compareTo('${y.$2['hostname']}'.toLowerCase());
                if (order == 'name') return name;
                if (order == 'disk') return disk(y) != disk(x) ? disk(y).compareTo(disk(x)) : name;
                final on = (silent(x.$2) ? 0 : 1) - (silent(y.$2) ? 0 : 1);
                if (on != 0) return on;
                final sev = worst(y) - worst(x);
                return sev != 0 ? sev : name;
              });
            final resting = [for (final x in rows) if (rest(x.$2)) x];
            final failed = [for (final e in read.entries) if (!e.value['agents']!.ok) e.key];
            final silentOnes = [for (final s in read.keys) if (!s.isLive && s.mode != Mode.connecting) s], someone = anyAnswers(sessions);
            void only(String what) => setState(() => _only = _only == what ? '' : what);
            Widget row((SentinelProvider, Map<String, dynamic>) x) => _row(context, x.$1, x.$2, found(x), several, reload);
            // Groups as set on the web; the machines without one come last.
            String group((SentinelProvider, Map<String, dynamic>) x) => '${x.$2['agent_group'] ?? ''}';
            final waiting = [for (final x in rows) if (agentWaiting(x.$2)) x];
            final watched = [for (final x in rows) if (!rest(x.$2) && !agentWaiting(x.$2)) x];
            final groups = {for (final x in all) if (!agentWaiting(x.$2)) group(x)}.toList()..sort((a, b) => a.isEmpty || b.isEmpty ? b.length.compareTo(a.length) : a.compareTo(b));
            final grouped = groups.any((g) => g.isNotEmpty), searching = _q.isNotEmpty || _only.isNotEmpty;
            final storage = context.read<StorageService>();
            List<Widget> part(String name) {
              final its = [for (final x in watched) if (group(x) == name) x];
              if (its.isEmpty) return const [];
              // What is searched for is never hidden in a closed group.
              final open = searching || !closed.contains(name), quiet = its.where((x) => silent(x.$2)).length;
              return [
                Semantics(
                  expanded: open,
                  child: ListRow(name.isEmpty ? context.tr('lbl_no_group') : name,
                      titleLines: 2,
                      icon: open ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                      right: quiet > 0 ? '${context.tr('ma_silent_n')} $quiet / ${its.length}' : '${its.length}',
                      rightColor: quiet > 0 ? AppTheme.red : null,
                      onTap: searching ? null : () => storage.setMachinesView({...view, 'closed': (open ? {...closed, name} : closed.difference({name})).join('\n')})),
                ),
                if (open) for (final x in its) row(x),
              ];
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ChipRow([
                ChipRow.chip(all.isEmpty ? context.tr('all_short') : '${context.tr('all_short')} ${all.length}', _only.isEmpty, () => only('')),
                if (off > 0 || _only == 'silent') ChipRow.chip('${context.tr('ma_silent_n')} $off', _only == 'silent', () => only('silent')),
                if (withFound > 0 || _only == 'found') ChipRow.chip('${context.tr('ma_found_n')} $withFound', _only == 'found', () => only('found')),
                if (all.length > 1) _sortChip(context, order, (to) => storage.setMachinesView({...view, 'sort': to})),
              ]),
              Expanded(
                child: ListView(padding: pagePadding(context), children: [
                  if (read.length < sessions.length) const Skeleton(rows: 4),
                  if (waiting.isNotEmpty) SectionTitle(context.tr('ag_waiting'), note: '${waiting.length}'),
                  for (final x in waiting) _waitingRow(context, x.$1, x.$2, several, reload),
                  for (final s in failed)
                    if (!silentOnes.contains(s)) EmptyState(context.tr('err_${read[s]!['agents']!.error}'), text: several ? s.name : null) else if (!someone) NeedsServer(s),
                  if (grouped) for (final g in groups) ...part(g) else for (final x in watched) row(x),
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

  static Widget _sortChip(BuildContext context, String order, void Function(String) choose) {
    String words(String o) => context.tr('ma_sort_${o.isEmpty ? 'trouble' : o}');
    return MenuAnchor(
      menuChildren: [
        for (final o in const ['', 'disk', 'name'])
          MenuItemButton(leadingIcon: Icon(o == order ? Icons.check_rounded : null, size: 18), onPressed: () => choose(o), child: Text(words(o))),
      ],
      builder: (_, menu, __) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ActionChip(
            avatar: const Icon(Icons.swap_vert_rounded, size: 18),
            label: Text(words(order)),
            tooltip: context.tr('ma_sort'),
            onPressed: () => menu.isOpen ? menu.close() : menu.open()),
      ),
    );
  }

  Widget _waitingRow(BuildContext context, SentinelProvider s, Map<String, dynamic> a, bool several, Future<void> Function() reload) {
    final host = '${a['hostname']}', since = dayTime(context, a['registered_at']);
    final can = s.isLive && !_busy.contains((s, host));
    return ListRow(host,
        titleLines: 1,
        icon: _systemIcon(a),
        edge: AppTheme.orange,
        tag: instanceTag(context, s, several),
        lines: ['${a['os_name'] ?? ''}', if (since.isNotEmpty) context.tr('ag_since', args: [since])],
        below: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, children: [
            FilledButton(onPressed: can ? () => _decide(context, s, host, true, reload) : null, child: Text(context.tr('ag_approve'))),
            OutlinedButton(onPressed: can ? () => _decide(context, s, host, false, reload) : null, child: Text(context.tr('ag_reject'))),
          ]),
          if (!s.isLive) Text(noChangeText(context, s), style: TextStyle(fontSize: 13, height: 1.35, color: AppTheme.muted)),
        ]),
        onTap: () async {
          await openIn(context, s, AgentDetailScreen(hostname: host, agentData: a));
          unawaited(reload());
        });
  }

  Widget _row(BuildContext context, SentinelProvider s, Map<String, dynamic> a, List<String> open, bool several, Future<void> Function() reload) {
    final host = '${a['hostname']}', up = agentOnline(a), rest = !up && asBool(a['ignore_offline']);
    final critical = open.where((x) => x == 'critical').length, worst = severities.where((x) => open.contains(x) || x == 'medium' && open.contains('warning')).firstOrNull;
    final load = a['load'] as Map?, disk = up ? (load?['disk']) : null;
    final since = dayTime(context, a['last_seen']), upkeep = inMaintenance(a);
    return ListRow(host,
        titleLines: 1,
        icon: _systemIcon(a),
        edge: up ? AppTheme.green : rest ? AppTheme.muted : AppTheme.red,
        // A silent machine is red, the others have the colour of their worst finding.
        tint: !up ? (rest ? null : AppTheme.red) : worst == null ? AppTheme.green : severityColor(worst),
        iconLabel: context.tr(up ? 'ma_online' : 'ma_offline'),
        right: critical > 0 ? context.trn('n_crit', critical) : open.isEmpty ? null : context.trn('n_findings', open.length),
        rightColor: critical > 0 ? AppTheme.red : null,
        tag: instanceTag(context, s, several),
        lines: [if (up) disk is num ? context.tr('ma_disk_n', args: ['${disk.round()}']) : '${a['os_name'] ?? ''}'],
        chips: [
          if (!up) (since.isEmpty ? context.tr('ma_offline') : context.tr(rest ? 'ma_off_for' : 'ma_silent', args: [since]), rest ? AppTheme.muted : AppTheme.red),
          if (upkeep) (context.tr('lbl_maintenance'), AppTheme.orange),
        ],
        below: disk is num ? Padding(padding: const EdgeInsets.only(top: 4), child: DiskBar(disk, load!)) : null,
        onTap: () async {
          await openIn(context, s, AgentDetailScreen(hostname: host, agentData: a));
          unawaited(reload());
        });
  }
}
