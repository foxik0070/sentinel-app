import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';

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
        backgroundColor: isDark ? const Color(0xff1a1a1a) : Colors.white,
        elevation: 0,
        title: Row(children: [
          const Icon(Icons.history_edu_rounded, color: Color(0xff0078d4), size: 20),
          const SizedBox(width: 8),
          Flexible(child: Text(context.tr('title_changelog'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
        ]),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xff0078d4)))
          : _commits.isEmpty
              ? Center(child: Text(context.tr('empty_no_changelog'), style: TextStyle(color: isDark ? Colors.white38 : Colors.black38)))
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
                          color: isDark ? const Color(0xff1e1e1e) : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border(left: const BorderSide(color: Color(0xff0078d4), width: 3)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.05), blurRadius: 6, offset: const Offset(0, 2))],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                              decoration: BoxDecoration(color: const Color(0xff0078d4).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                              child: Text(short, style: const TextStyle(fontFamily: 'monospace', fontSize: 10, color: Color(0xff0078d4), fontWeight: FontWeight.bold)),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(subject, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isDark ? Colors.white : Colors.black87)),
                              const SizedBox(height: 4),
                              Row(children: [
                                Icon(Icons.person_outline_rounded, size: 11, color: isDark ? Colors.white38 : Colors.black38),
                                const SizedBox(width: 3),
                                Text(author, style: TextStyle(fontSize: 10, color: isDark ? Colors.white38 : Colors.black38)),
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
