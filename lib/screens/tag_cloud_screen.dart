import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

class TagCloudScreen extends StatefulWidget {
  const TagCloudScreen({super.key});
  @override
  State<TagCloudScreen> createState() => _TagCloudScreenState();
}

class _TagCloudScreenState extends State<TagCloudScreen> {
  Map<String, dynamic> _data = {};
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final d = await api.fetchTagCounts();
    if (mounted) setState(() { _data = d; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // _data may be {tag: count, ...} or {tags: [...]}
    final Map<String, int> tagCounts = {};
    if (_data.containsKey('tags') && _data['tags'] is List) {
      for (final t in _data['tags'] as List) {
        if (t is Map) tagCounts[t['tag'] as String? ?? ''] = (t['count'] as num?)?.toInt() ?? 1;
      }
    } else {
      _data.forEach((k, v) {
        if (k != 'status' && v is num) tagCounts[k] = v.toInt();
      });
    }

    final sorted = tagCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final maxCount = sorted.isEmpty ? 1 : sorted.first.value;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(children: [
          Icon(Icons.label_rounded, color: AppTheme.accent, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_tag_cloud'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
          if (!_loading && sorted.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text('(${sorted.length})', style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : sorted.isEmpty
              ? Center(child: Text(context.tr('empty_tags'), style: TextStyle(color: AppTheme.faint)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      // Cloud view
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: sorted.map((entry) {
                          final tag   = entry.key;
                          final count = entry.value;
                          final pct   = maxCount > 0 ? count / maxCount : 0.0;
                          // Scale font 10-20
                          final fontSize = 10.0 + pct * 10.0;
                          final opacity  = 0.4 + pct * 0.6;
                          return GestureDetector(
                            onTap: () => _showTagInfo(context, tag, count, isDark),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: AppTheme.accent.withValues(alpha: 0.08 + pct * 0.12),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: AppTheme.accent.withValues(alpha: 0.15 + pct * 0.25)),
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Text('#$tag', style: TextStyle(fontSize: fontSize, color: AppTheme.accent.withValues(alpha: opacity), fontWeight: pct > 0.6 ? FontWeight.bold : FontWeight.normal)),
                                const SizedBox(width: 4),
                                Text('$count', style: TextStyle(fontSize: 9, color: Colors.grey.withValues(alpha: opacity))),
                              ]),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 24),
                      // List view
                      Text(context.tr('lbl_tag_list'), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.muted)),
                      const SizedBox(height: 8),
                      ...sorted.take(20).map((entry) {
                        final pct = maxCount > 0 ? entry.value / maxCount : 0.0;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(children: [
                            SizedBox(width: 120, child: Text('#${entry.key}', style: TextStyle(fontSize: 12, color: AppTheme.text2), overflow: TextOverflow.ellipsis)),
                            Expanded(child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(value: pct, backgroundColor: Colors.grey.withValues(alpha: 0.15), color: AppTheme.accent, minHeight: 6),
                            )),
                            const SizedBox(width: 8),
                            SizedBox(width: 28, child: Text('${entry.value}', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.muted), textAlign: TextAlign.right)),
                          ]),
                        );
                      }),
                    ]),
                  ),
                ),
    );
  }

  void _showTagInfo(BuildContext context, String tag, int count, bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            Icon(Icons.label_rounded, color: AppTheme.accent),
            const SizedBox(width: 8),
            Text('#$tag', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
              child: Text(context.tr('lbl_count_issues', args: ['$count']), style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold, fontSize: 13)),
            ),
          ]),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('btn_close')))),
        ]),
      ),
    );
  }
}
