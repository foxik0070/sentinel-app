import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

class IgnoredIssuesScreen extends StatefulWidget {
  const IgnoredIssuesScreen({super.key});

  @override
  State<IgnoredIssuesScreen> createState() => _IgnoredIssuesScreenState();
}

class _IgnoredIssuesScreenState extends State<IgnoredIssuesScreen> {
  List<dynamic> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final raw = await api.fetchIgnoredIssues();
    if (mounted) setState(() { _items = raw; _loading = false; });
  }

  Future<void> _unignore(String keyB64) async {
    final api = context.read<SentinelProvider>().apiService;
    final ok = await api.unignoreIssue(keyB64);
    if (ok && mounted) _load();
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
            Icon(Icons.visibility_off_outlined, color: AppTheme.accent, size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(context.tr('title_ignored'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white))),
          ],
        ),
        actions: [IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load)],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
            : _items.isEmpty
                ? Center(child: Text(context.tr('empty_ignored'), style: TextStyle(color: AppTheme.muted)))
                : ListView.builder(
                    padding: const EdgeInsets.all(8),
                    itemCount: _items.length,
                    itemBuilder: (ctx, i) {
                      final item = _items[i];
                      final key = item is Map ? (item['key'] ?? item['key_b64'] ?? item.toString()) : item.toString();
                      final keyB64 = item is Map ? (item['key_b64'] ?? item['key'] ?? '') : item.toString();

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppTheme.card,
                          borderRadius: BorderRadius.circular(10),
                          border: Border(left: BorderSide(color: Colors.grey.withValues(alpha: 0.5), width: 3)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 4, offset: const Offset(0, 2))],
                        ),
                        child: Row(children: [
                          Container(width: 30, height: 30, decoration: BoxDecoration(color: Colors.grey.withValues(alpha: 0.1), shape: BoxShape.circle), child: const Icon(Icons.visibility_off_rounded, size: 15, color: Colors.grey)),
                          const SizedBox(width: 10),
                          Expanded(child: Text(key.toString(), style: TextStyle(fontSize: 11, color: AppTheme.muted, fontFamily: 'monospace'), maxLines: 2, overflow: TextOverflow.ellipsis)),
                          const SizedBox(width: 8),
                          OutlinedButton(
                            onPressed: () => _unignore(keyB64.toString()),
                            style: OutlinedButton.styleFrom(foregroundColor: AppTheme.accent, side: BorderSide(color: AppTheme.accent, width: 1), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                            child: Text(context.tr('btn_unignore'), style: const TextStyle(fontSize: 11)),
                          ),
                        ]),
                      );
                    },
                  ),
      ),
    );
  }
}
