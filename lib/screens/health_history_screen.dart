import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class HealthHistoryScreen extends StatefulWidget {
  const HealthHistoryScreen({super.key});

  @override
  State<HealthHistoryScreen> createState() => _HealthHistoryScreenState();
}

class _HealthHistoryScreenState extends State<HealthHistoryScreen> {
  List<Map<String, dynamic>> _history = [];
  bool _loading = true;
  int _days = 7;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final raw = await api.fetchHealthHistory(_days);
    if (mounted) {
      setState(() {
        _history = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loading = false;
      });
    }
  }

  double get _avg {
    if (_history.isEmpty) return 0;
    return _history.fold<double>(0, (s, e) => s + ((e['score'] ?? 0) as num).toDouble()) / _history.length;
  }

  int get _min => _history.isEmpty ? 0 : _history.map((e) => (e['score'] ?? 0) as int).reduce((a, b) => a < b ? a : b);
  int get _max => _history.isEmpty ? 0 : _history.map((e) => (e['score'] ?? 0) as int).reduce((a, b) => a > b ? a : b);

  Color _scoreColor(double score) {
    if (score >= 80) return const Color(0xff2ecc71);
    if (score >= 50) return const Color(0xffffc107);
    return const Color(0xffe74c3c);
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
          const Icon(Icons.favorite_border_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_health'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [
          ...([7, 14, 30].map((d) => Padding(
            padding: const EdgeInsets.only(right: 4),
            child: TextButton(
              onPressed: () { setState(() => _days = d); _load(); },
              child: Text('${d}d', style: TextStyle(fontSize: 11, color: _days == d ? const Color(0xff0078d4) : Colors.grey, fontWeight: _days == d ? FontWeight.bold : FontWeight.normal)),
            ),
          ))),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _history.isEmpty
              ? Center(child: Text(context.tr('empty_data'), style: TextStyle(color: isDark ? Colors.white54 : Colors.black54)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // Stats row
                      Row(children: [
                        _statCard(context.tr('lbl_avg'), '${_avg.toStringAsFixed(1)}', const Color(0xff0078d4), isDark),
                        const SizedBox(width: 8),
                        _statCard(context.tr('lbl_min'), '$_min', const Color(0xffe74c3c), isDark),
                        const SizedBox(width: 8),
                        _statCard(context.tr('lbl_max'), '$_max', const Color(0xff2ecc71), isDark),
                        const SizedBox(width: 8),
                        _statCard(context.tr('lbl_samples'), '${_history.length}', Colors.grey, isDark),
                      ]),
                      const SizedBox(height: 20),
                      // Line chart
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                        decoration: BoxDecoration(
                          color: Theme.of(context).cardColor,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Theme.of(context).dividerColor),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(context.tr('lbl_health_score_trend'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 180,
                            child: _buildLineChart(isDark),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 20),
                      Text(context.tr('lbl_history_detail'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                      const SizedBox(height: 10),
                      ..._history.take(50).map((e) {
                        final score = ((e['score'] ?? 0) as num).toDouble();
                        final issues = ((e['issues'] ?? 0) as num).toInt();
                        final ts = (e['ts'] ?? '').toString();
                        final label = ts.length >= 16 ? ts.substring(0, 16).replaceFirst('T', ' ') : ts;
                        final color = _scoreColor(score);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(8), border: Border.all(color: Theme.of(context).dividerColor)),
                          child: Row(children: [
                            Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'monospace')),
                            const Spacer(),
                            if (issues > 0)
                              Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Text('⚠ $issues', style: const TextStyle(fontSize: 10, color: Colors.orange)),
                              ),
                            Container(
                              width: 52, height: 22,
                              decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
                              alignment: Alignment.center,
                              child: Text('${score.toInt()}', style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.bold)),
                            ),
                          ]),
                        );
                      }),
                    ],
                  ),
                ),
    );
  }

  Widget _buildLineChart(bool isDark) {
    final spots = _history.asMap().entries.map((e) {
      final score = ((e.value['score'] ?? 0) as num).toDouble();
      return FlSpot(e.key.toDouble(), score);
    }).toList();

    return LineChart(
      LineChartData(
        minY: 0, maxY: 105,
        gridData: FlGridData(
          show: true, drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: isDark ? Colors.white10 : Colors.black12, strokeWidth: 0.5),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, getTitlesWidget: (v, _) => Text('${v.toInt()}', style: const TextStyle(fontSize: 9, color: Colors.grey)))),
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
            spots: spots,
            isCurved: true,
            gradient: LinearGradient(colors: [const Color(0xff0078d4), const Color(0xff2ecc71)]),
            barWidth: 2.5,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, _, __, ___) => FlDotCirclePainter(
                radius: 3,
                color: _scoreColor(spot.y),
                strokeWidth: 1.5,
                strokeColor: isDark ? Colors.black : Colors.white,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [const Color(0xff0078d4).withValues(alpha: 0.2), Colors.transparent],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statCard(String label, String value, Color color, bool isDark) {
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(children: [
        Text(value, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 18)),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 10)),
      ]),
    ));
  }
}
