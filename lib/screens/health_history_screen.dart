import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../widgets/read_screen.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';

class HealthHistoryScreen extends StatefulWidget {
  const HealthHistoryScreen({super.key});

  @override
  State<HealthHistoryScreen> createState() => _HealthHistoryScreenState();
}

class _HealthHistoryScreenState extends State<HealthHistoryScreen> with Readings {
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
    final raw = await reading(() => api.fetchHealthHistory(_days));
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
    if (score >= 80) return AppTheme.green;
    if (score >= 50) return AppTheme.yellow;
    return AppTheme.red;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: SessionTitle(context.tr('title_health')),
        actions: [
          const SizedBox(width: 4),
        ],
      ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ChipRow([for (final d in const [7, 14, 30]) ChipRow.chip(context.trn('n_days_last', d), _days == d, () { setState(() => _days = d); _load(); })]),
        Expanded(
          child: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : readError != null ? ReadError(readError!)
          : _history.isEmpty
              ? Center(child: Text(context.tr('empty_data'), style: TextStyle(color: AppTheme.muted)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: pagePadding(context, 16),
                    children: [
                      // Stats row
                      Row(children: [
                        _statCard(context.tr('lbl_avg'), '${_avg.toStringAsFixed(1)}', AppTheme.accent, isDark),
                        const SizedBox(width: 8),
                        _statCard(context.tr('lbl_min'), '$_min', AppTheme.red, isDark),
                        const SizedBox(width: 8),
                        _statCard(context.tr('lbl_max'), '$_max', AppTheme.green, isDark),
                        const SizedBox(width: 8),
                        _statCard(context.tr('lbl_samples'), '${_history.length}', AppTheme.muted, isDark),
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
                          Text(context.tr('lbl_health_score_trend'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.text)),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 180,
                            child: _buildLineChart(isDark),
                          ),
                        ]),
                      ),
                      const SizedBox(height: 20),
                      Text(context.tr('lbl_history_detail'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.text)),
                      const SizedBox(height: 10),
                      ..._history.take(50).map((e) {
                        final score = ((e['score'] ?? 0) as num).toDouble();
                        final issues = ((e['issues'] ?? 0) as num).toInt();
                        final ts = (e['ts'] ?? '').toString();
                        final label = localTime(ts);
                        final color = _scoreColor(score);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(8), border: Border.all(color: Theme.of(context).dividerColor)),
                          child: Row(children: [
                            Text(label, style: TextStyle(fontSize: 11, color: AppTheme.muted, fontFamily: 'monospace')),
                            const Spacer(),
                            if (issues > 0)
                              Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Text('⚠ $issues', style: TextStyle(fontSize: 11, color: AppTheme.orange)),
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
        ),
      ]),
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
          getDrawingHorizontalLine: (_) => FlLine(color: AppTheme.line, strokeWidth: 0.5),
        ),
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, getTitlesWidget: (v, _) => Text('${v.toInt()}', style: TextStyle(fontSize: 11, color: AppTheme.muted)))),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => AppTheme.input,
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            preventCurveOverShooting: true,
            gradient: LinearGradient(colors: [AppTheme.accent, AppTheme.green]),
            barWidth: 2.5,
            dotData: FlDotData(
              show: true,
              getDotPainter: (spot, _, __, ___) => FlDotCirclePainter(
                radius: 3,
                color: _scoreColor(spot.y),
                strokeWidth: 1.5,
                strokeColor: AppTheme.card,
              ),
            ),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppTheme.accent.withValues(alpha: 0.2), Colors.transparent],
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
        Text(label, style: TextStyle(color: AppTheme.muted, fontSize: 11)),
      ]),
    ));
  }
}
