import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../services/api_ext_analytics.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabs;

  // Forecast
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
    _loadTab(0);
    _loadTab(1);
    _loadTab(2);
    _loadTab(3);
  }

  Future<void> _loadTab(int idx) async {
    final api = context.read<SentinelProvider>().apiService;
    switch (idx) {
      case 0:
        setState(() => _forecastLoading = true);
        final d = await api.fetchForecast();
        if (mounted) setState(() { _forecast = d; _forecastLoading = false; });
        break;
      case 1:
        setState(() => _resolutionLoading = true);
        final d = await api.fetchResolutionTime();
        if (mounted) setState(() { _resolution = List<dynamic>.from(d['stats'] ?? []); _resolutionLoading = false; });
        break;
      case 2:
        setState(() => _flappingLoading = true);
        final d = await api.fetchFlapping();
        if (mounted) setState(() { _flapping = List<dynamic>.from(d['issues'] ?? []); _flappingLoading = false; });
        break;
      case 3:
        setState(() => _fatigueLoading = true);
        final d = await api.fetchAlertFatigue();
        if (mounted) setState(() { _fatigue = List<dynamic>.from(d['stats'] ?? []); _fatigueLoading = false; });
        break;
    }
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
          const Icon(Icons.analytics_outlined, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_analytics'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: () => _loadTab(_tabs.index)),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          indicatorColor: const Color(0xff0078d4),
          labelColor: const Color(0xff0078d4),
          unselectedLabelColor: Colors.grey,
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
          _ForecastTab(data: _forecast, loading: _forecastLoading, isDark: isDark),
          _ResolutionTab(data: _resolution, loading: _resolutionLoading, isDark: isDark),
          _FlappingTab(data: _flapping, loading: _flappingLoading, isDark: isDark),
          _FatigueTab(data: _fatigue, loading: _fatigueLoading, isDark: isDark),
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
      case 'up': return const Color(0xffdc3545);
      case 'down': return const Color(0xff107c10);
      default: return const Color(0xff0078d4);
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
    if (loading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));
    if (data.isEmpty || data['error'] != null) {
      return Center(child: Text(context.tr('err_no_data'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));
    }

    final history = List<Map<String, dynamic>>.from((data['history'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final forecast = List<Map<String, dynamic>>.from((data['forecast'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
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
        padding: const EdgeInsets.all(14),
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
                Text('slope: ${slope >= 0 ? '+' : ''}${slope.toStringAsFixed(2)}', style: TextStyle(color: trendColor.withValues(alpha: 0.7), fontSize: 11)),
              ]),
            ),
          ]),
          const SizedBox(height: 14),

          // Chart
          _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('lbl_forecast_chart'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white70 : Colors.black87)),
            const SizedBox(height: 6),
            // Legend
            Row(children: [
              _legendDot(const Color(0xff0078d4), context.tr('lbl_actual')),
              const SizedBox(width: 16),
              _legendDot(Colors.orange, context.tr('lbl_forecast')),
              const SizedBox(width: 16),
              _legendDot(Colors.grey, context.tr('lbl_regression')),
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
                    color: const Color(0xff0078d4),
                    barWidth: 2.5,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(show: true, color: const Color(0xff0078d4).withValues(alpha: 0.08)),
                  ),
                  // Regression line (history)
                  LineChartBarData(
                    spots: predictedSpots,
                    isCurved: false,
                    color: Colors.grey.withValues(alpha: 0.5),
                    barWidth: 1,
                    dotData: const FlDotData(show: false),
                    dashArray: [4, 4],
                  ),
                  // Forecast (dashed orange)
                  if (forecastSpots.isNotEmpty)
                    LineChartBarData(
                      spots: [historySpots.last, ...forecastSpots],
                      isCurved: true,
                      color: Colors.orange,
                      barWidth: 2,
                      dotData: const FlDotData(show: false),
                      dashArray: [6, 4],
                    ),
                ],
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, getTitlesWidget: (v, _) => Text(v.toStringAsFixed(0), style: const TextStyle(fontSize: 9, color: Colors.grey)))),
                  bottomTitles: AxisTitles(sideTitles: SideTitles(
                    showTitles: true, reservedSize: 18,
                    getTitlesWidget: (v, _) {
                      final idx = v.toInt();
                      if (idx < history.length) {
                        final day = history[idx]['day'] as String? ?? '';
                        if (day.length >= 10 && idx % 3 == 0) return Text(day.substring(5), style: const TextStyle(fontSize: 8, color: Colors.grey));
                      }
                      return const SizedBox.shrink();
                    },
                  )),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                gridData: FlGridData(
                  show: true,
                  getDrawingHorizontalLine: (_) => FlLine(color: isDark ? Colors.white10 : Colors.black12, strokeWidth: 0.5),
                  drawVerticalLine: false,
                ),
                borderData: FlBorderData(show: false),
              )),
            ),
          ])),

          const SizedBox(height: 12),

          // Forecast table
          _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('lbl_forecast_table'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white70 : Colors.black87)),
            const SizedBox(height: 8),
            ...forecast.map((f) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                SizedBox(width: 90, child: Text(f['day'] as String? ?? '', style: const TextStyle(fontSize: 12, color: Colors.grey))),
                Text('${(f['predicted'] as num?)?.toStringAsFixed(1) ?? '—'} ${context.tr('lbl_issues')}',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white : Colors.black87)),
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
    Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
  ]);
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
    if (loading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));
    if (data.isEmpty) {
      return Center(child: Text(context.tr('err_no_data'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));
    }

    final maxH = data.map((e) => (e['avg_h'] as num?)?.toDouble() ?? 0).fold(0.0, (a, b) => a > b ? a : b);

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text(context.tr('lbl_resolution_desc'), style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54)),
        const SizedBox(height: 12),
        ...data.map((item) {
          final plugin = item['plugin'] as String? ?? '—';
          final avgH = (item['avg_h'] as num?)?.toDouble() ?? 0;
          final count = (item['count'] as num?)?.toInt() ?? 0;
          final pct = maxH > 0 ? avgH / maxH : 0.0;

          return _card(isDark, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(plugin, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xff0078d4).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                child: Text('×$count', style: const TextStyle(color: Color(0xff0078d4), fontSize: 11, fontWeight: FontWeight.bold)),
              ),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: pct.clamp(0.0, 1.0),
                  backgroundColor: isDark ? Colors.white12 : Colors.black12,
                  color: avgH > 24 ? const Color(0xffdc3545) : avgH > 8 ? Colors.orange : const Color(0xff107c10),
                  minHeight: 6,
                ),
              )),
              const SizedBox(width: 10),
              Text(_fmtHours(avgH, context), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white70 : Colors.black54)),
            ]),
          ]));
        }).map((w) => Padding(padding: const EdgeInsets.only(bottom: 8), child: w)).toList(),
      ],
    );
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
    if (loading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));
    if (data.isEmpty) {
      return Center(child: Text(context.tr('err_no_data'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Text(context.tr('lbl_flapping_desc'), style: TextStyle(fontSize: 12, color: isDark ? Colors.white54 : Colors.black54)),
        const SizedBox(height: 12),
        ...data.map((item) {
          final host = item['host'] as String? ?? '—';
          final plugin = item['plugin'] as String? ?? '—';
          final count = (item['count'] as num?)?.toInt() ?? 0;
          final lastResolved = (item['last_resolved'] as String? ?? '').replaceAll('T', ' ');
          final countColor = count > 10 ? const Color(0xffdc3545) : count > 5 ? Colors.orange : const Color(0xffffc107);

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _card(isDark, child: Row(children: [
              Container(
                width: 48, height: 48,
                decoration: BoxDecoration(color: countColor.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('$count', style: TextStyle(color: countColor, fontWeight: FontWeight.bold, fontSize: 17)),
                  Text('FLAP', style: TextStyle(color: countColor.withValues(alpha: 0.7), fontSize: 7, letterSpacing: 0.4)),
                ]),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(host, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                const SizedBox(height: 2),
                Text(plugin, style: TextStyle(fontSize: 11, color: isDark ? Colors.white54 : Colors.black54)),
                if (lastResolved.isNotEmpty)
                  Text('${context.tr('lbl_last_resolved')}: ${lastResolved.length > 16 ? lastResolved.substring(0, 16) : lastResolved}',
                      style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ])),
            ])),
          );
        }),
      ],
    );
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
    if (loading) return const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)));
    if (data.isEmpty) {
      return Center(child: Text(context.tr('err_no_data'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));
    }

    final total = data.fold<int>(0, (s, e) => s + ((e['fp_count'] as num?)?.toInt() ?? 0));

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Summary
        _card(isDark, child: Row(children: [
          const Icon(Icons.psychology_alt_outlined, color: Color(0xff0078d4), size: 28),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$total', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
            Text(context.tr('lbl_fatigue_total'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ]),
        ])),
        const SizedBox(height: 12),
        ...data.map((item) {
          final plugin = item['plugin'] as String? ?? '—';
          final fpCount = (item['fp_count'] as num?)?.toInt() ?? 0;
          final lastFp = (item['last_fp'] as String? ?? '').replaceAll('T', ' ');

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _card(isDark, child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(plugin, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87)),
                if (lastFp.isNotEmpty)
                  Text('${context.tr('lbl_last_fp')}: ${lastFp.length > 16 ? lastFp.substring(0, 16) : lastFp}',
                      style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ])),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xffdc3545).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xffdc3545).withValues(alpha: 0.3)),
                ),
                child: Text('$fpCount FP', style: const TextStyle(color: Color(0xffdc3545), fontWeight: FontWeight.bold, fontSize: 13)),
              ),
            ])),
          );
        }),
      ],
    );
  }
}

// ────────────────────────────────────────────────────────────────────────────
// Shared card widget
// ────────────────────────────────────────────────────────────────────────────
Widget _card(bool isDark, {required Widget child}) => Container(
  width: double.infinity,
  padding: const EdgeInsets.all(14),
  decoration: BoxDecoration(
    color: isDark ? const Color(0xff1e1e1e) : Colors.white,
    borderRadius: BorderRadius.circular(12),
    border: Border(left: const BorderSide(color: Color(0xff0078d4), width: 3)),
    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
  ),
  child: child,
);
