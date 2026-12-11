import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../l10n/tr_extension.dart';
import '../services/api_service.dart';

class PredictionsScreen extends StatefulWidget {
  final ApiService api;
  const PredictionsScreen({super.key, required this.api});
  @override
  State<PredictionsScreen> createState() => _PredictionsScreenState();
}

class _PredictionsScreenState extends State<PredictionsScreen> {
  List<dynamic> _trends = [];
  int _hiddenCount = 0;
  String? _dataAgeWarning;
  bool _isLoading = true;
  bool _showHidden = false;

  @override
  void initState() {
    super.initState();
    _loadPredictions();
  }

  Future<void> _loadPredictions() async {
    setState(() => _isLoading = true);
    final res = await widget.api.fetchPredictions(showHidden: _showHidden);
    if (mounted) setState(() {
      _trends = (res['data'] ?? []) as List;
      _hiddenCount = (res['hidden_count'] ?? 0) as int;
      _dataAgeWarning = res['data_age_warning'] as String?;
      _isLoading = false;
    });
  }

  Future<void> _toggleHidden(String metric) async {
    await widget.api.toggleHiddenSensor(metric);
    _loadPredictions();
  }

  Future<void> _resetHidden() async {
    await widget.api.resetHiddenSensors();
    _loadPredictions();
  }

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'CRITICAL':   return const Color(0xffdc3545);
      case 'WARNING':    return const Color(0xffffc107);
      case 'PREDICTION': return const Color(0xff0078d4);
      default:           return const Color(0xff107c10);
    }
  }

  IconData _statusIcon(String status) {
    switch (status.toUpperCase()) {
      case 'CRITICAL':   return Icons.error_rounded;
      case 'WARNING':    return Icons.warning_amber_rounded;
      case 'PREDICTION': return Icons.trending_up_rounded;
      default:           return Icons.check_circle_rounded;
    }
  }

  void _showDetailSheet(Map<String, dynamic> item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).brightness == Brightness.dark ? const Color(0xff1e1e1e) : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => _MetricDetailSheet(item: item, api: widget.api, onToggleHidden: _toggleHidden),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));
    }

    final critCount = _trends.where((t) => (t['status'] ?? '').toString().toUpperCase() == 'CRITICAL').length;
    final warnCount = _trends.where((t) => (t['status'] ?? '').toString().toUpperCase() == 'WARNING').length;
    final predCount = _trends.where((t) => (t['status'] ?? '').toString().toUpperCase() == 'PREDICTION').length;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RefreshIndicator(
        onRefresh: _loadPredictions,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // Data age warning
                  if (_dataAgeWarning != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: Colors.orange.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.orange.withValues(alpha: 0.3))),
                      child: Row(children: [
                        const Icon(Icons.warning_amber_rounded, size: 14, color: Colors.orange),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_dataAgeWarning!, style: const TextStyle(fontSize: 11, color: Colors.orange))),
                      ]),
                    ),

                  // Summary row
                  if (_trends.isNotEmpty) ...[
                    Row(children: [
                      _summaryCard(critCount.toString(), 'CRITICAL', const Color(0xffdc3545), isDark),
                      const SizedBox(width: 8),
                      _summaryCard(warnCount.toString(), 'WARNING', const Color(0xffffc107), isDark),
                      const SizedBox(width: 8),
                      _summaryCard(predCount.toString(), 'PREDICTION', const Color(0xff0078d4), isDark),
                    ]),
                    const SizedBox(height: 12),

                    // Controls row
                    Row(children: [
                      // Show hidden toggle
                      GestureDetector(
                        onTap: () { setState(() => _showHidden = !_showHidden); _loadPredictions(); },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: _showHidden ? Colors.grey.withValues(alpha: 0.2) : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(_showHidden ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 13, color: Colors.grey),
                            const SizedBox(width: 5),
                            Text(context.tr('pred_show_hidden', args: ['$_hiddenCount']),
                                style: const TextStyle(fontSize: 11, color: Colors.grey)),
                          ]),
                        ),
                      ),
                      if (_hiddenCount > 0) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _resetHidden,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), border: Border.all(color: Colors.orange.withValues(alpha: 0.3))),
                            child: Text(context.tr('pred_reset_hidden'), style: const TextStyle(fontSize: 11, color: Colors.orange)),
                          ),
                        ),
                      ],
                    ]),
                    const SizedBox(height: 12),

                    // Mini bar chart
                    if (_trends.length > 1)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Theme.of(context).dividerColor),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(context.tr('lbl_trend_overview'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white70 : Colors.black54)),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 100,
                            child: BarChart(BarChartData(
                              alignment: BarChartAlignment.spaceAround,
                              maxY: _trends.map((t) => ((t['value'] ?? 0) as num).toDouble()).fold(0.0, (a, b) => a > b ? a : b) * 1.3,
                              barTouchData: BarTouchData(enabled: false),
                              titlesData: const FlTitlesData(
                                leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              ),
                              borderData: FlBorderData(show: false),
                              gridData: const FlGridData(show: false),
                              barGroups: _trends.take(12).toList().asMap().entries.map((e) {
                                final color = _statusColor((e.value['status'] ?? '').toString());
                                final val = ((e.value['value'] ?? 0) as num).toDouble();
                                return BarChartGroupData(x: e.key, barRods: [
                                  BarChartRodData(toY: val.clamp(0.001, double.infinity), color: color, width: 10, borderRadius: BorderRadius.circular(4)),
                                ]);
                              }).toList(),
                            )),
                          ),
                        ]),
                      ),
                    const SizedBox(height: 16),
                  ],
                ]),
              ),
            ),

            _trends.isEmpty
                ? SliverFillRemaining(
                    child: Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.trending_up_rounded, size: 48, color: isDark ? Colors.white24 : Colors.black26),
                      const SizedBox(height: 12),
                      Text(context.tr('pred_no_trends'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38, fontSize: 14)),
                    ])),
                  )
                : SliverPadding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (ctx, i) {
                          final item = _trends[i] as Map<String, dynamic>;
                          final status  = (item['status'] ?? 'OK').toString();
                          final color   = _statusColor(status);
                          final metric  = item['metric'] as String? ?? 'Unknown';
                          final value   = item['value']?.toString() ?? '0';
                          final message = item['message'] as String? ?? '';
                          final trend   = (item['trend'] ?? 0.0) as num;
                          final isHidden = item['hidden'] == true;

                          return GestureDetector(
                            onTap: () => _showDetailSheet(item),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border(left: BorderSide(color: isHidden ? Colors.grey : color, width: 4)),
                                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 6, offset: const Offset(0, 2))],
                              ),
                              child: Opacity(
                                opacity: isHidden ? 0.5 : 1.0,
                                child: Padding(
                                  padding: const EdgeInsets.all(14),
                                  child: Row(children: [
                                    Container(
                                      width: 40, height: 40,
                                      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                                      child: Icon(_statusIcon(status), color: color, size: 20),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Row(children: [
                                        Expanded(child: Text(metric, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87))),
                                        if (isHidden)
                                          const Icon(Icons.visibility_off_rounded, size: 12, color: Colors.grey),
                                      ]),
                                      if (message.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(message, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54), maxLines: 2, overflow: TextOverflow.ellipsis),
                                      ],
                                    ])),
                                    const SizedBox(width: 10),
                                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                      Text(value, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: color)),
                                      const SizedBox(height: 4),
                                      Row(mainAxisSize: MainAxisSize.min, children: [
                                        Icon(trend >= 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 12, color: trend >= 0 ? Colors.red : Colors.green),
                                        Text('${trend.abs().toStringAsFixed(1)}%', style: TextStyle(fontSize: 10, color: trend >= 0 ? Colors.red : Colors.green)),
                                      ]),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                                        child: Text(status, style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color, letterSpacing: 0.5)),
                                      ),
                                    ]),
                                  ]),
                                ),
                              ),
                            ),
                          );
                        },
                        childCount: _trends.length,
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCard(String count, String label, Color color, bool isDark) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.25)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(children: [
        Text(count, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 9, color: color.withValues(alpha: 0.8), fontWeight: FontWeight.bold, letterSpacing: 0.5)),
      ]),
    ));
  }
}

// ── Metric Detail Sheet ──────────────────────────────────────────────────────

class _MetricDetailSheet extends StatelessWidget {
  final Map<String, dynamic> item;
  final ApiService api;
  final void Function(String) onToggleHidden;

  const _MetricDetailSheet({required this.item, required this.api, required this.onToggleHidden});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final metric  = item['metric'] as String? ?? '';
    final history = List<num>.from((item['history'] ?? []).map((v) => (v as num)));
    final isHidden = item['hidden'] == true;
    final status  = (item['status'] ?? 'OK').toString();
    final message = item['message'] as String? ?? '';
    final trend   = (item['trend'] ?? 0.0) as num;
    final value   = item['value']?.toString() ?? '0';

    final Color color;
    switch (status.toUpperCase()) {
      case 'CRITICAL':   color = const Color(0xffdc3545); break;
      case 'WARNING':    color = const Color(0xffffc107); break;
      case 'PREDICTION': color = const Color(0xff0078d4); break;
      default:           color = const Color(0xff107c10);
    }

    final maxY = history.isEmpty ? 1.0 : history.map((v) => v.toDouble()).reduce((a, b) => a > b ? a : b) * 1.2;

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (_, ctrl) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Expanded(child: Text(metric, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15))),
            IconButton(
              icon: Icon(isHidden ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 18, color: Colors.grey),
              tooltip: isHidden ? context.tr('pred_show') : context.tr('pred_hide'),
              onPressed: () { onToggleHidden(metric); Navigator.pop(context); },
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('btn_close'))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(children: [
            Text('${context.tr('lbl_current')}: ', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            Text(value, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(width: 12),
            Icon(trend >= 0 ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, size: 12, color: trend >= 0 ? Colors.red : Colors.green),
            Text('${trend.abs().toStringAsFixed(1)}%', style: TextStyle(fontSize: 11, color: trend >= 0 ? Colors.red : Colors.green)),
          ]),
        ),
        if (message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(message, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54)),
          ),
        // History line chart
        if (history.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SizedBox(
              height: 120,
              child: LineChart(LineChartData(
                minY: 0,
                maxY: maxY.clamp(0.001, double.infinity),
                lineBarsData: [
                  LineChartBarData(
                    spots: history.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value.toDouble())).toList(),
                    isCurved: true,
                    color: color,
                    barWidth: 2,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.1)),
                  ),
                ],
                titlesData: const FlTitlesData(
                  leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                gridData: FlGridData(
                  show: true,
                  getDrawingHorizontalLine: (_) => FlLine(color: isDark ? Colors.white10 : Colors.black12, strokeWidth: 0.5),
                  drawVerticalLine: false,
                ),
                borderData: FlBorderData(show: false),
              )),
            ),
          ),
        const SizedBox(height: 12),
        Expanded(child: ListView(controller: ctrl, padding: const EdgeInsets.all(16), children: [
          _row(isDark, context.tr('lbl_metric'), metric),
          _row(isDark, context.tr('lbl_status'), status),
          _row(isDark, context.tr('lbl_trend'), '${trend >= 0 ? '+' : ''}${trend.toStringAsFixed(2)}%'),
          _row(isDark, context.tr('lbl_history_points'), '${history.length}'),
        ])),
      ]),
    );
  }

  Widget _row(bool isDark, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(children: [
      SizedBox(width: 120, child: Text(label, style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54))),
      Expanded(child: Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white : Colors.black87))),
    ]),
  );
}
