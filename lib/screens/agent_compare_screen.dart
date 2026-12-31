import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/chart_words.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';

class AgentCompareScreen extends StatefulWidget {
  final List<String> agentHostnames;

  const AgentCompareScreen({required this.agentHostnames, super.key});

  @override
  State<AgentCompareScreen> createState() => _AgentCompareScreenState();
}

class _AgentCompareScreenState extends State<AgentCompareScreen> with Readings {
  String? _agentA;
  String? _agentB;
  int _days = 3;
  Map<String, dynamic> _data = {};
  bool _loading = false;
  List<String> _commonMetrics = [];

  @override
  void initState() {
    super.initState();
    if (widget.agentHostnames.length >= 2) {
      _agentA = widget.agentHostnames[0];
      _agentB = widget.agentHostnames[1];
    } else if (widget.agentHostnames.length == 1) {
      _agentA = widget.agentHostnames[0];
    }
  }

  Future<void> _compare() async {
    if (_agentA == null || _agentB == null || _agentA == _agentB) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('err_select_two_agents'))));
      return;
    }
    setState(() { _loading = true; _data = {}; });
    final api = context.read<SentinelProvider>().apiService;
    final result = await reading(() => api.fetchAgentComparison(_agentA!, _agentB!, days: _days));
    if (mounted) {
      setState(() {
        _data = result;
        _commonMetrics = List<String>.from(result['common_metrics'] as Iterable? ?? []);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hosts = widget.agentHostnames;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: SessionTitle(context.tr('title_agent_compare')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(side, 12, side, 4),
          child: Row(children: [
            Expanded(child: _agentDropdown(context.tr('lbl_agent_a'), _agentA, hosts, (v) => setState(() => _agentA = v), isDark, AppTheme.blue)),
            const SizedBox(width: 12),
            Expanded(child: _agentDropdown(context.tr('lbl_agent_b'), _agentB, hosts, (v) => setState(() => _agentB = v), isDark, AppTheme.green)),
          ]),
        ),
        ChipRow([for (final d in const [1, 3, 7, 14]) ChipRow.chip(context.trn('n_days_last', d), _days == d, () => setState(() => _days = d))]),
        Padding(
          padding: const EdgeInsets.fromLTRB(side, 4, side, 8),
          child: SizedBox(width: double.infinity, child: FilledButton(onPressed: _loading ? null : _compare, child: Text(context.tr('btn_compare')))),
        ),
        Expanded(
          child: _loading
              ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
              : readError != null ? ReadError(readError!)
              : _data.isEmpty
                  ? Center(child: Text(context.tr('empty_compare_hint'), style: TextStyle(color: AppTheme.muted, fontSize: 13)))
                  : _buildResults(isDark),
        ),
      ]),
    );
  }

  Widget _agentDropdown(String label, String? value, List<String> hosts, ValueChanged<String?> onChanged, bool isDark, Color accent) {
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      style: DefaultTextStyle.of(context).style.copyWith(fontSize: 14, color: AppTheme.text),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.bold),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: accent)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: accent.withValues(alpha: 0.4))),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      items: hosts.map((h) => DropdownMenuItem(value: h, child: Text(h, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)))).toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildResults(bool isDark) {
    final dataA = (_data['data']?[_agentA] ?? {}) as Map<String, dynamic>;
    final dataB = (_data['data']?[_agentB] ?? {}) as Map<String, dynamic>;

    if (_commonMetrics.isEmpty) {
      return Center(child: Text(context.tr('empty_no_common_metrics'), style: TextStyle(color: AppTheme.muted)));
    }

    return ListView.builder(
      padding: pagePadding(context, 12),
      itemCount: _commonMetrics.length,
      itemBuilder: (_, i) {
        final metric = _commonMetrics[i];
        // A point without a number or a time is left out.
        List<(String, DateTime, double)> points(Object? raw) => [
              for (final p in raw is List ? raw : const [])
                if (p case {'ts': final String ts, 'v': final num v})
                  if (DateTime.tryParse(ts) case final at?) (ts, at, v.toDouble())
            ];
        final a = points(dataA[metric]), b = points(dataB[metric]), unit = unitOf(metric);
        final seriesA = [for (final p in a) p.$3];
        final seriesB = [for (final p in b) p.$3];
        // One axis of time for both machines.
        final all = [...a, ...b]..sort((x, y) => x.$2.compareTo(y.$2));

        final latestA = seriesA.isNotEmpty ? seriesA.last : null;
        final latestB = seriesB.isNotEmpty ? seriesB.last : null;

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppTheme.line))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(metric, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.text)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _valueChip(_agentA ?? '', latestA, unit, AppTheme.blue, isDark)),
              const SizedBox(width: 8),
              Expanded(child: _valueChip(_agentB ?? '', latestB, unit, AppTheme.green, isDark)),
            ]),
            if (seriesA.length > 1 || seriesB.length > 1) ...[
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: ExcludeSemantics(
                  child: Text('${shortNumber([...seriesA, ...seriesB].reduce(max))}$unit / ${shortNumber([...seriesA, ...seriesB].reduce(min))}$unit',
                      style: TextStyle(fontSize: 11, color: AppTheme.muted)),
                ),
              ),
              DescribedChart(
                from: all.first.$1,
                to: all.last.$1,
                unit: unit,
                series: [(_agentA ?? '', seriesA), (_agentB ?? '', seriesB)],
                height: 120,
                chart: _buildLineChart(a, b, isDark),
              ),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _legend(AppTheme.blue, _agentA ?? ''),
                const SizedBox(width: 16),
                _legend(AppTheme.green, _agentB ?? ''),
              ]),
            ],
          ]),
        );
      },
    );
  }

  Widget _buildLineChart(List<(String, DateTime, double)> seriesA, List<(String, DateTime, double)> seriesB, bool isDark) {
    final allVals = [for (final p in [...seriesA, ...seriesB]) p.$3];
    final minY = allVals.reduce((a, b) => a < b ? a : b);
    final maxY = allVals.reduce((a, b) => a > b ? a : b);
    final range = (maxY - minY).abs();
    final padY = range == 0 ? 1.0 : range * 0.15;

    List<FlSpot> toSpots(List<(String, DateTime, double)> s) => [for (final p in s) FlSpot(p.$2.millisecondsSinceEpoch / 60000, p.$3)];

    return LineChart(
      LineChartData(
        minY: minY - padY,
        maxY: maxY + padY,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: AppTheme.line, strokeWidth: 0.5),
        ),
        titlesData: const FlTitlesData(
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppTheme.input,
          ),
        ),
        lineBarsData: [
          if (seriesA.length > 1)
            LineChartBarData(
              spots: toSpots(seriesA),
              isCurved: true,
              preventCurveOverShooting: true,
              color: AppTheme.blue,
              barWidth: 2,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: true, color: AppTheme.blue.withValues(alpha: 0.08)),
            ),
          if (seriesB.length > 1)
            LineChartBarData(
              spots: toSpots(seriesB),
              isCurved: true,
              preventCurveOverShooting: true,
              color: AppTheme.green,
              barWidth: 2,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: true, color: AppTheme.green.withValues(alpha: 0.08)),
            ),
        ],
      ),
    );
  }

  Widget _valueChip(String label, double? value, String unit, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), border: Border.all(color: color.withValues(alpha: 0.3)), borderRadius: BorderRadius.circular(8)),
      child: Column(children: [
        Text(label, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.bold, letterSpacing: 0.3), overflow: TextOverflow.ellipsis, maxLines: 1),
        const SizedBox(height: 4),
        Text(value != null ? '${value.toStringAsFixed(2)}$unit' : '—', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.text)),
      ]),
    );
  }

  Widget _legend(Color color, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 16, height: 3, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 6),
    Text(label, style: TextStyle(fontSize: 11, color: color), overflow: TextOverflow.ellipsis),
  ]);
}
