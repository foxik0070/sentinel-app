import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/sentinel_provider.dart';
import '../services/api_ext_overview.dart';
import '../services/api_ext_wiki.dart';
import '../l10n/tr_extension.dart';
import '../widgets/mode_strip.dart';
import '../theme/app_theme.dart';
import '../widgets/instance_switch.dart';
import '../widgets/look.dart';
import '../widgets/read_screen.dart';

class WikiScreen extends StatelessWidget {
  const WikiScreen({super.key});
  @override
  Widget build(BuildContext context) => ReadScreen(
        title: context.tr('title_wiki'),
        webOnly: true,
        load: (api) => api.read('/api/wiki'),
        cards: (c, d, _) => [
          for (final p in asMaps(d['pages']))
            ListRow('${p['title'] ?? p['slug']}',
                lines: ['${p['updated_by'] ?? ''} · ${localTime(p['updated_at'])}'],
                onTap: () => openHere(c, WikiDetailScreen(slug: '${p['slug']}', title: '${p['title'] ?? ''}'))),
        ],
      );
}

// ─── Detail ───

class WikiDetailScreen extends StatefulWidget {
  final String slug;
  final String title;
  const WikiDetailScreen({required this.slug, required this.title, super.key});
  @override
  State<WikiDetailScreen> createState() => _WikiDetailScreenState();
}

class _WikiDetailScreenState extends State<WikiDetailScreen> with Readings {
  Map<String, dynamic>? _page;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final api = context.read<SentinelProvider>().apiService;
    final data = await reading(() => api.fetchWikiPage(widget.slug));
    if (mounted) setState(() { _page = data; _loading = false; });
  }

  List<Widget> _renderMarkdown(String text, bool isDark) {
    return text.split('\n').map((line) {
      if (line.startsWith('### ')) {
        return Padding(padding: const EdgeInsets.only(top: 10, bottom: 2),
          child: Text(line.substring(4), style: TextStyle(color: AppTheme.accent, fontSize: 14, fontWeight: FontWeight.bold)));
      } else if (line.startsWith('## ')) {
        return Padding(padding: const EdgeInsets.only(top: 14, bottom: 4),
          child: Text(line.substring(3), style: TextStyle(color: AppTheme.text, fontSize: 16, fontWeight: FontWeight.bold)));
      } else if (line.startsWith('# ')) {
        return Padding(padding: const EdgeInsets.only(top: 18, bottom: 6),
          child: Text(line.substring(2), style: TextStyle(color: AppTheme.accent, fontSize: 18, fontWeight: FontWeight.bold)));
      } else if (line.startsWith('- ') || line.startsWith('* ')) {
        return Padding(
          padding: const EdgeInsets.only(left: 12, top: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('• ', style: TextStyle(color: AppTheme.muted)),
            Expanded(child: Text(line.substring(2), style: TextStyle(color: AppTheme.text2, fontSize: 13))),
          ]),
        );
      } else if (line.startsWith('**') && line.endsWith('**') && line.length > 4) {
        return Padding(padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(line.substring(2, line.length - 2), style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.text)));
      } else if (line.isEmpty) {
        return const SizedBox(height: 4);
      } else {
        return Padding(padding: const EdgeInsets.symmetric(vertical: 1),
          child: Text(line, style: TextStyle(color: AppTheme.text2, fontSize: 13)));
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final page = _page;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: SessionTitle(widget.title),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.accent))
          : readError != null ? ReadError(readError!)
          : page == null
              ? Center(child: Text(context.tr('wiki_not_found'), style: TextStyle(color: AppTheme.muted)))
              : ListView(
                  padding: pagePadding(context, 16),
                  children: [
                    Text(page['title'] ?? '', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppTheme.text)),
                    const SizedBox(height: 4),
                    Text('${page['updated_by'] ?? ''} · ${page['updated_at'] ?? ''}',
                      style: TextStyle(fontSize: 11, color: AppTheme.muted)),
                    const Divider(height: 24),
                    ..._renderMarkdown(page['content'] ?? '', isDark),
                  ],
                ),
    );
  }
}
