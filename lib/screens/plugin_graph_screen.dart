import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class PluginGraphScreen extends StatefulWidget {
  const PluginGraphScreen({super.key});
  @override
  State<PluginGraphScreen> createState() => _PluginGraphScreenState();
}

class _PluginGraphScreenState extends State<PluginGraphScreen> {
  Map<String, dynamic> _data = {};
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final d = await api.fetchPluginGraph();
    if (mounted) setState(() { _data = d; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nodes = List<Map<String, dynamic>>.from((_data['nodes'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final edges = List<Map<String, dynamic>>.from((_data['edges'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));

    final pluginNodes  = nodes.where((n) => n['type'] == 'plugin').toList();
    final logNodes     = nodes.where((n) => n['type'] == 'log').toList();
    final channelNodes = nodes.where((n) => n['type'] == 'channel').toList();

    // Build: plugin → [log patterns] + [channels]
    Map<String, Set<String>> pluginLogs = {}, pluginChannels = {};
    for (final e in edges) {
      final from = e['from'] as String? ?? '';
      final to   = e['to']   as String? ?? '';
      if (from.startsWith('log:') && !to.startsWith('log:')) {
        pluginLogs.putIfAbsent(to, () => {}).add(from.replaceFirst('log:', ''));
      } else if (!from.startsWith('log:') && to.startsWith('channel:')) {
        pluginChannels.putIfAbsent(from, () => {}).add(to.replaceFirst('channel:', ''));
      }
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.schema_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_plugin_graph'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          if (!_loading) ...[
            const SizedBox(width: 8),
            Text('(${pluginNodes.length} plugins)', style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : nodes.isEmpty
              ? Center(child: Text(context.tr('empty_plugin_graph'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(12), children: [
                    // Summary row
                    Row(children: [
                      _statChip('${pluginNodes.length}', context.tr('lbl_plugins'), Colors.deepOrange, isDark),
                      const SizedBox(width: 8),
                      _statChip('${logNodes.length}', context.tr('lbl_log_patterns'), Colors.blue, isDark),
                      const SizedBox(width: 8),
                      _statChip('${channelNodes.length}', context.tr('lbl_channels'), Colors.green, isDark),
                    ]),
                    const SizedBox(height: 14),
                    // Plugin cards
                    ...pluginNodes.map((n) {
                      final id   = n['id'] as String? ?? '';
                      final logs = pluginLogs[id] ?? {};
                      final channels = pluginChannels[id] ?? {};
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border(left: const BorderSide(color: Colors.deepOrange, width: 3)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 5)],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              const Icon(Icons.extension_rounded, size: 14, color: Colors.deepOrange),
                              const SizedBox(width: 6),
                              Expanded(child: Text(id, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? Colors.white : Colors.black87))),
                            ]),
                            if (logs.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Text('Pattern: ', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                Expanded(child: Wrap(spacing: 4, runSpacing: 3, children: logs.take(3).map((l) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                                  child: Text(l.length > 30 ? '${l.substring(0, 29)}…' : l, style: const TextStyle(fontSize: 9, color: Colors.blue, fontFamily: 'monospace')),
                                )).toList())),
                              ]),
                            ],
                            if (channels.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Row(children: [
                                const Text('→ ', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                Wrap(spacing: 4, children: channels.map((c) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
                                  child: Text(c.toUpperCase(), style: const TextStyle(fontSize: 9, color: Colors.green, fontWeight: FontWeight.bold)),
                                )).toList()),
                              ]),
                            ],
                          ]),
                        ),
                      );
                    }),
                  ]),
                ),
    );
  }

  Widget _statChip(String val, String label, Color color, bool isDark) => Expanded(child: Container(
    padding: const EdgeInsets.symmetric(vertical: 10),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withValues(alpha: 0.2))),
    child: Column(children: [
      Text(val, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20, color: color)),
      Text(label, style: TextStyle(fontSize: 9, color: color.withValues(alpha: 0.8))),
    ]),
  ));
}
