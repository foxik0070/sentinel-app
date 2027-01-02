import 'dart:async';
import 'dart:math';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/tr_extension.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_findings.dart';
import '../services/api_ext_overview.dart';
import '../services/json_util.dart';
import '../theme/app_theme.dart';
import '../widgets/finding_bits.dart';
import '../widgets/instance_switch.dart';
import '../widgets/chart_words.dart';
import '../widgets/look.dart';
import '../widgets/mode_strip.dart';
import '../widgets/read_screen.dart';
import '../widgets/schedule_words.dart';
import '../widgets/settings_tiles.dart';
import '../widgets/follow_switch.dart';
import 'agent_actions.dart';
import 'agent_extras.dart';
import 'chat_screen.dart';
import 'findings_screen.dart';
import 'issue_history_screen.dart';
import 'security_screens.dart';


/// One machine on one page: its state, findings, security and what else is known about it.
class AgentDetailScreen extends StatefulWidget {
  final String hostname;

  /// The row of the list it was opened from, shown before the server answers.
  final Map<String, dynamic>? agentData;
  const AgentDetailScreen({required this.hostname, this.agentData, super.key});

  @override
  State<AgentDetailScreen> createState() => _AgentDetailScreenState();
}

class _AgentDetailScreenState extends State<AgentDetailScreen> {
  ApiReply? _detail, _center, _day;

  Map<String, dynamic>? get _agent => _detail?.data?['agent'] is Map<String, dynamic> ? {...?widget.agentData, ..._detail!.data!['agent'] as Map<String, dynamic>} : widget.agentData;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<SentinelProvider>().apiService;
    final detail = await api.read('/api/agents/${Uri.encodeComponent(widget.hostname)}/detail');
    if (mounted) setState(() => _detail = detail);
    // The only way to a whole day of one machine: the comparison, of it with itself.
    final name = Uri.encodeQueryComponent(widget.hostname);
    final day = await api.read('/api/agents/compare?a=$name&b=$name&days=1');
    if (mounted) setState(() => _day = day);
    final center = await api.read('/api/security_center');
    if (mounted) setState(() => _center = center);
  }

  Future<void> _maintenance(bool on) async {
    final session = context.read<SentinelProvider>();
    final minutes = on ? await askUpkeep(context, session.name) : null;
    if (!mounted || on && minutes == null) return;
    final now = DateTime.now();
    final done = on ? context.tr('snack_maintenance_on', args: [momentWords(context, now.add(Duration(minutes: minutes!)), now)]) : context.tr('snack_maintenance_off');
    if (await guardedChange(context, session, () => session.apiService.setAgentMaintenance(widget.hostname, minutes), done: done)) unawaited(_load());
  }

  /// A decision is being sent: nothing goes out twice.
  bool _busy = false;

  /// Approves, or removes and leaves the page of the machine that is gone.
  Future<void> _machine({required bool approve, bool waiting = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final session = context.read<SentinelProvider>(), host = widget.hostname;
    try {
      final done = approve ? await approveMachine(context, session, host) : await removeMachine(context, session, host, waiting: waiting);
      if (!done || !mounted) return;
      approve ? await _load() : Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _mayBeOff(bool on) async {
    final session = context.read<SentinelProvider>();
    if (await guardedChange(context, session, () => session.apiService.setMayBeOff(widget.hostname, on))) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SentinelProvider>(), agent = _agent, host = widget.hostname;
    final waiting = agentWaiting(agent), can = session.isLive && agent != null && !_busy;
    final up = agentOnline(agent), upkeep = inMaintenance(agent);
    final found = [for (final i in session.listed) if (sameHost(i.host, host)) i]..sort((a, b) => severityRank(b.severity) - severityRank(a.severity));
    final state = agent == null ? '' : context.tr(waiting ? 'ag_waiting' : up ? 'ma_online' : 'ma_offline');
    return Scaffold(
      appBar: pageBar(context, session, host,
          [state, if (agent != null && !up && !waiting) age(agent['last_seen']), session.apiService.storage.name, '${agent?['os_name'] ?? ''}'].where((x) => x.isNotEmpty).join(' · '),
          color: agent == null || up ? null : waiting ? AppTheme.orange : AppTheme.red),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(padding: pagePadding(context), children: [
              if (upkeep) ListRow(context.tr('ma_upkeep_until', args: [localTime(agent!['maintenance_until'])]), icon: Icons.construction_rounded, edge: AppTheme.orange, titleLines: 1),
              ..._lastDay(context),
              SectionTitle(context.tr('nav_findings'), note: found.isEmpty ? null : '${found.length}'),
              if (found.isEmpty && session.isLive) ListRow(context.tr('ma_no_findings'), icon: Icons.check_circle_outline_rounded, edge: AppTheme.green, titleLines: 1),
              if (found.isEmpty && !session.isLive) NeedsServer(session),
              for (final i in found) FindingRow((session: session, issue: i), onMachine: true),
              ..._security(context),
              SectionTitle(context.tr('lbl_host')),
              if (_detail?.data?['load'] case {'disk': final num disk}) _disk(context, disk, _detail!.data!['load'] as Map),
              SettingsTile(Icons.inventory_2_outlined, context.tr('ma_packages'), onTap: () => openHere(context, MachineSecurityScreen(host, tab: 2))),
              SettingsTile(Icons.history_rounded, context.tr('ma_week'),
                  value: _detail?.data?['resolved_7d'] == null ? null : context.tr('ma_week_n', args: ['${asInt(_detail!.data!['resolved_7d'])}']), onTap: () => openHere(context, _MachineHistory(host))),
              SettingsTile(Icons.info_outline_rounded, context.tr('ma_facts'), onTap: () => openHere(context, _MachineFacts(host, agent ?? const {}, _detail?.data?['labels'] as Map? ?? const {}))),
              SettingsTile(Icons.show_chart_rounded, context.tr('ma_measured'), onTap: () => openHere(context, _MachineMeasured(host))),
              SettingsTile(Icons.terminal_rounded, context.tr('ma_ssh'), onTap: () => openHere(context, _MachineSsh(host))),
              FollowSwitch(session.apiService.storage, 'machine', host),
              if (agent != null && !waiting) ...[
                MachineExtras(host, agent, _load),
                SettingsSwitch(Icons.power_settings_new_rounded, context.tr('ag_may_off'), context.tr('ag_may_off_sub'), asBool(agent['ignore_offline']), _mayBeOff),
                SettingsTile(Icons.delete_outline_rounded, context.tr('ag_remove'), onTap: () => _machine(approve: false)),
              ],
              if (_detail != null && !_detail!.ok && session.isLive) SettingsNote(context.tr(_detail!.error == 'notfound' ? 'err_gone_machine' : 'err_${_detail!.error}')),
            ]),
          ),
        ),
      ]),
      bottomNavigationBar: BottomButtons(waiting ? [
        FilledButton(onPressed: can ? () => _machine(approve: true) : null, child: Text(context.tr('ag_approve'), textAlign: TextAlign.center)),
        OutlinedButton(onPressed: can ? () => _machine(approve: false, waiting: true) : null, child: Text(context.tr('ag_reject'), textAlign: TextAlign.center)),
      ] : [
        OutlinedButton(onPressed: () => openIn(context, session, ChatScreen(ask: context.tr('ma_ask_text', args: [host]))), child: Text(context.tr('ma_ask'), textAlign: TextAlign.center)),
        OutlinedButton(onPressed: session.isLive && agent != null ? () => _maintenance(!upkeep) : null, child: Text(context.tr(upkeep ? 'ma_upkeep_off' : 'ma_upkeep_on'), textAlign: TextAlign.center)),
      ]),
    );
  }

  /// The fullest disk and the temperature of the processor. Agents send no load of the processor and of the memory.
  List<Widget> _lastDay(BuildContext context) {
    final by = (_day?.data?['data'] as Map?)?[widget.hostname] as Map? ?? const {};
    List<double> values(String metric) => [for (final p in asMaps(by[metric])) if (p['v'] case final num v) v.toDouble()];
    final disks = [for (final m in by.keys) if ('$m'.startsWith('disk_used_pct:') && values('$m').length > 1) '$m']
      ..sort((a, b) => values(b).last.compareTo(values(a).last));
    final series = [
      if (disks.isNotEmpty) (context.tr('ma_disk_at', args: [disks.first.substring(14)]), disks.first, ' %'),
      if (values('temp_cpu').length > 1) (context.tr('ma_temp'), 'temp_cpu', ' °C'),
    ];
    if (series.isEmpty) return const [];
    return [
      SectionTitle(context.tr('ma_day')),
      for (final (name, metric, unit) in series)
        ListRow(name,
            right: '${values(metric).last.round()}$unit',
            lines: ['${values(metric).reduce(min).round()}–${values(metric).reduce(max).round()}$unit'],
            below: _line(values(metric))),
    ];
  }

  /// The fullest disk; a value older than half an hour is grey and says how old it is.
  Widget _disk(BuildContext context, num disk, Map load) {
    final old = asInt((load['age'] as Map?)?['disk']), stale = old > 1800;
    final color = diskColor(disk, load);
    return ListRow(context.tr('ma_disk_at', args: ['${load['disk_path'] ?? ''}']).trim(),
        icon: Icons.storage_rounded,
        titleLines: 1,
        lines: [if (stale) context.tr('ma_disk_old', args: ['${old ~/ 60} min'])],
        right: '${disk.round()} %',
        rightColor: disk >= 80 && !stale ? color : null,
        below: Padding(padding: const EdgeInsets.only(top: 6), child: DiskBar(disk, load)),
        onTap: () => openHere(context, _MachineMeasured(widget.hostname)));
  }

  /// The numbers of the Security Center; without them (another role, no data) only what can be opened.
  List<Widget> _security(BuildContext context) {
    final h = asMaps(_center?.data?['hosts']).where((h) => sameHost('${h['host']}', widget.hostname)).firstOrNull;
    if (h == null) return const [];
    final v = h['vulns'] as Map? ?? {}, kev = asInt(v['kev']), critical = asInt(v['critical']), fixable = asInt(v['fixable']);
    final weak = [for (final f in h['flags'] as List? ?? []) if (!const {'kev', 'critical_cve'}.contains(f)) '$f'];
    void go(int tab, {bool fixable = false}) => openHere(context, MachineSecurityScreen(widget.hostname, tab: tab, fixable: fixable));
    return [
      SectionTitle(context.tr('nav_security')),
      SettingsTile(Icons.bug_report_outlined, context.tr('menu_vulns'),
          value: kev + critical == 0 ? context.tr('ma_none_urgent') : [if (kev > 0) context.trn('n_kev', kev), if (critical > 0) context.trn('n_critical', critical)].join(', '), urgent: kev > 0, onTap: () => go(1)),
      SettingsTile(Icons.system_update_alt_rounded, context.tr('ma_fixable'), value: fixable == 0 ? context.tr('ma_none') : '$fixable', onTap: () => go(1, fixable: true)),
      SettingsTile(Icons.shield_outlined, context.tr('sc_weak'), value: weak.isEmpty ? context.tr('ma_none_n') : '${weak.length}', urgent: weak.any(urgentFlags.contains), onTap: () => go(0)),
    ];
  }
}

class _MachineHistory extends StatelessWidget {
  final String host;
  const _MachineHistory(this.host);

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: '${context.tr('ma_week')}: $host',
        emptyKey: 'empty_no_history',
        load: (api) => api.read('/api/issues/history?host=${Uri.encodeQueryComponent(host)}&days=7&limit=500'),
        cards: (c, d, _) => [for (final i in asMaps(d['items'])) historyRow(c, i, withHost: false)],
      );
}

class _MachineSsh extends StatelessWidget {
  final String host;
  const _MachineSsh(this.host);

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: '${context.tr('ma_ssh')}: $host',
        emptyKey: 'empty_no_ssh_history',
        load: (api) => api.read('/api/agents/${Uri.encodeComponent(host)}/ssh_history?limit=200'),
        cards: (c, d, _) => [
          for (final h in asMaps(d['history']))
            ListRow('${h['command'] ?? '?'}',
                icon: asBool(h['success']) ? Icons.check_rounded : Icons.close_rounded,
                edge: asBool(h['success']) ? AppTheme.green : AppTheme.red,
                iconLabel: c.tr(asBool(h['success']) ? 'rl_done' : 'rl_failed'),
                lines: ['${h['actor'] ?? '?'} · ${localTime(h['executed_at'])}'])
        ],
      );
}

/// What is known about the machine, its labels and thresholds. They are changed on the web.
class _MachineFacts extends StatelessWidget {
  final String host;
  final Map<String, dynamic> agent;
  final Map labels;
  const _MachineFacts(this.host, this.agent, this.labels);

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: '${context.tr('ma_facts')}: $host',
        webOnly: true,
        load: (api) async {
          final path = '/api/agents/${Uri.encodeComponent(host)}';
          final t = await api.read('$path/thresholds');
          if (!t.ok) return t;
          return ApiReply(data: {...t.data!, 'health': (await api.read('$path/health-score-legacy')).data});
        },
        cards: (c, d, _) {
          final health = d['health'] as Map? ?? {}, parts = health['breakdown'] as Map? ?? {};
          final limits = asMaps(d['thresholds']);
          return [
            const SizedBox(height: 4),
            for (final (key, value) in [
              ('ad_system', agent['os_name']),
              ('ad_version', agent['agent_version']),
              ('ad_address', agent['ip_address'] ?? agent['ip']),
              ('ad_cluster', agent['cluster']),
              ('ad_group', agent['agent_group']),
              ('lbl_last_seen', localTime(agent['last_seen'])),
              ('lbl_notes', agent['notes']),
              if (health.isNotEmpty) ('ma_score', '${health['grade']} (${asInt(health['score'])}/100)'),
              if (health.isNotEmpty) ('ma_alerts', '${asInt(parts['alerts_24h'])} · ${asInt(parts['alerts_7d'])}'),
            ])
              if ('${value ?? ''}'.isNotEmpty) FactRow(c.tr(key), '$value'),
            SectionTitle(c.tr('ma_labels')),
            if (labels.isEmpty) SettingsNote(c.tr('empty_no_labels')),
            for (final e in labels.entries) FactRow('${e.key}', '${e.value}'),
            SectionTitle(c.tr('ma_thresholds')),
            if (limits.isEmpty) SettingsNote(c.tr('empty_no_thresholds')),
            for (final t in limits)
              ListRow('${t['metric_pattern'] ?? '?'}', lines: [
                [if (t['above'] != null) '> ${t['above']}', if (t['below'] != null) '< ${t['below']}', areaName(c, '${t['channel'] ?? 'agent'}'.toLowerCase())].join(' · ')
              ]),
          ];
        },
      );
}

class _MachineMeasured extends StatelessWidget {
  final String host;
  const _MachineMeasured(this.host);

  @override
  Widget build(BuildContext context) => ReadScreen(
        title: '${context.tr('ma_measured')}: $host',
        emptyKey: 'empty_no_telemetry',
        load: (api) => api.read('/api/agents/${Uri.encodeComponent(host)}/telemetry?days=3'),
        cards: (c, d, _) {
          final by = <String, List<Map<String, dynamic>>>{};
          for (final m in asMaps(d['telemetry'])) {
            (by['${m['category'] ?? ''} ${m['metric'] ?? '?'}'.trim()] ??= []).add(m);
          }
          // The server sends the newest first.
          return [for (final e in by.entries) _chart(e.key, [for (final m in e.value.reversed) if (m['value'] is num) m])];
        },
      );

  static Widget _chart(String name, List<Map<String, dynamic>> points) {
    final values = [for (final m in points) (m['value'] as num).toDouble()], unit = unitOf(name);
    if (values.isEmpty) return ListRow(name, right: '–');
    final sorted = [...values]..sort();
    return ListRow(name,
        right: '${shortNumber(values.last)}$unit',
        lines: ['${shortNumber(sorted.first)}–${shortNumber(sorted.last)}$unit'],
        below: values.length < 2
            ? null
            : DescribedChart(from: '${points.first['ts']}', to: '${points.last['ts']}', unit: unit, series: [('', values)], height: 64, chart: _line(values)));
  }
}

Widget _line(List<double> values) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: 56,
        child: LineChart(LineChartData(
          gridData: const FlGridData(show: false),
          titlesData: const FlTitlesData(show: false),
          borderData: FlBorderData(show: false),
          lineTouchData: const LineTouchData(enabled: false),
          lineBarsData: [
            LineChartBarData(
              spots: [for (final (n, v) in values.indexed) FlSpot(n.toDouble(), v)],
              color: AppTheme.accent,
              barWidth: 2,
              dotData: const FlDotData(show: false),
            ),
          ],
        )),
      ),
    );
