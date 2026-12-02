import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

class TopologyScreen extends StatefulWidget {
  const TopologyScreen({super.key});
  @override
  State<TopologyScreen> createState() => _TopologyScreenState();
}

class _TopologyScreenState extends State<TopologyScreen> {
  Map<String, dynamic> _data = {};
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final d = await api.fetchTopology();
    if (mounted) setState(() { _data = d; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nodes = List<Map<String, dynamic>>.from((_data['nodes'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));
    final edges = List<Map<String, dynamic>>.from((_data['edges'] ?? []).map((e) => Map<String, dynamic>.from(e as Map)));

    // Group: agents and their edges
    final agentNodes = nodes.where((n) => n['type'] == 'agent').toList();
    final groupNodes = nodes.where((n) => n['type'] == 'group').toList();
    final otherNodes = nodes.where((n) => n['type'] != 'agent' && n['type'] != 'group').toList();

    // Build adjacency: agent → connected nodes
    Map<String, List<String>> adjacency = {};
    for (final e in edges) {
      final from = e['from'] as String? ?? '';
      final to   = e['to']   as String? ?? '';
      adjacency.putIfAbsent(from, () => []).add(to);
      adjacency.putIfAbsent(to, () => []).add(from);
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.account_tree_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_topology'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          const SizedBox(width: 8),
          if (!_loading) Text('(${nodes.length} nodes, ${edges.length} edges)', style: const TextStyle(fontSize: 11, color: Colors.grey)),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : nodes.isEmpty
              ? Center(child: Text(context.tr('empty_topology'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(12), children: [
                    if (groupNodes.isNotEmpty) ...[
                      _sectionHeader(context.tr('lbl_groups'), Icons.folder_rounded, Colors.amber, isDark),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 8, children: groupNodes.map((n) => _chip(n['id'] as String? ?? '', Icons.folder_rounded, Colors.amber, isDark)).toList()),
                      const SizedBox(height: 14),
                    ],
                    _sectionHeader(context.tr('lbl_agents'), Icons.computer_rounded, const Color(0xff0078d4), isDark),
                    const SizedBox(height: 6),
                    ...agentNodes.map((n) {
                      final id = n['id'] as String? ?? '';
                      final status = n['status'] as String? ?? '';
                      final connected = adjacency[id] ?? [];
                      final isOnline = status.toUpperCase() == 'ONLINE';
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border(left: BorderSide(color: isOnline ? Colors.green : Colors.red, width: 3)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 5)],
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Icon(Icons.computer_rounded, size: 14, color: isOnline ? Colors.green : Colors.red),
                            const SizedBox(width: 6),
                            Expanded(child: Text(id, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: isDark ? Colors.white : Colors.black87))),
                            Container(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2), decoration: BoxDecoration(color: (isOnline ? Colors.green : Colors.red).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)), child: Text(status, style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: isOnline ? Colors.green : Colors.red))),
                          ]),
                          if (connected.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(spacing: 6, runSpacing: 4, children: connected.take(6).map((c) => Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                              child: Text(c, style: const TextStyle(fontSize: 9, color: Colors.grey)),
                            )).toList()),
                          ],
                        ]),
                      );
                    }),
                    if (otherNodes.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _sectionHeader(context.tr('lbl_other_nodes'), Icons.circle_outlined, Colors.grey, isDark),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 8, children: otherNodes.map((n) => _chip(n['id'] as String? ?? '', Icons.circle_outlined, Colors.grey, isDark)).toList()),
                    ],
                  ]),
                ),
    );
  }

  Widget _sectionHeader(String title, IconData icon, Color color, bool isDark) => Row(children: [
    Icon(icon, size: 13, color: color),
    const SizedBox(width: 6),
    Text(title.toUpperCase(), style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1, color: color)),
  ]);

  Widget _chip(String label, IconData icon, Color color, bool isDark) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: color.withValues(alpha: 0.25))),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 11, color: color),
      const SizedBox(width: 4),
      Text(label, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600)),
    ]),
  );
}
