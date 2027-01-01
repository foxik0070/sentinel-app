import 'dart:math';

import 'package:flutter/material.dart';
import '../services/api_http.dart' show tracked;
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';
import '../widgets/schedule_words.dart';
import '../widgets/instance_switch.dart';
import 'agent_detail_screen.dart';

class HeatmapScreen extends StatefulWidget {
  const HeatmapScreen({super.key});

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen> with Readings {
  Map<String, dynamic> _data = {};
  bool _loading = true;
  int _days = 7;
  int _asked = 0; // only the answer to the last range is shown

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final turn = ++_asked;
    final (data, error) = await tracked(() => api.fetchHostHeatmap(days: _days));
    if (mounted && turn == _asked) setState(() { _data = data; readError = error; _loading = false; });
  }

  // Parse API list [{host, day, count}] into {host: {day: count}}
  Map<String, Map<String, int>> _parseData() {
    final raw = _data['data'];
    final result = <String, Map<String, int>>{};
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final host = item['host'] as String? ?? '';
          final day  = item['day']  as String? ?? '';
          final cnt  = (item['count'] as num?)?.toInt() ?? 0;
          if (host.isEmpty || day.isEmpty) continue;
          result.putIfAbsent(host, () => {})[day] = cnt;
        }
      }
    } else if (raw is Map) {
      // fallback: server already returns {host: {day: count}}
      raw.forEach((host, dayMap) {
        if (dayMap is Map) {
          result[host as String] = dayMap.map((d, c) => MapEntry(d as String, (c as num).toInt()));
        }
      });
    }
    return result;
  }

  Color _heatColor(int count, int maxCount) {
    if (count == 0) return Colors.transparent;
    final t = maxCount == 0 ? 0.0 : (count / maxCount).clamp(0.0, 1.0);
    if (t < 0.25) return AppTheme.green;
    if (t < 0.5)  return AppTheme.yellow;
    if (t < 0.75) return AppTheme.orange;
    return AppTheme.red;
  }

  static const double _name = 100, _sum = 36;

  /// One machine: its numbers where a cell has room for them, its total always. A tap opens the machine.
  Widget _row(BuildContext context, String host, Map<String, int> dayData, List<String> days, int total, int maxVal) => Semantics(
        button: true,
        label: [context.tr('heat_row', args: [host, '$total']), for (final d in days) if ((dayData[d] ?? 0) > 0) '$d: ${dayData[d]}'].join(', '),
        excludeSemantics: true,
        onTap: () => openHere(context, AgentDetailScreen(hostname: host)),
        child: InkWell(
          onTap: () => openHere(context, AgentDetailScreen(hostname: host)),
          child: SizedBox(
            height: 48,
            child: Row(children: [
              SizedBox(width: _name, child: Text(host, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppTheme.muted))),
              Expanded(
                child: LayoutBuilder(builder: (context, size) {
                  final numbers = size.maxWidth / max(1, days.length) >= 18;
                  return Row(children: [
                    for (final day in days)
                      Expanded(
                        child: Tooltip(
                          message: '$day — ${dayData[day] ?? 0}',
                          child: Container(
                            height: 24,
                            alignment: Alignment.center,
                            margin: const EdgeInsets.symmetric(horizontal: 0.5),
                            decoration: BoxDecoration(
                              color: (dayData[day] ?? 0) == 0 ? AppTheme.line.withValues(alpha: 0.4) : _heatColor(dayData[day]!, maxVal),
                              borderRadius: BorderRadius.circular(2),
                            ),
                            child: numbers && (dayData[day] ?? 0) > 0
                                ? FittedBox(fit: BoxFit.scaleDown, child: Text('${dayData[day]}', style: TextStyle(fontSize: 11, color: AppTheme.onFill)))
                                : null,
                          ),
                        ),
                      ),
                  ]);
                }),
              ),
              SizedBox(width: _sum, child: Text('$total', textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: AppTheme.text))),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hostMap = _parseData();
    final allDays = hostMap.keys
        .expand((h) => hostMap[h]!.keys)
        .toSet()
        .toList()
      ..sort();
    // keep last _days days
    final days = allDays.length > _days ? allDays.sublist(allDays.length - _days) : allDays;
    // Of the shown days; the machines with the most findings first.
    final totals = {for (final MapEntry(key: h, value: m) in hostMap.entries) h: days.fold(0, (s, d) => s + (m[d] ?? 0))};
    final hosts = totals.keys.toList()..sort((a, b) => totals[a] == totals[b] ? a.compareTo(b) : totals[b]!.compareTo(totals[a]!));
    final maxVal = hostMap.values
        .expand((m) => m.values)
        .fold(1, (a, b) => a > b ? a : b);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: SessionTitle(context.tr('title_heatmap')),
        actions: [
          IconButton(tooltip: context.tr('btn_refresh'), icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ChipRow([for (final d in const [7, 14, 30]) ChipRow.chip(context.trn('n_days_last', d), _days == d, () { setState(() => _days = d); _load(); })]),
        Expanded(
          child: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : readError != null ? ReadError(readError!)
          : hosts.isEmpty
              ? Center(child: SingleChildScrollView(child: EmptyState(context.tr('empty_no_heatmap'))))
              : Column(children: [
                  // Legend
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(children: [
                      Text(context.tr('lbl_heatmap_legend'), style: TextStyle(fontSize: 11, color: AppTheme.muted)),
                      const Spacer(),
                      ...['0', context.tr('lbl_level_low'), context.tr('lbl_level_mid'), context.tr('lbl_level_high')].asMap().entries.map((e) {
                        final colors = [Colors.transparent, AppTheme.green, AppTheme.orange, AppTheme.red];
                        return Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Container(
                              width: 12, height: 12,
                              decoration: BoxDecoration(
                                color: colors[e.key].withValues(alpha: e.key == 0 ? 0.1 : 0.8),
                                borderRadius: BorderRadius.circular(2),
                                border: Border.all(color: AppTheme.muted.withValues(alpha: 0.3)),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Text(e.value, style: TextStyle(fontSize: 11, color: AppTheme.muted)),
                          ]),
                        );
                      }),
                    ]),
                  ),
                  // The first and the last day: one column of 30 is too narrow for a date.
                  if (days.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 14 + _name, right: 14 + _sum),
                      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                        for (final d in {days.first, days.last})
                          Text(DateTime.tryParse(d) == null ? d : dateWords(context, DateTime.parse(d)), style: TextStyle(fontSize: 12, color: AppTheme.muted)),
                      ]),
                    ),
                  const SizedBox(height: 4),
                  // Grid
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: pagePadding(context, 14),
                        itemCount: hosts.length,
                        itemBuilder: (_, i) {
                          final host = hosts[i];
                          return _row(context, host, hostMap[host]!, days, totals[host]!, maxVal);
                        },
                      ),
                    ),
                  ),
                ]),
        ),
      ]),
    );
  }
}
