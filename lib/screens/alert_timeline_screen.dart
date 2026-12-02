import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class AlertTimelineScreen extends StatefulWidget {
  const AlertTimelineScreen({super.key});

  @override
  State<AlertTimelineScreen> createState() => _AlertTimelineScreenState();
}

class _AlertTimelineScreenState extends State<AlertTimelineScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tab;
  Map<String, dynamic> _data = {};
  bool _loading = true;
  int _days = 7;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 2, vsync: this);
    _load();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchAlertTimeline(days: _days);
    if (mounted) setState(() { _data = data; _loading = false; });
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
          const Icon(Icons.timeline_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_alert_timeline'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
        ]),
        actions: [
          ...([7, 14, 30].map((d) => TextButton(
            onPressed: () { setState(() => _days = d); _load(); },
            child: Text('${d}d', style: TextStyle(fontSize: 11, color: _days == d ? const Color(0xff0078d4) : Colors.grey, fontWeight: _days == d ? FontWeight.bold : FontWeight.normal)),
          ))),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
        bottom: TabBar(
          controller: _tab,
          tabs: [
            Tab(text: context.tr('tab_by_channel')),
            Tab(text: context.tr('tab_heatmap_hour')),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : TabBarView(
              controller: _tab,
              children: [
                _buildChannelTab(isDark),
                _buildHeatmapTab(isDark),
              ],
            ),
    );
  }

  Widget _buildChannelTab(bool isDark) {
    final byChannel = List<Map<String, dynamic>>.from(
        (_data['by_channel'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));

    if (byChannel.isEmpty) return Center(child: Text(context.tr('empty_no_timeline'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));

    // Group by day and sum all channels for line chart
    final dayTotals = <String, int>{};
    final channelTotals = <String, int>{};
    for (final item in byChannel) {
      final day = item['day'] as String? ?? '';
      final count = (item['count'] as num).toInt();
      final channel = (item['channel'] as String? ?? 'OTHER').toLowerCase();
      dayTotals[day] = (dayTotals[day] ?? 0) + count;
      channelTotals[channel] = (channelTotals[channel] ?? 0) + count;
    }

    final sortedDays = dayTotals.keys.toList()..sort();
    final channelColors = {'agent': Colors.blue, 'security': Colors.purple, 'root': Colors.orange, 'alert': Colors.red, 'infra': Colors.teal, 'other': Colors.grey};

    // Build spots per channel
    final channels = channelTotals.keys.toList();
    final Map<String, List<FlSpot>> spotsByChannel = {};
    for (final ch in channels) {
      spotsByChannel[ch] = sortedDays.asMap().entries.map((e) {
        final cnt = byChannel.where((b) => b['day'] == e.value && (b['channel'] as String? ?? '').toLowerCase() == ch).fold<int>(0, (s, b) => s + (b['count'] as num).toInt());
        return FlSpot(e.key.toDouble(), cnt.toDouble());
      }).toList();
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Line chart
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(12), border: Border.all(color: Theme.of(context).dividerColor)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('lbl_daily_trend'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 14),
            SizedBox(
              height: 200,
              child: LineChart(LineChartData(
                gridData: FlGridData(show: true, drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: isDark ? Colors.white10 : Colors.black12, strokeWidth: 0.5)),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, getTitlesWidget: (v, _) => Text('${v.toInt()}', style: const TextStyle(fontSize: 9, color: Colors.grey)))),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 20, getTitlesWidget: (v, _) {
                    final idx = v.toInt();
                    if (idx < 0 || idx >= sortedDays.length || idx % 2 != 0) return const SizedBox.shrink();
                    final day = sortedDays[idx];
                    return Padding(padding: const EdgeInsets.only(top: 4), child: Text(day.length > 5 ? day.substring(5) : day, style: const TextStyle(fontSize: 9, color: Colors.grey)));
                  })),
                ),
                borderData: FlBorderData(show: false),
                lineTouchData: LineTouchData(touchTooltipData: LineTouchTooltipData(getTooltipColor: (_) => isDark ? const Color(0xff2a2a2a) : Colors.white)),
                lineBarsData: channels.map((ch) {
                  final color = channelColors[ch] ?? Colors.grey;
                  return LineChartBarData(spots: spotsByChannel[ch] ?? [], color: color, barWidth: 2, isCurved: true, dotData: const FlDotData(show: false), belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.06)));
                }).toList(),
              )),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 12, children: channels.map((ch) {
              final color = channelColors[ch] ?? Colors.grey;
              return Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 14, height: 3, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 5),
                Text(ch.toUpperCase(), style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold)),
                const SizedBox(width: 3),
                Text('(${channelTotals[ch]})', style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ]);
            }).toList()),
          ]),
        ),
        const SizedBox(height: 16),
        // Channel totals bar chart
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Theme.of(context).cardColor, borderRadius: BorderRadius.circular(12), border: Border.all(color: Theme.of(context).dividerColor)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('lbl_by_channel_total'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 14),
            ...channelTotals.entries.map((e) {
              final color = channelColors[e.key] ?? Colors.grey;
              final maxVal = channelTotals.values.fold(0, (a, b) => a > b ? a : b);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  SizedBox(width: 70, child: Text(e.key.toUpperCase(), style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold))),
                  Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(value: maxVal == 0 ? 0 : e.value / maxVal, backgroundColor: color.withValues(alpha: 0.1), valueColor: AlwaysStoppedAnimation(color), minHeight: 16))),
                  const SizedBox(width: 8),
                  Text('${e.value}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: color)),
                ]),
              );
            }),
          ]),
        ),
      ],
    );
  }

  Widget _buildHeatmapTab(bool isDark) {
    final heatmap = List<Map<String, dynamic>>.from((_data['heatmap'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));

    if (heatmap.isEmpty) return Center(child: Text(context.tr('empty_no_timeline'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)));

    // Group by day
    final days = heatmap.map((h) => h['day'] as String).toSet().toList()..sort();
    final Map<String, Map<int, int>> dayHourMap = {};
    for (final item in heatmap) {
      final day = item['day'] as String;
      final hour = (item['hour'] as num).toInt();
      final count = (item['count'] as num).toInt();
      dayHourMap.putIfAbsent(day, () => {})[hour] = count;
    }
    final maxVal = heatmap.map((h) => (h['count'] as num).toInt()).fold(0, (a, b) => a > b ? a : b);

    Color cellColor(int count) {
      if (count == 0) return isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.04);
      final t = maxVal == 0 ? 0.0 : (count / maxVal).clamp(0.0, 1.0);
      if (t < 0.25) return Colors.green.withValues(alpha: 0.5);
      if (t < 0.5)  return Colors.yellow.withValues(alpha: 0.7);
      if (t < 0.75) return Colors.orange.withValues(alpha: 0.8);
      return Colors.red.withValues(alpha: 0.9);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Hour labels
        Padding(
          padding: const EdgeInsets.only(left: 46),
          child: Row(children: List.generate(24, (h) => Expanded(child: Text(h % 6 == 0 ? '$h' : '', style: const TextStyle(fontSize: 8, color: Colors.grey), textAlign: TextAlign.center)))),
        ),
        const SizedBox(height: 4),
        ...days.map((day) {
          final hourData = dayHourMap[day] ?? {};
          return Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(children: [
              SizedBox(width: 44, child: Text(day.length > 5 ? day.substring(5) : day, style: const TextStyle(fontSize: 9, color: Colors.grey, fontFamily: 'monospace'))),
              Expanded(child: Row(children: List.generate(24, (h) {
                final count = hourData[h] ?? 0;
                return Expanded(child: Tooltip(
                  message: '${day} ${h}:00 — $count',
                  child: Container(height: 14, margin: const EdgeInsets.symmetric(horizontal: 0.5), decoration: BoxDecoration(color: cellColor(count), borderRadius: BorderRadius.circular(2))),
                ));
              }))),
            ]),
          );
        }),
        const SizedBox(height: 12),
        // Legend
        Row(children: [
          Text(context.tr('lbl_heatmap_legend'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const Spacer(),
          ...[Colors.green, Colors.yellow, Colors.orange, Colors.red].map((c) => Container(width: 14, height: 14, margin: const EdgeInsets.only(left: 4), decoration: BoxDecoration(color: c.withValues(alpha: 0.8), borderRadius: BorderRadius.circular(2)))),
          const SizedBox(width: 4),
          const Text('low → high', style: TextStyle(fontSize: 9, color: Colors.grey)),
        ]),
      ]),
    );
  }
}
