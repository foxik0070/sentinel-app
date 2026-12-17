import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

class ConfigHistoryScreen extends StatefulWidget {
  const ConfigHistoryScreen({super.key});

  @override
  State<ConfigHistoryScreen> createState() => _ConfigHistoryScreenState();
}

class _ConfigHistoryScreenState extends State<ConfigHistoryScreen> {
  List<Map<String, dynamic>> _snapshots = [];
  int? _selectedId;
  String _content = '';
  bool _loadingList = true;
  bool _loadingContent = false;

  @override
  void initState() {
    super.initState();
    _loadList();
  }

  Future<void> _loadList() async {
    setState(() => _loadingList = true);
    final api = context.read<SentinelProvider>().apiService;
    final raw = await api.fetchConfigHistory();
    if (mounted) {
      setState(() {
        _snapshots = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        _loadingList = false;
      });
      if (_snapshots.isNotEmpty) _loadSnapshot(_snapshots.first['id'] as int);
    }
  }

  Future<void> _loadSnapshot(int id) async {
    setState(() { _selectedId = id; _loadingContent = true; _content = ''; });
    final api = context.read<SentinelProvider>().apiService;
    final content = await api.fetchConfigSnapshot(id);
    if (mounted) setState(() { _content = content; _loadingContent = false; });
  }

  @override
  Widget build(BuildContext context) {

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(
          children: [
            Icon(Icons.history_rounded, color: AppTheme.accent, size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(context.tr('title_config_hist'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white))),
          ],
        ),
        actions: [IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _loadList)],
      ),
      body: _loadingList
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : _snapshots.isEmpty
              ? Center(child: Text(context.tr('empty_history'), style: TextStyle(color: AppTheme.muted)))
              : Row(
                  children: [
                    SizedBox(
                      width: 160,
                      child: ListView.builder(
                        itemCount: _snapshots.length,
                        itemBuilder: (ctx, i) {
                          final s = _snapshots[i];
                          final id = s['id'] as int? ?? i;
                          final ts = (s['created_at'] ?? s['timestamp'] ?? '').toString();
                          final label = ts.length >= 16 ? ts.substring(0, 16).replaceFirst('T', '\n') : ts;
                          final hash = (s['hash'] ?? '').toString();
                          final hashShort = hash.length > 8 ? hash.substring(0, 8) : hash;
                          final selected = _selectedId == id;
                          return GestureDetector(
                            onTap: () => _loadSnapshot(id),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              decoration: BoxDecoration(
                                color: selected ? AppTheme.accent.withValues(alpha: 0.15) : Colors.transparent,
                                border: Border(
                                  left: BorderSide(color: selected ? AppTheme.accent : Colors.transparent, width: 2),
                                  bottom: BorderSide(color: Theme.of(context).dividerColor),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(label, style: TextStyle(fontSize: 11, color: selected ? AppTheme.accent : Colors.white70, fontFamily: 'monospace')),
                                  if (hashShort.isNotEmpty)
                                    Text(hashShort, style: const TextStyle(fontSize: 10, color: Colors.grey, fontFamily: 'monospace')),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    Container(width: 1, color: Theme.of(context).dividerColor),
                    Expanded(
                      child: _loadingContent
                          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
                          : SingleChildScrollView(
                              padding: const EdgeInsets.all(12),
                              child: Text(
                                _content.isEmpty ? context.tr('empty_snapshot') : _content,
                                style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: AppTheme.text2),
                              ),
                            ),
                    ),
                  ],
                ),
    );
  }
}
