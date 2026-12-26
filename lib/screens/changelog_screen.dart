import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

class ChangelogScreen extends StatefulWidget {
  const ChangelogScreen({super.key});
  @override
  State<ChangelogScreen> createState() => _ChangelogScreenState();
}

class _ChangelogScreenState extends State<ChangelogScreen> {
  List _commits = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await api.fetchChangelog();
    if (mounted) setState(() { _commits = data; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(children: [
          Icon(Icons.history_edu_rounded, color: AppTheme.accent, size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_changelog'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : _commits.isEmpty
              ? Center(child: Text(context.tr('empty_no_changelog'), style: TextStyle(color: AppTheme.faint)))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(14),
                    itemCount: _commits.length,
                    itemBuilder: (_, i) {
                      final c = _commits[i] as Map;
                      final short   = c['short'] as String? ?? '';
                      final subject = c['subject'] as String? ?? '';
                      final author  = c['author'] as String? ?? '';
                      final when    = c['when'] as String? ?? '';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.card,
                          borderRadius: BorderRadius.circular(10),
                          border: Border(left: BorderSide(color: AppTheme.accent, width: 3)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05), blurRadius: 6, offset: const Offset(0, 2))],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(color: AppTheme.accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                              child: Text(short, style: TextStyle(fontFamily: 'monospace', fontSize: 10, color: AppTheme.accent, fontWeight: FontWeight.bold)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(subject, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.text)),
                              const SizedBox(height: 4),
                              Row(children: [
                                Icon(Icons.person_outline_rounded, size: 11, color: AppTheme.faint),
                                const SizedBox(width: 3),
                                Text(author, style: TextStyle(fontSize: 10, color: AppTheme.faint)),
                                const Spacer(),
                                Text(when, style: const TextStyle(fontSize: 10, color: Colors.grey)),
                              ]),
                            ])),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
