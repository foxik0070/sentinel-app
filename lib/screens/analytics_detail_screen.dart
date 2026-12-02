import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../l10n/tr_extension.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';

class AnalyticsDetailScreen extends StatefulWidget {
  final String metricName;
  final String metricValue;
  final Color accentColor;

  const AnalyticsDetailScreen({
    required this.metricName,
    required this.metricValue,
    required this.accentColor,
    super.key,
  });

  @override
  State<AnalyticsDetailScreen> createState() => _AnalyticsDetailScreenState();
}

class _AnalyticsDetailScreenState extends State<AnalyticsDetailScreen> {
  List<double> chartData = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchHistory();
  }

  Future<void> _fetchHistory() async {
    setState(() => _loading = true);
    try {
      final api = context.read<SentinelProvider>().apiService;
      final raw = await api.fetchMetricHistory(widget.metricName);
      if (mounted && raw.isNotEmpty) {
        final data = raw.map((e) {
          if (e is Map) return ((e['value'] ?? e['v'] ?? 0) as num).toDouble();
          return (e as num).toDouble();
        }).toList();
        setState(() { chartData = data; _loading = false; });
        return;
      }
    } catch (_) {}
    if (mounted) setState(() { _loading = false; });
  }

  String _fmt(double v) {
    if (v == v.truncateToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasData = chartData.isNotEmpty;
    final maxV = hasData ? chartData.reduce((a, b) => a > b ? a : b) : 0.0;
    final minV = hasData ? chartData.reduce((a, b) => a < b ? a : b) : 0.0;
    final avgV = hasData ? chartData.fold(0.0, (s, v) => s + v) / chartData.length : 0.0;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        leading: IconButton(icon: const Icon(Icons.arrow_back_ios_rounded), onPressed: () => Navigator.pop(context)),
        title: Text(widget.metricName,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _fetchHistory),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Current value card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      border: Border.all(color: widget.accentColor.withValues(alpha: 0.3), width: 1.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(context.tr('lbl_cur_value'),
                                style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87)),
                            const SizedBox(height: 8),
                            Text(widget.metricValue,
                                style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: widget.accentColor)),
                          ],
                        ),
                        Icon(Icons.trending_up_rounded, color: widget.accentColor, size: 40),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  Text('📈 ${context.tr('lbl_trend')} (${chartData.length} ${context.tr('lbl_samples')})',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(height: 12),

                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      border: Border.all(color: Theme.of(context).dividerColor),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: hasData
                        ? SizedBox(
                            height: 200,
                            child: LineChart(
                              LineChartData(
                                minY: minV - (maxV - minV) * 0.1,
                                maxY: maxV + (maxV - minV) * 0.1 + (maxV == minV ? 1 : 0),
                                gridData: FlGridData(
                                  show: true, drawVerticalLine: false,
                                  getDrawingHorizontalLine: (_) => FlLine(color: isDark ? Colors.white10 : Colors.black12, strokeWidth: 0.5),
                                ),
                                titlesData: FlTitlesData(
                                  leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 36, getTitlesWidget: (v, _) => Text(_fmt(v), style: const TextStyle(fontSize: 9, color: Colors.grey)))),
                                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                  bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                ),
                                borderData: FlBorderData(show: false),
                                lineTouchData: LineTouchData(
                                  touchTooltipData: LineTouchTooltipData(
                                    getTooltipColor: (_) => isDark ? const Color(0xff2a2a2a) : Colors.white,
                                  ),
                                ),
                                lineBarsData: [
                                  LineChartBarData(
                                    spots: chartData.asMap().entries.map((e) => FlSpot(e.key.toDouble(), e.value)).toList(),
                                    isCurved: true,
                                    color: widget.accentColor,
                                    barWidth: 2.5,
                                    dotData: FlDotData(show: chartData.length <= 20, getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(radius: 3, color: widget.accentColor, strokeWidth: 1.5, strokeColor: isDark ? Colors.black : Colors.white)),
                                    belowBarData: BarAreaData(show: true, color: widget.accentColor.withValues(alpha: 0.1)),
                                  ),
                                ],
                              ),
                            ),
                          )
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(context.tr('empty_no_metric'),
                                  style: TextStyle(color: isDark ? Colors.white38 : Colors.black38, fontSize: 13)),
                            ),
                          ),
                  ),
                  const SizedBox(height: 20),

                  Text('📊 ${context.tr('lbl_stats')}',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _buildStatCard(context.tr('lbl_max'), _fmt(maxV), isDark)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildStatCard(context.tr('lbl_avg'), _fmt(avgV), isDark)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildStatCard(context.tr('lbl_min'), _fmt(minV), isDark)),
                    ],
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildStatCard(String title, String value, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          Text(title, style: TextStyle(fontSize: 11, color: isDark ? Colors.white70 : Colors.black87)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: widget.accentColor)),
        ],
      ),
    );
  }
}

