import 'dart:async';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../widgets/read_screen.dart';
import '../services/json_util.dart';
import '../services/api_ext_analytics.dart';
import '../services/planner.dart' show shortDate;
import '../services/storage_service.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../services/api_http.dart' show tracked;

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabs;

  // Forecast
  /// Why each tab could not be read.
  final _errors = List<String?>.filled(4, null);

  Map<String, dynamic> _forecast = {};
  bool _forecastLoading = true;

  // Resolution
  List<dynamic> _resolution = [];
  bool _resolutionLoading = true;

  // Flapping
  List<dynamic> _flapping = [];
  bool _flappingLoading = true;

  // Fatigue
  List<dynamic> _fatigue = [];
  bool _fatigueLoading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging) _loadTab(_tabs.index);
    });
    _loadAll();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    unawaited(_loadTab(0));
    unawaited(_loadTab(1));
    unawaited(_loadTab(2));
    unawaited(_loadTab(3));
  }

  Future<void> _loadTab(int idx) async {
    final api = context.read<SentinelProvider>().apiService;
    switch (idx) {
      case 0:
        setState(() => _forecastLoading = true);
        final (d, error) = await tracked(api.fetchForecast);
        if (mounted) setState(() { _errors[0] = error; _forecast = d; _forecastLoading = false; });
        break;
      case 1:
        setState(() => _resolutionLoading = true);
        final (d, error) = await tracked(api.fetchResolutionTime);
        if (mounted) setState(() { _errors[1] = error; _resolution = List<dynamic>.from(d['stats'] as Iterable? ?? []); _resolutionLoading = false; });
        break;
      case 2:
        setState(() => _flappingLoading = true);
        final (d, error) = await tracked(api.fetchFlapping);
        if (mounted) setState(() { _errors[2] = error; _flapping = List<dynamic>.from(d['issues'] as Iterable? ?? []); _flappingLoading = false; });
        break;
      case 3:
        setState(() => _fatigueLoading = true);
        final (d, error) = await tracked(api.fetchAlertFatigue);
        if (mounted) setState(() { _errors[3] = error; _fatigue = List<dynamic>.from(d['stats'] as Iterable? ?? []); _fatigueLoading = false; });
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: SessionTitle(context.tr('title_analytics')),
        actions: [
          IconButton(tooltip: context.tr('btn_refresh'), icon: const Icon(Icons.refresh), onPressed: () => _loadTab(_tabs.index)),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          indicatorColor: AppTheme.accent,
          labelColor: AppTheme.accent,
          unselectedLabelColor: AppTheme.muted,
          labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          tabs: [
            Tab(text: context.tr('tab_forecast')),
            Tab(text: context.tr('tab_resolution')),
            Tab(text: context.tr('tab_flapping')),
            Tab(text: context.tr('tab_fatigue')),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          if (_errors[0] != null) ReadError(_errors[0]!) else _ForecastTab(data: _forecast, loading: _forecastLoading, isDark: isDark),
          if (_errors[1] != null) ReadError(_errors[1]!) else _ResolutionTab(data: _resolution, loading: _resolutionLoading, isDark: isDark),
          if (_errors[2] != null) ReadError(_errors[2]!) else _FlappingTab(data: _flapping, loading: _flappingLoading, isDark: isDark),
          if (_errors[3] != null) ReadError(_errors[3]!) else _FatigueTab(data: _fatigue, loading: _fatigueLoading, isDark: isDark),
        ],
      ),
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Forecast Tab
// ────────────────────────────────────────────────────────────────────────────
class _ForecastTab extends StatelessWidget {
  final Map<String, dynamic> data;
  final bool loading;
  final bool isDark;
  const _ForecastTab({required this.data, required this.loading, required this.isDark});

  Color _trendColor(String trend) {
    switch (trend) {
      case 'up': return AppTheme.red;
      case 'down': return AppTheme.green;
      default: return AppTheme.accent;
    }
  }

  String _trendLabel(BuildContext ctx, String trend) {
    switch (trend) {
      case 'up': return ctx.tr('trend_up');
      case 'down': return ctx.tr('trend_down');
      default: return ctx.tr('trend_stable');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return Center(child: CircularProgressIndicator(color: AppTheme.accent));
    if (data.isEmpty || data['error'] != null) {
      return Center(child: Text(context.tr('err_no_data'), style: TextStyle(color: AppTheme.muted)));
    }

    final history = List<Map<String, dynamic>>.from((data['history'] as Iterable? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final forecast = List<Map<String, dynamic>>.from((data['forecast'] as Iterable? ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final trend = data['trend'] as String? ?? 'stable';
    final slope = (data['slope'] as num?)?.toDouble() ?? 0.0;
    final trendColor = _trendColor(trend);

    // Build chart spots
    final historySpots = history.asMap().entries.map((e) => FlSpot(e.key.toDouble(), ((e.value['actual'] as num?)?.toDouble() ?? 0))).toList();
    final predictedSpots = history.asMap().entries.map((e) => FlSpot(e.key.toDouble(), ((e.value['predicted'] as num?)?.toDouble() ?? 0))).toList();
    final forecastSpots = forecast.asMap().entries.map((e) => FlSpot((history.length + e.key).toDouble(), ((e.value['predicted'] as num?)?.toDouble() ?? 0))).toList();

    final allY = [...historySpots.map((s) => s.y), ...forecastSpots.map((s) => s.y)];
    final maxY = allY.isEmpty ? 10.0 : (allY.reduce((a, b) => a > b ? a : b) * 1.3).clamp(1.0, double.infinity);

    return RefreshIndicator(
      onRefresh: () async {},
      child: ListView(
        padding: pagePadding(context, 14),
        children: [
          // Trend badge
          Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: trendColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20), border: Border.all(color: trendColor.withValues(alpha: 0.3))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(trend == 'up' ? Icons.trending_up_rounded : trend == 'down' ? Icons.trending_down_rounded : Icons.trending_flat_rounded, color: trendColor, size: 16),
                const SizedBox(width: 6),
                Text(_trendLabel(context, trend), style: TextStyle(color: trendColor, fontWeight: FontWeight.bold, fontSize: 13)),
                const SizedBox(width: 8),
                Text(context.tr('lbl_slope', args: ['${slope >= 0 ? '+' : ''}${slope.toStringAsFixed(2)}']), style: TextStyle(color: trendColor.withValues(alpha: 0.7), fontSize: 11)),
              ]),
            ),
          ]),
          const SizedBox(height: 14),

          // Chart
          _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('lbl_forecast_chart'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.text2)),
            const SizedBox(height: 6),
            // Legend
            Row(children: [
              _legendDot(AppTheme.accent, context.tr('lbl_actual')),
              const SizedBox(width: 16),
              _legendDot(AppTheme.orange, context.tr('lbl_forecast')),
              const SizedBox(width: 16),
              _legendDot(AppTheme.muted, context.tr('lbl_regression')),
            ]),
            const SizedBox(height: 10),
            SizedBox(
              height: 180,
              child: LineChart(LineChartData(
                minY: 0, maxY: maxY,
                lineBarsData: [
                  // Actual history
                  LineChartBarData(
                    spots: historySpots,
                    isCurved: true,
                    preventCurveOverShooting: true,
                    color: AppTheme.accent,
                    barWidth: 2.5,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(show: true, color: AppTheme.accent.withValues(alpha: 0.08)),
                  ),
                  // Regression line (history)
                  LineChartBarData(
                    spots: predictedSpots,
                    isCurved: false,
                    color: AppTheme.muted.withValues(alpha: 0.5),
                    barWidth: 1,
                    dotData: const FlDotData(show: false),
                    dashArray: [4, 4],
                  ),
                  // Forecast (dashed orange)
                  if (forecastSpots.isNotEmpty)
                    LineChartBarData(
                      spots: [historySpots.last, ...forecastSpots],
                      isCurved: true,
                      preventCurveOverShooting: true,
                      color: AppTheme.orange,
                      barWidth: 2,
                      dotData: const FlDotData(show: false),
                      dashArray: [6, 4],
                    ),
                ],
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, getTitlesWidget: (v, _) => Text(v.toStringAsFixed(0), style: TextStyle(fontSize: 11, color: AppTheme.muted)))),
                  bottomTitles: AxisTitles(sideTitles: SideTitles(
                    showTitles: true, reservedSize: 18,
                    getTitlesWidget: (v, _) {
                      final idx = v.toInt();
                      if (idx < history.length) {
                        final day = history[idx]['day'] as String? ?? '';
                        if (day.length >= 10 && idx % 3 == 0) return Text(_day(context, day), style: TextStyle(fontSize: 11, color: AppTheme.muted));
                      }
                      return const SizedBox.shrink();
                    },
                  )),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                gridData: FlGridData(
                  show: true,
                  getDrawingHorizontalLine: (_) => FlLine(color: AppTheme.line, strokeWidth: 0.5),
                  drawVerticalLine: false,
                ),
                borderData: FlBorderData(show: false),
              )),
            ),
          ])),

          const SizedBox(height: 12),

          // Forecast table
          _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('lbl_forecast_table'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.text2)),
            const SizedBox(height: 8),
            ...forecast.map((f) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(width: 90, child: Text(_day(context, '${f['day'] ?? ''}'), style: TextStyle(fontSize: 12, color: AppTheme.muted))),
                Text(context.tr('an_about', args: ['${(f['predicted'] as num?)?.round() ?? '–'}']),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.text)),
              ]),
            )),
          ])),
        ],
      ),
    );
  }

  Widget _legendDot(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
    const SizedBox(width: 4),
    Text(label, style: TextStyle(fontSize: 11, color: AppTheme.muted)),
  ]);
}

String _day(BuildContext c, String day) {
  final d = DateTime.tryParse(day);
  return d == null ? day : shortDate(c.read<StorageService>().locale, d);
}

// ────────────────────────────────────────────────────────────────────────────
// Resolution Tab
// ────────────────────────────────────────────────────────────────────────────
class _ResolutionTab extends StatelessWidget {
  final List<dynamic> data;
  final bool loading;
  final bool isDark;
  const _ResolutionTab({required this.data, required this.loading, required this.isDark});

  @override
  Widget build(BuildContext context) {
    if (loading) return Center(child: CircularProgressIndicator(color: AppTheme.accent));
    if (data.isEmpty) {
      return Center(child: Text(context.tr('err_no_data'), style: TextStyle(color: AppTheme.muted)));
    }

    return ListView(padding: pagePadding(context), children: [
      Padding(padding: const EdgeInsets.fromLTRB(side, 12, side, 4), child: Text(context.tr('lbl_resolution_desc'), style: TextStyle(fontSize: 13, color: AppTheme.muted))),
      for (final i in asMaps(data)) ListRow(checkName(i), lines: [...checkId(i), context.trn('n_findings', asInt(i['count']))], right: _fmtHours((i['avg_h'] as num? ?? 0).toDouble(), context)),
    ]);
  }

  String _fmtHours(double h, BuildContext ctx) {
    if (h < 1) return '${(h * 60).toStringAsFixed(0)} min';
    if (h < 24) return '${h.toStringAsFixed(1)} h';
    return '${(h / 24).toStringAsFixed(1)} ${ctx.tr('lbl_days')}';
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Flapping Tab
// ────────────────────────────────────────────────────────────────────────────
class _FlappingTab extends StatelessWidget {
  final List<dynamic> data;
  final bool loading;
  final bool isDark;
  const _FlappingTab({required this.data, required this.loading, required this.isDark});

  @override
  Widget build(BuildContext context) {
    if (loading) return Center(child: CircularProgressIndicator(color: AppTheme.accent));
    if (data.isEmpty) {
      return Center(child: Text(context.tr('err_no_data'), style: TextStyle(color: AppTheme.muted)));
    }

    return ListView(padding: pagePadding(context), children: [
      Padding(padding: const EdgeInsets.fromLTRB(side, 12, side, 4), child: Text(context.tr('lbl_flapping_desc'), style: TextStyle(fontSize: 13, color: AppTheme.muted))),
      for (final i in asMaps(data))
        ListRow('${i['host'] ?? '—'}',
            lines: [checkName(i), if (i['last_resolved'] != null) '${context.tr('lbl_last_resolved')}: ${localTime(i['last_resolved'])}'],
            right: '${asInt(i['count'])}×',
            rightColor: asInt(i['count']) > 10 ? AppTheme.red : null),
    ]);
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Fatigue Tab
// ────────────────────────────────────────────────────────────────────────────
class _FatigueTab extends StatelessWidget {
  final List<dynamic> data;
  final bool loading;
  final bool isDark;
  const _FatigueTab({required this.data, required this.loading, required this.isDark});

  @override
  Widget build(BuildContext context) {
    if (loading) return Center(child: CircularProgressIndicator(color: AppTheme.accent));
    if (data.isEmpty) {
      return Center(child: Text(context.tr('err_no_data'), style: TextStyle(color: AppTheme.muted)));
    }

    final total = data.fold<int>(0, (s, e) => s + ((e['fp_count'] as num?)?.toInt() ?? 0));

    return ListView(padding: pagePadding(context), children: [
      Padding(padding: const EdgeInsets.fromLTRB(side, 12, side, 4), child: Text('${context.tr('lbl_fatigue_total')}: $total', style: TextStyle(fontSize: 13, color: AppTheme.muted))),
      for (final i in asMaps(data))
        ListRow(checkName(i), lines: [...checkId(i), if (i['last_fp'] != null) '${context.tr('lbl_last_fp')}: ${localTime(i['last_fp'])}'], right: '${asInt(i['fp_count'])}×'),
    ]);
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Shared card widget
// ────────────────────────────────────────────────────────────────────────────
Widget _card(bool isDark, {required Widget child}) => Container(
  width: double.infinity,
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppTheme.line))),
  child: child,
);
