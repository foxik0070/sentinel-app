import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class HeatmapScreen extends StatefulWidget {
  const HeatmapScreen({super.key});

  @override
  State<HeatmapScreen> createState() => _HeatmapScreenState();
}

class _HeatmapScreenState extends State<HeatmapScreen> {
  Map<String, dynamic> _data = {};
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
    final data = await api.fetchHostHeatmap(days: _days);
    if (mounted) setState(() { _data = data; _loading = false; });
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
    if (t < 0.25) return Colors.green.withValues(alpha: 0.55);
    if (t < 0.5)  return Colors.yellow.withValues(alpha: 0.70);
    if (t < 0.75) return Colors.orange.withValues(alpha: 0.85);
    return Colors.red.withValues(alpha: 0.95);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hostMap = _parseData();
    final hosts = hostMap.keys.toList()..sort();
    final allDays = hosts
        .expand((h) => hostMap[h]!.keys)
        .toSet()
        .toList()
      ..sort();
    // keep last _days days
    final days = allDays.length > _days ? allDays.sublist(allDays.length - _days) : allDays;
    final maxVal = hostMap.values
        .expand((m) => m.values)
        .fold(1, (a, b) => a > b ? a : b);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.grid_view_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_heatmap'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [
          ...([7, 14, 30].map((d) => TextButton(
            onPressed: () { setState(() => _days = d); _load(); },
            child: Text('${d}d', style: TextStyle(
              fontSize: 11,
              color: _days == d ? const Color(0xff0078d4) : Colors.grey,
              fontWeight: _days == d ? FontWeight.bold : FontWeight.normal,
            )),
          ))),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : hosts.isEmpty
              ? Center(child: Text(context.tr('empty_no_heatmap'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
              : Column(children: [
                  // Legend
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(children: [
                      Text(context.tr('lbl_heatmap_legend'), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                      const Spacer(),
                      ...['0', 'nízký', 'střední', 'vysoký'].asMap().entries.map((e) {
                        final colors = [Colors.transparent, Colors.green, Colors.orange, Colors.red];
                        return Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Container(
                              width: 12, height: 12,
                              decoration: BoxDecoration(
                                color: colors[e.key].withValues(alpha: e.key == 0 ? 0.1 : 0.8),
                                borderRadius: BorderRadius.circular(2),
                                border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Text(e.value, style: const TextStyle(fontSize: 9, color: Colors.grey)),
                          ]),
                        );
                      }),
                    ]),
                  ),
                  // Day labels header
                  if (days.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 90, right: 14),
                      child: Row(
                        children: days.map((d) => Expanded(
                          child: Text(
                            d.length >= 10 ? d.substring(5) : d, // MM-DD
                            style: const TextStyle(fontSize: 7, color: Colors.grey),
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.visible,
                          ),
                        )).toList(),
                      ),
                    ),
                  const SizedBox(height: 4),
                  // Grid
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                        itemCount: hosts.length,
                        itemBuilder: (_, i) {
                          final host = hosts[i];
                          final dayData = hostMap[host] ?? {};
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(children: [
                              SizedBox(
                                width: 80,
                                child: Text(
                                  host.length > 12 ? '${host.substring(0, 11)}…' : host,
                                  style: TextStyle(fontSize: 9, color: isDark ? Colors.white54 : Colors.black54, fontFamily: 'monospace'),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Expanded(
                                child: Row(
                                  children: days.map((day) {
                                    final count = dayData[day] ?? 0;
                                    final color = _heatColor(count, maxVal);
                                    return Expanded(child: Tooltip(
                                      message: '$day — $count',
                                      child: Container(
                                        height: 16,
                                        margin: const EdgeInsets.symmetric(horizontal: 0.5),
                                        decoration: BoxDecoration(
                                          color: count == 0
                                              ? (isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.04))
                                              : color,
                                          borderRadius: BorderRadius.circular(2),
                                        ),
                                      ),
                                    ));
                                  }).toList(),
                                ),
                              ),
                            ]),
                          );
                        },
                      ),
                    ),
                  ),
                ]),
    );
  }
}
