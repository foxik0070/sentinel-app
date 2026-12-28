import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../l10n/tr_extension.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> with Readings {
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
    final content = await reading(api.fetchHistory);
    if (mounted) setState(() { _content = content; _loading = false; });
  }

  List<Widget> _renderMarkdown(String text, bool isDark) {
    final lines = text.replaceAllMapped(RegExp(r'([^\n])\n {2,}(?=\S)'), (m) => '${m[1]} ').split('\n');
    return lines.map((line) {
      if (line.startsWith('### ')) {
        return Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Text(line.substring(4), style: TextStyle(color: AppTheme.accent, fontSize: 14, fontWeight: FontWeight.bold)),
        );
      } else if (line.startsWith('## ')) {
        return Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 4),
          child: Text(line.substring(3), style: TextStyle(color: AppTheme.text, fontSize: 16, fontWeight: FontWeight.bold)),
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
              Text('• ', style: TextStyle(color: AppTheme.muted)),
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
        title: SessionTitle(context.tr('title_history')),
        actions: [IconButton(icon: const Icon(Icons.refresh, size: 18), onPressed: _load)],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : readError != null ? ReadError(readError!)
          : _content.isEmpty
              ? Center(child: Text(context.tr('empty_history'), style: TextStyle(color: AppTheme.muted)))
              : ListView(
                  padding: pagePadding(context, 16),
                  children: _renderMarkdown(_content, isDark),
                ),
    );
  }
}
