import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../l10n/tr_extension.dart';
import 'package:provider/provider.dart';
import '../widgets/sys_monitor_widget.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_analytics.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic> _dash = {};
  Map<String, dynamic> _changes = {};
  bool _changesBannerDismissed = false;

  @override
  void initState() {
    super.initState();
    _loadDash();
    _loadChanges();
  }

  Future<void> _loadDash() async {
    final api = context.read<SentinelProvider>().apiService;
    final d = await api.fetchDashboard();
    if (mounted) setState(() => _dash = d);
  }

  Future<void> _loadChanges() async {
    final api = context.read<SentinelProvider>().apiService;
    final d = await api.fetchChangesSinceLogin();
    if (mounted) setState(() { _changes = d; _changesBannerDismissed = false; });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SentinelProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final issues = provider.issues;

    final criticalCount = issues.where((i) => i.severity.toLowerCase() == 'critical').length;
    final warningCount  = issues.where((i) => i.severity.toLowerCase() == 'warning').length;
    final totalCount    = issues.length;

    // dashboard API data
    final agents      = _dash['agents'] as Map? ?? {};
    final topPlugins  = List<Map<String, dynamic>>.from((_dash['top_plugins'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final sparklines  = List<Map<String, dynamic>>.from((_dash['sparklines'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final recentApi   = List<Map<String, dynamic>>.from((_dash['recent_issues'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final pendingCount  = _dash['pending_actions'] ?? 0;
    final aiQueue       = _dash['ai_queue'] ?? 0;
    final aiLatency     = _dash['ai_latency'] ?? '—';
    final version       = _dash['version'] as String? ?? '';
    final snoozed       = (_dash['issues'] as Map?)?['snoozed'] ?? 0;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RefreshIndicator(
        onRefresh: () async {
          await provider.refreshIssues();
          await provider.refreshMetrics();
          await _loadDash();
          await _loadChanges();
        },
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Header gradient
            SliverToBoxAdapter(child: Container(
              decoration: BoxDecoration(gradient: LinearGradient(
                begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: provider.isOnline
                    ? [const Color(0xff0d47a1), const Color(0xff0078d4)]
                    : [const Color(0xff5c1010), const Color(0xff9c1919)],
              )),
              child: SafeArea(bottom: false, child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(width: 36, height: 36, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), shape: BoxShape.circle), child: const Icon(Icons.shield_rounded, color: Colors.white, size: 20)),
                    const SizedBox(width: 10),
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('SENTINEL', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16, letterSpacing: 2)),
                      Text(version.isNotEmpty ? 'v$version' : context.tr('lbl_dashboard'), style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 11)),
                    ]),
                    const Spacer(),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 7, height: 7, decoration: BoxDecoration(color: provider.isOnline ? Colors.greenAccent : Colors.redAccent, shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          Text(provider.isOnline ? context.tr('status_online') : context.tr('status_offline'), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500)),
                        ]),
                      ),
                      if (provider.lastRefresh != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3, right: 2),
                          child: Text('↻ ${_formatAge(provider.lastRefresh!)}', style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 9)),
                        ),
                    ]),
                  ]),
                  const SizedBox(height: 20),
                  Row(children: [
                    _summaryChip(totalCount.toString(), context.tr('lbl_total_issues'), Colors.white.withValues(alpha: 0.2), Colors.white),
                    const SizedBox(width: 8),
                    _summaryChip(criticalCount.toString(), context.tr('lbl_critical'), Colors.red.withValues(alpha: 0.25), Colors.redAccent),
                    const SizedBox(width: 8),
                    _summaryChip(warningCount.toString(), context.tr('lbl_warning'), Colors.orange.withValues(alpha: 0.2), Colors.orange),
                    if (snoozed > 0) ...[
                      const SizedBox(width: 8),
                      _summaryChip('$snoozed', context.tr('lbl_snoozed'), Colors.blue.withValues(alpha: 0.2), Colors.lightBlueAccent),
                    ],
                  ]),
                ]),
              )),
            )),

            // Changes-since-login banner
            if (!_changesBannerDismissed &&
                ((_changes['new_count'] ?? 0) > 0 || (_changes['resolved_count'] ?? 0) > 0))
              SliverToBoxAdapter(child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xff0078d4).withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xff0078d4).withValues(alpha: 0.35)),
                  ),
                  child: Row(children: [
                    const SizedBox(width: 12),
                    const Icon(Icons.info_outline_rounded, color: Color(0xff0078d4), size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(
                        context.tr('banner_changes_since_login',
                            args: ['${_changes['new_count'] ?? 0}', '${_changes['resolved_count'] ?? 0}']),
                        style: const TextStyle(color: Color(0xff0078d4), fontSize: 12, fontWeight: FontWeight.w500),
                      ),
                    )),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 16, color: Color(0xff0078d4)),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => setState(() => _changesBannerDismissed = true),
                    ),
                    const SizedBox(width: 8),
                  ]),
                ),
              )),

            // Sys monitor
            SliverToBoxAdapter(child: ColorFiltered(
              colorFilter: provider.isOnline
                  ? const ColorFilter.mode(Colors.transparent, BlendMode.multiply)
                  : const ColorFilter.matrix(<double>[0.2126,0.7152,0.0722,0,0, 0.2126,0.7152,0.0722,0,0, 0.2126,0.7152,0.0722,0,0, 0,0,0,1,0]),
              child: const SysMonitorWidget(),
            )),

            // Offline / cache warning
            if (!provider.isOnline)
              SliverToBoxAdapter(child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
                decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.12), border: Border.all(color: Colors.red.withValues(alpha: 0.4)), borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  const Icon(Icons.wifi_off_rounded, color: Colors.redAccent, size: 18),
                  const SizedBox(width: 10),
                  Expanded(child: Text(
                    provider.fromCache && provider.lastRefresh != null
                        ? '${context.tr('status_offline_banner')} · ${context.tr('lbl_cached')}: ${_formatAge(provider.lastRefresh!)}'
                        : context.tr('status_offline_banner'),
                    style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12),
                  )),
                  TextButton(
                    onPressed: () => provider.retry(),
                    child: Text(context.tr('btn_retry'), style: const TextStyle(color: Colors.redAccent, fontSize: 11)),
                  ),
                ]),
              )),

            // Quick stats: uptime/cpu/ram + pending/queue/latency
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Column(children: [
                Row(children: [
                  _quickCard(context.tr('lbl_uptime'), _dash['uptime'] ?? provider.metrics?.uptime ?? '—', Icons.access_time_rounded, Colors.green, isDark),
                  const SizedBox(width: 8),
                  _quickCard(context.tr('lbl_load'), provider.metrics?.cpuLoad ?? '—', Icons.speed_rounded, Colors.orange, isDark),
                  const SizedBox(width: 8),
                  _quickCard('RAM', provider.metrics?.ramUsage ?? '—', Icons.memory_rounded, Colors.purple, isDark),
                ]),
                const SizedBox(height: 8),
                Row(children: [
                  _quickCard(context.tr('lbl_pending'), '$pendingCount', Icons.bolt_rounded, Colors.amber, isDark),
                  const SizedBox(width: 8),
                  _quickCard('AI Queue', '$aiQueue', Icons.queue_rounded, Colors.cyan, isDark),
                  const SizedBox(width: 8),
                  _quickCard('AI Latency', '$aiLatency', Icons.timer_rounded, Colors.teal, isDark),
                ]),
              ]),
            )),

            // Agent stats
            if (agents.isNotEmpty)
              SliverToBoxAdapter(child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: _buildAgentStats(context, agents, isDark),
              )),

            // Channel distribution
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: _buildChannelDistribution(context, provider, isDark),
            )),

            // Temperature sparklines
            if (sparklines.isNotEmpty)
              SliverToBoxAdapter(child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: _buildSparklines(context, sparklines, isDark),
              )),

            // Top plugins
            if (topPlugins.isNotEmpty)
              SliverToBoxAdapter(child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                child: _buildTopPlugins(context, topPlugins, isDark),
              )),

            // Recent issues (from API)
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: _buildRecentIssues(context, recentApi.isNotEmpty ? recentApi : null, issues, isDark),
            )),

            const SliverToBoxAdapter(child: SizedBox(height: 20)),
          ],
        ),
      ),
    );
  }

  Widget _summaryChip(String value, String label, Color bg, Color fg) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Column(children: [
        Text(value, style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 20)),
        Text(label, style: TextStyle(color: fg.withValues(alpha: 0.8), fontSize: 9), overflow: TextOverflow.ellipsis),
      ]),
    ));
  }

  Widget _quickCard(String label, String value, IconData icon, Color color, bool isDark) {
    return Expanded(child: Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xff1e1e1e) : Colors.white,
        border: Border.all(color: color.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(10),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 4, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(height: 6),
        Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87), overflow: TextOverflow.ellipsis),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 9)),
      ]),
    ));
  }

  Widget _card(bool isDark, {required Widget child}) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: isDark ? const Color(0xff1e1e1e) : Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05), blurRadius: 8, offset: const Offset(0, 2))],
    ),
    child: child,
  );

  Widget _sectionTitle(String title, bool isDark) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(title, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white54 : Colors.black54)),
  );

  Widget _buildAgentStats(BuildContext context, Map agents, bool isDark) {
    final online  = agents['online'] ?? 0;
    final offline = agents['offline'] ?? 0;
    final total   = agents['total'] ?? 0;
    if (total == 0) return const SizedBox.shrink();
    return _card(isDark, child: Row(children: [
      Expanded(child: Column(children: [
        Text('$total', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
        Text(context.tr('lbl_agents_total'), style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ])),
      Container(width: 1, height: 36, color: isDark ? Colors.white12 : Colors.black12),
      Expanded(child: Column(children: [
        Text('$online', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.green)),
        Text(context.tr('lbl_online'), style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ])),
      Container(width: 1, height: 36, color: isDark ? Colors.white12 : Colors.black12),
      Expanded(child: Column(children: [
        Text('$offline', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: offline > 0 ? Colors.red : Colors.grey)),
        Text(context.tr('lbl_offline'), style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ])),
    ]));
  }

  Widget _buildChannelDistribution(BuildContext context, SentinelProvider provider, bool isDark) {
    final sd = provider.statusCheckData;
    final channels = [
      {'label': 'Infra',    'count': sd['issues'] ?? 0,          'color': const Color(0xff0078d4)},
      {'label': 'Agent',    'count': sd['agent_issues'] ?? 0,     'color': Colors.orange},
      {'label': 'Security', 'count': sd['security_issues'] ?? 0,  'color': Colors.red},
      {'label': 'Root',     'count': sd['root_issues'] ?? 0,      'color': Colors.purple},
    ];
    final total = channels.fold<int>(0, (s, c) => s + (c['count'] as int));
    if (total == 0) return const SizedBox.shrink();

    return _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle(context.tr('lbl_alert_distribution'), isDark),
      Row(children: channels.map((c) {
        final count = c['count'] as int;
        final color = c['color'] as Color;
        final pct = total > 0 ? count / total : 0.0;
        return Expanded(child: Column(children: [
          Text('$count', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: color)),
          const SizedBox(height: 4),
          Container(height: 4, decoration: BoxDecoration(color: color.withValues(alpha: pct > 0 ? 0.7 : 0.15), borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 4),
          Text(c['label'] as String, style: const TextStyle(fontSize: 10, color: Colors.grey)),
        ]));
      }).toList()),
    ]));
  }

  Widget _buildSparklines(BuildContext context, List<Map<String, dynamic>> sparklines, bool isDark) {
    return _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle(context.tr('lbl_temp_sparklines'), isDark),
      ...sparklines.take(6).map((s) {
        final host = s['host'] as String? ?? '';
        final latest = (s['latest'] as num?)?.toDouble() ?? 0.0;
        final history = List<num>.from(s['history'] ?? []);
        final maxY = history.isEmpty ? 1.0 : history.map((v) => v.toDouble()).reduce((a, b) => a > b ? a : b) * 1.1;
        final color = latest > 80 ? Colors.red : latest > 60 ? Colors.orange : Colors.green;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            SizedBox(width: 90, child: Text(host.length > 12 ? '${host.substring(0, 11)}…' : host, style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : Colors.black54), overflow: TextOverflow.ellipsis)),
            Expanded(child: SizedBox(
              height: 28,
              child: history.length > 1 ? LineChart(LineChartData(
                minY: 0, maxY: maxY.clamp(1.0, double.infinity),
                lineBarsData: [LineChartBarData(
                  spots: history.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.toDouble())).toList(),
                  isCurved: true, color: color, barWidth: 1.5,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.08)),
                )],
                titlesData: const FlTitlesData(leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)), rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)), topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)), bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false))),
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
              )) : const SizedBox.shrink(),
            )),
            const SizedBox(width: 8),
            Text('${latest.toStringAsFixed(1)}°', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
          ]),
        );
      }),
    ]));
  }

  Widget _buildTopPlugins(BuildContext context, List<Map<String, dynamic>> plugins, bool isDark) {
    int countOf(Map<String, dynamic> p) =>
        ((p['total'] ?? p['count'] ?? p['issue_count'] ?? 0) as num).toInt();
    final maxCount = plugins.map(countOf).fold(1, (a, b) => a > b ? a : b);
    return _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle(context.tr('lbl_top_plugins'), isDark),
      ...plugins.take(5).map((p) {
        final name  = (p['plugin'] ?? p['plugin_name'] ?? '?') as String;
        final count = countOf(p);
        final pct   = maxCount > 0 ? count / maxCount : 0.0;
        return Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(children: [
            SizedBox(width: 120, child: Text(name, style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87), overflow: TextOverflow.ellipsis)),
            Expanded(child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(value: pct, backgroundColor: Colors.grey.withValues(alpha: 0.15), color: const Color(0xff0078d4), minHeight: 6),
            )),
            const SizedBox(width: 8),
            SizedBox(width: 28, child: Text('$count', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.white54 : Colors.black54), textAlign: TextAlign.right)),
          ]),
        );
      }),
    ]));
  }

  Widget _buildRecentIssues(BuildContext context, List<Map<String, dynamic>>? apiIssues, List issues, bool isDark) {
    if (apiIssues != null && apiIssues.isNotEmpty) {
      return _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle(context.tr('lbl_recent_issues'), isDark),
        ...apiIssues.take(8).map((item) {
          final host    = item['host'] as String? ?? '';
          final msg     = item['last_line'] as String? ?? '';
          final ch      = (item['channel'] ?? item['channel_type'] ?? '') as String;
          final color   = ch.toLowerCase() == 'security' ? Colors.red : ch.toLowerCase() == 'agent' ? Colors.orange : const Color(0xff0078d4);
          return Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(children: [
              Container(width: 4, height: 34, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 8),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(host, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isDark ? Colors.white : Colors.black87), overflow: TextOverflow.ellipsis),
                Text(msg, style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : Colors.black54), maxLines: 1, overflow: TextOverflow.ellipsis),
              ])),
              Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1), decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(3)), child: Text(ch.toUpperCase(), style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: color))),
            ]),
          );
        }),
      ]));
    }
    if (issues.isEmpty) return const SizedBox.shrink();
    return _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle(context.tr('lbl_recent_issues'), isDark),
      ...issues.take(5).map((issue) {
        final sc = _severityColor(issue.severity);
        return Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Row(children: [
            Container(width: 4, height: 34, decoration: BoxDecoration(color: sc, borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 8),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(issue.host, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11, color: isDark ? Colors.white : Colors.black87), overflow: TextOverflow.ellipsis),
              Text(issue.lastLine, style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : Colors.black54), maxLines: 1, overflow: TextOverflow.ellipsis),
            ])),
            Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1), decoration: BoxDecoration(color: sc.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(3)), child: Text(issue.severity.toUpperCase(), style: TextStyle(fontSize: 8, fontWeight: FontWeight.bold, color: sc))),
          ]),
        );
      }),
    ]));
  }

  String _formatAge(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    return '${diff.inHours}h';
  }

  Color _severityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'critical': return const Color(0xffdc3545);
      case 'high':     return Colors.orange;
      case 'medium':   return const Color(0xffffc107);
      default:         return Colors.grey;
    }
  }
}
