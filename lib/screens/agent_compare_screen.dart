import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

class AgentCompareScreen extends StatefulWidget {
  final List<String> agentHostnames;

  const AgentCompareScreen({required this.agentHostnames, super.key});

  @override
  State<AgentCompareScreen> createState() => _AgentCompareScreenState();
}

class _AgentCompareScreenState extends State<AgentCompareScreen> {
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
    final result = await api.fetchAgentComparison(_agentA!, _agentB!, days: _days);
    if (mounted) {
      setState(() {
        _data = result;
        _commonMetrics = List<String>.from(result['common_metrics'] ?? []);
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
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(children: [
          Icon(Icons.compare_arrows_rounded, color: AppTheme.accent, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_agent_compare'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
      ),
      body: Column(children: [
        Container(
          padding: const EdgeInsets.all(12),
          color: AppTheme.card,
          child: Column(children: [
            Row(children: [
              Expanded(child: _agentDropdown(context.tr('lbl_agent_a'), _agentA, hosts, (v) => setState(() => _agentA = v), isDark, Colors.blue)),
              Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.compare_arrows_rounded, color: AppTheme.accent)),
              Expanded(child: _agentDropdown(context.tr('lbl_agent_b'), _agentB, hosts, (v) => setState(() => _agentB = v), isDark, Colors.green)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Text(context.tr('lbl_days'), style: const TextStyle(fontSize: 12)),
              const SizedBox(width: 8),
              ...([1, 3, 7, 14].map((d) => Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text('$d d', style: const TextStyle(fontSize: 11)),
                  selected: _days == d,
                  onSelected: (_) => setState(() => _days = d),
                  selectedColor: AppTheme.accent,
                  labelStyle: TextStyle(fontSize: 11, color: _days == d ? Colors.white : null),
                ),
              ))),
              const Spacer(),
              ElevatedButton.icon(
                icon: const Icon(Icons.compare_arrows_rounded, size: 16),
                label: Text(context.tr('btn_compare')),
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
                onPressed: _loading ? null : _compare,
              ),
            ]),
          ]),
        ),
        Expanded(
          child: _loading
              ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
              : _data.isEmpty
                  ? Center(child: Text(context.tr('empty_compare_hint'), style: TextStyle(color: AppTheme.faint, fontSize: 13)))
                  : _buildResults(isDark),
        ),
      ]),
    );
  }

  Widget _agentDropdown(String label, String? value, List<String> hosts, ValueChanged<String?> onChanged, bool isDark, Color accent) {
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      style: TextStyle(fontSize: 12, color: AppTheme.text),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: accent, fontSize: 11, fontWeight: FontWeight.bold),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: accent)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: accent.withValues(alpha: 0.4))),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      ),
      items: hosts.map((h) => DropdownMenuItem(value: h, child: Text(h, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)))).toList(),
      onChanged: onChanged,
    );
  }

  Widget _buildResults(bool isDark) {
    final dataA = (_data['data']?[_agentA] ?? {}) as Map<String, dynamic>;
    final dataB = (_data['data']?[_agentB] ?? {}) as Map<String, dynamic>;

    if (_commonMetrics.isEmpty) {
      return Center(child: Text(context.tr('empty_no_common_metrics'), style: TextStyle(color: AppTheme.faint)));
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _commonMetrics.length,
      itemBuilder: (_, i) {
        final metric = _commonMetrics[i];
        final rawA = (dataA[metric] as List? ?? []);
        final rawB = (dataB[metric] as List? ?? []);

        final seriesA = rawA.map((p) => (p['v'] as num).toDouble()).toList();
        final seriesB = rawB.map((p) => (p['v'] as num).toDouble()).toList();

        final latestA = seriesA.isNotEmpty ? seriesA.last : null;
        final latestB = seriesB.isNotEmpty ? seriesB.last : null;

        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            border: Border.all(color: Theme.of(context).dividerColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(metric, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.text)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _valueChip(_agentA ?? '', latestA, Colors.blue, isDark)),
              const SizedBox(width: 8),
              Expanded(child: _valueChip(_agentB ?? '', latestB, Colors.green, isDark)),
            ]),
            if (seriesA.length > 1 || seriesB.length > 1) ...[
              const SizedBox(height: 14),
              SizedBox(
                height: 120,
                child: _buildLineChart(seriesA, seriesB, isDark),
              ),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _legend(Colors.blue, _agentA ?? ''),
                const SizedBox(width: 16),
                _legend(Colors.green, _agentB ?? ''),
              ]),
            ],
          ]),
        );
      },
    );
  }

  Widget _buildLineChart(List<double> seriesA, List<double> seriesB, bool isDark) {
    final allVals = [...seriesA, ...seriesB];
    final minY = allVals.reduce((a, b) => a < b ? a : b);
    final maxY = allVals.reduce((a, b) => a > b ? a : b);
    final range = (maxY - minY).abs();
    final padY = range == 0 ? 1.0 : range * 0.15;

    List<FlSpot> toSpots(List<double> s) => s.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value)).toList();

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
              color: Colors.blue,
              barWidth: 2,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: true, color: Colors.blue.withValues(alpha: 0.08)),
            ),
          if (seriesB.length > 1)
            LineChartBarData(
              spots: toSpots(seriesB),
              isCurved: true,
              color: Colors.green,
              barWidth: 2,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(show: true, color: Colors.green.withValues(alpha: 0.08)),
            ),
        ],
      ),
    );
  }

  Widget _valueChip(String label, double? value, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.08), border: Border.all(color: color.withValues(alpha: 0.3)), borderRadius: BorderRadius.circular(8)),
      child: Column(children: [
        Text(label, style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.bold, letterSpacing: 0.3), overflow: TextOverflow.ellipsis, maxLines: 1),
        const SizedBox(height: 4),
        Text(value != null ? value.toStringAsFixed(2) : '—', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.text)),
      ]),
    );
  }

  Widget _legend(Color color, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 16, height: 3, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
    const SizedBox(width: 6),
    Text(label, style: TextStyle(fontSize: 10, color: color), overflow: TextOverflow.ellipsis),
  ]);
}
