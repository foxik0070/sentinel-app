import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_security.dart';
import '../l10n/tr_extension.dart';

class AuditTrailScreen extends StatefulWidget {
  const AuditTrailScreen({super.key});
  @override
  State<AuditTrailScreen> createState() => _AuditTrailScreenState();
}

class _AuditTrailScreenState extends State<AuditTrailScreen> {
  List<dynamic> _events = [];
  bool _loading = true;
  String _filterType = 'all';

  static const _typeColors = {
    'config_change': Color(0xff0078d4),
    'ssh_execute': Color(0xff107c10),
    'action_run': Colors.orange,
    'action_stop': Colors.red,
    'action_error': Colors.red,
  };

  static const _typeIcons = {
    'config_change': Icons.settings_rounded,
    'ssh_execute': Icons.terminal_rounded,
    'action_run': Icons.play_circle_outline_rounded,
    'action_stop': Icons.stop_circle_outlined,
    'action_error': Icons.error_outline_rounded,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final events = await api.fetchAuditTrail(limit: 100);
    if (mounted) setState(() { _events = events; _loading = false; });
  }

  List<dynamic> get _filtered {
    if (_filterType == 'all') return _events;
    return _events.where((e) {
      final t = (e['type'] as String? ?? '');
      if (_filterType == 'action') return t.startsWith('action_');
      return t == _filterType;
    }).toList();
  }

  Set<String> get _allTypes {
    final types = <String>{};
    for (final e in _events) {
      final t = e['type'] as String? ?? '';
      if (t.startsWith('action_')) types.add('action');
      else if (t.isNotEmpty) types.add(t);
    }
    return types;
  }

  Color _colorFor(String type) {
    if (type.startsWith('action_')) {
      return _typeColors[type] ?? Colors.orange;
    }
    return _typeColors[type] ?? const Color(0xff0078d4);
  }

  IconData _iconFor(String type) {
    if (type.startsWith('action_')) {
      return _typeIcons[type] ?? Icons.bolt_rounded;
    }
    return _typeIcons[type] ?? Icons.info_outline_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.history_edu_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_audit_trail'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : RefreshIndicator(
              onRefresh: _load,
              child: Column(
                children: [
                  // Filter chips
                  if (_allTypes.isNotEmpty)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Row(children: [
                        _chip('all', context.tr('filter_all'), isDark),
                        ..._allTypes.map((t) => _chip(t, t.replaceAll('_', ' '), isDark)),
                      ]),
                    ),
                  // List
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(child: Text(context.tr('empty_no_events'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final e = filtered[i] as Map<String, dynamic>;
                              final type = e['type'] as String? ?? '';
                              final actor = e['actor'] as String? ?? '?';
                              final detail = e['detail'] as String? ?? '';
                              final at = e['at'] as String? ?? '';
                              final color = _colorFor(type);
                              final icon = _iconFor(type);
                              final label = at.length > 16 ? at.substring(0, 16) : at;

                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border(left: BorderSide(color: color, width: 3)),
                                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 2))],
                                ),
                                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Container(
                                    width: 36, height: 36,
                                    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                                    child: Icon(icon, size: 18, color: color),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Row(children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                                        child: Text(type.replaceAll('_', ' ').toUpperCase(), style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: color, letterSpacing: 0.5)),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(actor, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87), overflow: TextOverflow.ellipsis)),
                                    ]),
                                    const SizedBox(height: 4),
                                    Text(detail, style: TextStyle(fontSize: 12, color: isDark ? Colors.white70 : Colors.black87)),
                                    const SizedBox(height: 4),
                                    Text(label, style: TextStyle(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38, fontFamily: 'monospace')),
                                  ])),
                                ]),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _chip(String type, String label, bool isDark) {
    final selected = _filterType == type;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() => _filterType = type),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? const Color(0xff0078d4) : (isDark ? const Color(0xff2a2a2a) : Colors.white),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? const Color(0xff0078d4) : (isDark ? Colors.white24 : Colors.black12)),
          ),
          child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: selected ? Colors.white : (isDark ? Colors.white70 : Colors.black54))),
        ),
      ),
    );
  }
}
