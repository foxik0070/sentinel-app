import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class AdvancedReportsScreen extends StatefulWidget {
  const AdvancedReportsScreen({super.key});

  @override
  State<AdvancedReportsScreen> createState() => _AdvancedReportsScreenState();
}

class _AdvancedReportsScreenState extends State<AdvancedReportsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;

  // Monthly trend
  Map<String, dynamic> _trend = {};
  bool _trendLoading = true;

  // SLA
  Map<String, dynamic> _sla = {};
  bool _slaLoading = true;

  // Plugin efficiency
  Map<String, dynamic> _pluginEff = {};
  bool _pluginEffLoading = true;

  // AI Trend Report
  String _aiReport = '';
  bool _aiLoading = false;
  int _aiDays = 7;

  int _slaDays = 30;
  int _effDays = 30;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
    _loadAll();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    _loadTrend();
    _loadSla();
    _loadPluginEff();
  }

  Future<void> _loadTrend() async {
    setState(() => _trendLoading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchMonthlyTrend();
    if (mounted) setState(() { _trend = data; _trendLoading = false; });
  }

  Future<void> _loadSla() async {
    setState(() => _slaLoading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchSlaCompliance(days: _slaDays);
    if (mounted) setState(() { _sla = data; _slaLoading = false; });
  }

  Future<void> _loadPluginEff() async {
    setState(() => _pluginEffLoading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchPluginEfficiency(days: _effDays);
    if (mounted) setState(() { _pluginEff = data; _pluginEffLoading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.bar_chart_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_advanced_reports'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        bottom: TabBar(
          controller: _tab,
          isScrollable: true,
          tabs: [
            Tab(text: context.tr('tab_monthly_trend')),
            Tab(text: context.tr('tab_sla')),
            Tab(text: context.tr('tab_plugin_eff')),
            Tab(text: context.tr('tab_ai_trend')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tab,
        children: [
          _buildTrendTab(isDark),
          _buildSlaTab(isDark),
          _buildPluginEffTab(isDark),
          _buildAiTrendTab(isDark),
        ],
      ),
    );
  }

  Widget _buildTrendTab(bool isDark) {
    if (_trendLoading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));

    final months = List<String>.from(_trend['months'] ?? []);
    final data = (_trend['data'] ?? {}) as Map<String, dynamic>;

    if (months.isEmpty) return Center(child: Text(context.tr('empty_no_trend_data'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));

    // Collect all channels
    final channels = <String>{};
    for (final m in data.values) { channels.addAll((m as Map<String, dynamic>).keys); }

    final channelColors = {
      'agent': Colors.blue,
      'security': Colors.purple,
      'root': Colors.orange,
      'alert': Colors.red,
    };

    return RefreshIndicator(
      onRefresh: _loadTrend,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(context.tr('lbl_monthly_trend_chart'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
          const SizedBox(height: 4),
          Text('${months.isNotEmpty ? months.first : ''} – ${months.isNotEmpty ? months.last : ''}', style: const TextStyle(color: Colors.grey, fontSize: 11)),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(12), border: Border.all(color: Theme.of(context).dividerColor)),
            child: SizedBox(
              height: 220,
              child: LineChart(
                LineChartData(
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(color: isDark ? Colors.white10 : Colors.black12, strokeWidth: 0.5),
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, getTitlesWidget: (v, _) => Text('${v.toInt()}', style: const TextStyle(fontSize: 9, color: Colors.grey)))),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(sideTitles: SideTitles(
                      showTitles: true, reservedSize: 22,
                      getTitlesWidget: (v, _) {
                        final idx = v.toInt();
                        if (idx < 0 || idx >= months.length) return const SizedBox.shrink();
                        final m = months[idx];
                        return Padding(padding: const EdgeInsets.only(top: 4), child: Text(m.substring(5), style: const TextStyle(fontSize: 9, color: Colors.grey)));
                      },
                    )),
                  ),
                  borderData: FlBorderData(show: false),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(getTooltipColor: (_) => isDark ? const Color(0xff2a2a2a) : Colors.white),
                  ),
                  lineBarsData: channels.map((ch) {
                    final color = channelColors[ch] ?? Colors.grey;
                    final spots = <FlSpot>[];
                    for (int i = 0; i < months.length; i++) {
                      final cnt = ((data[months[i]] as Map?)??{})[ch] ?? 0;
                      spots.add(FlSpot(i.toDouble(), (cnt as num).toDouble()));
                    }
                    return LineChartBarData(
                      spots: spots, color: color, barWidth: 2, isCurved: true,
                      dotData: FlDotData(show: spots.length <= 6),
                      belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.06)),
                    );
                  }).toList(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(spacing: 12, runSpacing: 8, children: channels.map((ch) {
            final color = channelColors[ch] ?? Colors.grey;
            return Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 14, height: 3, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 6),
              Text(ch.toUpperCase(), style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.bold)),
            ]);
          }).toList()),
        ],
      ),
    );
  }

  Widget _buildSlaTab(bool isDark) {
    if (_slaLoading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));

    final items = List<dynamic>.from(_sla['sla_compliance'] ?? []);
    final err = _sla['error'] as String?;

    return RefreshIndicator(
      onRefresh: _loadSla,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Text(context.tr('lbl_period'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(width: 8),
            ...([7, 30, 90].map((d) => Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text('$d d', style: const TextStyle(fontSize: 11)),
                selected: _slaDays == d,
                selectedColor: const Color(0xff0078d4),
                onSelected: (_) { setState(() => _slaDays = d); _loadSla(); },
                labelStyle: TextStyle(color: _slaDays == d ? Colors.white : null),
              ),
            ))),
          ]),
          const SizedBox(height: 16),
          if (err != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.orange.withValues(alpha: 0.3))),
              child: Text(err, style: const TextStyle(color: Colors.orange, fontSize: 13)),
            )
          else if (items.isEmpty)
            Center(child: Text(context.tr('empty_no_sla'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
          else
            ...items.map((item) {
              final m = item as Map<String, dynamic>;
              final pct = (m['compliance_pct'] as num?)?.toDouble();
              final breaches = m['active_breaches'] ?? 0;
              final channel = m['channel'] ?? '?';
              final slaH = m['sla_hours'] ?? 0;
              final resolved = m['resolved_total'] ?? 0;
              final color = pct == null ? Colors.grey : pct >= 90 ? Colors.green : pct >= 70 ? Colors.orange : Colors.red;

              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text(channel.toUpperCase(), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87)),
                    const Spacer(),
                    Text('SLA: ${slaH}h', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: Column(children: [
                      Text(pct != null ? '${pct.toStringAsFixed(1)}%' : '—', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: color)),
                      Text(context.tr('lbl_compliance'), style: const TextStyle(fontSize: 10, color: Colors.grey)),
                    ])),
                    Expanded(child: Column(children: [
                      Text('$resolved', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                      Text(context.tr('lbl_resolved'), style: const TextStyle(fontSize: 10, color: Colors.grey)),
                    ])),
                    Expanded(child: Column(children: [
                      Text('$breaches', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: breaches > 0 ? Colors.red : Colors.green)),
                      Text(context.tr('lbl_breaches'), style: const TextStyle(fontSize: 10, color: Colors.grey)),
                    ])),
                  ]),
                  if (pct != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: pct / 100,
                        backgroundColor: color.withValues(alpha: 0.15),
                        valueColor: AlwaysStoppedAnimation<Color>(color),
                        minHeight: 8,
                      ),
                    ),
                  ],
                ]),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildPluginEffTab(bool isDark) {
    if (_pluginEffLoading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));

    final plugins = List<dynamic>.from(_pluginEff['plugins'] ?? []);

    return RefreshIndicator(
      onRefresh: _loadPluginEff,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(children: [
            Text(context.tr('lbl_period'), style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(width: 8),
            ...([7, 30, 90].map((d) => Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                label: Text('$d d', style: const TextStyle(fontSize: 11)),
                selected: _effDays == d,
                selectedColor: const Color(0xff0078d4),
                onSelected: (_) { setState(() => _effDays = d); _loadPluginEff(); },
                labelStyle: TextStyle(color: _effDays == d ? Colors.white : null),
              ),
            ))),
          ]),
          const SizedBox(height: 16),
          if (plugins.isEmpty)
            Center(child: Text(context.tr('empty_no_plugin_data'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
          else ...[
            // Bar chart top 8 plugins by active count
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(12), border: Border.all(color: Theme.of(context).dividerColor)),
              child: SizedBox(
                height: 180,
                child: BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: (plugins.take(8).map((p) => ((p as Map)['active'] as num).toDouble()).fold(0.0, (a, b) => a > b ? a : b)) * 1.2,
                    barTouchData: BarTouchData(
                      touchTooltipData: BarTouchTooltipData(
                        getTooltipColor: (_) => isDark ? const Color(0xff2a2a2a) : Colors.white,
                        getTooltipItem: (group, groupIndex, rod, rodIndex) {
                          final p = (plugins[groupIndex] as Map);
                          return BarTooltipItem('${p['plugin']}\n${rod.toY.toInt()}', const TextStyle(color: Colors.white, fontSize: 11));
                        },
                      ),
                    ),
                    titlesData: FlTitlesData(
                      leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 24, getTitlesWidget: (v, _) => Text('${v.toInt()}', style: const TextStyle(fontSize: 9, color: Colors.grey)))),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(sideTitles: SideTitles(
                        showTitles: true, reservedSize: 20,
                        getTitlesWidget: (v, _) {
                          final idx = v.toInt();
                          if (idx < 0 || idx >= plugins.length) return const SizedBox.shrink();
                          final name = (plugins[idx] as Map)['plugin'] as String? ?? '';
                          return Padding(padding: const EdgeInsets.only(top: 4), child: Text(name.length > 8 ? '${name.substring(0, 7)}…' : name, style: const TextStyle(fontSize: 8, color: Colors.grey)));
                        },
                      )),
                    ),
                    borderData: FlBorderData(show: false),
                    gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: isDark ? Colors.white10 : Colors.black12, strokeWidth: 0.5)),
                    barGroups: plugins.take(8).toList().asMap().entries.map((e) {
                      final p = e.value as Map<String, dynamic>;
                      final active = (p['active'] as num).toDouble();
                      final acked = (p['acknowledged'] as num).toDouble();
                      return BarChartGroupData(x: e.key, barRods: [
                        BarChartRodData(toY: active, color: const Color(0xff0078d4), width: 12, borderRadius: BorderRadius.circular(4),
                          rodStackItems: [BarChartRodStackItem(0, acked, Colors.green.withValues(alpha: 0.7))]),
                      ]);
                    }).toList(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            ...plugins.map((item) {
              final p = item as Map<String, dynamic>;
              final ackRate = (p['ack_rate_pct'] as num?)?.toDouble() ?? 0;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(10), border: Border.all(color: Theme.of(context).dividerColor)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.extension_rounded, size: 14, color: Color(0xff0078d4)),
                    const SizedBox(width: 6),
                    Expanded(child: Text(p['plugin'] ?? '?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87))),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xff0078d4).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                      child: Text('${p['active']} active', style: const TextStyle(fontSize: 10, color: Color(0xff0078d4), fontWeight: FontWeight.bold)),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    _statPill('✓ ${p['acknowledged']}', context.tr('lbl_acknowledged'), Colors.green),
                    const SizedBox(width: 6),
                    _statPill('★ ${p['high_severity']}', context.tr('lbl_high_sev'), Colors.red),
                    const SizedBox(width: 6),
                    _statPill('✔ ${p['resolved']}', context.tr('lbl_resolved'), Colors.teal),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Text('${context.tr('lbl_ack_rate')}: ${ackRate.toStringAsFixed(1)}%', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    const SizedBox(width: 8),
                    Expanded(child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(value: ackRate / 100, backgroundColor: Colors.green.withValues(alpha: 0.1), valueColor: const AlwaysStoppedAnimation(Colors.green), minHeight: 6),
                    )),
                  ]),
                ]),
              );
            }),
          ],
        ],
      ),
    );
  }

  Widget _statPill(String value, String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
    child: Column(children: [
      Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
      Text(label, style: TextStyle(fontSize: 9, color: color.withValues(alpha: 0.7))),
    ]),
  );

  Widget _buildAiTrendTab(bool isDark) {
    final stripped = _aiReport
        .replaceAll(RegExp(r'<div[^>]*>'), '')
        .replaceAll(RegExp(r'</div>'), '\n')
        .replaceAll('<br>', '\n')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .trim();

    return ListView(padding: const EdgeInsets.all(14), children: [
      // Day selector + run button
      Row(children: [
        ...([7, 14, 30].map((d) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: GestureDetector(
            onTap: () => setState(() => _aiDays = d),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _aiDays == d ? const Color(0xff6366f1).withValues(alpha: 0.15) : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _aiDays == d ? const Color(0xff6366f1) : Colors.grey.withValues(alpha: 0.3)),
              ),
              child: Text('${d}d', style: TextStyle(fontSize: 11, fontWeight: _aiDays == d ? FontWeight.bold : FontWeight.normal, color: _aiDays == d ? const Color(0xff6366f1) : Colors.grey)),
            ),
          ),
        ))),
        const Spacer(),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xff6366f1), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
          onPressed: _aiLoading ? null : () async {
            setState(() { _aiLoading = true; _aiReport = ''; });
            final api = context.read<SentinelProvider>().apiService;
            final reply = await api.analyzeTrendReport(days: _aiDays);
            if (mounted) setState(() { _aiReport = reply; _aiLoading = false; });
          },
          icon: _aiLoading
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.psychology_rounded, size: 16),
          label: Text(_aiLoading ? context.tr('lbl_analyzing') : context.tr('btn_run_ai_report')),
        ),
      ]),
      const SizedBox(height: 16),
      if (_aiReport.isEmpty && !_aiLoading)
        Center(child: Column(children: [
          const SizedBox(height: 40),
          const Icon(Icons.psychology_outlined, size: 48, color: Colors.grey),
          const SizedBox(height: 12),
          Text(context.tr('lbl_ai_report_hint'), style: const TextStyle(color: Colors.grey, fontSize: 13)),
        ]))
      else if (stripped.isNotEmpty)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xff6366f1).withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xff6366f1).withValues(alpha: 0.2)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.smart_toy_outlined, size: 14, color: Color(0xff6366f1)),
              const SizedBox(width: 6),
              Text(context.tr('tab_ai_trend'), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xff6366f1))),
              const SizedBox(width: 6),
              Text('(${_aiDays}d)', style: const TextStyle(fontSize: 10, color: Colors.grey)),
            ]),
            const SizedBox(height: 10),
            Text(stripped, style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87, height: 1.6)),
          ]),
        ),
    ]);
  }
}
