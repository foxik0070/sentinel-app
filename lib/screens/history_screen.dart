import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../theme/app_theme.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String _content = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final content = await api.fetchHistory();
    if (mounted) setState(() { _content = content; _loading = false; });
  }

  List<Widget> _renderMarkdown(String text, bool isDark) {
    final lines = text.split('\n');
    return lines.map((line) {
      if (line.startsWith('### ')) {
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(line.substring(4), style: TextStyle(color: AppTheme.accent, fontSize: 14, fontWeight: FontWeight.bold)),
        );
      } else if (line.startsWith('## ')) {
        return Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Text(line.substring(3), style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        );
      } else if (line.startsWith('# ')) {
        return Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 6),
          child: Text(line.substring(2), style: TextStyle(color: AppTheme.accent, fontSize: 18, fontWeight: FontWeight.bold)),
        );
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        return Padding(
          padding: const EdgeInsets.only(left: 12, top: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('• ', style: TextStyle(color: Colors.grey)),
              Expanded(child: Text(line.substring(2), style: TextStyle(color: AppTheme.text2, fontSize: 13))),
            ],
          ),
        );
      } else if (line.isEmpty) {
        return const SizedBox(height: 4);
      } else {
        return Text(line, style: TextStyle(color: AppTheme.muted, fontSize: 13));
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: AppTheme.card,
        elevation: 0,
        title: Row(
          children: [
            Icon(Icons.history_edu_rounded, color: AppTheme.accent, size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(context.tr('title_history'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white))),
          ],
        ),
        actions: [IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load)],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : _content.isEmpty
              ? Center(child: Text(context.tr('empty_history'), style: TextStyle(color: AppTheme.muted)))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: _renderMarkdown(_content, isDark),
                ),
    );
  }
}
